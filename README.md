<div align="center">

# DeloOS

**توزيعة لينكس عربية مبنية على Arch، بواجهة DeloWay**

[تنزيل آخر نسخة](https://github.com/DeloNest/DeloOS/releases/latest) · [DeloWay](https://github.com/DeloNest/DeloWay) · [English](#english)

![سطح المكتب](docs/screenshots/desktop.webp)

</div>

## لماذا DeloOS؟

- **عربي من أول إقلاع:** الخطوط، والاتجاه من اليمين لليسار، ولوحة المفاتيح العربية، والتقويم الهجري جاهزة بدون إعداد.
- **واجهة نظيفة:** DeloWay بثلاث كبسولات علوية وشريط تطبيقات، وسمات داكنة وفاتحة وزجاجية.
- **تحديثات آمنة:** لقطة btrfs تلقائية قبل كل تحديث، ويمكنك الرجوع لها من قائمة الإقلاع.
- **مثبّت بسيط:** يمسح القرص، أو يثبّت بجانب ويندوز، أو بتقسيم يدوي، مع تشفير اختياري.
- **Arch تحت الغطاء:** مستودعات Arch الرسمية وAUR، ومستودع `[deloos]` موقّع لحزم النظام.

## لقطات

| الإعدادات السريعة | نظرة عامة على النوافذ |
|---|---|
| ![الإعدادات السريعة](docs/screenshots/qs.webp) | ![نظرة عامة](docs/screenshots/overview.webp) |
| **الإعدادات** | **المثبّت** |
| ![الإعدادات](docs/screenshots/settings.webp) | ![المثبّت](docs/screenshots/installer.webp) |

## التثبيت

1. نزّل ملف ISO من [صفحة الإصدارات](https://github.com/DeloNest/DeloOS/releases/latest) وتحقّق من `sha256`.
2. اكتبه على فلاشة (مثلًا بـ [Ventoy](https://www.ventoy.net) أو `dd`).
3. أقلع منها: تفتح DeloWay مباشرة في وضع التجربة، ويظهر المثبّت.
4. اختر «تثبيت DeloOS» واتبع الخطوات.

**المتطلبات:** معالج 64 بت، ذاكرة 4 جيجا على الأقل، قرص 25 جيجا، واتصال إنترنت أثناء التثبيت.

> على VMware فعّل خيار **Accelerate 3D graphics** في إعدادات الجهاز الوهمي.

## بنية المستودع

| المجلد | المحتوى |
|---|---|
| `packages/` | حزم النظام: `deloway-shell`، `deloway-settings`، `deloway-meta`، تعريفات الرسوميات، الأيقونات، المثبّت، مفتاح التوقيع |
| `build/` | بناء مستودع `[deloos]` (الحزم + ما يلزم من AUR) |
| `iso/` | ملف تعريف archiso لقرص الإقلاع |
| `installer/` | المثبّت: واجهة QML ومحرك فوق archinstall |
| `tests/` | تشغيل ISO في QEMU للاختبار |

### البناء محليًا

```bash
build/build-repo.sh          # يبني مستودع الحزم في out/repo
sudo iso/build-iso.sh        # يبني ملف ISO في out/iso
tests/vm.sh live             # يشغّله في جهاز وهمي
```

البناء الآلي على GitHub Actions يبني المستودع وملف ISO وينشرهما في صفحة الإصدارات.

## المساهمة

البلاغات والاقتراحات مرحّب بها في [Issues](https://github.com/DeloNest/DeloOS/issues). ولو المشكلة في الواجهة نفسها (الكبسولات، الإعدادات، السمات) فمكانها [مستودع DeloWay](https://github.com/DeloNest/DeloWay/issues).

## الترخيص

[GPL-3.0](LICENSE)

---

<a id="english"></a>

## English

**DeloOS** is an Arabic-first Linux distribution based on Arch Linux, shipping the [DeloWay](https://github.com/DeloNest/DeloWay) desktop on Hyprland.

- Arabic fonts, RTL, keyboard and Hijri calendar ready from the first boot
- Automatic btrfs snapshots before every update, bootable from GRUB
- Simple installer: erase disk, install alongside Windows, or manual partitioning, with optional encryption
- Official Arch repositories and AUR, plus a signed `[deloos]` repository

Download the latest ISO from [Releases](https://github.com/DeloNest/DeloOS/releases/latest). Requirements: 64-bit CPU, 4 GB RAM, 25 GB disk, internet during installation. Licensed under GPL-3.0.
