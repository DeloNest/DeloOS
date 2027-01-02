#!/usr/bin/env python3
"""DeloOS installer backend — everything the installer UI needs, as JSON on stdout.

    deloos_install.py disks                  the disks the system can go on
    deloos_install.py options                keyboards, time zones, firmware (UEFI/BIOS), GPU
    deloos_install.py plan    ANSWERS.json   check the answers; a readable summary + the
                                             archinstall configuration (nothing is changed)
    deloos_install.py install ANSWERS.json   install (root): progress lines {"stage","percent","line"}

The disk work itself — partitioning, formatting, encryption, pacstrap, GRUB, snapper —
is done by archinstall (Arch's own installer library, 4.x configuration format): this
file only turns the user's answers into its configuration. Nothing is ever written to a
disk the answers do not name, and `plan` never writes anything.

ANSWERS (from the UI):
{
  "language": "ar" | "en",
  "keyboard": ["us", "ara"],
  "timezone": "Asia/Riyadh",
  "hostname": "deloos",
  "user": {"name": "...", "fullname": "...", "password": "...", "autologin": true},
  "disk": {
    "mode": "erase" | "alongside" | "manual",
    "device": "/dev/nvme0n1",
    "free_region": {"start": BYTES, "size": BYTES},        # alongside: the free space used
    "partitions": [ ... ],                                  # manual, see manual_partitions()
    "encrypt": false, "encryption_password": ""
  },
  "gpu": "nvidia" | "amd" | "intel" | "none",
  "extras": ["flatpak", "pamac-aur", ...]
}
"""
import json
import os
import re
import shlex
import subprocess
import sys
import time
import uuid
from pathlib import Path

MiB = 1024 ** 2
GiB = 1024 ** 3
MIN_SYSTEM = 25 * GiB                 # smallest space DeloOS is installed on
BOOT_SIZE = 1 * GiB
REPO_URL = os.environ.get("DELOOS_REPO_URL", "https://github.com/DeloNest/DeloOS/releases/download/repo-$arch")
BTRFS_SUBVOLS = [("@", "/"), ("@home", "/home"), ("@log", "/var/log"), ("@pkg", "/var/cache/pacman/pkg")]
SERVICES = ["NetworkManager", "systemd-resolved", "bluetooth", "sddm", "power-profiles-daemon", "ufw", "fstrim.timer", "grub-btrfsd"]


def out(obj):
    print(json.dumps(obj, ensure_ascii=False), flush=True)


def is_uefi() -> bool:
    return Path("/sys/firmware/efi").is_dir()


# ── Disks ────────────────────────────────────────────────────────────────────
def live_medium_disks() -> set:
    """The disk(s) the live system runs from — never offered."""
    disks = set()
    for mnt in ("/run/archiso/bootmnt", "/run/archiso/img_dev"):
        try:
            src = subprocess.run(["findmnt", "-no", "SOURCE", mnt], capture_output=True, text=True).stdout.strip()
            if src:
                pk = subprocess.run(["lsblk", "-no", "PKNAME", src], capture_output=True, text=True).stdout.strip()
                disks.add("/dev/" + (pk or Path(src).name))
        except OSError:
            pass
    return disks


def sysfs_int(path: Path, default=0) -> int:
    try:
        return int(path.read_text().strip())
    except (OSError, ValueError):
        return default


def guess_os(p: dict) -> str:
    fs, label = (p.get("fstype") or ""), (p.get("label") or p.get("partlabel") or "").lower()
    if fs == "ntfs" or "windows" in label or "microsoft" in label:
        return "windows"
    if fs in ("ext4", "btrfs", "xfs", "f2fs"):
        return "linux"
    if fs == "vfat" and ("efi" in label or (p.get("parttypename") or "").lower().startswith("efi")):
        return "efi"
    return ""


