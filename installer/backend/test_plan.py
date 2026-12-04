#!/usr/bin/env python3
"""Plan tests on synthetic disks (no real disk is read or touched): python3 test_plan.py"""
import unittest
from unittest import mock

import deloos_install as di

GiB, MiB = di.GiB, di.MiB


def disk(path="/dev/vda", size=200 * GiB, parts=(), table="gpt"):
    ps = [dict(path=p[0], start=p[1], size=p[2], fstype=p[3], label="", mounted=False, os=di.guess_os({"fstype": p[3]}))
          for p in parts]
    return {"path": path, "model": "TEST", "size": size, "transport": "", "removable": False, "ssd": True,
            "table": table, "sector": 512, "partitions": ps, "free": di.free_regions(size, ps, table),
            "systems": sorted({p["os"] for p in ps if p["os"] in ("windows", "linux")})}


BASE = {"language": "ar", "keyboard": ["us", "ara"], "timezone": "Asia/Riyadh", "hostname": "deloos",
        "user": {"name": "test", "password": "pass1234", "autologin": False}, "gpu": "amd"}


def plan(disks, disk_answer, uefi=True):
    a = dict(BASE, disk=disk_answer)
    with mock.patch.object(di, "list_disks", return_value=disks), mock.patch.object(di, "is_uefi", return_value=uefi):
        return di.build(a)


def parts_of(b):
    return b["config"]["disk_config"]["device_modifications"][0]["partitions"]


class Plans(unittest.TestCase):
    def test_erase_uefi(self):
        b = plan([disk()], {"mode": "erase", "device": "/dev/vda"})
        boot, root = parts_of(b)
        self.assertEqual(boot["flags"], ["boot", "esp"])
        self.assertEqual(boot["start"]["value"], MiB)
        self.assertEqual(root["start"]["value"], MiB + GiB)
        end = root["start"]["value"] + root["size"]["value"]
        self.assertLessEqual(end, 200 * GiB - 33 * 512)          # GPT backup header kept free
        self.assertEqual(end % MiB, 0)

    def test_erase_bios_has_no_esp_flag(self):
        boot, _ = parts_of(plan([disk(table="dos")], {"mode": "erase", "device": "/dev/vda"}, uefi=False))
        self.assertEqual(boot["flags"], ["boot"])

    def test_erase_too_small(self):
        with self.assertRaisesRegex(di.PlanError, "disk_too_small"):
            plan([disk(size=20 * GiB)], {"mode": "erase", "device": "/dev/vda"})

    def test_alongside_keeps_windows_untouched(self):
        d = disk(parts=[("/dev/vda1", MiB, 100 * MiB, "vfat"), ("/dev/vda2", 101 * MiB, 99 * GiB, "ntfs")])
        self.assertEqual(d["systems"], ["windows"])
        region = d["free"][-1]
        self.assertGreater(region["size"], 90 * GiB)
        ps = parts_of(plan([d], {"mode": "alongside", "device": "/dev/vda", "free_region": {"start": region["start"]}}))
        existing = [p for p in ps if p["status"] == "existing"]
        self.assertEqual([p["dev_path"] for p in existing], ["/dev/vda1", "/dev/vda2"])
        self.assertTrue(all(p["mountpoint"] is None and p["fs_type"] is None for p in existing))
        new = [p for p in ps if p["status"] == "create"]
        self.assertGreaterEqual(new[0]["start"]["value"], 101 * MiB + 99 * GiB)

    def test_alongside_too_small(self):
        d = disk(size=120 * GiB, parts=[("/dev/vda1", MiB, 110 * GiB, "ntfs")])
        with self.assertRaisesRegex(di.PlanError, "free_region_too_small"):
            plan([d], {"mode": "alongside", "device": "/dev/vda", "free_region": {"start": d["free"][0]["start"]}})

    def test_manual_valid(self):
        d = disk(parts=[("/dev/vda1", MiB, GiB, "vfat"), ("/dev/vda2", GiB + MiB, 50 * GiB, "ext4")])
        b = plan([d], {"mode": "manual", "device": "/dev/vda", "partitions": [
            {"action": "format", "path": "/dev/vda1", "fs": "fat32", "mountpoint": "/boot"},
            {"action": "keep", "path": "/dev/vda2", "mountpoint": "/home"},
            {"action": "create", "start": 52 * GiB, "size": 100 * GiB, "fs": "btrfs", "mountpoint": "/"},
        ]})
        ps = parts_of(b)
        self.assertEqual(ps[0]["status"], "modify")
        self.assertEqual(ps[0]["flags"], ["boot", "esp"])
        self.assertEqual(ps[1]["mountpoint"], "/home")
        self.assertEqual([s["name"] for s in ps[2]["btrfs"]], ["@", "@home", "@log", "@pkg"])

    def test_manual_overlap(self):
        d = disk(parts=[("/dev/vda1", MiB, 10 * GiB, "ext4")])
        with self.assertRaisesRegex(di.PlanError, "partitions_overlap"):
            plan([d], {"mode": "manual", "device": "/dev/vda", "partitions": [
                {"action": "keep", "path": "/dev/vda1", "mountpoint": "/boot"},
                {"action": "create", "start": 5 * GiB, "size": 50 * GiB, "fs": "btrfs", "mountpoint": "/"}]})

    def test_manual_needs_boot(self):
        d = disk()
        with self.assertRaisesRegex(di.PlanError, "no_boot"):
            plan([d], {"mode": "manual", "device": "/dev/vda", "partitions": [
                {"action": "create", "start": MiB, "size": 50 * GiB, "fs": "btrfs", "mountpoint": "/"}]})

    def test_encryption_targets_root_only(self):
        b = plan([disk()], {"mode": "erase", "device": "/dev/vda", "encrypt": True, "encryption_password": "longenough"})
        boot, root = parts_of(b)
        self.assertEqual(b["config"]["disk_config"]["disk_encryption"]["partitions"], [root["obj_id"]])
        self.assertEqual(b["creds"]["encryption_password"], "longenough")

    def test_bad_inputs(self):
        for user, err in ((dict(BASE["user"], name="Bad Name"), "bad_username"),
                          (dict(BASE["user"], password="1"), "password_short")):
            with self.subTest(err=err), self.assertRaisesRegex(di.PlanError, err):
                with mock.patch.object(di, "list_disks", return_value=[disk()]):
                    di.build(dict(BASE, user=user, disk={"mode": "erase", "device": "/dev/vda"}))


if __name__ == "__main__":
    unittest.main(verbosity=1)
