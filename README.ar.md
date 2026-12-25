<div dir="rtl">

<p align="left"><a href="README.md">English</a> | <strong>العربية</strong></p>

# DeloOS

توزيعة لينكس مبنية على Arch بواجهة [DeloWay](https://github.com/DeloNest/DeloWay) على Hyprland مع دعم أصيل للغة العربية من أول تشغيل.

[تنزيل آخر نسخة](https://github.com/DeloNest/DeloOS/releases/latest) · [DeloWay](https://github.com/DeloNest/DeloWay)

![سطح المكتب](docs/screenshots/desktop.webp)

## نظرة عامة

- **جاهزية عربية من أول إقلاع:** الخطوط، والاتجاه من اليمين إلى اليسار، ولوحة المفاتيح العربية، والتقويم الهجري مُعدّة مسبقًا دون الحاجة لإعداد يدوي.
- **واجهة DeloWay:** ثلاث كبسولات علوية، شريط تطبيقات، وسمات داكنة وفاتحة وزجاجية.
- **تحديثات آمنة:** إنشاء لقطة btrfs تلقائيًا قبل كل تحديث مع إمكانية الاسترجاع من قائمة الإقلاع (GRUB).
- **مثبّت واضح:** يتيح مسح القرص، أو التثبيت بجانب ويندوز، أو التقسيم اليدوي، مع تشفير اختياري للقرص.
- **أساس Arch:** مستودعات Arch الرسمية وAUR، بالإضافة إلى مستودع `[deloos]` موقّع لحزم النظام.

## لقطات شاشة

| الإعدادات السريعة | نظرة عامة على النوافذ |
|---|---|
| ![الإعدادات السريعة](docs/screenshots/qs.webp) | ![نظرة عامة](docs/screenshots/overview.webp) |
| **الإعدادات** | **المثبّت** |
| ![الإعدادات](docs/screenshots/settings.webp) | ![المثبّت](docs/screenshots/installer.webp) |

## التثبيت

1. نزّل ملف ISO من [صفحة الإصدارات](https://github.com/DeloNest/DeloOS/releases/latest) وتحقّق من بصمة `sha256`.
2. اكتب الملف على ذاكرة USB (باستخدام [Ventoy](https://www.ventoy.net) أو `dd`).
3. أقلع من الذاكرة؛ تفتح بيئة DeloWay مباشرة في وضع التجربة ويظهر المثبّت.
4. اختر «تثبيت DeloOS» واتبع الخطوات.

**المتطلبات:** معالج 64 بت، ذاكرة 4 جيجابايت على الأقل، مساحة تخزين 25 جيجابايت، واتصال بالإنترنت أثناء التثبيت.

> على VMware يُرجى تفعيل خيار **Accelerate 3D graphics** في إعدادات العرض للجهاز الوهمي.

## بنية المستودع

| المجلد | المحتوى |
|---|---|
| `packages/` | حزم النظام: `deloway-shell`، `deloway-settings`، `deloway-meta`، تعريفات الرسوميات، الأيقونات، المثبّت، ومفتاح التوقيع |
| `build/` | سكربتات بناء مستودع `[deloos]` |
| `iso/` | ملف تعريف `archiso` لقرص الإقلاع |
| `installer/` | واجهة المثبّت (QML) والمحرك المبني فوق `archinstall` |
| `tests/` | سكربتات اختبار ملف ISO عبر QEMU |

### البناء محليًا

```bash
build/build-repo.sh          # بناء مستودع الحزم في out/repo
sudo iso/build-iso.sh        # بناء ملف ISO في out/iso
tests/vm.sh live             # تشغيل القرص في جهاز وهمي
```

يقوم البناء الآلي على GitHub Actions ببناء المستودع وملف ISO ونشرهما في صفحة الإصدارات.

## الإبلاغ عن المشكلات

يمكن فتح البلاغات والاقتراحات عبر [Issues](https://github.com/DeloNest/DeloOS/issues). أما المشكلات المتعلقة بواجهة سطح المكتب نفسها (الشريط العلوي، الإعدادات، السمات) فيُرجى الإبلاغ عنها في [مستودع DeloWay](https://github.com/DeloNest/DeloWay/issues).

## الترخيص

مرخّص بموجب [GPL-3.0](LICENSE).

</div>