def list_disks() -> list:
    raw = subprocess.run(["lsblk", "-J", "-b", "-o",
                          "NAME,PATH,SIZE,MODEL,TYPE,TRAN,RM,RO,ROTA,PTTYPE,FSTYPE,LABEL,PARTLABEL,PARTTYPENAME,MOUNTPOINTS,LOG-SEC"],
                         capture_output=True, text=True, check=True).stdout
    skip = live_medium_disks()
    disks = []
    for d in json.loads(raw).get("blockdevices", []):
        if d.get("type") != "disk" or d.get("ro") or d["path"] in skip or d["path"].startswith(("/dev/zram", "/dev/loop")):
            continue
        sector = d.get("log-sec") or 512
        parts = []
        for c in d.get("children") or []:
            if c.get("type") != "part":
                continue
            name = Path(c["path"]).name
            start = sysfs_int(Path(f"/sys/class/block/{name}/start")) * 512
            parts.append({"path": c["path"], "start": start, "size": c.get("size") or 0,
                          "fstype": c.get("fstype") or "", "label": c.get("label") or c.get("partlabel") or "",
                          "mounted": any(m for m in (c.get("mountpoints") or []) if m),
                          "os": guess_os(c)})
        parts.sort(key=lambda p: p["start"])
        disks.append({
            "path": d["path"], "model": (d.get("model") or "").strip(), "size": d.get("size") or 0,
            "transport": d.get("tran") or "", "removable": bool(d.get("rm")), "ssd": not d.get("rota"),
            "table": d.get("pttype") or "", "sector": sector, "partitions": parts,
            "free": free_regions(d.get("size") or 0, parts, d.get("pttype") or ""),
            "systems": sorted({p["os"] for p in parts if p["os"] in ("windows", "linux")}),
        })
    return disks


def align_up(v: int) -> int:
    return (v + MiB - 1) // MiB * MiB


def align_down(v: int) -> int:
    return v // MiB * MiB


def usable_end(size: int, table: str) -> int:
    """Last usable byte boundary. GPT: archinstall refuses a partition ending after
    size - 1 MiB (Size.gpt_end), not just the 33 sectors of the backup header, so a disk
    whose size is not a whole number of MiB failed with "overlaps backup GPT header"."""
    return align_down(size - (MiB if table in ("gpt", "") else 0))


def free_regions(size: int, parts: list, table: str) -> list:
    """Unpartitioned stretches of at least 1 GiB, aligned to 1 MiB."""
    regions, cursor = [], MiB
    for p in parts:
        if p["start"] - cursor >= GiB:
            regions.append({"start": align_up(cursor), "size": align_down(p["start"]) - align_up(cursor)})
        cursor = max(cursor, p["start"] + p["size"])
    end = usable_end(size, table)
    if end - cursor >= GiB:
        regions.append({"start": align_up(cursor), "size": end - align_up(cursor)})
    return regions


# ── Options for the UI ───────────────────────────────────────────────────────
def detect_gpu() -> str:
    try:
        lspci = subprocess.run(["lspci", "-mm"], capture_output=True, text=True).stdout.lower()
    except OSError:
        return "none"
    vga = [l for l in lspci.splitlines() if "vga" in l or "3d controller" in l or "display" in l]
    text = " ".join(vga)
    if "nvidia" in text:
        return "nvidia"
    if "amd" in text or "ati " in text or "radeon" in text:
        return "amd"
    if "intel" in text:
        return "intel"
    return "none"


def options() -> dict:
    zones = []
    try:
        zones = subprocess.run(["timedatectl", "list-timezones"], capture_output=True, text=True).stdout.split()
    except OSError:
        pass
    return {"uefi": is_uefi(), "gpu": detect_gpu(), "timezones": zones,
            "keyboards": [{"id": "us", "name": "English (US)"}, {"id": "ara", "name": "العربية"},
                          {"id": "fr", "name": "Français"}, {"id": "de", "name": "Deutsch"},
                          {"id": "tr", "name": "Türkçe"}, {"id": "gb", "name": "English (UK)"}]}


# ── Answers → archinstall configuration ─────────────────────────────────────
# archinstall parses every size with its disk's sector size (SectorSize.parse_args reads
# ["value"]): None crashed the install at 1%. Set from the chosen disk (512 or 4096).
_SECTOR = 512


def size(v: int) -> dict:
    return {"value": int(v), "unit": "B", "sector_size": {"value": _SECTOR, "unit": "B"}}


