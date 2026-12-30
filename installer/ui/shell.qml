//@ pragma UseQApplication
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io

// DeloOS installer — flagship monochrome UI matching the DeloWay desktop aesthetic.
// Every decision ends in one JSON "answers" object passed to ../backend/deloos_install.py
// (`plan` previews what will happen, `install` executes as root via sudo).
ShellRoot {
    id: app

    // ── Look: DeloWay's three monochrome themes, synced with the live session ──
    property string theme: "dark"
    readonly property var palettes: ({
        dark:  { bg: "#050506", rail: "#0b0b0d", surface: "#111114", surface2: "#1b1b20",
                 surfaceHover: "#17171c", border: Qt.rgba(1, 1, 1, 0.11), borderStrong: Qt.rgba(1, 1, 1, 0.24),
                 ink: "#ffffff", ink2: Qt.rgba(1, 1, 1, 0.80), ink3: Qt.rgba(1, 1, 1, 0.56), onInk: "#050506" },
        glass: { bg: "#0c0d11", rail: Qt.rgba(1, 1, 1, 0.035), surface: Qt.rgba(1, 1, 1, 0.055), surface2: Qt.rgba(1, 1, 1, 0.11),
                 surfaceHover: Qt.rgba(1, 1, 1, 0.085), border: Qt.rgba(1, 1, 1, 0.14), borderStrong: Qt.rgba(1, 1, 1, 0.28),
                 ink: "#ffffff", ink2: Qt.rgba(1, 1, 1, 0.82), ink3: Qt.rgba(1, 1, 1, 0.60), onInk: "#08080b" },
        light: { bg: "#f4f4f6", rail: "#ececf0", surface: "#ffffff", surface2: "#e8e8ee",
                 surfaceHover: "#f8f8fb", border: Qt.rgba(0, 0, 0, 0.10), borderStrong: Qt.rgba(0, 0, 0, 0.24),
                 ink: "#111827", ink2: Qt.rgba(0.07, 0.09, 0.15, 0.80), ink3: Qt.rgba(0.07, 0.09, 0.15, 0.58), onInk: "#ffffff" }
    })
    readonly property var pal: palettes[theme] || palettes.dark
    readonly property color bg: pal.bg
    readonly property color railBg: pal.rail
    readonly property color surface: pal.surface
    readonly property color surface2: pal.surface2
    readonly property color surfaceHover: pal.surfaceHover
    readonly property color border: pal.border
    readonly property color borderStrong: pal.borderStrong
    readonly property color ink: pal.ink
    readonly property color ink2: pal.ink2
    readonly property color ink3: pal.ink3
    readonly property color onInk: pal.onInk
    readonly property color danger: "#ef4444"
    readonly property color warn: "#f59e0b"
    readonly property color okColor: "#22c55e"
    readonly property string font: "Cairo"
    readonly property int fast: 140
    readonly property int base: 240
    readonly property int slow: 380

    readonly property var subtitles: [
        [t("اختر لغة المثبّت والنظام الأساسي", "Choose the language of the installer and the system")],
        [t("حدّد لوحات المفاتيح التي تكتب بها ومنطقتك الزمنية", "Select the layouts you type with and your time zone")],
        [t("يحتاج التثبيت اتصالًا بالإنترنت لتنزيل أحدث الحزم", "Installing downloads the latest packages from Arch & DeloOS")],
        [t("اختر القرص وطريقة التقسيم المناسبة لك", "Choose where DeloOS will be installed and how")],
        [t("أنشئ حسابك الشخصي واسم هذا الجهاز", "Create your account and name this computer")],
        [t("راجع جميع الإعدادات قبل تنفيذ أي تغيير على القرص", "Review everything before any changes are written to disk")],
        [t("يجري الآن تنزيل وتجهيز نظامك الجديد", "Downloading and configuring your new system")],
        [""]
    ]

    // ── State ───────────────────────────────────────────────────────────
    readonly property string backend: Quickshell.shellDir + "/../backend/deloos_install.py"
    property string lang: "ar"
    readonly property bool rtl: lang === "ar"
    function t(ar, en) { return rtl ? ar : en; }

    // DELOOS_INSTALLER_STEP / _DEVICE / _USER: test & screenshot overrides
    property int step: Number(Quickshell.env("DELOOS_INSTALLER_STEP") || 0)
    Component.onCompleted: {
        if (Quickshell.env("DELOOS_INSTALLER_DEVICE")) app.device = Quickshell.env("DELOOS_INSTALLER_DEVICE");
        if (Quickshell.env("DELOOS_INSTALLER_USER")) {
            app.userName = Quickshell.env("DELOOS_INSTALLER_USER");
            app.userNameEdited = true;
            app.password = app.password2 = "test1234";
        }
        if (app.step === 5) planDelay.start();
    }

    FileView {
        path: Quickshell.env("HOME") + "/.config/deloway/deloway.json"
        onLoaded: {
            try {
                const n = String((JSON.parse(text()).theme || {}).themeName || "").toLowerCase();
                if (app.palettes[n]) app.theme = n;
            } catch (e) {}
        }
    }

    property bool welcome: app.step === 0 && !Quickshell.env("DELOOS_INSTALLER_STEP")
    readonly property bool live: Quickshell.env("USER") === "deloos"
    Timer { id: planDelay; interval: 1500; onTriggered: app.makePlan() }
    readonly property var steps: [
        t("اللغة", "Language"),
        t("الكتابة والوقت", "Keyboard & time"),
        t("الشبكة", "Network"),
        t("القرص", "Disk"),
        t("المستخدم", "User"),
        t("الملخص", "Summary"),
        t("التثبيت", "Install"),
        t("تم", "Done")
    ]

    property var disks: []
    property var opts: ({ uefi: true, gpu: "none", timezones: [], keyboards: [] })
    property bool online: false
    property bool checkingNet: false

    property var keyboard: ["us", "ara"]
    property string timezone: "Asia/Riyadh"
    property string diskMode: "erase"
    property string device: ""
    property var freeRegion: null
    property var manualParts: []
    property bool encrypt: false
    property string encPassword: ""
    property bool showEncPass: false
    property string userName: ""
    property bool userNameEdited: false
    property string fullName: ""
    property string password: ""
    property string password2: ""
    property bool showPass: false
    property bool showPass2: false
    property string hostname: "deloos"
    property bool autologin: false

    property var plan: null
    property string planError: ""
    property real progress: 0
    property string progressLine: ""
    property string progressStage: ""
    property var progressLog: []
    property var failTail: []
    property string failLog: ""
    property string installState: ""      // "" · running · done · failed

    readonly property var selectedDisk: disks.find(d => d.path === device) || null

    function gib(b) { return (b / 1073741824).toFixed(b >= 1073741824 * 100 ? 0 : 1) + " GB"; }

    function passwordScore(p) {
        if (!p || p.length === 0) return 0;
        let s = 0;
        if (p.length >= 4) s++;
        if (p.length >= 8) s++;
        if (/[A-Z]/.test(p) && /[a-z]/.test(p)) s++;
        if (/[0-9]/.test(p) || /[^A-Za-z0-9]/.test(p)) s++;
        return Math.min(4, s);
    }

    function stageText(st) {
        const m = {
            start: t("التحضير", "Preparing"),
            disk: t("تجهيز القرص", "Preparing the disk"),
            packages: t("تنزيل الحزم وتثبيتها", "Downloading and installing packages"),
            boot: t("تثبيت محمّل الإقلاع", "Installing the boot loader"),
            users: t("إنشاء المستخدم", "Creating the user"),
            snapshots: t("اللقطات", "Snapshots"),
            finish: t("اللمسات الأخيرة", "Finishing touches"),
            done: t("اكتمل", "Done")
        };
        return m[st] || t("جارٍ التثبيت", "Installing");
    }

    function answers() {
        return {
            language: lang, keyboard: keyboard, timezone: timezone, hostname: hostname,
            user: { name: userName, fullname: fullName, password: password, autologin: autologin },
            disk: { mode: diskMode, device: device, free_region: freeRegion,
                    partitions: manualParts, encrypt: encrypt, encryption_password: encPassword },
            gpu: opts.gpu, extras: ["pamac-aur", "flatpak"]
        };
    }

    function suggestUsername(full) {
        return String(full || "").trim().toLowerCase()
            .replace(/[^a-z0-9\s_-]/g, "")
            .split(/\s+/)[0]
            .replace(/^[^a-z_]+/, "")
            .slice(0, 24);
    }

    // ── Backend calls ───────────────────────────────────────────────────
    Process {
        id: disksProc
        command: ["python3", app.backend, "disks"]
        running: true
        stdout: StdioCollector { onStreamFinished: { try { app.disks = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: optsProc
        command: ["python3", app.backend, "options"]
        running: true
        stdout: StdioCollector { onStreamFinished: { try { app.opts = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: netProc
        command: ["sh", "-c", "nmcli -t -f CONNECTIVITY general 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                app.online = text.trim() === "full";
                app.checkingNet = false;
            }
        }
    }
    function checkNetwork() {
        app.checkingNet = true;
        netProc.running = true;
    }
    Timer { interval: 3000; running: app.step === 2; repeat: true; triggeredOnStart: true; onTriggered: app.checkNetwork() }

    Process {
        id: planProc
        stdinEnabled: true
        command: ["python3", app.backend, "plan"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok) { app.plan = r; app.planError = ""; }
                    else { app.plan = null; app.planError = r.error; }
                } catch (e) { app.planError = "backend"; }
            }
        }
        onRunningChanged: if (running) { write(JSON.stringify(app.answers())); stdinEnabled = false; }
    }
    function makePlan() { app.plan = null; app.planError = ""; planProc.stdinEnabled = true; planProc.running = true; }

    Process {
        id: installProc
        stdinEnabled: true
        command: ["sudo", "-n", "python3", app.backend, "install"]
        stdout: SplitParser {
            onRead: (l) => {
                try {
                    const r = JSON.parse(l);
                    app.progress = r.percent / 100;
                    if (r.stage && r.stage !== "failed") app.progressStage = r.stage;
                    if (r.line) { app.progressLine = r.line; app.progressLog = app.progressLog.concat([r.line]).slice(-250); }
                    if (r.tail) app.failTail = r.tail;
                    if (r.log) app.failLog = r.log;
                    if (r.stage === "done") { app.installState = "done"; app.step = 7; }
                    if (r.stage === "failed") app.installState = "failed";
                } catch (e) {}
            }
        }
        onRunningChanged: if (running) { write(JSON.stringify(app.answers())); stdinEnabled = false; }
        onExited: (code) => { if (code !== 0 && app.installState === "running") app.installState = "failed"; }
    }
    function install() { app.installState = "running"; app.step = 6; installProc.stdinEnabled = true; installProc.running = true; }

    function gpuShort(g) {
        const m = { nvidia: "NVIDIA", amd: "AMD", intel: "Intel" };
        return m[g] || t("عام", "Generic");
    }
    function gpuText(g) {
        const m = {
            nvidia: t("NVIDIA (تعريف NVIDIA الرسمي)", "NVIDIA (official NVIDIA driver)"),
            amd: t("AMD (تعريف Mesa مفتوح المصدر)", "AMD (open Mesa driver)"),
            intel: t("Intel (تعريف Mesa مفتوح المصدر)", "Intel (open Mesa driver)")
        };
        return m[g] || t("عام (يعمل على أي جهاز)", "Generic (works everywhere)");
    }
    function diskTypeLabel(d) {
        if (!d) return "";
        if ((d.transport || "").toLowerCase() === "nvme" || String(d.path || "").includes("nvme")) return "NVMe";
        return d.ssd ? "SSD" : "HDD";
    }

    function errorText(e) {
        const m = {
            disk_missing: t("اختر القرص", "Pick a disk"),
            disk_too_small: t("القرص أصغر من 25 جيجا", "The disk is smaller than 25 GB"),
            free_region_missing: t("اختر مساحة فارغة", "Pick a free space"),
            free_region_too_small: t("المساحة الفارغة أقل من 25 جيجا", "The free space is under 25 GB"),
            alongside_needs_gpt: t("هذا القرص بجدول MBR: التثبيت بجانب نظام آخر يحتاج GPT", "This disk uses MBR: installing alongside needs GPT"),
            encryption_password_short: t("كلمة مرور التشفير 8 أحرف على الأقل", "The encryption password needs 8+ characters"),
            no_root: t("حدد قسمًا للنظام ( / )", "Choose a partition for the system ( / )"),
            no_boot: t("حدد قسم الإقلاع ( /boot )", "Choose a boot partition ( /boot )"),
            partitions_overlap: t("قسمان يتداخلان", "Two partitions overlap"),
            partition_past_end: t("قسم يتجاوز نهاية القرص", "A partition goes past the end of the disk"),
            mountpoint_twice: t("نقطة تركيب مكررة", "A mount point is used twice"),
            bad_username: t("اسم المستخدم: أحرف إنجليزية صغيرة وأرقام فقط", "User name: small Latin letters and digits"),
            password_short: t("كلمة المرور 4 أحرف على الأقل", "The password needs 4+ characters"),
            bad_hostname: t("اسم الجهاز غير صالح", "Invalid computer name")
        };
        return m[e] || e;
    }

    // ── Window ──────────────────────────────────────────────────────────
    FloatingWindow {
        id: win
        visible: true
        title: "DeloOS Installer"
        implicitWidth: 1120
        implicitHeight: 740
        color: app.bg

        // ── Welcome screen ──────────────────────────────────────────────
        Rectangle {
            anchors.fill: parent
            z: 10
            visible: app.welcome
            color: app.bg
            LayoutMirroring.enabled: app.rtl
            LayoutMirroring.childrenInherit: true

            // Subtle concentric atmospheric ring behind the hero card
            Rectangle {
                anchors.centerIn: parent
                width: 680; height: 480; radius: 240
                color: Qt.alpha(app.ink, app.theme === "light" ? 0.03 : 0.025)
            }

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width - 72, 660)
                implicitHeight: welcomeCol.implicitHeight + 72
                radius: 28
                color: app.surface
                border.color: app.border
                border.width: 1

                ColumnLayout {
                    id: welcomeCol
                    anchors.fill: parent
                    anchors.margins: 36
                    spacing: 18

                    // Animated DeloWay 4-square monogram
                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 76; height: 76
                        Rectangle {
                            anchors.fill: parent
                            radius: 22
                            color: app.surface2
                            border.color: app.border
                        }
                        Grid {
                            anchors.centerIn: parent
                            columns: 2
                            spacing: 6
                            Repeater {
                                id: heroMark
                                model: 4
                                Rectangle {
                                    property bool lit: true
                                    width: 16; height: 16; radius: 5
                                    color: app.ink
                                    scale: lit ? 1 : 0.65
                                    opacity: lit ? 1 : 0.25
                                    Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutBack } }
                                    Behavior on opacity { NumberAnimation { duration: 300 } }
                                }
                            }
                        }
                    }

                    Label2 {
                        text: app.t("أهلًا بك في DeloOS", "Welcome to DeloOS")
                        size: 34; weight: Font.Bold
                        horizontalAlignment: Text.AlignHCenter
                        Layout.alignment: Qt.AlignHCenter
                    }
                    Label2 {
                        text: app.t("نظام مبني على Arch Linux بواجهة DeloWay — عربي وجاهز من أول إقلاع مع لقطات النظام التلقائية وتحديثات سلسة.",
                                    "An Arch-based system featuring the DeloWay desktop — Arabic-ready from first boot with automatic snapshots and seamless updates.")
                        color: app.ink2; size: 14; wrap: true
                        horizontalAlignment: Text.AlignHCenter
                        Layout.fillWidth: true
                    }

                    // Hardware pills
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8
                        Pill { text: app.opts.uefi ? "UEFI" : "BIOS" }
                        Pill { text: app.t("الرسوميات: ", "GPU: ") + app.gpuShort(app.opts.gpu) }
                        Pill { text: app.t("النسخة الحية", "Live ISO") }
                    }

                    // Live warning card
                    Rectangle {
                        visible: app.live
                        Layout.fillWidth: true
                        implicitHeight: liveNote.implicitHeight + 20
                        radius: 14
                        color: app.surface2
                        border.color: app.border
                        Label2 {
                            id: liveNote
                            anchors.fill: parent
                            anchors.margins: 10
                            text: app.t("أنت الآن في وضع التجربة: النظام يعمل من الذاكرة ولم يُثبَّت بعد، وأي تغيير يُفقد عند إعادة التشغيل.",
                                        "You are running the live session from memory. Nothing is installed yet and changes are lost on restart.")
                            color: app.ink2; size: 12; wrap: true
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }

                    // Language choice cards
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 4
                        spacing: 12
                        BigChoice { title: "العربية"; subtitle: "Arabic (RTL)"; active: app.lang === "ar"; onClicked: app.lang = "ar"; implicitWidth: 196; implicitHeight: 72 }
                        BigChoice { title: "English"; subtitle: "الإنجليزية (LTR)"; active: app.lang === "en"; onClicked: app.lang = "en"; implicitWidth: 196; implicitHeight: 72 }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 8
                        spacing: 12
                        Btn {
                            primary: true
                            text: app.t("بدء تثبيت DeloOS", "Install DeloOS")
                            onClicked: { app.welcome = false; app.step = 1; }
                        }
                        Btn {
                            visible: app.live
                            text: app.t("تجربة بدون تثبيت", "Try without installing")
                            onClicked: Qt.quit()
                        }
                    }
                }
            }
        }

        // ── Main Installer Shell ────────────────────────────────────────
        Item {
            anchors.fill: parent
            LayoutMirroring.enabled: app.rtl
            LayoutMirroring.childrenInherit: true

            RowLayout {
                anchors.fill: parent
                spacing: 0

                // ── Navigation Rail ─────────────────────────────────────
                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 258
                    color: app.railBg

                    // Vertical hairline divider on reading-end edge
                    Rectangle {
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        width: 1
                        color: app.border
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 22
                        spacing: 6

                        // Brand header
                        RowLayout {
                            spacing: 10
                            Layout.bottomMargin: 16
                            Rectangle {
                                width: 32; height: 32; radius: 9
                                color: app.surface2
                                border.color: app.border
                                Grid {
                                    anchors.centerIn: parent
                                    columns: 2
                                    spacing: 3
                                    Repeater {
                                        model: 4
                                        Rectangle { width: 6; height: 6; radius: 2; color: app.ink }
                                    }
                                }
                            }
                            ColumnLayout {
                                spacing: 0
                                Label2 { text: "DeloOS"; size: 18; weight: Font.Bold }
                                Label2 { text: app.t("مثبّت النظام", "System Installer"); size: 11; color: app.ink3 }
                            }
                        }

                        // Interactive Timeline
                        Repeater {
                            model: app.steps
                            delegate: Item {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                implicitHeight: 42
                                readonly property bool done: index < app.step
                                readonly property bool current: index === app.step
                                readonly property bool clickable: done && app.step < 6

                                // Soft pill background for current step
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.topMargin: 2
                                    anchors.bottomMargin: 2
                                    radius: 11
                                    color: parent.current ? app.surface2 : (stepMa.containsMouse && parent.clickable ? app.surfaceHover : "transparent")
                                    border.color: parent.current ? app.border : "transparent"
                                    Behavior on color { ColorAnimation { duration: app.fast } }
                                }

                                // Connector line
                                Rectangle {
                                    visible: index < app.steps.length - 1
                                    x: 20; y: 31; width: 2; height: 22
                                    color: parent.done ? app.ink : app.border
                                    Behavior on color { ColorAnimation { duration: app.base } }
                                }

                                // Node circle
                                Rectangle {
                                    x: 12; y: 12; width: 18; height: 18; radius: 9
                                    color: parent.done ? app.ink : (parent.current ? app.bg : "transparent")
                                    border.color: parent.done || parent.current ? app.ink : app.ink3
                                    border.width: parent.current ? 2 : 1.5
                                    scale: parent.current ? 1.08 : 1
                                    Behavior on color { ColorAnimation { duration: app.base } }
                                    Behavior on scale { NumberAnimation { duration: app.base; easing.type: Easing.OutBack } }
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 6; height: 6; radius: 3
                                        color: app.ink
                                        visible: parent.parent.current
                                    }
                                    Label2 {
                                        anchors.centerIn: parent
                                        visible: parent.parent.done
                                        text: "✓"; size: 10; weight: Font.Bold; color: app.onInk
                                    }
                                }

                                Label2 {
                                    x: 40; y: 10
                                    text: modelData
                                    size: 13
                                    color: parent.current ? app.ink : (parent.done ? app.ink2 : app.ink3)
                                    weight: parent.current ? Font.DemiBold : Font.Normal
                                    Behavior on color { ColorAnimation { duration: app.base } }
                                }

                                MouseArea {
                                    id: stepMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: parent.clickable
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: app.step = index
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }

                        // Hardware info card
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: hwCol.implicitHeight + 18
                            radius: 12
                            color: app.surface
                            border.color: app.border
                            ColumnLayout {
                                id: hwCol
                                anchors.fill: parent
                                anchors.margins: 9
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Label2 { text: app.t("الوضع", "Firmware"); size: 11; color: app.ink3 }
                                    Item { Layout.fillWidth: true }
                                    Label2 { text: app.opts.uefi ? "UEFI" : "BIOS"; size: 11; weight: Font.DemiBold }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Label2 { text: app.t("الرسوميات", "Graphics"); size: 11; color: app.ink3 }
                                    Item { Layout.fillWidth: true }
                                    Label2 { text: app.gpuShort(app.opts.gpu); size: 11; weight: Font.DemiBold }
                                }
                            }
                        }

                        // Segmented theme switcher
                        Label2 { text: app.t("المظهر", "Appearance"); color: app.ink3; size: 11; Layout.topMargin: 8 }
                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            radius: 10
                            color: app.surface
                            border.color: app.border
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 3
                                spacing: 3
                                Repeater {
                                    model: [["dark", "داكن", "Dark"], ["light", "فاتح", "Light"], ["glass", "زجاجي", "Glass"]]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool active: app.theme === modelData[0]
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 7
                                        color: active ? app.ink : (thMa.containsMouse ? app.surface2 : "transparent")
                                        Behavior on color { ColorAnimation { duration: app.fast } }
                                        Label2 {
                                            anchors.centerIn: parent
                                            text: app.t(modelData[1], modelData[2])
                                            size: 11
                                            weight: parent.active ? Font.DemiBold : Font.Normal
                                            color: parent.active ? app.onInk : app.ink2
                                        }
                                        MouseArea {
                                            id: thMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: app.theme = modelData[0]
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ── Active Page Area ────────────────────────────────────
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.leftMargin: 38
                    Layout.rightMargin: 38
                    Layout.topMargin: 30
                    Layout.bottomMargin: 24
                    spacing: 16

                    // Page Header
                    ColumnLayout {
                        id: header
                        Layout.fillWidth: true
                        spacing: 4
                        RowLayout {
                            visible: app.step < 7
                            spacing: 8
                            Pill { text: app.t("الخطوة ", "Step ") + (app.step + 1) + " / 7" }
                            Item { Layout.fillWidth: true }
                        }
                        Label2 { text: app.steps[app.step]; size: 28; weight: Font.Bold }
                        Label2 { text: app.subtitles[app.step][0]; size: 13; color: app.ink2; visible: text.length > 0 }
                    }

                    // Page Stack
                    StackLayout {
                        id: pages
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.topMargin: 4
                        currentIndex: app.step
                        onCurrentIndexChanged: pageIn.restart()
                        transform: Translate { id: pageShift }
                        ParallelAnimation {
                            id: pageIn
                            NumberAnimation { target: pages; property: "opacity"; from: 0; to: 1; duration: app.slow; easing.type: Easing.OutCubic }
                            NumberAnimation { target: pageShift; property: "x"; from: app.rtl ? -24 : 24; to: 0; duration: app.slow; easing.type: Easing.OutCubic }
                        }

                        PageLanguage {}
                        PageKeyboard {}
                        PageNetwork {}
                        PageDisk {}
                        PageUser {}
                        PageSummary {}
                        PageInstall {}
                        PageDone {}
                    }

                    // Bottom Action Bar
                    Rectangle {
                        Layout.fillWidth: true
                        height: 60
                        radius: 16
                        visible: app.step < 6
                        color: app.surface
                        border.color: app.border

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 12

                            Btn {
                                visible: app.step > 0
                                text: app.t("رجوع", "Back")
                                onClicked: app.step--
                            }
                            Item { Layout.fillWidth: true }
                            Label2 {
                                visible: app.step === 5 && app.planError.length > 0
                                text: app.errorText(app.planError)
                                color: app.danger
                                size: 12
                                weight: Font.Medium
                            }
                            Label2 {
                                visible: app.step !== 5 && !app.canContinue()
                                text: app.blockedReason()
                                color: app.ink3
                                size: 12
                            }
                            Btn {
                                primary: true
                                danger: app.step === 5
                                enabled: app.canContinue()
                                text: app.step === 5 ? app.t("ثبّت الآن", "Install now") : app.t("التالي", "Next")
                                onClicked: {
                                    if (app.step === 5) app.install();
                                    else { app.step++; if (app.step === 5) app.makePlan(); }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    function blockedReason() {
        switch (app.step) {
        case 2: return t("التثبيت يحتاج اتصالًا بالإنترنت", "Connect to the internet to continue");
        case 3:
            if (!app.device) return t("اضغط على القرص لتحديده", "Select a disk to continue");
            if (app.diskMode === "alongside" && app.freeRegion === null) return t("اختر المساحة الفارغة", "Pick a free space");
            if (app.encrypt) return t("كلمة مرور التشفير 8 أحرف على الأقل", "Encryption password needs 8+ chars");
            return "";
        case 4:
            if (!/^[a-z_][a-z0-9_-]{0,31}$/.test(app.userName)) return t("اسم المستخدم: أحرف إنجليزية صغيرة وأرقام", "Username: lowercase Latin letters & digits");
            if (app.password.length < 4) return t("كلمة المرور 4 أحرف على الأقل", "Password needs 4+ chars");
            if (app.password !== app.password2) return t("كلمتا المرور غير متطابقتين", "Passwords do not match");
            return t("اكتب اسم الجهاز", "Enter a computer name");
        }
        return "";
    }

    function canContinue() {
        switch (app.step) {
        case 2: return app.online;
        case 3:
            if (!app.device) return false;
            if (app.diskMode === "alongside") return app.freeRegion !== null;
            if (app.encrypt) return app.encPassword.length >= 8;
            return true;
        case 4: return /^[a-z_][a-z0-9_-]{0,31}$/.test(app.userName) && app.password.length >= 4
                       && app.password === app.password2 && app.hostname.length > 0;
        case 5: return app.plan !== null;
        default: return true;
        }
    }

    // ── Pages ───────────────────────────────────────────────────────────
    component PageLanguage: ColumnLayout {
        spacing: 16
        Card {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 14
                Label2 { text: app.t("لغة الواجهة والنظام", "Interface & system language"); size: 14; weight: Font.DemiBold }
                Label2 {
                    text: app.t("تُفعَّل اللغة العربية والإنجليزية معاً في النظام، ويمكنك التبديل بينهما لاحقاً من الإعدادات.",
                                "Both Arabic and English locales are generated. You can switch later from Settings.")
                    color: app.ink3; size: 12; wrap: true; Layout.fillWidth: true
                }
                RowLayout {
                    spacing: 14
                    Layout.topMargin: 4
                    BigChoice {
                        title: "العربية"
                        subtitle: app.t("واجهة من اليمين إلى اليسار مع خط Cairo", "Right-to-left interface with Cairo font")
                        active: app.lang === "ar"
                        onClicked: app.lang = "ar"
                        implicitWidth: 280; implicitHeight: 96
                    }
                    BigChoice {
                        title: "English"
                        subtitle: app.t("واجهة من اليسار إلى اليمين", "Left-to-right interface")
                        active: app.lang === "en"
                        onClicked: app.lang = "en"
                        implicitWidth: 280; implicitHeight: 96
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }
    }

    component PageKeyboard: ColumnLayout {
        spacing: 14
        Card {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10
                Label2 { text: app.t("لوحات المفاتيح (Alt+Shift للتبديل بينها)", "Keyboard layouts (Alt+Shift toggles)"); size: 14; weight: Font.DemiBold }
                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: app.opts.keyboards
                        delegate: Chip {
                            required property var modelData
                            text: modelData.name
                            active: app.keyboard.indexOf(modelData.id) >= 0
                            onClicked: {
                                const k = app.keyboard.slice();
                                const i = k.indexOf(modelData.id);
                                if (i >= 0) { if (k.length > 1) k.splice(i, 1); } else k.push(modelData.id);
                                app.keyboard = k;
                            }
                        }
                    }
                }
            }
        }

        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    Label2 { text: app.t("المنطقة الزمنية", "Time zone"); size: 14; weight: Font.DemiBold }
                    Item { Layout.fillWidth: true }
                    Pill { text: app.timezone; active: true }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Field {
                        id: tzSearch
                        Layout.fillWidth: true
                        placeholder: app.t("ابحث: Riyadh، Dubai، Cairo، London…", "Search: Riyadh, Dubai, Cairo, London…")
                    }
                    Btn {
                        visible: tzSearch.text.length > 0
                        text: app.t("مسح", "Clear")
                        implicitHeight: 42
                        onClicked: tzSearch.text = ""
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 12
                    color: app.bg
                    border.color: app.border
                    clip: true
                    ListView {
                        anchors.fill: parent
                        anchors.margins: 6
                        clip: true
                        model: app.opts.timezones.filter(z => !tzSearch.text || z.toLowerCase().includes(tzSearch.text.toLowerCase())).slice(0, 200)
                        delegate: Row2 {
                            required property var modelData
                            width: ListView.view.width
                            title: modelData
                            active: app.timezone === modelData
                            onClicked: app.timezone = modelData
                        }
                    }
                }
            }
        }
    }

    component PageNetwork: ColumnLayout {
        spacing: 14
        Card {
            Layout.fillWidth: true
            RowLayout {
                Layout.fillWidth: true
                spacing: 16
                Rectangle {
                    width: 48; height: 48; radius: 24
                    color: app.online ? Qt.alpha(app.okColor, 0.14) : Qt.alpha(app.warn, 0.14)
                    border.color: app.online ? Qt.alpha(app.okColor, 0.35) : Qt.alpha(app.warn, 0.35)
                    Rectangle {
                        anchors.centerIn: parent
                        width: 12; height: 12; radius: 6
                        color: app.online ? app.okColor : app.warn
                        SequentialAnimation on opacity {
                            running: !app.online
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.3; duration: 700 }
                            NumberAnimation { to: 1.0; duration: 700 }
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Label2 {
                        text: app.online ? app.t("متصل بالإنترنت وجاهز للتثبيت", "Connected and ready to install")
                                         : app.t("غير متصل بالإنترنت", "No internet connection")
                        size: 16; weight: Font.Bold
                        color: app.online ? app.ink : app.ink
                    }
                    Label2 {
                        text: app.online
                              ? app.t("سيُنزّل المثبّت أحدث حزم Arch و DeloOS أثناء التثبيت.",
                                      "The installer will download the latest Arch and DeloOS packages.")
                              : app.t("اتصل بشبكة Wi-Fi من الإعدادات السريعة أو وصل كابل إيثرنت.",
                                      "Connect to Wi-Fi from Quick Settings or plug in an Ethernet cable.")
                        color: app.ink3; size: 12; wrap: true; Layout.fillWidth: true
                    }
                }
                Btn {
                    text: app.checkingNet ? app.t("جارٍ الفحص…", "Checking…") : app.t("تحديث", "Refresh")
                    enabled: !app.checkingNet
                    onClicked: app.checkNetwork()
                }
            }
        }

        RowLayout {
            visible: !app.online
            spacing: 10
            Btn {
                primary: true
                text: app.t("فتح إعدادات الشبكة (Wi-Fi)", "Open Wi-Fi settings")
                onClicked: Quickshell.execDetached(["qs", "-p", "/usr/share/deloway/shell", "ipc", "call", "deloway", "openQuickSettings", "wifi"])
            }
        }
        Item { Layout.fillHeight: true }
    }

    component PageDisk: Flickable {
        contentHeight: diskCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: diskCol
            width: parent.width
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                BigChoice {
                    Layout.fillWidth: true
                    title: app.t("مسح القرص بالكامل", "Erase entire disk")
                    subtitle: app.t("الأسهل: DeloOS مع Btrfs واللقطات", "Easiest: DeloOS with Btrfs snapshots")
                    active: app.diskMode === "erase"
                    onClicked: { app.diskMode = "erase"; app.freeRegion = null; }
                    implicitHeight: 84
                }
                BigChoice {
                    Layout.fillWidth: true
                    title: app.t("بجانب نظام آخر", "Install alongside")
                    subtitle: app.t("في مساحة فارغة دون لمس Windows", "In free space; Windows untouched")
                    active: app.diskMode === "alongside"
                    onClicked: app.diskMode = "alongside"
                    implicitHeight: 84
                }
                BigChoice {
                    Layout.fillWidth: true
                    title: app.t("يدوي (متقدم)", "Manual (advanced)")
                    subtitle: app.t("تحكم كامل بالأقسام", "Full partition control")
                    active: app.diskMode === "manual"
                    onClicked: { app.diskMode = "manual"; app.freeRegion = null; }
                    implicitHeight: 84
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Label2 { text: app.t("اختر القرص", "Select disk"); size: 13; weight: Font.DemiBold; color: app.ink2 }
                Item { Layout.fillWidth: true }
                Row {
                    spacing: 10
                    Row { spacing: 4; Rectangle { width: 8; height: 8; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: Qt.alpha(app.ink, 0.55) } Label2 { text: "Windows"; size: 11; color: app.ink3 } }
                    Row { spacing: 4; Rectangle { width: 8; height: 8; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: Qt.alpha(app.ink, 0.32) } Label2 { text: "Linux"; size: 11; color: app.ink3 } }
                    Row { spacing: 4; Rectangle { width: 8; height: 8; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: Qt.alpha(app.ink, 0.14) } Label2 { text: app.t("أخرى", "Other"); size: 11; color: app.ink3 } }
                }
            }

            Repeater {
                model: app.disks
                delegate: DiskRow {
                    required property var modelData
                    Layout.fillWidth: true
                    d: modelData
                    active: app.device === modelData.path
                    onClicked: { app.device = modelData.path; app.freeRegion = null; app.manualParts = app.initialManual(modelData); }
                }
            }

            // Erase warning banner
            Rectangle {
                visible: app.diskMode === "erase" && app.selectedDisk && app.selectedDisk.systems.length > 0
                Layout.fillWidth: true
                implicitHeight: eraseWarn.implicitHeight + 20
                radius: 12
                color: Qt.alpha(app.danger, 0.12)
                border.color: Qt.alpha(app.danger, 0.40)
                Label2 {
                    id: eraseWarn
                    anchors.fill: parent
                    anchors.margins: 10
                    text: app.t("⚠ تحذير: سيُمسح كل ما على هذا القرص نهائياً، بما في ذلك: ",
                                "⚠ Warning: everything on this disk will be erased permanently, including: ")
                          + (app.selectedDisk ? app.selectedDisk.systems.join("، ") : "")
                    color: app.danger
                    weight: Font.DemiBold
                    size: 12
                    wrap: true
                }
            }

            // Alongside free space chooser
            Card {
                visible: app.diskMode === "alongside" && app.selectedDisk !== null
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Label2 {
                        text: app.selectedDisk && app.selectedDisk.free.length === 0
                              ? app.t("لا توجد مساحة فارغة. صغّر قسم Windows من إدارة الأقراص (25 جيجا على الأقل) أولاً.",
                                      "No free space found. Shrink a partition from Disk Management (25 GB+) first.")
                              : app.t("اختر المساحة الفارغة:", "Choose free space:")
                        color: app.ink2; size: 12; wrap: true; Layout.fillWidth: true
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: app.selectedDisk ? app.selectedDisk.free : []
                            delegate: Chip {
                                required property var modelData
                                text: app.t("مساحة فارغة ", "Free space ") + app.gib(modelData.size)
                                active: app.freeRegion && app.freeRegion.start === modelData.start
                                onClicked: app.freeRegion = { start: modelData.start, size: modelData.size }
                            }
                        }
                    }
                }
            }

            // Manual partition editor
            Card {
                visible: app.diskMode === "manual" && app.selectedDisk !== null
                Layout.fillWidth: true
                ManualEditor { Layout.fillWidth: true }
            }

            // Encryption card
            Card {
                visible: app.device !== ""
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Chip {
                        text: app.encrypt ? app.t("التشفير مفعّل (LUKS2) ✓", "Encryption enabled (LUKS2) ✓")
                                          : app.t("تشفير القرص (LUKS2)", "Encrypt disk (LUKS2)")
                        active: app.encrypt
                        onClicked: app.encrypt = !app.encrypt
                    }
                    Field {
                        visible: app.encrypt
                        Layout.fillWidth: true
                        echo: app.showEncPass ? TextInput.Normal : TextInput.Password
                        placeholder: app.t("كلمة مرور التشفير (8 أحرف على الأقل)", "Encryption password (8+ characters)")
                        onTextChanged: app.encPassword = text
                    }
                    Btn {
                        visible: app.encrypt
                        text: app.showEncPass ? app.t("إخفاء", "Hide") : app.t("عرض", "Show")
                        implicitHeight: 40
                        onClicked: app.showEncPass = !app.showEncPass
                    }
                }
            }
        }
    }

    function initialManual(d) {
        return d.partitions.map(p => ({ action: "keep", path: p.path, start: p.start, size: p.size, fs: p.fstype, mountpoint: "" }));
    }

    component ManualEditor: ColumnLayout {
        spacing: 8
        Label2 { text: app.t("الأقسام الحالية", "Current partitions"); size: 13; weight: Font.DemiBold; color: app.ink2 }
        Repeater {
            model: app.manualParts.length
            delegate: RowLayout {
                required property int index
                readonly property var row: app.manualParts[index]
                Layout.fillWidth: true
                spacing: 8
                Label2 { text: row.action === "create" ? app.t("جديد", "New") : row.path; weight: Font.Medium; Layout.preferredWidth: 124 }
                Label2 { text: app.gib(row.size); color: app.ink3; Layout.preferredWidth: 72 }
                Repeater {
                    model: row.action === "create" ? ["create"] : ["keep", "format", "delete"]
                    delegate: Chip {
                        required property var modelData
                        text: ({ keep: app.t("إبقاء", "Keep"), format: app.t("تهيئة", "Format"),
                                 delete: app.t("حذف", "Delete"), create: app.t("إنشاء", "Create") })[modelData]
                        active: row.action === modelData
                        onClicked: app.setManual(index, { action: modelData })
                    }
                }
                Chip {
                    visible: row.action === "format" || row.action === "create"
                    text: row.fs || "btrfs"
                    onClicked: app.setManual(index, { fs: ({ btrfs: "ext4", ext4: "fat32", fat32: "xfs", xfs: "btrfs" })[row.fs] || "btrfs" })
                }
                Chip {
                    visible: row.action !== "delete"
                    text: row.mountpoint || app.t("بدون تركيب", "Not mounted")
                    onClicked: app.setManual(index, { mountpoint: ({ "": "/", "/": "/boot", "/boot": "/home", "/home": "" })[row.mountpoint || ""] })
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: app.selectedDisk ? app.selectedDisk.free : []
                delegate: Chip {
                    required property var modelData
                    text: app.t("+ قسم جديد في ", "+ New partition in ") + app.gib(modelData.size) + app.t(" فارغة", " free")
                    onClicked: {
                        const rows = app.manualParts.slice();
                        rows.push({ action: "create", start: modelData.start, size: modelData.size, fs: "btrfs", mountpoint: "/" });
                        app.manualParts = rows;
                    }
                }
            }
        }
    }
    function setManual(i, patch) {
        const rows = app.manualParts.slice();
        rows[i] = Object.assign({}, rows[i], patch);
        app.manualParts = rows;
    }

    component PageUser: ColumnLayout {
        spacing: 12
        Card {
            Layout.fillWidth: true
            Layout.maximumWidth: 660
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 16
                rowSpacing: 12

                Label2 { text: app.t("الاسم الكامل", "Full name"); color: app.ink2; size: 13 }
                Field {
                    Layout.fillWidth: true
                    text: app.fullName
                    placeholder: app.t("مثال: وليد", "e.g. Waleed")
                    onTextChanged: {
                        app.fullName = text;
                        if (!app.userNameEdited) {
                            const sug = app.suggestUsername(text);
                            if (sug) app.userName = sug;
                        }
                    }
                }

                Label2 { text: app.t("اسم المستخدم", "Username"); color: app.ink2; size: 13 }
                Field {
                    Layout.fillWidth: true
                    text: app.userName
                    placeholder: app.t("أحرف إنجليزية صغيرة (مثال: waleed)", "lowercase Latin letters (e.g. waleed)")
                    onTextChanged: {
                        const clean = text.toLowerCase().replace(/[^a-z0-9_-]/g, "");
                        if (clean !== text) text = clean;
                        app.userName = clean;
                    }
                    onEditedByUser: app.userNameEdited = true
                }

                Label2 { text: app.t("كلمة المرور", "Password"); color: app.ink2; size: 13 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Field {
                            Layout.fillWidth: true
                            echo: app.showPass ? TextInput.Normal : TextInput.Password
                            placeholder: app.t("4 أحرف على الأقل", "At least 4 characters")
                            onTextChanged: app.password = text
                        }
                        Btn {
                            text: app.showPass ? app.t("إخفاء", "Hide") : app.t("عرض", "Show")
                            implicitHeight: 42
                            onClicked: app.showPass = !app.showPass
                        }
                    }
                    // Password strength meter
                    RowLayout {
                        visible: app.password.length > 0
                        Layout.fillWidth: true
                        spacing: 6
                        readonly property int score: app.passwordScore(app.password)
                        Repeater {
                            model: 4
                            delegate: Rectangle {
                                required property int index
                                Layout.fillWidth: true
                                height: 4
                                radius: 2
                                readonly property int sc: parent.score
                                color: index < sc ? (sc <= 1 ? app.danger : (sc === 2 ? app.warn : app.okColor)) : app.surface2
                                Behavior on color { ColorAnimation { duration: 180 } }
                            }
                        }
                        Label2 {
                            size: 11
                            color: parent.score <= 1 ? app.danger : (parent.score === 2 ? app.warn : app.okColor)
                            text: parent.score <= 1 ? app.t("ضعيفة", "Weak")
                                : parent.score === 2 ? app.t("متوسطة", "Fair")
                                : parent.score === 3 ? app.t("جيدة", "Good")
                                : app.t("قوية", "Strong")
                        }
                    }
                }

                Label2 { text: app.t("تأكيد كلمة المرور", "Confirm password"); color: app.ink2; size: 13 }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Field {
                        Layout.fillWidth: true
                        echo: app.showPass2 ? TextInput.Normal : TextInput.Password
                        onTextChanged: app.password2 = text
                    }
                    Btn {
                        text: app.showPass2 ? app.t("إخفاء", "Hide") : app.t("عرض", "Show")
                        implicitHeight: 42
                        onClicked: app.showPass2 = !app.showPass2
                    }
                }

                Label2 { text: app.t("اسم الجهاز", "Computer name"); color: app.ink2; size: 13 }
                Field {
                    Layout.fillWidth: true
                    text: app.hostname
                    onTextChanged: app.hostname = text.replace(/[^A-Za-z0-9-]/g, "")
                }

                Item { implicitWidth: 1 }
                Chip {
                    text: app.t("الدخول تلقائياً (شاشة القفل تطلب كلمة المرور)", "Log in automatically (lock screen still asks password)")
                    active: app.autologin
                    onClicked: app.autologin = !app.autologin
                }

                Label2 {
                    Layout.columnSpan: 2
                    visible: app.password2.length > 0 && app.password !== app.password2
                    text: app.t("⚠ كلمتا المرور غير متطابقتين", "⚠ Passwords do not match")
                    color: app.danger; size: 12; weight: Font.Medium
                }
            }
        }
        Item { Layout.fillHeight: true }
    }

    component PageSummary: ColumnLayout {
        spacing: 12
        Label2 {
            Layout.fillWidth: true
            visible: app.plan === null && !app.planError
            text: app.t("جارٍ مراجعة خطة التثبيت…", "Checking installation plan…")
            color: app.ink3
        }

        GridLayout {
            visible: app.plan !== null
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 12
            rowSpacing: 12

            // System & Account Card
            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Label2 { text: app.t("النظام والحساب", "System & Account"); size: 13; weight: Font.Bold; color: app.ink2 }
                    SummaryItem { k: app.t("اللغة", "Language"); v: app.lang === "ar" ? "العربية" : "English" }
                    SummaryItem { k: app.t("لوحات المفاتيح", "Keyboards"); v: app.keyboard.join(", ") }
                    SummaryItem { k: app.t("المنطقة الزمنية", "Time zone"); v: app.timezone }
                    SummaryItem { k: app.t("المستخدم", "User"); v: (app.fullName ? app.fullName + " (" + app.userName + ")" : app.userName) }
                    SummaryItem { k: app.t("اسم الجهاز", "Hostname"); v: app.hostname }
                }
            }

            // Hardware & Features Card
            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Label2 { text: app.t("العتاد والمزايا", "Hardware & Features"); size: 13; weight: Font.Bold; color: app.ink2 }
                    SummaryItem { k: app.t("وضع الإقلاع", "Boot mode"); v: app.opts.uefi ? "UEFI (GRUB)" : "BIOS (GRUB)" }
                    SummaryItem { k: app.t("كرت الشاشة", "Graphics"); v: app.gpuText(app.opts.gpu) }
                    SummaryItem { k: app.t("نظام الملفات", "Filesystem"); v: "Btrfs + Snapper + grub-btrfs" }
                    SummaryItem { k: app.t("المتصفح والملفات", "Browser & Files"); v: "Helium + Nautilus" }
                    SummaryItem { k: app.t("الدخول التلقائي", "Auto-login"); v: app.autologin ? app.t("نعم", "Yes") : app.t("لا", "No") }
                }
            }
        }

        // Disk operations card
        Card {
            visible: app.plan !== null
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Label2 { text: app.t("عمليات القرص", "Disk operations"); size: 13; weight: Font.Bold; color: app.ink2 }
                Repeater {
                    model: app.plan ? app.plan.summary : []
                    delegate: Label2 {
                        required property var modelData
                        Layout.fillWidth: true
                        wrap: true
                        text: "•  " + app.summaryText(modelData)
                        size: 13
                        weight: (modelData[0] === "erase" || modelData[0] === "delete" || modelData[0] === "format") ? Font.DemiBold : Font.Normal
                        color: (modelData[0] === "erase" || modelData[0] === "delete" || modelData[0] === "format") ? app.danger : app.ink
                    }
                }
                Repeater {
                    model: app.plan ? app.plan.warnings : []
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: wt.implicitHeight + 16
                        radius: 10
                        color: Qt.alpha(app.danger, 0.14)
                        border.color: Qt.alpha(app.danger, 0.35)
                        Label2 {
                            id: wt
                            anchors.fill: parent
                            anchors.margins: 8
                            text: "⚠  " + app.t("سيُمسح نظام موجود: ", "An existing system will be erased: ") + modelData[1]
                            color: app.danger; weight: Font.Bold; size: 12; wrap: true
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: app.plan !== null
            Layout.fillWidth: true
            implicitHeight: noteT.implicitHeight + 18
            radius: 12
            color: Qt.alpha(app.warn, 0.10)
            border.color: Qt.alpha(app.warn, 0.30)
            Label2 {
                id: noteT
                anchors.fill: parent
                anchors.margins: 9
                wrap: true
                size: 12
                text: app.t("بعد الضغط على «ثبّت الآن» ستبدأ التغييرات على القرص ولا يمكن إيقافها.",
                            "After clicking «Install now», disk changes will begin and cannot be undone.")
                color: app.warn
            }
        }
        Item { Layout.fillHeight: true }
    }

    function summaryText(s) {
        switch (s[0]) {
        case "erase": return t("مسح القرص ", "Erase disk ") + s[1] + t(" بالكامل وتثبيت DeloOS عليه", " completely and install DeloOS");
        case "alongside": return t("تثبيت DeloOS في ", "Install DeloOS in ") + gib(s[2]) + t(" فارغة على ", " free on ") + s[1] + t("، بدون لمس الأقسام الأخرى", ", leaving other partitions untouched");
        case "delete": return t("حذف القسم ", "Delete partition ") + s[1];
        case "format": return t("تهيئة ", "Format ") + s[1] + " (" + s[2] + ")" + (s[3] ? " → " + s[3] : "");
        case "create": return t("إنشاء قسم ", "Create partition ") + gib(s[1]) + " (" + s[2] + ")" + (s[3] ? " → " + s[3] : "");
        case "encrypted": return t("تشفير القرص (LUKS2 — يطلب كلمة مرور عند الإقلاع)", "Encrypted disk (LUKS2 — password at boot)");
        default: return s.join(" ");
        }
    }

    component PageInstall: ColumnLayout {
        id: pi
        spacing: 12
        property bool details: false

        Card {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Label2 {
                            text: app.installState === "failed" ? app.t("تعذّر التثبيت", "Installation failed")
                                                                 : app.t("جارٍ تثبيت DeloOS…", "Installing DeloOS…")
                            color: app.installState === "failed" ? app.danger : app.ink
                            size: 17; weight: Font.Bold
                        }
                        Label2 {
                            visible: app.installState !== "failed"
                            text: app.stageText(app.progressStage) + (app.progressLine ? "  ·  " + app.progressLine : "")
                            color: app.ink3; size: 12; cut: true; Layout.fillWidth: true
                        }
                    }
                    Label2 {
                        text: Math.round(app.progress * 100) + "%"
                        size: 36; weight: Font.Light
                        color: app.installState === "failed" ? app.danger : app.ink
                    }
                }

                // Animated progress track
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 8
                    radius: 4
                    color: app.surface2
                    clip: true
                    Rectangle {
                        id: fill
                        width: parent.width * app.progress
                        height: parent.height
                        radius: 4
                        color: app.installState === "failed" ? app.danger : app.ink
                        Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                        Rectangle {
                            visible: app.installState === "running"
                            width: 120; height: parent.height
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "transparent" }
                                GradientStop { position: 0.5; color: Qt.alpha(app.bg, 0.35) }
                                GradientStop { position: 1; color: "transparent" }
                            }
                            NumberAnimation on x { from: -120; to: fill.width; duration: 1500; loops: Animation.Infinite; running: app.installState === "running" }
                        }
                    }
                }
            }
        }

        // Stages card
        Card {
            visible: app.installState !== "failed"
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10
                Repeater {
                    model: ["disk", "packages", "boot", "users", "finish"]
                    delegate: RowLayout {
                        required property var modelData
                        readonly property var order: ["start", "disk", "packages", "boot", "users", "finish", "done"]
                        readonly property int at: order.indexOf(app.progressStage)
                        readonly property int me: order.indexOf(modelData)
                        Layout.fillWidth: true
                        spacing: 12
                        Rectangle {
                            width: 20; height: 20; radius: 10
                            color: parent.at > parent.me ? app.ink : "transparent"
                            border.color: parent.at >= parent.me ? app.ink : app.ink3
                            border.width: 1.5
                            Behavior on color { ColorAnimation { duration: app.base } }
                            Label2 { anchors.centerIn: parent; visible: parent.parent.at > parent.parent.me; text: "✓"; size: 10; weight: Font.Bold; color: app.onInk }
                            SequentialAnimation on opacity {
                                running: parent.at === parent.me
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.35; duration: 650 }
                                NumberAnimation { to: 1; duration: 650 }
                            }
                        }
                        Label2 {
                            Layout.fillWidth: true
                            text: app.stageText(modelData)
                            size: 13
                            weight: parent.at === parent.me ? Font.DemiBold : Font.Normal
                            color: parent.at >= parent.me ? app.ink : app.ink3
                        }
                    }
                }
            }
        }

        // Failure diagnostics
        Rectangle {
            visible: app.installState === "failed"
            Layout.fillWidth: true
            implicitHeight: failCol.implicitHeight + 24
            radius: 14
            color: Qt.alpha(app.danger, 0.10)
            border.color: Qt.alpha(app.danger, 0.38)
            ColumnLayout {
                id: failCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 4
                Label2 { text: app.t("تفاصيل الخطأ:", "Error details:"); weight: Font.Bold; color: app.danger }
                Repeater {
                    model: app.failTail.slice(-6)
                    delegate: Label2 { required property var modelData; text: modelData; color: app.ink2; size: 11; Layout.fillWidth: true; wrap: true; font.family: "monospace"; LayoutMirroring.enabled: false }
                }
                Label2 {
                    text: app.t("السجل الكامل: ", "Full log: ") + (app.failLog || "/var/log/archinstall/install.log")
                    color: app.ink3; size: 11; Layout.fillWidth: true; wrap: true
                }
            }
        }

        RowLayout {
            spacing: 10
            Btn {
                text: pi.details ? app.t("إخفاء السجل", "Hide log") : app.t("عرض السجل", "Show log")
                onClicked: pi.details = !pi.details
            }
            Btn {
                visible: app.installState === "failed"
                primary: true
                text: app.t("رجوع للملخص", "Back to summary")
                onClicked: { app.installState = ""; app.step = 5; }
            }
        }

        Rectangle {
            visible: pi.details
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 12
            color: app.bg
            border.color: app.border
            ListView {
                id: logView
                anchors.fill: parent
                anchors.margins: 10
                clip: true
                model: app.progressLog
                onCountChanged: positionViewAtEnd()
                delegate: Label2 { required property var modelData; text: modelData; color: app.ink2; size: 11; width: logView.width; cut: true; font.family: "monospace"; LayoutMirroring.enabled: false }
            }
        }
        Item { Layout.fillHeight: true; visible: !pi.details }
    }

    component PageDone: Item {
        ColumnLayout {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -20
            spacing: 18

            Item {
                Layout.alignment: Qt.AlignHCenter
                width: 118; height: 118
                Rectangle {
                    anchors.fill: parent
                    radius: 59
                    color: Qt.alpha(app.okColor, 0.14)
                    border.color: Qt.alpha(app.okColor, 0.35)
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 86; height: 86; radius: 43
                    color: app.ink
                    scale: app.step === 7 ? 1 : 0.4
                    opacity: app.step === 7 ? 1 : 0
                    Behavior on scale { NumberAnimation { duration: 520; easing.type: Easing.OutBack } }
                    Behavior on opacity { NumberAnimation { duration: app.base } }
                    Label2 { anchors.centerIn: parent; text: "✓"; size: 42; weight: Font.Bold; color: app.onInk }
                }
            }
            Label2 {
                Layout.alignment: Qt.AlignHCenter
                text: app.t("تم تثبيت DeloOS بنجاح", "DeloOS is ready")
                size: 32; weight: Font.Bold
            }
            Label2 {
                Layout.alignment: Qt.AlignHCenter
                text: app.t("أزِل قرص التثبيت ثم أعد التشغيل. عند أول دخول سيكتمل إعداد مظهرك وتطبيقاتك تلقائياً.",
                            "Remove the installation medium and restart. You will finish setting up your look and apps on first boot.")
                color: app.ink2; size: 14
                horizontalAlignment: Text.AlignHCenter
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 8
                spacing: 12
                Btn {
                    primary: true
                    text: app.t("إعادة التشغيل الآن", "Restart now")
                    onClicked: Quickshell.execDetached(["systemctl", "reboot"])
                }
                Btn {
                    text: app.t("إغلاق المثبّت", "Close installer")
                    onClicked: Qt.quit()
                }
            }
        }
    }

    // ── Building blocks ─────────────────────────────────────────────────
    component Card: Rectangle {
        default property alias content: cardInner.data
        implicitHeight: cardInner.implicitHeight + 32
        radius: 16
        color: app.surface
        border.color: app.border
        border.width: 1
        ColumnLayout {
            id: cardInner
            anchors.fill: parent
            anchors.margins: 16
            spacing: 8
        }
    }

    component SummaryItem: RowLayout {
        property string k: ""
        property string v: ""
        Layout.fillWidth: true
        Label2 { text: parent.k; size: 12; color: app.ink3 }
        Item { Layout.fillWidth: true }
        Label2 { text: parent.v; size: 12; weight: Font.DemiBold; cut: true; Layout.maximumWidth: 220 }
    }

    component Pill: Rectangle {
        property string text: ""
        property bool active: false
        implicitWidth: ptxt.implicitWidth + 18
        implicitHeight: 24
        radius: 12
        color: active ? Qt.alpha(app.ink, 0.14) : app.surface2
        border.color: active ? app.borderStrong : app.border
        border.width: 1
        Label2 { id: ptxt; anchors.centerIn: parent; text: parent.text; size: 11; weight: parent.active ? Font.DemiBold : Font.Normal; color: parent.active ? app.ink : app.ink2 }
    }

    component Label2: Text {
        property int size: 13
        property int weight: Font.Normal
        property bool wrap: false
        property bool cut: false
        font.family: app.font
        font.pixelSize: size
        font.weight: weight
        color: app.ink
        wrapMode: wrap ? Text.WordWrap : Text.NoWrap
        elide: cut ? Text.ElideRight : Text.ElideNone
        horizontalAlignment: Text.AlignLeft
    }

    component Btn: Rectangle {
        id: b
        property string text: ""
        property bool primary: false
        property bool danger: false
        signal clicked()
        implicitWidth: bt.implicitWidth + 40
        implicitHeight: 42
        radius: 21
        opacity: enabled ? 1 : 0.34
        color: primary ? app.ink : (bm.containsMouse ? app.surface2 : app.surface)
        border.color: primary ? "transparent" : (bm.containsMouse ? app.borderStrong : app.border)
        border.width: 1
        scale: bm.pressed ? 0.97 : (bm.containsMouse && enabled ? 1.02 : 1)
        Behavior on scale { NumberAnimation { duration: app.fast; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: app.fast } }
        Behavior on opacity { NumberAnimation { duration: app.base } }
        Label2 { id: bt; anchors.centerIn: parent; text: b.text; size: 13; weight: Font.DemiBold; color: b.primary ? app.onInk : app.ink }
        MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; enabled: b.enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: b.clicked() }
    }

    component Chip: Rectangle {
        id: c
        property string text: ""
        property bool active: false
        signal clicked()
        implicitWidth: ct.implicitWidth + 24
        implicitHeight: 34
        radius: 17
        Behavior on color { ColorAnimation { duration: app.fast } }
        color: active ? app.ink : (cm.containsMouse ? app.surface2 : app.surface)
        border.color: active ? "transparent" : app.border
        border.width: 1
        Label2 { id: ct; anchors.centerIn: parent; text: c.text; size: 12; color: c.active ? app.onInk : app.ink; weight: c.active ? Font.DemiBold : Font.Medium }
        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.clicked() }
    }

    component BigChoice: Rectangle {
        id: bc
        property string title: ""
        property string subtitle: ""
        property bool active: false
        signal clicked()
        implicitWidth: 220
        implicitHeight: 88
        radius: 16
        scale: bcm.pressed ? 0.98 : 1
        Behavior on color { ColorAnimation { duration: app.base } }
        Behavior on border.color { ColorAnimation { duration: app.fast } }
        Behavior on scale { NumberAnimation { duration: app.fast } }
        color: active ? app.ink : (bcm.containsMouse ? app.surfaceHover : app.surface)
        border.color: active ? "transparent" : (bcm.containsMouse ? app.borderStrong : app.border)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 10
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Label2 { text: bc.title; size: 14; weight: Font.Bold; color: bc.active ? app.onInk : app.ink; Layout.fillWidth: true; cut: true }
                Label2 { text: bc.subtitle; size: 11; color: bc.active ? app.onInk : app.ink3; opacity: bc.active ? 0.78 : 1; Layout.fillWidth: true; wrap: true }
            }
            Rectangle {
                visible: bc.active
                width: 22; height: 22; radius: 11
                color: Qt.alpha(app.onInk, 0.16)
                Label2 { anchors.centerIn: parent; text: "✓"; size: 11; weight: Font.Bold; color: app.onInk }
            }
        }
        MouseArea { id: bcm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bc.clicked() }
    }

    component Row2: Rectangle {
        id: r2
        property string title: ""
        property bool active: false
        signal clicked()
        implicitHeight: 34
        radius: 8
        color: active ? app.surface2 : (r2m.containsMouse ? app.surfaceHover : "transparent")
        Label2 {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 12
            text: (r2.active ? "✓  " : "") + r2.title
            weight: r2.active ? Font.DemiBold : Font.Normal
            size: 12
        }
        MouseArea { id: r2m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: r2.clicked() }
    }

    component DiskRow: Rectangle {
        id: dr
        property var d: ({})
        property bool active: false
        signal clicked()
        implicitHeight: 78
        radius: 16
        Behavior on color { ColorAnimation { duration: app.base } }
        Behavior on border.color { ColorAnimation { duration: app.base } }
        color: active ? app.surface2 : (drm.containsMouse ? app.surfaceHover : app.surface)
        border.color: active ? app.ink : app.border
        border.width: active ? 1.5 : 1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label2 { text: (dr.d.model || dr.d.path); size: 13; weight: Font.Bold }
                Pill { text: app.diskTypeLabel(dr.d) }
                Label2 { text: dr.d.path; size: 12; color: app.ink3 }
                Label2 {
                    visible: dr.d.systems && dr.d.systems.length > 0
                    text: "·  " + (dr.d.systems ? dr.d.systems.join("، ") : "")
                    size: 12; color: app.ink2
                }
                Item { Layout.fillWidth: true }
                Label2 { text: app.gib(dr.d.size || 0); size: 13; weight: Font.DemiBold }
            }
            Rectangle {
                Layout.fillWidth: true
                height: 8
                radius: 4
                color: app.bg
                border.color: app.border
                clip: true
                Row {
                    anchors.fill: parent
                    anchors.margins: 1
                    spacing: 2
                    Repeater {
                        model: dr.d.partitions || []
                        delegate: Rectangle {
                            required property var modelData
                            width: Math.max(4, (dr.width - 36) * modelData.size / Math.max(1, dr.d.size))
                            height: parent.height
                            radius: 3
                            color: modelData.os === "windows" ? Qt.alpha(app.ink, 0.55)
                                 : (modelData.os === "linux" ? Qt.alpha(app.ink, 0.32) : Qt.alpha(app.ink, 0.14))
                        }
                    }
                }
            }
        }
        MouseArea { id: drm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: dr.clicked() }
    }

    component Field: Rectangle {
        id: f
        property alias text: ti.text
        property string placeholder: ""
        property int echo: TextInput.Normal
        signal editedByUser()
        implicitHeight: 42
        radius: 11
        color: app.bg
        border.color: ti.activeFocus ? app.ink : app.border
        border.width: ti.activeFocus ? 1.5 : 1
        Behavior on border.color { ColorAnimation { duration: app.fast } }
        TextInput {
            id: ti
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            horizontalAlignment: TextInput.AlignLeft
            echoMode: f.echo
            color: app.ink
            font.family: app.font
            font.pixelSize: 13
            clip: true
            onTextEdited: f.editedByUser()
            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignLeft
                visible: ti.text.length === 0
                text: f.placeholder
                color: app.ink3
                font: ti.font
            }
        }
    }
}
