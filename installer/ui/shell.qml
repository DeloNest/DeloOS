//@ pragma UseQApplication
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io

// DeloOS installer — clean monochrome OLED UI.
// Every decision ends in one JSON "answers" object passed to ../backend/deloos_install.py
// (`plan` previews what will happen, `install` executes as root via sudo).
ShellRoot {
    id: app

    // ── Single authoritative OLED monochrome palette (no theme switching) ──
    readonly property color bg: "#070709"
    readonly property color railBg: "#0c0c0f"
    readonly property color surface: "#121216"
    readonly property color surface2: "#1a1a20"
    readonly property color surfaceHover: "#202028"
    readonly property color border: Qt.rgba(1, 1, 1, 0.09)
    readonly property color borderStrong: Qt.rgba(1, 1, 1, 0.22)
    readonly property color ink: "#f5f5f7"
    readonly property color ink2: Qt.rgba(1, 1, 1, 0.72)
    readonly property color ink3: Qt.rgba(1, 1, 1, 0.46)
    readonly property color inkInverse: "#070709"
    readonly property color danger: "#e5484d"
    readonly property color warn: "#d99b26"
    readonly property string font: "Cairo"
    readonly property int fast: 140
    readonly property int base: 220
    readonly property int slow: 320

    // ── State ───────────────────────────────────────────────────────────
    readonly property string backend: Quickshell.shellDir + "/../backend/deloos_install.py"
    property string lang: "ar"
    readonly property bool rtl: lang === "ar"
    function t(ar, en) { return rtl ? ar : en; }

    // DELOOS_INSTALLER_STEP / _DEVICE / _USER: test & screenshot overrides
    property int step: Number(Quickshell.env("DELOOS_INSTALLER_STEP") || 0)
    property bool welcome: app.step === 0 && !Quickshell.env("DELOOS_INSTALLER_STEP")
    readonly property bool live: Quickshell.env("USER") === "deloos"

    Component.onCompleted: {
        if (Quickshell.env("DELOOS_INSTALLER_DEVICE")) app.device = Quickshell.env("DELOOS_INSTALLER_DEVICE");
        if (Quickshell.env("DELOOS_INSTALLER_USER")) {
            app.userName = Quickshell.env("DELOOS_INSTALLER_USER");
            app.userNameEdited = true;
            app.password = app.password2 = "test1234";
        }
        if (app.step === 4) planDelay.start();
    }

    Timer { id: planDelay; interval: 1500; onTriggered: app.makePlan() }

    readonly property var steps: [
        t("الكتابة والوقت", "Keyboard & time"),
        t("الشبكة", "Network"),
        t("القرص", "Disk"),
        t("الحساب", "Account"),
        t("الملخص", "Summary"),
        t("التثبيت", "Install"),
        t("تم", "Done")
    ]

    readonly property var subtitles: [
        t("اختر لوحات المفاتيح ومنطقتك الزمنية", "Choose your keyboard layouts and time zone"),
        t("تحقق من الاتصال بالإنترنت قبل المتابعة", "Check your internet connection to continue"),
        t("اختر القرص وطريقة التثبيت المناسبة", "Choose where and how to install DeloOS"),
        t("أنشئ حسابك الشخصي واسم الجهاز", "Create your user account and computer name"),
        t("راجع اختياراتك قبل كتابة أي تغيير على القرص", "Review your choices before writing to disk"),
        t("يجري تجهيز نظامك الآن", "Setting up your system now"),
        ""
    ]

    readonly property var popularTimezones: [
        "Asia/Riyadh", "Asia/Dubai", "Asia/Kuwait", "Asia/Qatar",
        "Asia/Bahrain", "Africa/Cairo", "Asia/Amman", "Asia/Baghdad",
        "Europe/London", "America/New_York", "UTC"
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
    ListModel { id: logModel }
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
            packages: t("تثبيت الحزم والنظام", "Installing packages"),
            boot: t("تثبيت محمّل الإقلاع", "Installing boot loader"),
            users: t("إنشاء الحساب", "Creating account"),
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

    function visibleTimezones(query) {
        const q = String(query || "").trim().toLowerCase();
        if (q.length > 0) {
            return (app.opts.timezones || []).filter(z => z.toLowerCase().includes(q)).slice(0, 120);
        }
        const list = app.popularTimezones.slice();
        if (app.timezone && list.indexOf(app.timezone) < 0) list.unshift(app.timezone);
        return list;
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
    Timer { interval: 3000; running: app.step === 1; repeat: true; triggeredOnStart: true; onTriggered: app.checkNetwork() }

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
                    if (r.line) {
                        app.progressLine = r.line;
                        logModel.append({ "line": r.line });
                        if (logModel.count > 200) logModel.remove(0);
                    }
                    if (r.tail) app.failTail = r.tail;
                    if (r.log) app.failLog = r.log;
                    if (r.stage === "done") { app.installState = "done"; app.step = 6; }
                    if (r.stage === "failed") app.installState = "failed";
                } catch (e) {}
            }
        }
        onRunningChanged: if (running) { write(JSON.stringify(app.answers())); stdinEnabled = false; }
        onExited: (code) => { if (code !== 0 && app.installState === "running") app.installState = "failed"; }
    }
    function install() { logModel.clear(); app.installState = "running"; app.step = 5; installProc.stdinEnabled = true; installProc.running = true; }

    function gpuText(g) {
        const m = {
            nvidia: "NVIDIA",
            amd: "AMD (Mesa)",
            intel: "Intel (Mesa)"
        };
        return m[g] || t("عام", "Generic");
    }
    function diskTypeLabel(d) {
        if (!d) return "";
        if ((d.transport || "").toLowerCase() === "nvme" || String(d.path || "").includes("nvme")) return "NVMe";
        return d.ssd ? "SSD" : "HDD";
    }

    function errorText(e) {
        const m = {
            disk_missing: t("اختر القرص", "Pick a disk"),
            disk_too_small: t("القرص أصغر من 25 جيجا", "Disk is smaller than 25 GB"),
            free_region_missing: t("اختر مساحة فارغة", "Pick a free space"),
            free_region_too_small: t("المساحة الفارغة أقل من 25 جيجا", "Free space is under 25 GB"),
            alongside_needs_gpt: t("التثبيت بجانب نظام آخر يحتاج GPT", "Installing alongside requires GPT"),
            encryption_password_short: t("كلمة مرور التشفير 8 أحرف على الأقل", "Encryption password needs 8+ characters"),
            no_root: t("حدد قسم النظام ( / )", "Select a root partition ( / )"),
            no_boot: t("حدد قسم الإقلاع ( /boot )", "Select a boot partition ( /boot )"),
            partitions_overlap: t("قسمان يتداخلان", "Two partitions overlap"),
            partition_past_end: t("قسم يتجاوز نهاية القرص", "A partition extends past the disk end"),
            mountpoint_twice: t("نقطة تركيب مكررة", "Duplicate mount point"),
            bad_username: t("اسم المستخدم: أحرف إنجليزية صغيرة وأرقام فقط", "Username: lowercase Latin letters and digits"),
            password_short: t("كلمة المرور 4 أحرف على الأقل", "Password needs 4+ characters"),
            bad_hostname: t("اسم الجهاز غير صالح", "Invalid computer name")
        };
        return m[e] || e;
    }

    function blockedReason() {
        switch (app.step) {
        case 1: return t("اتصل بالإنترنت للمتابعة", "Connect to the internet to continue");
        case 2:
            if (!app.device) return t("اختر قرصًا للمتابعة", "Select a disk to continue");
            if (app.diskMode === "alongside" && app.freeRegion === null) return t("اختر المساحة الفارغة", "Choose a free space");
            if (app.encrypt) return t("كلمة مرور التشفير 8 أحرف على الأقل", "Encryption password needs 8+ chars");
            return "";
        case 3:
            if (!/^[a-z_][a-z0-9_-]{0,31}$/.test(app.userName)) return t("اسم المستخدم بأحرف إنجليزية صغيرة", "Use lowercase Latin letters for username");
            if (app.password.length < 4) return t("كلمة المرور 4 أحرف على الأقل", "Password needs 4+ characters");
            if (app.password !== app.password2) return t("كلمتا المرور غير متطابقتين", "Passwords do not match");
            return t("أدخل اسم الجهاز", "Enter a computer name");
        }
        return "";
    }

    function canContinue() {
        switch (app.step) {
        case 1: return app.online;
        case 2:
            if (!app.device) return false;
            if (app.diskMode === "alongside") return app.freeRegion !== null;
            if (app.encrypt) return app.encPassword.length >= 8;
            return true;
        case 3: return /^[a-z_][a-z0-9_-]{0,31}$/.test(app.userName) && app.password.length >= 4
                       && app.password === app.password2 && app.hostname.length > 0;
        case 4: return app.plan !== null;
        default: return true;
        }
    }

    // ── Window ──────────────────────────────────────────────────────────
    FloatingWindow {
        id: win
        visible: true
        title: "DeloOS"
        implicitWidth: 1080
        implicitHeight: 720
        color: app.bg

        // ── Minimal Welcome Screen ──────────────────────────────────────
        Rectangle {
            anchors.fill: parent
            z: 10
            visible: app.welcome
            color: app.bg
            LayoutMirroring.enabled: app.rtl
            LayoutMirroring.childrenInherit: true

            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width - 64, 460)
                spacing: 20

                // DeloOS 4-square monogram
                Item {
                    Layout.alignment: Qt.AlignHCenter
                    width: 68; height: 68
                    Rectangle {
                        anchors.fill: parent
                        radius: 20
                        color: app.surface
                        border.color: app.border
                        border.width: 1
                    }
                    Grid {
                        anchors.centerIn: parent
                        columns: 2
                        spacing: 6
                        Repeater {
                            model: 4
                            Rectangle {
                                width: 15; height: 15; radius: 4
                                color: app.ink
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 6
                    Label2 {
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: app.t("أهلًا بك في DeloOS", "Welcome to DeloOS")
                        size: 32; weight: Font.Bold
                    }
                    Label2 {
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: app.t("بسيط. سريع. متقن.", "Simple. Fast. Refined.")
                        size: 14; color: app.ink3
                    }
                }

                // Language choice cards
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    spacing: 12
                    BigChoice {
                        Layout.fillWidth: true
                        title: "العربية"
                        subtitle: "Arabic (RTL)"
                        active: app.lang === "ar"
                        onClicked: app.lang = "ar"
                        implicitHeight: 72
                    }
                    BigChoice {
                        Layout.fillWidth: true
                        title: "English"
                        subtitle: "الإنجليزية (LTR)"
                        active: app.lang === "en"
                        onClicked: app.lang = "en"
                        implicitHeight: 72
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 8
                    spacing: 12
                    Btn {
                        primary: true
                        text: app.t("تثبيت DeloOS", "Install DeloOS")
                        onClicked: { app.welcome = false; app.step = 0; }
                    }
                    Btn {
                        visible: app.live
                        text: app.t("جرّب النظام", "Try DeloOS")
                        onClicked: Qt.quit()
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
                    Layout.preferredWidth: 248
                    color: app.railBg

                    // Hairline divider on reading-end edge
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
                            Layout.bottomMargin: 20
                            Rectangle {
                                width: 30; height: 30; radius: 8
                                color: app.surface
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
                                Label2 { text: "DeloOS"; size: 17; weight: Font.Bold }
                                Label2 { text: app.t("الإعداد", "Setup"); size: 11; color: app.ink3 }
                            }
                        }

                        // Step timeline
                        Repeater {
                            model: app.steps
                            delegate: Item {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                implicitHeight: 40
                                readonly property bool done: index < app.step
                                readonly property bool current: index === app.step
                                readonly property bool clickable: done && app.step < 5

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.topMargin: 2
                                    anchors.bottomMargin: 2
                                    radius: 10
                                    color: parent.current ? app.surface2 : (stepMa.containsMouse && parent.clickable ? app.surfaceHover : "transparent")
                                    border.color: parent.current ? app.border : "transparent"
                                    Behavior on color { ColorAnimation { duration: app.fast } }
                                }

                                // Vertical connector line
                                Rectangle {
                                    visible: index < app.steps.length - 1
                                    anchors.left: parent.left
                                    anchors.leftMargin: 19
                                    y: 29
                                    width: 1.5
                                    height: 22
                                    color: parent.done ? app.ink : app.border
                                    Behavior on color { ColorAnimation { duration: app.base } }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 11
                                    anchors.rightMargin: 11
                                    spacing: 12

                                    Rectangle {
                                        width: 18; height: 18; radius: 9
                                        color: parent.parent.done ? app.ink : (parent.parent.current ? app.bg : "transparent")
                                        border.color: parent.parent.done || parent.parent.current ? app.ink : app.ink3
                                        border.width: parent.parent.current ? 2 : 1.5
                                        Behavior on color { ColorAnimation { duration: app.base } }
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 5; height: 5; radius: 2.5
                                            color: app.ink
                                            visible: parent.parent.parent.current
                                        }
                                        Label2 {
                                            anchors.centerIn: parent
                                            visible: parent.parent.parent.done
                                            text: "✓"; size: 10; weight: Font.Bold; color: app.inkInverse
                                        }
                                    }

                                    Label2 {
                                        Layout.fillWidth: true
                                        text: modelData
                                        size: 13
                                        color: parent.parent.current ? app.ink : (parent.parent.done ? app.ink2 : app.ink3)
                                        weight: parent.parent.current ? Font.DemiBold : Font.Normal
                                        Behavior on color { ColorAnimation { duration: app.base } }
                                    }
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

                        // Compact language toggle pill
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
                                    model: [["ar", "العربية"], ["en", "English"]]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool active: app.lang === modelData[0]
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 7
                                        color: active ? app.ink : (lgMa.containsMouse ? app.surface2 : "transparent")
                                        Behavior on color { ColorAnimation { duration: app.fast } }
                                        Label2 {
                                            anchors.centerIn: parent
                                            text: modelData[1]
                                            size: 12
                                            weight: parent.active ? Font.DemiBold : Font.Normal
                                            color: parent.active ? app.inkInverse : app.ink2
                                        }
                                        MouseArea {
                                            id: lgMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: app.lang = modelData[0]
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ── Centered Active Page Area ───────────────────────────
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 36
                        anchors.rightMargin: 36
                        anchors.topMargin: 30
                        anchors.bottomMargin: 24
                        spacing: 0

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.maximumWidth: 760
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 16

                            // Page Header
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Pill {
                                    visible: app.step < 5
                                    text: app.t("الخطوة ", "Step ") + (app.step + 1) + " / 5"
                                }
                                Label2 { text: app.steps[app.step]; size: 26; weight: Font.Bold }
                                Label2 {
                                    text: app.subtitles[app.step]
                                    size: 13; color: app.ink3
                                    visible: text.length > 0
                                }
                            }

                            // Page Stack
                            StackLayout {
                                id: pages
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.topMargin: 2
                                currentIndex: app.step
                                onCurrentIndexChanged: pageIn.restart()
                                transform: Translate { id: pageShift }
                                ParallelAnimation {
                                    id: pageIn
                                    NumberAnimation { target: pages; property: "opacity"; from: 0; to: 1; duration: app.slow; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: pageShift; property: "x"; from: app.rtl ? -18 : 18; to: 0; duration: app.slow; easing.type: Easing.OutCubic }
                                }

                                PageKeyboard {}
                                PageNetwork {}
                                PageDisk {}
                                PageAccount {}
                                PageSummary {}
                                PageInstall {}
                                PageDone {}
                            }

                            // Bottom Action Bar
                            Rectangle {
                                Layout.fillWidth: true
                                height: 60
                                radius: 14
                                visible: app.step < 5
                                color: app.surface
                                border.color: app.border

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 12

                                    Btn {
                                        text: app.t("رجوع", "Back")
                                        onClicked: {
                                            if (app.step === 0) app.welcome = true;
                                            else app.step--;
                                        }
                                    }
                                    Item { Layout.fillWidth: true }
                                    Label2 {
                                        visible: app.step === 4 && app.planError.length > 0
                                        text: app.errorText(app.planError)
                                        color: app.danger
                                        size: 12
                                        weight: Font.Medium
                                    }
                                    Label2 {
                                        visible: app.step !== 4 && !app.canContinue()
                                        text: app.blockedReason()
                                        color: app.ink3
                                        size: 12
                                    }
                                    Btn {
                                        primary: true
                                        enabled: app.canContinue()
                                        text: app.step === 4 ? app.t("ثبّت الآن", "Install now") : app.t("التالي", "Next")
                                        onClicked: {
                                            if (app.step === 4) app.install();
                                            else { app.step++; if (app.step === 4) app.makePlan(); }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Pages ───────────────────────────────────────────────────────────
    component PageKeyboard: ColumnLayout {
        spacing: 14

        Card {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10
                Label2 { text: app.t("لوحات المفاتيح", "Keyboard layouts"); size: 14; weight: Font.DemiBold }
                Label2 { text: app.t("استخدم Alt+Shift للتبديل بينها", "Press Alt+Shift to switch layouts"); size: 12; color: app.ink3 }
                Flow {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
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
                    Pill { text: app.timezone; active: true; LayoutMirroring.enabled: false }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Field {
                        id: tzSearch
                        Layout.fillWidth: true
                        placeholder: app.t("ابحث باسم المدينة: Riyadh، Cairo، London…", "Search city: Riyadh, Cairo, London…")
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
                    radius: 10
                    color: app.bg
                    border.color: app.border
                    clip: true
                    ListView {
                        anchors.fill: parent
                        anchors.margins: 6
                        clip: true
                        model: app.visibleTimezones(tzSearch.text)
                        delegate: Row2 {
                            required property var modelData
                            width: ListView.view.width
                            title: modelData
                            active: app.timezone === modelData
                            ltrText: true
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
                    width: 44; height: 44; radius: 22
                    color: app.surface2
                    border.color: app.online ? app.ink : app.borderStrong
                    border.width: 1
                    Rectangle {
                        anchors.centerIn: parent
                        width: 10; height: 10; radius: 5
                        color: app.online ? app.ink : app.ink3
                        SequentialAnimation on opacity {
                            running: !app.online
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.35; duration: 700 }
                            NumberAnimation { to: 1.0; duration: 700 }
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Label2 {
                        text: app.online ? app.t("متصل بالإنترنت", "Connected")
                                         : app.t("غير متصل بالإنترنت", "No internet connection")
                        size: 16; weight: Font.Bold
                    }
                    Label2 {
                        text: app.online
                              ? app.t("جاهز للمتابعة وتنزيل النظام.", "Ready to continue and download the system.")
                              : app.t("اتصل بشبكة Wi-Fi أو وصل كابل الشبكة.", "Connect to Wi-Fi or plug in an Ethernet cable.")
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
                text: app.t("فتح إعدادات الشبكة", "Open Wi-Fi settings")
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
                    subtitle: app.t("تثبيت نظيف وتلقائي", "Clean automatic install")
                    active: app.diskMode === "erase"
                    onClicked: { app.diskMode = "erase"; app.freeRegion = null; }
                    implicitHeight: 82
                }
                BigChoice {
                    Layout.fillWidth: true
                    title: app.t("بجانب نظام آخر", "Install alongside")
                    subtitle: app.t("في مساحة فارغة دون لمس الباقي", "In free space, keeps other systems")
                    active: app.diskMode === "alongside"
                    onClicked: app.diskMode = "alongside"
                    implicitHeight: 82
                }
                BigChoice {
                    Layout.fillWidth: true
                    title: app.t("يدوي", "Manual")
                    subtitle: app.t("تحكم كامل بالأقسام", "Full partition control")
                    active: app.diskMode === "manual"
                    onClicked: { app.diskMode = "manual"; app.freeRegion = null; }
                    implicitHeight: 82
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Label2 { text: app.t("اختر القرص", "Select disk"); size: 13; weight: Font.DemiBold; color: app.ink2 }
                Item { Layout.fillWidth: true }
                Row {
                    spacing: 12
                    Row { spacing: 5; Rectangle { width: 8; height: 8; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.55) } Label2 { text: "Windows"; size: 11; color: app.ink3 } }
                    Row { spacing: 5; Rectangle { width: 8; height: 8; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.30) } Label2 { text: "Linux"; size: 11; color: app.ink3 } }
                    Row { spacing: 5; Rectangle { width: 8; height: 8; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.14) } Label2 { text: app.t("أخرى", "Other"); size: 11; color: app.ink3 } }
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

            // Erase warning banner (only when erasing an existing OS)
            Rectangle {
                visible: app.diskMode === "erase" && app.selectedDisk && app.selectedDisk.systems.length > 0
                Layout.fillWidth: true
                implicitHeight: eraseWarn.implicitHeight + 20
                radius: 12
                color: Qt.alpha(app.danger, 0.10)
                border.color: Qt.alpha(app.danger, 0.35)
                Label2 {
                    id: eraseWarn
                    anchors.fill: parent
                    anchors.margins: 10
                    text: app.t("تنبيه: سيُمسح القرص ", "Warning: disk ")
                          + (app.selectedDisk ? app.selectedDisk.path : "")
                          + app.t(" فقط نهائيًا (بما في ذلك: ", " only will be erased permanently (including: ")
                          + (app.selectedDisk ? app.selectedDisk.systems.join("، ") : "")
                          + app.t("). الأقراص الأخرى وأقسام Windows/EFI عليها لن تُلمس.", "). Other disks and their Windows/EFI partitions will not be touched.")
                    color: app.danger
                    weight: Font.DemiBold
                    size: 12
                    wrap: true
                }
            }

            // Reassuring disk safety note when erasing a disk without Windows
            Rectangle {
                visible: app.diskMode === "erase" && app.selectedDisk !== null && !(app.selectedDisk.systems || []).some(s => String(s).toLowerCase().includes("windows"))
                Layout.fillWidth: true
                implicitHeight: safeNote.implicitHeight + 20
                radius: 12
                color: app.surface
                border.color: app.borderStrong
                Label2 {
                    id: safeNote
                    anchors.fill: parent
                    anchors.margins: 10
                    text: app.t("ملاحظة أمان: سيتم تعديل القرص المحدد (", "Safety note: only the selected disk (")
                          + (app.selectedDisk ? app.selectedDisk.path : "")
                          + app.t(") فقط. نظام Windows وقسم EFI الموجودان على الأقراص الأخرى لن يتأثرا إطلاقًا.",
                                  ") will be modified. Windows and its EFI partition on other disks will remain untouched.")
                    color: app.ink2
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
                              ? app.t("لا توجد مساحة فارغة. صغّر قسمًا من إدارة الأقراص (25 جيجا على الأقل) أولًا.",
                                      "No free space found. Shrink a partition (25 GB+) first.")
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
                Label2 { text: row.action === "create" ? app.t("جديد", "New") : row.path; weight: Font.Medium; Layout.preferredWidth: 124; LayoutMirroring.enabled: false }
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

    component PageAccount: ColumnLayout {
        spacing: 12
        Card {
            Layout.fillWidth: true
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 16
                rowSpacing: 14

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
                    placeholder: app.t("مثال: waleed", "e.g. waleed")
                    ltrText: true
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
                    // Monochrome password strength meter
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
                                height: 3
                                radius: 1.5
                                color: index < parent.score ? app.ink : app.surface2
                                opacity: index < parent.score ? (0.45 + parent.score * 0.14) : 1
                                Behavior on color { ColorAnimation { duration: 160 } }
                            }
                        }
                        Label2 {
                            size: 11
                            color: app.ink3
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
                    ltrText: true
                    onTextChanged: app.hostname = text.replace(/[^A-Za-z0-9-]/g, "")
                }

                Item { implicitWidth: 1 }
                Chip {
                    text: app.t("الدخول تلقائيًا", "Log in automatically")
                    active: app.autologin
                    onClicked: app.autologin = !app.autologin
                }

                Label2 {
                    Layout.columnSpan: 2
                    visible: app.password2.length > 0 && app.password !== app.password2
                    text: app.t("كلمتا المرور غير متطابقتين", "Passwords do not match")
                    color: app.danger; size: 12; weight: Font.Medium
                }
            }
        }
        Item { Layout.fillHeight: true }
    }

    component PageSummary: Flickable {
        contentHeight: summaryCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: summaryCol
            width: parent.width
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

                Card {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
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

                Card {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Label2 { text: app.t("الإعدادات", "Configuration"); size: 13; weight: Font.Bold; color: app.ink2 }
                        SummaryItem { k: app.t("وضع الإقلاع", "Boot mode"); v: app.opts.uefi ? "UEFI" : "BIOS" }
                        SummaryItem { k: app.t("الرسوميات", "Graphics"); v: app.gpuText(app.opts.gpu) }
                        SummaryItem { k: app.t("نظام الملفات", "Filesystem"); v: "Btrfs + Snapper" }
                        SummaryItem { k: app.t("الدخول التلقائي", "Auto-login"); v: app.autologin ? app.t("نعم", "Yes") : app.t("لا", "No") }
                    }
                }
            }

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
                            color: Qt.alpha(app.danger, 0.12)
                            border.color: Qt.alpha(app.danger, 0.35)
                            Label2 {
                                id: wt
                                anchors.fill: parent
                                anchors.margins: 8
                                text: app.t("سيُمسح نظام موجود: ", "An existing system will be erased: ") + modelData[1]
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
                color: app.surface
                border.color: app.borderStrong
                Label2 {
                    id: noteT
                    anchors.fill: parent
                    anchors.margins: 9
                    wrap: true
                    size: 12
                    text: app.t("بعد الضغط على «ثبّت الآن» ستبدأ التغييرات على القرص ولا يمكن التراجع عنها.",
                                "After clicking «Install now», disk changes will begin and cannot be undone.")
                    color: app.ink2
                }
            }
        }
    }

    function summaryText(s) {
        switch (s[0]) {
        case "erase": return t("مسح القرص ", "Erase disk ") + s[1] + t(" بالكامل وتثبيت DeloOS عليه", " completely and install DeloOS");
        case "alongside": return t("تثبيت DeloOS في ", "Install DeloOS in ") + gib(s[2]) + t(" فارغة على ", " free on ") + s[1] + t(" دون لمس الأقسام الأخرى", ", leaving other partitions untouched");
        case "delete": return t("حذف القسم ", "Delete partition ") + s[1];
        case "format": return t("تهيئة ", "Format ") + s[1] + " (" + s[2] + ")" + (s[3] ? " → " + s[3] : "");
        case "create": return t("إنشاء قسم ", "Create partition ") + gib(s[1]) + " (" + s[2] + ")" + (s[3] ? " → " + s[3] : "");
        case "encrypted": return t("تشفير القرص (LUKS2)", "Encrypted disk (LUKS2)");
        default: return s.join(" ");
        }
    }

    component PageInstall: ColumnLayout {
        id: pi
        spacing: 14
        property bool details: false

        Card {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Label2 {
                            text: app.installState === "failed" ? app.t("تعذّر التثبيت", "Installation failed")
                                                                 : app.t("جارٍ تثبيت DeloOS", "Installing DeloOS")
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
                        size: 32; weight: Font.DemiBold
                        color: app.installState === "failed" ? app.danger : app.ink
                    }
                }

                // Clean monochrome progress bar (no shimmer)
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 6
                    radius: 3
                    color: app.surface2
                    clip: true
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, app.progress))
                        height: parent.height
                        radius: 3
                        color: app.installState === "failed" ? app.danger : app.ink
                        Behavior on width { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }

        // Stages checklist
        Card {
            visible: app.installState !== "failed"
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12
                Repeater {
                    model: ["disk", "packages", "users", "boot", "finish"]
                    delegate: RowLayout {
                        id: stageRow
                        required property var modelData
                        readonly property var order: ["start", "disk", "packages", "users", "boot", "finish", "done"]
                        readonly property int at: order.indexOf(app.progressStage)
                        readonly property int me: order.indexOf(modelData)
                        Layout.fillWidth: true
                        spacing: 12
                        Rectangle {
                            width: 18; height: 18; radius: 9
                            color: stageRow.at > stageRow.me ? app.ink : "transparent"
                            border.color: stageRow.at >= stageRow.me ? app.ink : app.borderStrong
                            border.width: 1.5
                            Behavior on color { ColorAnimation { duration: app.base } }
                            Label2 { anchors.centerIn: parent; visible: stageRow.at > stageRow.me; text: "✓"; size: 10; weight: Font.Bold; color: app.inkInverse }
                            SequentialAnimation on opacity {
                                running: stageRow.at === stageRow.me
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.4; duration: 650 }
                                NumberAnimation { to: 1.0; duration: 650 }
                            }
                        }
                        Label2 {
                            Layout.fillWidth: true
                            text: app.stageText(stageRow.modelData)
                            size: 13
                            weight: stageRow.at === stageRow.me ? Font.DemiBold : Font.Normal
                            color: stageRow.at >= stageRow.me ? app.ink : app.ink3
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
            border.color: Qt.alpha(app.danger, 0.35)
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
                onClicked: { app.installState = ""; app.step = 4; }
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
                model: logModel
                onCountChanged: positionViewAtEnd()
                delegate: Label2 { required property string line; text: line; color: app.ink2; size: 11; width: logView.width; cut: true; font.family: "monospace"; LayoutMirroring.enabled: false }
            }
        }
        Item { Layout.fillHeight: true; visible: !pi.details }
    }

    component PageDone: Item {
        ColumnLayout {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -20
            spacing: 18

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 76; height: 76; radius: 38
                color: app.ink
                scale: app.step === 6 ? 1 : 0.6
                opacity: app.step === 6 ? 1 : 0
                Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutBack } }
                Behavior on opacity { NumberAnimation { duration: app.base } }
                Label2 { anchors.centerIn: parent; text: "✓"; size: 34; weight: Font.Bold; color: app.inkInverse }
            }

            Label2 {
                Layout.alignment: Qt.AlignHCenter
                horizontalAlignment: Text.AlignHCenter
                text: app.t("اكتمل التثبيت", "Installation complete")
                size: 28; weight: Font.Bold
            }
            Label2 {
                Layout.alignment: Qt.AlignHCenter
                horizontalAlignment: Text.AlignHCenter
                text: app.t("أزل الفلاش ثم أعد تشغيل الجهاز.", "Remove the USB drive and restart your computer.")
                color: app.ink3; size: 14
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
                    text: app.t("إغلاق", "Close")
                    onClicked: Qt.quit()
                }
            }
        }
    }

    // ── Building blocks ─────────────────────────────────────────────────
    component Card: Rectangle {
        default property alias content: cardInner.data
        implicitHeight: cardInner.implicitHeight + 32
        radius: 14
        color: app.surface
        border.color: app.border
        border.width: 1
        ColumnLayout {
            id: cardInner
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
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
        color: active ? app.surface2 : app.surface
        border.color: active ? app.borderStrong : app.border
        border.width: 1
        Label2 {
            id: ptxt
            anchors.centerIn: parent
            text: parent.text
            size: 11
            weight: parent.active ? Font.DemiBold : Font.Normal
            color: parent.active ? app.ink : app.ink2
        }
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
        signal clicked()
        implicitWidth: bt.implicitWidth + 36
        implicitHeight: 40
        radius: 20
        opacity: enabled ? 1 : 0.36
        color: primary ? app.ink : (bm.containsMouse ? app.surface2 : app.surface)
        border.color: primary ? "transparent" : (bm.containsMouse ? app.borderStrong : app.border)
        border.width: 1
        Behavior on color { ColorAnimation { duration: app.fast } }
        Behavior on opacity { NumberAnimation { duration: app.fast } }
        Label2 {
            id: bt
            anchors.centerIn: parent
            text: b.text
            size: 13
            weight: Font.DemiBold
            color: b.primary ? app.inkInverse : app.ink
        }
        MouseArea {
            id: bm
            anchors.fill: parent
            hoverEnabled: true
            enabled: b.enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: b.clicked()
        }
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
        Label2 {
            id: ct
            anchors.centerIn: parent
            text: c.text
            size: 12
            color: c.active ? app.inkInverse : app.ink
            weight: c.active ? Font.DemiBold : Font.Medium
        }
        MouseArea {
            id: cm
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: c.clicked()
        }
    }

    component BigChoice: Rectangle {
        id: bc
        property string title: ""
        property string subtitle: ""
        property bool active: false
        signal clicked()
        implicitWidth: 200
        implicitHeight: 82
        radius: 14
        Behavior on color { ColorAnimation { duration: app.fast } }
        Behavior on border.color { ColorAnimation { duration: app.fast } }
        color: active ? app.ink : (bcm.containsMouse ? app.surfaceHover : app.surface)
        border.color: active ? "transparent" : (bcm.containsMouse ? app.borderStrong : app.border)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Label2 { text: bc.title; size: 14; weight: Font.Bold; color: bc.active ? app.inkInverse : app.ink; Layout.fillWidth: true; cut: true }
                Label2 { text: bc.subtitle; size: 11; color: bc.active ? app.inkInverse : app.ink3; opacity: bc.active ? 0.72 : 1; Layout.fillWidth: true; wrap: true }
            }
            Rectangle {
                visible: bc.active
                width: 20; height: 20; radius: 10
                color: Qt.alpha(app.inkInverse, 0.14)
                Label2 { anchors.centerIn: parent; text: "✓"; size: 10; weight: Font.Bold; color: app.inkInverse }
            }
        }
        MouseArea { id: bcm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bc.clicked() }
    }

    component Row2: Rectangle {
        id: r2
        property string title: ""
        property bool active: false
        property bool ltrText: false
        signal clicked()
        implicitHeight: 34
        radius: 8
        color: active ? app.surface2 : (r2m.containsMouse ? app.surfaceHover : "transparent")
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 8
            LayoutMirroring.enabled: r2.ltrText ? false : app.rtl
            Label2 {
                text: r2.active ? "✓" : ""
                visible: r2.active
                weight: Font.Bold
                size: 12
                color: app.ink
            }
            Label2 {
                Layout.fillWidth: true
                text: r2.title
                weight: r2.active ? Font.DemiBold : Font.Normal
                size: 12
                color: r2.active ? app.ink : app.ink2
                horizontalAlignment: Text.AlignLeft
            }
        }
        MouseArea { id: r2m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: r2.clicked() }
    }

    component DiskRow: Rectangle {
        id: dr
        property var d: ({})
        property bool active: false
        signal clicked()
        implicitHeight: 74
        radius: 14
        Behavior on color { ColorAnimation { duration: app.fast } }
        Behavior on border.color { ColorAnimation { duration: app.fast } }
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
                Label2 { text: dr.d.path; size: 12; color: app.ink3; LayoutMirroring.enabled: false }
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
                height: 7
                radius: 3.5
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
                            radius: 2.5
                            color: modelData.os === "windows" ? Qt.rgba(1, 1, 1, 0.55)
                                 : (modelData.os === "linux" ? Qt.rgba(1, 1, 1, 0.30) : Qt.rgba(1, 1, 1, 0.14))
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
        property bool ltrText: false
        signal editedByUser()
        implicitHeight: 42
        radius: 10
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
            horizontalAlignment: f.ltrText ? TextInput.AlignLeft : TextInput.AlignLeft
            LayoutMirroring.enabled: f.ltrText ? false : app.rtl
            echoMode: f.echo
            color: app.ink
            font.family: app.font
            font.pixelSize: 13
            clip: true
            onTextEdited: f.editedByUser()
            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: f.ltrText ? Text.AlignLeft : Text.AlignLeft
                visible: ti.text.length === 0
                text: f.placeholder
                color: app.ink3
                font: ti.font
            }
        }
    }
}