def part(status, start, length, fs=None, mountpoint=None, flags=(), subvols=(), dev_path=None, opts=()):
    return {"obj_id": str(uuid.uuid4()), "status": status, "type": "primary",
            "start": size(start), "size": size(length), "fs_type": fs, "mountpoint": mountpoint,
            "mount_options": list(opts), "flags": list(flags), "dev_path": dev_path,
            "btrfs": [{"name": n, "mountpoint": m} for n, m in subvols]}


def system_partitions(start: int, end: int, uefi: bool) -> list:
    """DeloOS's two partitions in [start, end): the boot partition and btrfs for the rest."""
    boot = part("create", start, BOOT_SIZE, "fat32", "/boot", ["boot", "esp"] if uefi else ["boot"])
    root_start = start + BOOT_SIZE
    root = part("create", root_start, end - root_start, "btrfs", None, (),
                BTRFS_SUBVOLS, opts=["compress=zstd", "noatime"])
    return [boot, root]


class PlanError(Exception):
    pass


def disk_config(a: dict, disks: list, uefi: bool) -> tuple:
    d = a.get("disk") or {}
    disk = next((x for x in disks if x["path"] == d.get("device")), None)
    global _SECTOR
    _SECTOR = int((disk or {}).get("sector") or 512)
    if not disk:
        raise PlanError("disk_missing")
    mode = d.get("mode")
    summary, warnings = [], []
    if mode == "erase":
        end = usable_end(disk["size"], "gpt" if uefi else "dos")
        if end - MiB < MIN_SYSTEM:
            raise PlanError("disk_too_small")
        mods = [{"device": disk["path"], "wipe": True, "partitions": system_partitions(MiB, end, uefi)}]
        summary.append(("erase", disk["path"]))
        if disk["systems"]:
            warnings.append(("erases_systems", ", ".join(disk["systems"])))
        config_type = "default_layout"
    elif mode == "alongside":
        r = d.get("free_region") or {}
        region = next((f for f in disk["free"] if f["start"] == r.get("start")), None)
        if not region:
            raise PlanError("free_region_missing")
        if region["size"] < MIN_SYSTEM:
            raise PlanError("free_region_too_small")
        if uefi and disk["table"] != "gpt":
            raise PlanError("alongside_needs_gpt")
        existing = [part("existing", p["start"], p["size"], None, None, dev_path=p["path"]) for p in disk["partitions"]]
        for e in existing:            # leave every partition as it is, unmounted, untouched
            e["fs_type"] = None
        mods = [{"device": disk["path"], "wipe": False,
                 "partitions": existing + system_partitions(region["start"], region["start"] + region["size"], uefi)}]
        summary.append(("alongside", disk["path"], region["size"]))
        config_type = "manual_partitioning"
    elif mode == "manual":
        mods, summary = manual_partitions(d, disk, uefi)
        config_type = "manual_partitioning"
    else:
        raise PlanError("mode_missing")

    cfg = {"config_type": config_type, "device_modifications": mods,
           "btrfs_options": {"snapshot_config": {"type": "Snapper"}}}
    if d.get("encrypt"):
        if len(d.get("encryption_password") or "") < 8:
            raise PlanError("encryption_password_short")
        roots = [p["obj_id"] for m in mods for p in m["partitions"]
                 if p["status"] in ("create", "modify") and (p["mountpoint"] == "/" or p["btrfs"])]
        cfg["disk_encryption"] = {"encryption_type": "luks", "partitions": roots}
        summary.append(("encrypted",))
    return cfg, summary, warnings


