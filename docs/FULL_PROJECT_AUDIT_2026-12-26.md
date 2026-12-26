# ممیزی سرتاسری سیمرغ — 2026-12-26

## مبنای بررسی

- Repository: `Tahmoures54/MoshaverTahsili`
- Base SHA: `70d4f706d0fbe7e1ca1b759bc59a152e554b72bf`
- Version: `1.1.3+6`
- Default branch: `main`
- Git tree: 152 entries; بررسی ساختار کامل و فایل‌های اصلی Dart، تست‌ها، workflow، Android manifest/native bridge، storage، AI، billing و مستندات انتشار انجام شد.

## شواهد CI روی SHA مبنا

[GitHub Actions Run #1496](https://github.com/Tahmoures54/MoshaverTahsili/actions/runs/51933553386) نتیجه `success` دارد:

- `validate-and-build`: موفق
- Dart format و `flutter analyze`: موفق
- Unit/widget tests: **۲۵۶ تست موفق**
- Source/Android security checks: موفق
- Android arm64 APK build: موفق
- APK signature، certificate pin و production certificate policy: موفق
- `android-smoke`: موفق؛ نصب و اجرای برنامه در emulator
- `publish`: skip طبیعی برای push عادی؛ انتشار بازار انجام نشده است.

Artifact فعلی: `android-1.1.3-51933553386-1`  
APK size: 19,028,825 bytes  
APK SHA-256: `09cdfdac7eb1419a01d879e6521b2c92423d22ece257f197f992e86d905dfad2`  
Certificate SHA-256: `D50BDF456D0640F5676EDD771B7406E40E066FF4EDF413589F677128D6FC851F`

## یافته‌های تأییدشده

### 1. مهم — Secret هرموز به کد Pull Request داده می‌شد

در workflow قبلی، `AI_API_KEY` بدون شرط رویداد به دو مرحله داده می‌شد: بررسی پیکربندی و ساخت APK. این مراحل، اسکریپت‌های checkout‌شده از شاخه PR را اجرا می‌کنند. بنابراین PR داخلیِ دارای کد مخرب می‌توانست تلاش کند secret را از طریق لاگ، artifact یا تغییر اسکریپت build خارج کند.

**اصلاح این شاخه:** تزریق `AI_API_KEY` فقط برای push روی `main` یا tag انتشار و اجرای دستی روی `main` مجاز می‌شود. در PR مقدار خالی خواهد بود. مقدار secret در مرحله redaction نیز پوشش داده می‌شود. این تغییر باید با CI همین شاخه تأیید شود.

### 2. بالا — کلید Hormouz در APK نهایی قابل استخراج است

این رفتار فعلی و عمدی است: `AI_API_KEY` از Secret زمان build به Dart define تبدیل و داخل APK قرار می‌گیرد. این معماری، کلید را از Git دور نگه می‌دارد، اما در برابر دریافت‌کننده APK محرمانه نمی‌کند.

**کنترل‌های لازم:** quota و سقف هزینه در Hormouz، هشدار مصرف، پایش، محدودسازی کلید در صورت امکان، و فرایند revoke/rotate. حذف کلید از APK نیازمند gateway امن سمت سرور یا تغییر آگاهانه معماری است؛ در این ممیزی بدون اجازه معماری را تغییر نمی‌دهیم.

### 3. متوسط — نام اسکن امنیتی APK بیش از دامنه واقعی آن ادعا می‌کرد

اسکریپت `check_apk_ai_secrets.py` markerهای قدیمی و canaryهای مشخص را بررسی می‌کند؛ کلید فعلی Hormouz را به‌عنوان مقدار مورد انتظار اسکن نمی‌کند. بنابراین موفقیت آن به معنی «نبود هرگونه AI key در APK» نیست.

**اصلاح این شاخه:** نام مرحله workflow به «اسکن markerهای قدیمی AI» محدود می‌شود و این محدودیت در مستندات انتشار تصریح می‌شود.

### 4. متوسط — مستندات انتشار با معماری فعال ناسازگار بودند

README و اسناد آمادگی انتشار، BYOK Gemini یا gateway بدون secret را به‌عنوان مسیر فعال معرفی می‌کردند، درحالی‌که `AdvisorPage` از Hormouz مستقیم و کلید ناشر build-time استفاده می‌کند.

**اصلاح این شاخه:** README، چک‌لیست و readiness با رفتار واقعی main هماهنگ می‌شوند؛ اسناد BYOK و gateway به‌عنوان طراحی غیرفعال/آینده علامت‌گذاری می‌شوند.

### 5. متوسط — آزمون رضایت حریم خصوصی یک tap خارج از صفحه داشت

در Run #1496، تست `Persian welcome requires privacy acknowledgement before profile` یک هشدار hit-test داشت: دکمه «بزن بریم» خارج از محدوده صفحه emulator تست قرار گرفته بود. در نتیجه tap اول واقعاً اجرا نمی‌شد و تست، حالت قبل از رضایت را به‌طور معتبر اثبات نمی‌کرد.

**اصلاح این شاخه:** تست با اسکرول واقعی تا دکمه، بررسی disabled بودن پیش از رضایت و enabled شدن پس از رضایت بازنویسی می‌شود.

### 6. پیگیری محصولی — پیشرفت راهنمای مطالعه در backup/clear نیست

صفحه `StudyTipsPage` سه مقدار پیشرفت را در SharedPreferences جدا از `EducationStore` ذخیره می‌کند: روش انتخاب‌شده، تمرین‌های تکمیل‌شده و بازخورد. این مقادیر در workspace backup/export نیستند و `EducationStore.clear()` نیز آن‌ها را حذف نمی‌کند.

این مورد در کد تأیید شد؛ در این تغییر برای جلوگیری از مهاجرت شتاب‌زده داده، دست نخورده باقی می‌ماند. باید در گام جداگانه تصمیم بگیریم که این پیشرفت وارد workspace و backup شود یا در متن حذف داده به‌عنوان preference مستقل معرفی شود.

## مرور بخش‌های اصلی

- **Storage:** داده‌های workspace با AES-GCM و Android Keystore رمز می‌شوند؛ شناسه storage key به‌عنوان AAD استفاده می‌شود. خطای decrypt باعث reset خاموش داده نمی‌شود.
- **Backup:** wallet و purchase tokens عمداً از workspace backup جدا هستند؛ فایل backup JSON رمزنگاری نشده و هشدار UI دارد.
- **AI:** محدودیت اندازه ورودی/خروجی، timeout، cancellation، bounded history، رزرو و بازپرداخت اعتبار، و پاسخ‌های خطای ثابت وجود دارد. سیاست self-harm قاعده‌محور است و تشخیص بالینی نیست.
- **Learning:** SM-2، برنامه‌ریز ظرفیت‌محور، تحلیل نمرات معتبر و آزمون آفلاین تست واحد دارند؛ این شاخص‌ها نباید به‌عنوان سنجش علمی قطعی mastery معرفی شوند.
- **Billing:** افزونه کافه‌بازار با کلید RSA و `SecurityCheck.Enable` متصل می‌شود؛ دفتر اعتبار همچنان محلی است و مرجع مالی سروری/ضدتقلب قطعی وجود ندارد. خرید واقعی هنوز باید روی دستگاه بازار آزموده شود.
- **Android:** manifest، cleartext policy، backup settings، native Keystore bridge و SAF backup flow بررسی شدند.
- **Dependencies/CI:** dependencyها قفل‌اند؛ workflow actionها با SHA pin شده‌اند؛ build، test و emulator smoke در Run #1496 موفق بودند.

## مواردی که این ممیزی اثبات نمی‌کند

- تست فیزیکی روی گوشی و نسخه‌های مختلف Android
- خرید واقعی/لغو/بازیابی در اپ کافه‌بازار
- سیاست نگهداری، محل پردازش و حذف داده در Hormouz
- تست نفوذ مستقل یا بازبینی دستی کامل باینری
- صحت آموزشی بانک سؤال و کالیبراسیون روان‌سنجی

## جمع‌بندی

در SHA مبنا، CI و emulator smoke سبز هستند؛ یک نقص واقعی در مرزبندی Secretهای PR و دو مشکل در کیفیت تست/مستندات شناسایی شد. اصلاحات امنیتی و تستی این شاخه باید پیش از ادغام با CI تازه تأیید شوند. این نتیجه به معنی تأیید انتشار عمومی نیست.
