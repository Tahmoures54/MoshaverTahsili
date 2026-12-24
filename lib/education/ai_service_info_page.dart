import 'package:flutter/material.dart';

/// Explains the centrally managed AI connection without asking students
/// to create provider accounts or handle API credentials.
class AiServiceInfoPage extends StatelessWidget {
  const AiServiceInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('مشاور هوشمند سیمرغ')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Icon(Icons.cloud_done_outlined, size: 52, color: colors.primary),
            const SizedBox(height: 16),
            Text(
              'اتصال هوش مصنوعی توسط سیمرغ مدیریت می‌شود',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            const Text(
              'برای استفاده از مشاور، نیازی به ساخت حساب در سرویس‌دهنده هوش مصنوعی یا واردکردن API Key نداری. درخواست فقط هنگام انتخاب قابلیت مشاور و از طریق اتصال امن سیمرغ به سرویس‌دهنده بیرونی ارسال می‌شود.',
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
                      title: 'بدون کلید شخصی',
                      detail: 'هیچ کلید ارائه‌دهنده‌ای در برنامه یا گوشی تو قرار نمی‌گیرد.',
                    ),
                    SizedBox(height: 16),
                    _InfoRow(
                      icon: Icons.lock_outline,
                      title: 'ارسال محدود و آگاهانه',
                      detail: 'فقط اطلاعات لازم برای همان درخواست ارسال می‌شود؛ زمینه تحصیلی نیازمند رضایت جداگانه است.',
                    ),
                    SizedBox(height: 16),
                    _InfoRow(
                      icon: Icons.offline_bolt_outlined,
                      title: 'امکانات محلی همیشه در دسترس',
                      detail: 'برنامه‌ریزی، ثبت نمره، آزمون و مرور بدون اتصال هوش مصنوعی نیز کار می‌کنند.',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'پاسخ‌های هوش مصنوعی ممکن است اشتباه باشند. اطلاعات حساس مانند شماره تماس، نشانی و کد شناسایی را در گفتگو وارد نکن.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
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