def manual_partitions(d: dict, disk: dict, uefi: bool) -> tuple:
    """d["partitions"]: the disk's partitions after the user's edits, each
         {"action": "keep" | "delete" | "format" | "create",
          "path": "/dev/sda2" (keep/delete/format), "start": B, "size": B,
          "fs": "btrfs|ext4|xfs|fat32|linux-swap", "mountpoint": "/" | "/boot" | "/home" | ...}"""
    known = {p["path"]: p for p in disk["partitions"]}
    parts, summary, mounts = [], [], set()
    spans = []
    for e in d.get("partitions") or []:
        act = e.get("action")
        if act in ("keep", "delete", "format"):
            p = known.get(e.get("path"))
            if not p:
                raise PlanError("partition_missing")
            if act == "keep":
                parts.append(part("existing", p["start"], p["size"], dev_path=p["path"],
                                  mountpoint=e.get("mountpoint") or None))
                spans.append((p["start"], p["size"]))
            elif act == "delete":
                parts.append(part("delete", p["start"], p["size"], dev_path=p["path"]))
                summary.append(("delete", p["path"]))
            else:
                parts.append(part("modify", p["start"], p["size"], e.get("fs"), None, dev_path=p["path"]))
                spans.append((p["start"], p["size"]))
                summary.append(("format", p["path"], e.get("fs"), e.get("mountpoint")))
        elif act == "create":
            start, length = align_up(int(e.get("start", 0))), align_down(int(e.get("size", 0)))
            if length < 32 * MiB:
                raise PlanError("partition_too_small")
            parts.append(part("create", start, length, e.get("fs"), None))
            spans.append((start, length))
            summary.append(("create", length, e.get("fs"), e.get("mountpoint")))
        else:
            raise PlanError("bad_action")
        mp = e.get("mountpoint")
        if act != "delete" and mp:
            if mp in mounts:
                raise PlanError("mountpoint_twice")
            mounts.add(mp)
            last = parts[-1]
            if last["fs_type"] == "btrfs" and mp == "/":
                last["btrfs"] = [{"name": n, "mountpoint": m} for n, m in BTRFS_SUBVOLS]
                last["mount_options"] = ["compress=zstd", "noatime"]
            else:
                last["mountpoint"] = mp
            if mp == "/boot":
                last["flags"] = ["boot", "esp"] if uefi else ["boot"]
    spans.sort()
    for (s1, l1), (s2, _) in zip(spans, spans[1:]):
        if s1 + l1 > s2:
            raise PlanError("partitions_overlap")
    if spans and spans[-1][0] + spans[-1][1] > usable_end(disk["size"], disk["table"] or "gpt"):
        raise PlanError("partition_past_end")
    if "/" not in mounts:
        raise PlanError("no_root")
    if "/boot" not in mounts:
        raise PlanError("no_boot")
    return [{"device": disk["path"], "wipe": False, "partitions": parts}], summary


VALID_USER = re.compile(r"^[a-z_][a-z0-9_-]{0,31}$")
VALID_HOST = re.compile(r"^[A-Za-z0-9][A-Za-z0-9-]{0,62}$")


