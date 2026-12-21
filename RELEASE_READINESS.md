# وضعیت آمادگی انتشار سیمرغ

**تاریخ بازبینی:** 2026-12-21  
**مخزن:** `Tahmoures54/MoshaverTahsili`  
**HEAD مبنای main:** `95d6538b8e07fbbb461f85e50a586f1847868bbc`  
**شاخه بهسازی:** `audit/release-readiness-20261219`  
**نسخه:** `1.1.2+5`  
**PR باز مستقل:** #67، پشتیبانی provider رسمی OpenAI

> این سند شواهد را از ادعاهای محصول جدا می‌کند. ساخت موفق و `PRODUCTION_READY` در CI به معنی تأیید کامل عرضه عمومی نیست.

## حکم

**برای انتشار عمومی تأیید نشده است.**

علت اصلی: job شبیه‌ساز Android در run آخر `skipped` شده و هیچ step اجرا نکرده است؛ آزمون روی گوشی واقعی، پرداخت واقعی کافه‌بازار و تطبیق نهایی گواهی APK نیز از اینجا قابل اثبات نیستند.

## 1. شواهد موجود

| بررسی | نتیجه مشاهده‌شده |
|---|---|
| main / Run 50530066478 (2026-12-19) | نتیجه کلی success |
| validate-and-build | success |
| format / analyze / Flutter tests | success |
| Android APK build | success |
| APK signature policy | success |
| گزارش تست | 225 آزمون طبق خلاصه workflow موفق |
| artifact | `android-1.1.2-50530066478-1`؛ 19,092,519 بایت |
| مهلت نگهداری artifact | 2027-01-02 |
| android-smoke | skipped؛ صفر step |
| publish | skipped؛ در workflow_dispatch ورودی publish_candidate فعال نبود |
| آزمون گوشی/بازار واقعی | مدرک مشاهده نشد |

artifact در حال حاضر در فهرست GitHub وجود دارد. دانلود، hash فایل و تطبیق certificate آن باید از سوی مالک انجام شود؛ صرف وجود فایل در artifact list این بررسی را انجام‌شده نمی‌کند.

## 2. تشخیص job شبیه‌ساز

در `.github/workflows/build-apk.yml` job `android-smoke` تعریف شده است و runner، setup، وابستگی‌ها و اجرای emulator در آن وجود دارد. با وجود موفقیت `validate-and-build`، API اجرای GitHub job را `skipped` و بدون step نشان می‌دهد. شواهد فعلی علت قطعی این رفتار را روشن نمی‌کند؛ بنابراین نباید آن را به نبود runner یا شکست تست نسبت داد.

در شاخه بهسازی، شرط صریح زیر به job اضافه شده تا شرط اجرا وابسته به موفقیت job ساخت باشد و status check ضمنیِ موفقیتِ همه ancestorها آن را به‌طور ناخواسته حذف نکند:

```yaml
if: ${{ !cancelled() && needs.validate-and-build.result == 'success' }}
```

این اصلاح هنوز نیازمند اجرای تازه CI و مشاهده نتیجه واقعی است. اگر همچنان skipped شد، جزئیات workflow/job و تنظیمات Actions باید در GitHub بررسی شوند؛ تا آن زمان smoke را موفق فرض نکنید.

## 3. artifact و گواهی

- Artifact: `android-1.1.2-50530066478-1`
- Artifact ID: `17327040883`
- اندازه ZIP: `19092519` بایت؛ اندازه APK: `19077374` بایت
- SHA-256 مستقل APK با مقدار `SHA256SUMS` داخل ZIP برابر است: `21bfb20667d69b48fefbf3bba16ece31a7b8e488418dbe3c1939f0f71c5b1981`.
- گزارش `signature.txt`، verification و pin check را PASSED ثبت می‌کند؛ fingerprint گزارش‌شده: `D50BDF456D0640F5676EDD771B7406E40E066FF4EDF413589F677128D6FC851F`.
- مالک باید fingerprint را با گواهی نسخه منتشرشده در Bazaar تطبیق دهد.
- CI در گزارش خود policy گواهی انتشار را pass کرده؛ این جایگزین تطبیق مستقل مالک با گواهی نسخه موجود بازار نیست.

## 4. دروازه‌های باز

1. CI جدید روی شاخه بهسازی؛ job شبیه‌ساز باید واقعاً شروع و موفق شود.
2. دریافت artifact و تأیید `SHA256SUMS` و `signature.txt`.
3. نصب تازه و ارتقای نسخه قبلی روی گوشی واقعی.
4. خرید موفق، لغو، pending، token تکراری، consume و restore با کافه‌بازار واقعی.
5. تأیید package، RSA public key و SKUهای `credit_10`، `credit_35`، `credit_90`/قیمت‌ها در پنل بازار.
6. تست AI آنلاین، قطع شبکه، timeout، پاسخ نامعتبر و کلید نامعتبر؛ تأیید سقف هزینه provider.
7. تأیید مالک برای سیاست حریم خصوصی، بانک سؤال، صفحه بازار و مسیر پشتیبانی.

## 5. ریسک‌های پذیرفته‌نشده به‌عنوان «رفع‌شده»

- کلید AI در APK قابل استخراج است.
- کیف اعتبار local-only است و backend authoritative برای تأیید مالی/همگام‌سازی وجود ندارد.
- backup JSON رمزنگاری نشده است.
- سیاست بحران محلی محدود و غیرتشخیصی است.
- پاسخ AI جایگزین معلم، مشاور مدرسه یا خدمات تخصصی نیست.

## 6. PR #67

PR #67 فقط پشتیبانی endpoint رسمی OpenAI را اضافه می‌کند، پیش‌فرض AvalAI/DeepSeek را حفظ می‌کند و برای endpoint رسمی OpenAI در نبود override مدل، `gpt-4o-mini` را انتخاب می‌کند. تست واحد انتخاب provider/model نیز اضافه شده است. CI موجود آن در 2026-12-16 برای validate/build موفق، ولی smoke skipped بوده است. این PR مستقل از تغییر workflow و اسناد این شاخه است؛ پیش از ادغام، CI تازه و diff نهایی آن جداگانه بررسی شود.

## تصمیم

tag، merge به main و انتشار در Bazaar در این شاخه انجام نمی‌شود. پس از CI تازه و بسته‌شدن دروازه‌های دستگاه/پرداخت/گواهی، تصمیم انتشار با تأیید مالک گرفته شود.
