//@ pragma UseQApplication
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io

// DeloOS installer — the user interface. Every decision ends in one JSON "answers"
// object; ../backend/deloos_install.py turns it into an archinstall configuration
// (`plan` shows what will happen, `install` does it as root through sudo).
ShellRoot {
    id: app

    // ── Look: DeloWay's three themes (monochrome), the live session's one first ──
    // Secondary text stays at AA contrast or better on every surface.
    property string theme: "dark"
    readonly property var palettes: ({
        dark:  { bg: "#000000", surface: "#0f0f10", surface2: "#1c1c1f", border: Qt.rgba(1, 1, 1, 0.12),
                 ink: "#ffffff", ink2: Qt.rgba(1, 1, 1, 0.82), ink3: Qt.rgba(1, 1, 1, 0.62), onInk: "#000000" },
        glass: { bg: "#101114", surface: Qt.rgba(1, 1, 1, 0.06), surface2: Qt.rgba(1, 1, 1, 0.11), border: Qt.rgba(1, 1, 1, 0.16),
                 ink: "#ffffff", ink2: Qt.rgba(1, 1, 1, 0.84), ink3: Qt.rgba(1, 1, 1, 0.64), onInk: "#000000" },
        light: { bg: "#f4f4f5", surface: "#ffffff", surface2: "#e7e7ea", border: Qt.rgba(0, 0, 0, 0.12),
                 ink: "#111827", ink2: Qt.rgba(0.07, 0.09, 0.15, 0.84), ink3: Qt.rgba(0.07, 0.09, 0.15, 0.64), onInk: "#ffffff" }
    })
    readonly property var pal: palettes[theme] || palettes.dark
    readonly property color bg: pal.bg
    readonly property color surface: pal.surface
    readonly property color surface2: pal.surface2
    readonly property color border: pal.border
    readonly property color ink: pal.ink
    readonly property color ink2: pal.ink2
    readonly property color ink3: pal.ink3
    readonly property color onInk: pal.onInk
    readonly property color danger: "#ef4444"
    readonly property color warn: "#f59e0b"
    readonly property string font: "Cairo"
    // Motion: short and quiet. One curve everywhere.
    readonly property int fast: 140
    readonly property int base: 240
    readonly property int slow: 380
    readonly property var subtitles: [
        [t("لغة المثبّت والنظام", "The installer's and the system's language")],
        [t("لوحات المفاتيح التي تكتب بها، ومنطقتك الزمنية", "The layouts you type with, and your time zone")],
        [t("يحتاج التثبيت اتصالًا لتنزيل أحدث الحزم", "Installing downloads the latest packages")],
        [t("أين يُثبَّت DeloOS، وكيف", "Where DeloOS goes, and how")],
        [t("حسابك على هذا الجهاز", "Your account on this computer")],
        [t("راجع قبل أن يبدأ أي تغيير", "Review before anything changes")],
        [t("يمكنك الاسترخاء، سننبهك عند الانتهاء", "Sit back; this takes a few minutes")],
        [""]
    ]

    // ── State ───────────────────────────────────────────────────────────
    readonly property string backend: Quickshell.shellDir + "/../backend/deloos_install.py"
    property string lang: "ar"
    readonly property bool rtl: lang === "ar"
    function t(ar, en) { return rtl ? ar : en; }

    // DELOOS_INSTALLER_STEP / _DEVICE / _USER: open on a step with answers filled in
    // (screenshots and tests; nothing is installed without the final button and root).
    property int step: Number(Quickshell.env("DELOOS_INSTALLER_STEP") || 0)
    Component.onCompleted: {
        if (Quickshell.env("DELOOS_INSTALLER_DEVICE")) app.device = Quickshell.env("DELOOS_INSTALLER_DEVICE");
        if (Quickshell.env("DELOOS_INSTALLER_USER")) { app.userName = Quickshell.env("DELOOS_INSTALLER_USER"); app.password = app.password2 = "test1234"; }
        if (app.step === 5) planDelay.start();
    }
    // The live session's DeloWay theme, so the installer looks like the desktop around it.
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
    readonly property var steps: [t("اللغة", "Language"), t("لوحة المفاتيح والوقت", "Keyboard & time"),
                                   t("الشبكة", "Network"), t("القرص", "Disk"), t("المستخدم", "User"),
                                   t("الملخص", "Summary"), t("التثبيت", "Install"), t("تم", "Done")]

    property var disks: []
    property var opts: ({ uefi: true, gpu: "none", timezones: [], keyboards: [] })
    property bool online: false

    property var keyboard: ["us", "ara"]
    property string timezone: "Asia/Riyadh"
    property string diskMode: "erase"
    property string device: ""
    property var freeRegion: null
    property var manualParts: []          // the manual editor's rows
    property bool encrypt: false
    property string encPassword: ""
    property string userName: ""
    property string fullName: ""
    property string password: ""
    property string password2: ""
    property string hostname: "deloos"
    property bool autologin: false

    property var plan: null
    property string planError: ""
    property real progress: 0
    property string progressLine: ""
    property string progressStage: ""
    property var progressLog: []           // the last lines, shown on demand
    property var failTail: []
    property string failLog: ""
    function stageText(st) {
        const m = { start: t("التحضير", "Preparing"), disk: t("تجهيز القرص", "Preparing the disk"),
                    packages: t("تنزيل الحزم وتثبيتها", "Downloading and installing packages"),
                    boot: t("تثبيت محمّل الإقلاع", "Installing the boot loader"),
                    users: t("إنشاء المستخدم", "Creating the user"), snapshots: t("اللقطات", "Snapshots"),
                    finish: t("اللمسات الأخيرة", "Finishing touches"), done: t("اكتمل", "Done") };
        return m[st] || t("جارٍ التثبيت", "Installing");
    }
    property string installState: ""      // "" · running · done · failed

    readonly property var selectedDisk: disks.find(d => d.path === device) || null

    function gib(b) { return (b / 1073741824).toFixed(b >= 1073741824 * 100 ? 0 : 1) + " GB"; }

    function answers() {
        return {
            language: lang, keyboard: keyboard, timezone: timezone, hostname: hostname,
            user: { name: userName, fullname: fullName, password: password, autologin: autologin },
            disk: { mode: diskMode, device: device, free_region: freeRegion,
                    partitions: manualParts, encrypt: encrypt, encryption_password: encPassword },
            gpu: opts.gpu, extras: ["pamac-aur", "flatpak"]
        };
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
        stdout: StdioCollector { onStreamFinished: app.online = text.trim() === "full" }
    }
    Timer { interval: 3000; running: app.step === 2; repeat: true; triggeredOnStart: true; onTriggered: netProc.running = true }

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
                    if (r.line) { app.progressLine = r.line; app.progressLog = app.progressLog.concat([r.line]).slice(-200); }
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

    // Human sentences for the plan and its refusals.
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
        implicitWidth: 1080
        implicitHeight: 720
        color: app.bg

        // Welcome: what DeloOS is, that nothing is installed yet, and the two ways on.
        Rectangle {
            anchors.fill: parent
            z: 10
            visible: app.welcome
            color: app.bg
            LayoutMirroring.enabled: app.rtl
            LayoutMirroring.childrenInherit: true
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width - 96, 620)
                spacing: 16
                Label2 { text: app.t("أهلًا بك في DeloOS", "Welcome to DeloOS"); size: 34; weight: Font.Bold; Layout.alignment: Qt.AlignHCenter }
                Label2 {
                    text: app.t("نظام مبني على Arch Linux بواجهة DeloWay، عربي من أول إقلاع: الخطوط والاتجاه ولوحة المفاتيح جاهزة.",
                                "An Arch Linux based system with the DeloWay desktop, Arabic-ready from the first boot: fonts, direction and keyboard included.")
                    color: app.ink2; size: 15; wrap: true; horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true
                }
                Rectangle {
                    visible: app.live
                    Layout.fillWidth: true
                    implicitHeight: liveNote.implicitHeight + 24
                    radius: 12
                    color: app.surface
                    border.color: app.border
                    Label2 {
                        id: liveNote
                        anchors.fill: parent
                        anchors.margins: 12
                        text: app.t("أنت الآن في وضع التجربة: النظام يعمل من الذاكرة ولم يُثبَّت بعد، وأي تغيير يضيع عند إعادة التشغيل.",
                                    "You are in the live session: the system runs from memory and is not installed yet; changes are lost on restart.")
                        color: app.ink; wrap: true; horizontalAlignment: Text.AlignHCenter
                    }
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 8
                    spacing: 12
                    BigChoice { title: "العربية"; subtitle: "Arabic"; active: app.lang === "ar"; onClicked: app.lang = "ar"; implicitWidth: 180; implicitHeight: 64 }
                    BigChoice { title: "English"; subtitle: "الإنجليزية"; active: app.lang === "en"; onClicked: app.lang = "en"; implicitWidth: 180; implicitHeight: 64 }
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 12
                    spacing: 12
                    Btn { primary: true; text: app.t("تثبيت DeloOS", "Install DeloOS"); onClicked: { app.welcome = false; app.step = 1; } }
                    Btn { visible: app.live; text: app.t("تجربة بدون تثبيت", "Try without installing"); onClicked: Qt.quit() }
                }
            }
        }

        Item {
            anchors.fill: parent
            LayoutMirroring.enabled: app.rtl
            LayoutMirroring.childrenInherit: true

            RowLayout {
                anchors.fill: parent
                spacing: 0

                // Steps rail
                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 230
                    color: app.surface
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 24
                        spacing: 6
                        Label2 { text: "DeloOS"; size: 22; weight: Font.Bold }
                        Label2 { text: app.t("تثبيت النظام", "System installer"); color: app.ink3; Layout.bottomMargin: 18 }
                        // Timeline: dots joined by a line; done = filled, current = ring.
                        Repeater {
                            model: app.steps
                            delegate: Item {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                implicitHeight: 40
                                readonly property bool done: index < app.step
                                readonly property bool current: index === app.step
                                Rectangle {                     // connector to the next step
                                    visible: index < app.steps.length - 1
                                    x: 10; y: 26; width: 2; height: 28
                                    color: parent.done ? app.ink : app.border
                                    Behavior on color { ColorAnimation { duration: app.base } }
                                }
                                Rectangle {
                                    x: 2; y: 8; width: 18; height: 18; radius: 9
                                    color: parent.done ? app.ink : app.bg
                                    border.color: parent.done || parent.current ? app.ink : app.ink3
                                    border.width: parent.current ? 2 : 1.5
                                    scale: parent.current ? 1.12 : 1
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
                                    x: 32; y: 6
                                    text: modelData
                                    size: 13
                                    color: parent.current ? app.ink : (parent.done ? app.ink2 : app.ink3)
                                    weight: parent.current ? Font.DemiBold : Font.Normal
                                    Behavior on color { ColorAnimation { duration: app.base } }
                                }
                            }
                        }
                        Item { Layout.fillHeight: true }
                        Label2 { text: app.t("المظهر", "Appearance"); color: app.ink3; size: 11 }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: [["dark", "داكن", "Dark"], ["light", "فاتح", "Light"], ["glass", "زجاجي", "Glass"]]
                                delegate: Chip {
                                    required property var modelData
                                    text: app.t(modelData[1], modelData[2])
                                    active: app.theme === modelData[0]
                                    onClicked: app.theme = modelData[0]
                                }
                            }
                        }
                    }
                }

                // Page
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 36
                    spacing: 18

                    ColumnLayout {
                        id: header
                        Layout.fillWidth: true
                        spacing: 4
                        Label2 {
                            visible: app.step < 7
                            text: app.t("الخطوة ", "Step ") + (app.step + 1) + app.t(" من ", " of ") + 7
                            size: 12; color: app.ink3
                        }
                        Label2 { text: app.steps[app.step]; size: 30; weight: Font.Bold }
                        Label2 { text: app.subtitles[app.step][0]; size: 14; color: app.ink2; visible: text.length > 0 }
                    }

                    StackLayout {
                        id: pages
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.topMargin: 8
                        currentIndex: app.step
                        // Each step slides in from the reading direction and fades up.
                        onCurrentIndexChanged: pageIn.restart()
                        transform: Translate { id: pageShift }
                        ParallelAnimation {
                            id: pageIn
                            NumberAnimation { target: pages; property: "opacity"; from: 0; to: 1; duration: app.slow; easing.type: Easing.OutCubic }
                            NumberAnimation { target: pageShift; property: "x"; from: app.rtl ? -28 : 28; to: 0; duration: app.slow; easing.type: Easing.OutCubic }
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

                    // Navigation
                    RowLayout {
                        Layout.fillWidth: true
                        visible: app.step < 6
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
                        }
                        Label2 {
                            visible: app.step !== 5 && !app.canContinue()
                            text: app.blockedReason()
                            color: app.ink2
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

    // What still stops "Next", in words (shown beside it).
    function blockedReason() {
        switch (app.step) {
        case 2: return t("التثبيت يحتاج اتصالًا بالإنترنت", "The installation needs an internet connection");
        case 3:
            if (!app.device) return t("اضغط على القرص لتحديده، حتى لو كان القرص الوحيد", "Click the disk to select it, even if it is the only one");
            if (app.diskMode === "alongside" && app.freeRegion === null) return t("اختر المساحة الفارغة", "Pick the free space");
            if (app.encrypt) return t("كلمة مرور التشفير 8 أحرف على الأقل", "The encryption password needs 8+ characters");
            return "";
        case 4:
            if (!/^[a-z_][a-z0-9_-]{0,31}$/.test(app.userName)) return t("اسم المستخدم: أحرف إنجليزية صغيرة وأرقام", "User name: small Latin letters and digits");
            if (app.password.length < 4) return t("كلمة المرور 4 أحرف على الأقل", "The password needs 4+ characters");
            if (app.password !== app.password2) return t("كلمتا المرور غير متطابقتين", "The passwords do not match");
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
        spacing: 14
        Label2 { text: app.t("اختر لغة التثبيت والنظام", "Choose the language of the installer and the system"); color: app.ink2 }
        RowLayout {
            spacing: 12
            BigChoice { title: "العربية"; subtitle: "Arabic"; active: app.lang === "ar"; onClicked: app.lang = "ar" }
            BigChoice { title: "English"; subtitle: "الإنجليزية"; active: app.lang === "en"; onClicked: app.lang = "en" }
        }
        Item { Layout.fillHeight: true }
    }

    component PageKeyboard: ColumnLayout {
        spacing: 14
        Label2 { text: app.t("لوحات المفاتيح (Alt+Shift للتبديل بينها)", "Keyboard layouts (Alt+Shift switches)"); color: app.ink2 }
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
        Label2 { text: app.t("المنطقة الزمنية", "Time zone"); color: app.ink2; Layout.topMargin: 12 }
        Field {
            id: tzSearch
            Layout.preferredWidth: 360
            placeholder: app.t("ابحث: Riyadh، Dubai، Cairo…", "Search: Riyadh, Dubai, Cairo…")
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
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

    component PageNetwork: ColumnLayout {
        spacing: 14
        Label2 {
            text: app.online ? app.t("متصل بالإنترنت ✓", "Connected to the internet ✓")
                             : app.t("التثبيت يحتاج إنترنت لتحميل أحدث نسخة من النظام.", "Installing needs the internet to download the latest system.")
            color: app.online ? app.ink : app.ink2
            size: 15
            Layout.fillWidth: true
        }
        Label2 {
            visible: !app.online
            text: app.t("اتصل بشبكة من الإعدادات السريعة أعلى اليمين (أيقونة الشبكة)، أو صِل كابل الإنترنت.",
                        "Connect from Quick Settings at the top right (the network icon), or plug in a cable.")
            color: app.ink3
            wrap: true
            Layout.fillWidth: true
        }
        Btn {
            visible: !app.online
            text: app.t("افتح إعدادات الشبكة", "Open network settings")
            onClicked: Quickshell.execDetached(["qs", "-p", "/usr/share/deloway/shell", "ipc", "call", "deloway", "openQuickSettings", "wifi"])
        }
        Item { Layout.fillHeight: true }
    }

    component PageDisk: ColumnLayout {
        spacing: 12
        RowLayout {
            spacing: 10
            BigChoice {
                title: app.t("مسح القرص بالكامل", "Erase the whole disk")
                subtitle: app.t("الأسهل: DeloOS وحده على القرص", "Simplest: DeloOS alone on the disk")
                active: app.diskMode === "erase"; onClicked: { app.diskMode = "erase"; app.freeRegion = null; }
            }
            BigChoice {
                title: app.t("بجانب نظام آخر", "Alongside another system")
                subtitle: app.t("في المساحة الفارغة، بدون لمس Windows", "In free space; Windows untouched")
                active: app.diskMode === "alongside"; onClicked: app.diskMode = "alongside"
            }
            BigChoice {
                title: app.t("يدوي (متقدم)", "Manual (advanced)")
                subtitle: app.t("أنت تحدد الأقسام", "You choose the partitions")
                active: app.diskMode === "manual"; onClicked: { app.diskMode = "manual"; app.freeRegion = null; }
            }
        }

        Label2 { text: app.t("القرص", "Disk"); color: app.ink2; Layout.topMargin: 4 }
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

        // Erase: what will disappear
        Label2 {
            visible: app.diskMode === "erase" && app.selectedDisk && app.selectedDisk.systems.length > 0
            text: app.t("⚠ سيُمسح كل شي على هذا القرص، ومنه نظام: ", "⚠ Everything on this disk is erased, including: ")
                  + (app.selectedDisk ? app.selectedDisk.systems.join("، ") : "")
            color: app.danger
            weight: Font.DemiBold
        }

        // Alongside: pick a free space
        ColumnLayout {
            visible: app.diskMode === "alongside" && app.selectedDisk !== null
            spacing: 6
            Label2 {
                text: app.selectedDisk && app.selectedDisk.free.length === 0
                      ? app.t("لا توجد مساحة فارغة. صغّر قسم Windows من داخل Windows (إدارة الأقراص) أولًا، 25 جيجا على الأقل.",
                              "No free space. Shrink the Windows partition from Windows (Disk Management) first, 25 GB or more.")
                      : app.t("اختر المساحة الفارغة اللي يُثبَّت فيها DeloOS:", "Choose the free space for DeloOS:")
                color: app.ink2; wrap: true; Layout.fillWidth: true
            }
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

        // Manual: keep / delete / format each partition, create in free space
        ManualEditor { visible: app.diskMode === "manual" && app.selectedDisk !== null; Layout.fillWidth: true }

        // Encryption
        RowLayout {
            visible: app.device !== ""
            spacing: 10
            Chip { text: app.t("تشفير القرص", "Encrypt the disk"); active: app.encrypt; onClicked: app.encrypt = !app.encrypt }
            Field {
                visible: app.encrypt
                Layout.preferredWidth: 260
                echo: TextInput.Password
                placeholder: app.t("كلمة مرور التشفير (8+)", "Encryption password (8+)")
                onTextChanged: app.encPassword = text
            }
        }
        Item { Layout.fillHeight: true }
    }

    function initialManual(d) {
        const rows = d.partitions.map(p => ({ action: "keep", path: p.path, start: p.start, size: p.size, fs: p.fstype, mountpoint: "" }));
        return rows;
    }

    component ManualEditor: ColumnLayout {
        spacing: 6
        Label2 { text: app.t("الأقسام الحالية", "Current partitions"); color: app.ink2 }
        Repeater {
            model: app.manualParts.length
            delegate: RowLayout {
                required property int index
                readonly property var row: app.manualParts[index]
                spacing: 8
                Label2 { text: row.action === "create" ? app.t("جديد", "New") : row.path; Layout.preferredWidth: 130 }
                Label2 { text: app.gib(row.size); color: app.ink3; Layout.preferredWidth: 70 }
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
    function setManual(i, patch) {
        const rows = app.manualParts.slice();
        rows[i] = Object.assign({}, rows[i], patch);
        app.manualParts = rows;
    }

    component PageUser: ColumnLayout {
      GridLayout {
        Layout.alignment: Qt.AlignLeft | Qt.AlignTop      // the reading edge (mirrored in Arabic)
        columns: 2
        columnSpacing: 16
        rowSpacing: 12
        Label2 { text: app.t("اسمك", "Your name"); color: app.ink2 }
        Field { Layout.preferredWidth: 320; text: app.fullName; onTextChanged: app.fullName = text }
        Label2 { text: app.t("اسم المستخدم", "User name"); color: app.ink2 }
        Field {
            Layout.preferredWidth: 320; text: app.userName
            placeholder: app.t("أحرف إنجليزية صغيرة", "small Latin letters")
            onTextChanged: app.userName = text.toLowerCase().replace(/[^a-z0-9_-]/g, "")
        }
        Label2 { text: app.t("كلمة المرور", "Password"); color: app.ink2 }
        Field { Layout.preferredWidth: 320; echo: TextInput.Password; onTextChanged: app.password = text }
        Label2 { text: app.t("تأكيدها", "Confirm it"); color: app.ink2 }
        Field { Layout.preferredWidth: 320; echo: TextInput.Password; onTextChanged: app.password2 = text }
        Label2 { text: app.t("اسم الجهاز", "Computer name"); color: app.ink2 }
        Field { Layout.preferredWidth: 320; text: app.hostname; onTextChanged: app.hostname = text.replace(/[^A-Za-z0-9-]/g, "") }
        Item { implicitWidth: 1 }
        Chip { text: app.t("الدخول تلقائيًا (القفل يطلب كلمة المرور)", "Log in automatically (the lock screen asks the password)"); active: app.autologin; onClicked: app.autologin = !app.autologin }
        Label2 {
            Layout.columnSpan: 2
            visible: app.password2.length > 0 && app.password !== app.password2
            text: app.t("كلمتا المرور غير متطابقتين", "The passwords differ"); color: app.danger
        }
      }
      Item { Layout.fillHeight: true }
    }

    component PageSummary: ColumnLayout {
        spacing: 10
        Label2 { Layout.fillWidth: true; visible: app.plan === null && !app.planError; text: app.t("أراجع الخطة…", "Checking the plan…"); color: app.ink3 }
        Repeater {
            model: app.plan ? app.plan.summary : []
            delegate: Label2 {
                required property var modelData
                Layout.fillWidth: true
                wrap: true
                text: "• " + app.summaryText(modelData)
                size: 14
                color: modelData[0] === "erase" || modelData[0] === "delete" || modelData[0] === "format" ? app.danger : app.ink
            }
        }
        Repeater {
            model: app.plan ? app.plan.warnings : []
            delegate: Label2 {
                required property var modelData
                Layout.fillWidth: true
                text: "⚠ " + app.t("سيُمسح نظام موجود: ", "An existing system will be erased: ") + modelData[1]
                color: app.danger; weight: Font.Bold
            }
        }
        Label2 {
            Layout.fillWidth: true
            visible: app.plan !== null
            text: app.t("اللغة: ", "Language: ") + (app.lang === "ar" ? "العربية" : "English")
                  + "  ·  " + app.t("الوقت: ", "Time: ") + app.timezone
                  + "  ·  " + app.t("المستخدم: ", "User: ") + app.userName
                  + "  ·  " + app.t("كرت الشاشة: ", "Graphics: ") + app.gpuText(app.opts.gpu)
            color: app.ink2
        }
        Label2 {
            Layout.fillWidth: true
            wrap: true
            visible: app.plan !== null
            text: app.t("بعد الضغط على «ثبّت الآن» تبدأ التغييرات على القرص ولا يمكن إيقافها.",
                        "After «Install now» the disk changes start and cannot be stopped.")
            color: app.warn
        }
        Item { Layout.fillHeight: true }
    }
    // The detected graphics card and the driver DeloOS installs for it.
    function gpuText(g) {
        const m = { nvidia: t("NVIDIA (تعريف NVIDIA الرسمي)", "NVIDIA (official NVIDIA driver)"),
                    amd: t("AMD (تعريف Mesa مفتوح المصدر)", "AMD (open Mesa driver)"),
                    intel: t("Intel (تعريف Mesa مفتوح المصدر)", "Intel (open Mesa driver)") };
        return m[g] || t("عام (يعمل على أي جهاز)", "Generic (works everywhere)");
    }
    function summaryText(s) {
        switch (s[0]) {
        case "erase": return t("مسح القرص ", "Erase disk ") + s[1] + t(" بالكامل وتثبيت DeloOS عليه", " and install DeloOS");
        case "alongside": return t("تثبيت DeloOS في ", "Install DeloOS in ") + gib(s[2]) + t(" فارغة على ", " free on ") + s[1] + t("، بدون لمس الأقسام الأخرى", ", other partitions untouched");
        case "delete": return t("حذف القسم ", "Delete partition ") + s[1];
        case "format": return t("تهيئة ", "Format ") + s[1] + " (" + s[2] + ")" + (s[3] ? " → " + s[3] : "");
        case "create": return t("إنشاء قسم ", "Create a partition ") + gib(s[1]) + " (" + s[2] + ")" + (s[3] ? " → " + s[3] : "");
        case "encrypted": return t("القرص مشفّر (يطلب كلمة مرور عند الإقلاع)", "The disk is encrypted (password at boot)");
        default: return s.join(" ");
        }
    }

    component PageInstall: ColumnLayout {
        id: pi
        spacing: 12
        property bool details: false
        Label2 {
            text: app.installState === "failed" ? app.t("تعذّر التثبيت.", "The installation failed.")
                                                 : app.t("جارٍ تثبيت DeloOS… هذا يأخذ عدة دقائق.", "Installing DeloOS… this takes a few minutes.")
            color: app.installState === "failed" ? app.danger : app.ink
            size: 16
            weight: Font.DemiBold
        }
        Label2 {
            visible: app.installState !== "failed"
            text: app.stageText(app.progressStage)
            color: app.ink2
            size: 14
        }
        Label2 {
            text: Math.round(app.progress * 100) + "%"
            size: 44; weight: Font.Light
            color: app.installState === "failed" ? app.ink3 : app.ink
        }
        // The bar, with a soft light sweeping along the filled part while it works.
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 6
            radius: 3
            color: app.surface2
            clip: true
            Rectangle {
                id: fill
                width: parent.width * app.progress
                height: parent.height
                radius: 3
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
                    NumberAnimation on x { from: -120; to: fill.width; duration: 1600; loops: Animation.Infinite; running: app.installState === "running" }
                }
            }
        }
        // The stages, ticked off as they pass.
        Column {
            id: stageList
            visible: app.installState !== "failed"
            spacing: 8
            Layout.topMargin: 6
            Layout.fillWidth: true
            Repeater {
                model: ["disk", "packages", "boot", "users", "finish"]
                delegate: Row {
                    required property var modelData
                    required property int index
                    readonly property var order: ["start", "disk", "packages", "boot", "users", "finish", "done"]
                    readonly property int at: order.indexOf(app.progressStage)
                    readonly property int me: order.indexOf(modelData)
                    spacing: 10
                    LayoutMirroring.enabled: false          // the direction is set here, not inherited
                    x: app.rtl ? stageList.width - width : 0
                    layoutDirection: app.rtl ? Qt.RightToLeft : Qt.LeftToRight
                    Rectangle {
                        width: 16; height: 16; radius: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: parent.at > parent.me ? app.ink : "transparent"
                        border.color: parent.at >= parent.me ? app.ink : app.ink3
                        border.width: 1.5
                        Behavior on color { ColorAnimation { duration: app.base } }
                        Label2 { anchors.centerIn: parent; visible: parent.parent.at > parent.parent.me; text: "✓"; size: 9; weight: Font.Bold; color: app.onInk }
                        SequentialAnimation on opacity {
                            running: parent.at === parent.me
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.35; duration: 700 }
                            NumberAnimation { to: 1; duration: 700 }
                        }
                    }
                    Label2 {
                        text: app.stageText(modelData)
                        size: 14
                        color: parent.at >= parent.me ? app.ink : app.ink3
                    }
                }
            }
        }

        // Why it failed: archinstall's last lines and where the full log is.
        Rectangle {
            visible: app.installState === "failed"
            Layout.fillWidth: true
            implicitHeight: failCol.implicitHeight + 24
            radius: 12
            color: app.surface
            border.color: app.border
            Column {
                id: failCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 4
                Label2 { text: app.t("السبب:", "Reason:"); weight: Font.DemiBold }
                Repeater {
                    model: app.failTail.slice(-6)
                    delegate: Label2 { required property var modelData; text: modelData; color: app.ink2; size: 11; width: failCol.width; wrap: true; font.family: "monospace" }
                }
                Label2 {
                    text: app.t("السجل الكامل: ", "Full log: ") + (app.failLog || "/var/log/archinstall/install.log")
                    color: app.ink3; size: 11; width: failCol.width; wrap: true
                }
            }
        }

        Btn {
            text: pi.details ? app.t("إخفاء التفاصيل", "Hide details") : app.t("عرض التفاصيل", "Show details")
            onClicked: pi.details = !pi.details
        }
        Rectangle {
            visible: pi.details
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 12
            color: app.surface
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
        Btn {
            visible: app.installState === "failed"
            text: app.t("رجوع للملخص", "Back to the summary")
            onClicked: { app.installState = ""; app.step = 5; }
        }
        Item { Layout.fillHeight: true }
    }

    component PageDone: Item {
        // A ring that draws in, a check that pops, then the words.
        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -40
            spacing: 18
            Rectangle {
                id: ring
                anchors.horizontalCenter: parent.horizontalCenter
                width: 96; height: 96; radius: 48
                color: app.ink
                scale: app.step === 7 ? 1 : 0.4
                opacity: app.step === 7 ? 1 : 0
                Behavior on scale { NumberAnimation { duration: 520; easing.type: Easing.OutBack } }
                Behavior on opacity { NumberAnimation { duration: app.base } }
                Label2 { anchors.centerIn: parent; text: "✓"; size: 46; weight: Font.Bold; color: app.onInk }
            }
            Label2 {
                anchors.horizontalCenter: parent.horizontalCenter
                text: app.t("DeloOS جاهز", "DeloOS is ready"); size: 32; weight: Font.Bold
            }
            Label2 {
                anchors.horizontalCenter: parent.horizontalCenter
                text: app.t("أزِل قرص التثبيت ثم أعد التشغيل. ستكمل إعداد مظهرك وتطبيقاتك عند أول دخول.",
                            "Remove the installation medium and restart. You will finish your look and apps at first login.")
                color: app.ink2; size: 14
            }
            Btn {
                anchors.horizontalCenter: parent.horizontalCenter
                primary: true
                text: app.t("أعد التشغيل الآن", "Restart now")
                onClicked: Quickshell.execDetached(["systemctl", "reboot"])
            }
        }
    }

    // ── Building blocks ─────────────────────────────────────────────────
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
        implicitWidth: bt.implicitWidth + 44
        implicitHeight: 44
        radius: 22
        opacity: enabled ? 1 : 0.32
        color: primary ? app.ink : (bm.containsMouse ? app.surface2 : app.surface)
        border.color: primary ? "transparent" : (bm.containsMouse ? app.ink3 : app.border)
        border.width: 1
        scale: bm.pressed ? 0.97 : (bm.containsMouse && enabled ? 1.02 : 1)
        Behavior on scale { NumberAnimation { duration: app.fast; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: app.fast } }
        Behavior on opacity { NumberAnimation { duration: app.base } }
        Label2 { id: bt; anchors.centerIn: parent; text: b.text; size: 14; weight: Font.DemiBold; color: b.primary ? app.onInk : app.ink }
        MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; enabled: b.enabled; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }

    component Chip: Rectangle {
        id: c
        property string text: ""
        property bool active: false
        signal clicked()
        implicitWidth: ct.implicitWidth + 26
        implicitHeight: 34
        radius: 17
        Behavior on color { ColorAnimation { duration: app.fast } }
        color: active ? app.ink : (cm.containsMouse ? app.surface2 : app.surface)
        border.color: active ? "transparent" : app.border
        border.width: 1
        Label2 { id: ct; anchors.centerIn: parent; text: c.text; color: c.active ? app.onInk : app.ink; weight: Font.Medium }
        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.clicked() }
    }

    component BigChoice: Rectangle {
        id: bc
        property string title: ""
        property string subtitle: ""
        property bool active: false
        signal clicked()
        implicitWidth: 230
        implicitHeight: 92
        radius: 18
        scale: bcm.pressed ? 0.98 : 1
        Behavior on color { ColorAnimation { duration: app.base } }
        Behavior on scale { NumberAnimation { duration: app.fast } }
        color: active ? app.ink : (bcm.containsMouse ? app.surface2 : app.surface)
        border.color: active ? "transparent" : app.border
        border.width: 1
        Column {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 16
            spacing: 4
            Label2 { text: bc.title; size: 15; weight: Font.Bold; color: bc.active ? app.onInk : app.ink; width: parent.width; cut: true }
            Label2 { text: bc.subtitle; size: 11; color: bc.active ? app.onInk : app.ink3; opacity: bc.active ? 0.75 : 1; width: parent.width; wrap: true }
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
        color: active ? app.surface2 : (r2m.containsMouse ? app.surface : "transparent")
        Label2 { anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 12; text: (r2.active ? "✓  " : "") + r2.title }
        MouseArea { id: r2m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: r2.clicked() }
    }

    component DiskRow: Rectangle {
        id: dr
        property var d: ({})
        property bool active: false
        signal clicked()
        implicitHeight: 70
        radius: 16
        Behavior on color { ColorAnimation { duration: app.base } }
        Behavior on border.color { ColorAnimation { duration: app.base } }
        color: active ? app.surface2 : (drm.containsMouse ? app.surface : "transparent")
        border.color: active ? app.ink : app.border
        border.width: 1
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 6
            RowLayout {
                Label2 { text: (dr.d.model || dr.d.path) + "   " + app.gib(dr.d.size || 0); weight: Font.DemiBold }
                Label2 { text: dr.d.path + (dr.d.systems && dr.d.systems.length ? "   ·   " + dr.d.systems.join("، ") : ""); color: app.ink3 }
            }
            // The disk drawn to scale: each partition a segment, free space dashed
            Row {
                Layout.fillWidth: true
                height: 8
                spacing: 2
                Repeater {
                    model: dr.d.partitions || []
                    delegate: Rectangle {
                        required property var modelData
                        width: Math.max(3, (dr.width - 30) * modelData.size / Math.max(1, dr.d.size))
                        radius: 3
                        // Quiet segments: the disk map informs, it does not shout.
                        height: 6
                        color: modelData.os === "windows" ? Qt.alpha(app.ink, 0.45) : (modelData.os === "linux" ? Qt.alpha(app.ink, 0.3) : Qt.alpha(app.ink, 0.16))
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
        implicitHeight: 44
        radius: 12
        color: app.surface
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
            font.pixelSize: 14
            clip: true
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