def build(a: dict) -> dict:
    uefi = is_uefi()
    disks = list_disks()
    u = a.get("user") or {}
    if not VALID_USER.match(u.get("name") or ""):
        raise PlanError("bad_username")
    if len(u.get("password") or "") < 4:
        raise PlanError("password_short")
    host = a.get("hostname") or "deloos"
    if not VALID_HOST.match(host):
        raise PlanError("bad_hostname")
    dcfg, summary, warnings = disk_config(a, disks, uefi)

    lang = "ar" if a.get("language") == "ar" else "en"
    keyboard = [k for k in (a.get("keyboard") or ["us"]) if re.match(r"^[a-z]{2,8}$", k)] or ["us"]
    gpu = a.get("gpu") if a.get("gpu") in ("nvidia", "amd", "intel") else ""
    extras = [x for x in (a.get("extras") or []) if re.match(r"^[a-z0-9@._+-]+$", x)]
    packages = ["deloway-meta"] + ([f"deloway-hw-{gpu}"] if gpu else []) + ["linux-headers"] + extras
    name = u["name"]

    commands = [
        # Both languages available; the interface language comes from DeloWay's own config.
        "sed -i 's/^#\\(ar_SA.UTF-8\\)/\\1/; s/^#\\(en_US.UTF-8\\)/\\1/' /etc/locale.gen && locale-gen",
        "sed -i 's/^ENABLED=no/ENABLED=yes/' /etc/ufw/ufw.conf",
        # DeloWay for the new user: ensure parent dirs (~/.config, ~/.cache, ~/.local) are
        # owned by the user (install -d -o only sets owner on the final directory, which left
        # ~/.config owned by root and broke Helium and GTK/Qt theming).
        f"install -d -o {name} -g {name} /home/{name}/.config /home/{name}/.config/deloway /home/{name}/.cache /home/{name}/.local /home/{name}/.local/share /home/{name}/.local/state",
        "jq --arg lang %s --argjson kb %s '.system.uiLanguage = $lang | .system.keyboardLayouts = $kb | .defaultApps.browser = \"helium-browser\" | .defaultApps.fileManager = \"nautilus\"' "
        "/usr/share/deloway/config/deloway.json > /home/%s/.config/deloway/deloway.json"
        % (shlex.quote(lang), shlex.quote(json.dumps(keyboard)), name),
        f"chown -R {name}:{name} /home/{name}/.config /home/{name}/.cache /home/{name}/.local",
        # Local DNS caching stub resolver (paired with systemd-resolved in SERVICES).
        "ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf",
        # Silent monochrome boot splash (Plymouth) on the installed system.
        "grep -q '\\bplymouth\\b' /etc/mkinitcpio.conf || sed -i 's/^\\(HOOKS=([^)]*\\)\\budev\\b/\\1udev plymouth/' /etc/mkinitcpio.conf",
        "command -v plymouth-set-default-theme >/dev/null 2>&1 && plymouth-set-default-theme deloos || true",
        "command -v plymouth >/dev/null 2>&1 && mkinitcpio -P || true",
        "if [ -f /etc/default/grub ]; then grep -q 'splash' /etc/default/grub || sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT=\"\\([^\"]*\\)\"/GRUB_CMDLINE_LINUX_DEFAULT=\"\\1 quiet splash loglevel=3 rd.systemd.show_status=auto rd.udev.log_level=3 vt.global_cursor_default=0\"/' /etc/default/grub; grub-mkconfig -o /boot/grub/grub.cfg || true; fi",
    ]
    fullname = " ".join(str(u.get("fullname") or "").splitlines()).strip()
    if fullname:
        commands.append(f"usermod -c {shlex.quote(fullname)} {name}")
    if "flatpak" in extras:
        commands.append("flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || true")
    if u.get("autologin"):   # the same file DeloWay's Settings → Users and lock screen read
        commands.append("mkdir -p /etc/sddm.conf.d && printf '[Autologin]\\nUser=%s\\nSession=deloway.desktop\\nRelogin=false\\n' %s"
                        " > /etc/sddm.conf.d/20-deloway-autologin.conf" % ("%s", shlex.quote(name)))

    config = {
        "archinstall-language": "English",
        "app_config": {"audio_config": {"audio": "pipewire"}, "bluetooth_config": {"enabled": True}},
        "audio_config": {"audio": "pipewire"},
        "bootloader_config": {"bootloader": "Grub", "uki": False, "removable": False},
        "disk_config": dcfg,
        "hostname": host,
        "kernels": ["linux"],
        "locale_config": {"kb_layout": keyboard[0], "sys_enc": "UTF-8",
                          "sys_lang": "ar_SA.UTF-8" if lang == "ar" else "en_US.UTF-8"},
        "mirror_config": {"optional_repositories": ["multilib"],
                          "custom_repositories": [{"name": "deloos", "url": REPO_URL,
                                                   "sign_check": "Required", "sign_option": "TrustedOnly"}]},
        "network_config": {"type": "nm"},
        "ntp": True,
        "packages": packages,
        "services": SERVICES,
        "swap": {"enabled": True, "algorithm": "zstd"},
        "timezone": a.get("timezone") or "UTC",
        "custom_commands": commands,
        "silent": True,
    }
    creds = {"users": [{"username": name, "!password": u["password"], "sudo": True, "groups": ["i2c", "video"]}]}
    if dcfg.get("disk_encryption"):
        creds["encryption_password"] = a["disk"]["encryption_password"]
    return {"summary": summary, "warnings": warnings, "config": config, "creds": creds}


