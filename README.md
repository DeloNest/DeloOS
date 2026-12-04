# DeloOS

نظام مبني على Arch Linux بواجهة **DeloWay**: قرص إقلاع يشغّل DeloWay مباشرة، ومثبّت بنفس أسلوبها، ونظام يتحدّث كله بأمر واحد مع لقطة قبل كل تحديث للرجوع.

- `packages/` — حزم DeloOS (`deloway-shell`، `deloway-settings`، `deloway-meta`، `deloway-hw-*`، الأيقونات)
- `build/build-repo.sh` — يبني كل الحزم + حزم AUR اللازمة في مستودع pacman واحد (`[deloos]`)
- `iso/` — ملف تعريف archiso لقرص الإقلاع
- `installer/` — مثبّت DeloOS (واجهة QML + محرك archinstall)
- `docs/PLAN.md` — الخطة الكاملة

DeloWay نفسها مشروع مستقل يعمل على أي توزيعة: <https://github.com/DeloNest/DeloWay>
