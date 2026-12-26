import 'package:flutter/material.dart';

/// Explains the centrally managed AI connection without asking students
/// to create provider accounts or handle API credentials.
class AiServiceInfoPage extends StatelessWidget {
  const AiServiceInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('ابرهوش سیمرغ')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Icon(Icons.cloud_done_outlined, size: 52, color: colors.primary),
            const SizedBox(height: 16),
            Text(
              'راهنمایی آنلاین با ابرهوش سیمرغ',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            const Text(
              'برای دریافت راهنمایی آنلاین، متن پرسش و بخش مرتبط گفت‌وگو از طریق اتصال امن برای پردازش فرستاده می‌شود. نیازی به ساخت حساب یا تنظیمات فنی نداری.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    _InfoRow(
                      icon: Icons.key_off_outlined,
                      title: 'بدون تنظیمات اضافه',
                      detail:
                          'کلید متعلق به ناشر است؛ برای استفاده از مشاور نیازی به دریافت یا واردکردن کلید نداری.',
                    ),
                    SizedBox(height: 16),
                    _InfoRow(
                      icon: Icons.lock_outline,
                      title: 'ارسال فقط هنگام استفاده',
                      detail:
                          'فقط محتوای لازم برای پاسخ به ابرهوش فرستاده می‌شود؛ اطلاعات شناسایی‌کننده را در پیام ننویس.',
                    ),
                    SizedBox(height: 16),
                    _InfoRow(
                      icon: Icons.offline_bolt_outlined,
                      title: 'امکانات محلی همیشه در دسترس',
                      detail:
                          'برنامه‌ریزی، ثبت نمره، آزمون و مرور بدون ابرهوش هم کار می‌کنند.',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'پاسخ‌های ابرهوش ممکن است اشتباه یا ناقص باشند؛ برای تصمیم‌های مهم، آن‌ها را با معلم یا منبع معتبر بررسی کن. شماره تماس، نشانی و اطلاعات شناسایی را در پیام ننویس.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(detail),
            ],
          ),
        ),
      ],
    );
  }
}