# ── Install ──────────────────────────────────────────────────────────────────
# Progress from archinstall's own messages, matched at the start of a line (a package
# name such as "snapper" or "grub" in a download line no longer jumps the bar), and only
# forwards. During package installation pacman's "( n/m) installing" counts 20 → 80 %.
STAGES = [
    (r"^Wiping partitions", "disk", 5),
    (r"^(Delete existing partition|Use existing device)", "disk", 6),
    (r"^Creating partitions", "disk", 10),
    (r"^(luks2 formatting|Creating subvolumes)", "disk", 15),
    (r"^(Waiting for pacman-init|Installing packages)", "packages", 20),
    (r"^(Creating user|Setting password for)", "users", 82),
    (r"^(GRUB (boot|EFI) partition|Adding bootloader|Installing grub|grub-install)", "boot", 88),
    (r"^Executing custom command", "finish", 95),
]
PACMAN_COUNT = re.compile(r"^\(\s*(\d+)/(\d+)\)\s+(installing|upgrading|reinstalling)")
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]|\x1b[()][A-Z0-9]")
VERBOSE_SPAM = re.compile(
    r"grub-install: info: (adding a relocation entry|adding a padding fixup|writing \d+ bytes of a fixup block|copying )"
)
INSTALL_LOG = "/var/log/archinstall/install.log"


def clean(line: str) -> str:
    """archinstall/pacman output as plain text: no colour codes, only the last \\r frame."""
    return ANSI.sub("", line.split("\r")[-1]).strip()


def progress(line: str, percent: float, stage: str):
    for rx, st, pc in STAGES:
        if pc > percent and re.search(rx, line):
            percent, stage = pc, st
    m = PACMAN_COUNT.match(line)
    if m and stage == "packages":
        n, total = int(m.group(1)), max(1, int(m.group(2)))
        percent = max(percent, min(80.0, 20 + 60 * n / total))
    return percent, stage


def install(a: dict):
    if os.geteuid() != 0:
        raise PlanError("needs_root")
    b = build(a)
    work = Path("/run/deloos-installer")
    work.mkdir(mode=0o700, exist_ok=True)
    cfg, creds = work / "config.json", work / "creds.json"
    cfg.write_text(json.dumps(b["config"]))
    creds.touch(mode=0o600)
    creds.write_text(json.dumps(b["creds"]))
    out({"stage": "start", "percent": 1, "line": ""})
    proc = subprocess.Popen(["archinstall", "--config", str(cfg), "--creds", str(creds), "--silent"],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
    percent, stage, tail = 1.0, "start", []
    last_emit = 0.0
    last_stage = "start"
    last_percent = 1.0
    try:
        for raw in proc.stdout:
            line = clean(raw)
            if not line:
                continue
            tail = (tail + [line])[-25:]
            percent, stage = progress(line, percent, stage)
            rounded_pct = round(percent, 1)
            state_changed = (stage != last_stage) or (rounded_pct != last_percent)
            if not state_changed:
                if VERBOSE_SPAM.search(line):
                    continue
                now = time.monotonic()
                if now - last_emit < 0.12:
                    continue
            out({"stage": stage, "percent": rounded_pct, "line": line[-300:]})
            last_emit = time.monotonic()
            last_stage = stage
            last_percent = rounded_pct
        rc = proc.wait()
    finally:
        creds.unlink(missing_ok=True)        # the passwords never stay on disk
    end = {"stage": "done" if rc == 0 else "failed", "percent": 100 if rc == 0 else round(percent, 1),
           "line": "", "code": rc}
    if rc != 0:
        # the reason, not archinstall's last "share-log" hint: the lines before it and the log
        end.update(tail=[l for l in tail if "share-log" not in l][-15:], log=INSTALL_LOG)
    out(end)
    sys.exit(rc)


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        if cmd == "disks":
            out(list_disks())
        elif cmd == "options":
            out(options())
        elif cmd in ("plan", "install"):
            answers = json.loads(Path(sys.argv[2]).read_text()) if len(sys.argv) > 2 else json.load(sys.stdin)
            if cmd == "plan":
                b = build(answers)
                b.pop("creds")
                out({"ok": True, **b})
            else:
                install(answers)
        else:
            sys.exit(__doc__)
    except PlanError as e:
        out({"ok": False, "error": str(e)})
        sys.exit(3)


if __name__ == "__main__":
    main()
