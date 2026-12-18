# فيرموير VIMO 1.8.1 — إصلاح Wi-Fi ودعم لوحة الأهل

الـsketch النشط هو `VIMO_ESP32C3/VIMO_ESP32C3.ino`. المجلدات الأخرى من المصدر المرفوع تاريخية ولا يبنيها `BUILD_OTA_RELEASE.cmd`.

الأساس: `firmware (3).zip` الداخلي 1.6.0، مع نقل KIDS P1 المعتمد بشكل محدد، وإصلاح تسلسل إرسال ACK قبل تبديل Wi-Fi. اقرأ `docs/kids/MERGE_1_8_1_AR.md` لمعرفة ما نُقل وما حُفظ مطابقًا.

## أدوات البناء المحددة

- ESP32 Arduino core: 2.0.17.
- ArduinoJson: 7.4.3.
- Adafruit BusIO: 1.17.4.
- Adafruit GFX: 1.12.6.
- Adafruit SSD1306: 2.5.17.
- الهدف: ESP32-C3، فلاش 4MB، `min_spiffs`، `EraseFlash=none`.

## إنشاء OTA بمفتاحك الحالي

```bat
BUILD_OTA_RELEASE.cmd --signing-key "C:\path\to\your\ota_release_private.pem"
```

الملف الناتج: `releases/VIMO-1.8.1-ESP32C3.vimo`.

لا يحتوي هذا التسليم المفتاح الخاص، ولا يوجد ملف تحديث موقّع جاهز للتثبيت. لم يُغيّر `OtaSigningKey.h` المرفوع؛ أداة الإصدار تجهزه من مفتاحك الحالي عند البناء. لا تُنشئ مفتاحًا بديلًا لروبوت ثبت عليه مفتاح سابق.

قبل OTA يجب الخروج من KIDS برمز الأهل. لا تمسح NVS أو الفلاش الكامل، ولا تستعمل ملفات partitions/bootloader/BIN الخام في زر التحديث اليدوي.

واجهة الأهل المحلية تبقى متاحة عبر `/kids`، بالإضافة إلى شاشة Flutter الجديدة. عقد HTTP المفصل: `docs/kids/KIDS_API_AR.md`. التخزين وقفل الأهل: `docs/kids/SECURITY_AND_STORAGE_AR.md`.

الوثائق وMANIFEST التي تحمل 1.5/1.6 داخل المصدر تخص النسخ التاريخية؛ المرجع لهذا التسليم هو هذا الملف و`VALIDATION_AR.md` و`validation/` الجديدة. نتائج التجميع والاختبارات لا تعني أن تجربة الراديو أو OTA على عتاد فعلي أجريت هنا.
