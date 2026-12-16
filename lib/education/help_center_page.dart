import 'package:flutter/material.dart';

import 'study_pages.dart';
import 'ui.dart';

/// Offline, in-app orientation for students and families.
///
/// Navigation is injected so the guide stays independent from the dashboard.
class HelpCenterPage extends StatelessWidget {
  const HelpCenterPage({super.key, this.onOpenFeature, this.onOpenStudyTips});

  final ValueChanged<int>? onOpenFeature;
  final VoidCallback? onOpenStudyTips;

  void _openFeature(BuildContext context, int tab) {
    final callback = onOpenFeature;
    if (callback == null) return;

    final navigator = Navigator.of(context);
    if (!navigator.canPop()) {
      callback(tab);
      return;
    }

    navigator.pop();
    WidgetsBinding.instance.addPostFrameCallback((_) => callback(tab));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('راهنمای استفاده از سیمرغ')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Card(
            color: const Color(0xFFEAF6F4),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.auto_awesome, color: teal, size: 28),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'از کجا شروع کنم؟',
                          style: TextStyle(
                            color: navy,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'سیمرغ ابزارهایی برای برنامه‌ریزی، تمرین، مرور و شناخت '
                    'بهتر مسیر یادگیری در اختیارت می‌گذارد. لازم نیست همه '
                    'بخش‌ها را یک‌باره یاد بگیری؛ از یک قدم کوچک شروع کن.',
                    style: TextStyle(color: navy, height: 1.85),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'پیشنهاد شروع: یک کار درسی در برنامه ثبت کن، '
                    'بعد از مطالعه چند فلش‌کارت بساز و در پایان '
                    'نتیجه آزمون‌هایت را ثبت کن.',
                    style: TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w700,
                      height: 1.8,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const _GuideSectionTitle(
            title: 'امکانات اصلی',
            subtitle: 'هر بخش برای یک قدم از مسیر یادگیری توست.',
          ),
          _GuideFeatureCard(
            icon: Icons.auto_awesome,
            title: 'مشاور هوشمند',
            description:
                'سؤال درسی‌ات را مطرح کن، یک مفهوم را ساده‌تر بخواه '
                'یا برای روش مطالعه راهنمایی بگیر. پاسخ هوش مصنوعی '
                'ممکن است اشتباه باشد؛ نکات مهم را با کتاب و معلمت بررسی کن.',
            actionLabel: 'رفتن به مشاور',
            onTap: onOpenFeature == null
                ? null
                : () => _openFeature(context, 4),
          ),
          _GuideFeatureCard(
            icon: Icons.calendar_month_outlined,
            title: 'برنامه مطالعه',
            description:
                'کارهای درسی، موضوع و زمان تقریبی هر کار را ثبت کن. '
                'برنامه به تو کمک می‌کند قدم بعدی را روشن کنی و کارهای '
                'انجام‌شده را پیگیری کنی؛ زمان ثبت‌شده، اندازه‌گیری خودکار '
                'مطالعه واقعی نیست.',
            actionLabel: 'رفتن به برنامه',
            onTap: onOpenFeature == null
                ? null
                : () => _openFeature(context, 1),
          ),
          _GuideFeatureCard(
            icon: Icons.assessment_outlined,
            title: 'آزمون‌ها و کارنامه',
            description:
                'نتیجه آزمون‌هایت را همراه با درس و تاریخ ثبت کن تا '
                'بتوانی روند نتیجه‌ها را مرور کنی و برای تمرین بعدی '
                'تصمیم آگاهانه‌تری بگیری.',
            actionLabel: 'ثبت یا بررسی نمره‌ها',
            onTap: onOpenFeature == null
                ? null
                : () => _openFeature(context, 2),
          ),
          _GuideFeatureCard(
            icon: Icons.style_outlined,
            title: 'فلش‌کارت و مرور',
            description:
                'برای یک مبحث، پرسش و پاسخ کوتاه بساز. ابتدا سؤال را '
                'بخوان و جواب را از حافظه بگو؛ سپس پاسخ را ببین و میزان '
                'یادآوری‌ات را ثبت کن. کارت‌های دشوار زودتر برای مرور '
                'پیشنهاد می‌شوند.',
            actionLabel: 'رفتن به فلش‌کارت‌ها',
            onTap: onOpenFeature == null
                ? null
                : () => _openFeature(context, 3),
          ),
          _GuideFeatureCard(
            icon: Icons.menu_book_outlined,
            title: 'روش‌های مؤثر مطالعه',
            description:
                'با روش‌هایی مانند یادآوری فعال، مرور فاصله‌دار، '
                'خلاصه‌نویسی مفهومی و تحلیل اشتباه‌ها آشنا شو. '
                'یک روش متناسب با درس و شرایطت انتخاب کن.',
            actionLabel: 'دیدن روش‌های مطالعه',
            onTap:
                onOpenStudyTips ??
                () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const StudyTipsPage(),
                  ),
                ),
          ),
          const SizedBox(height: 8),
          const _GuideSectionTitle(
            title: 'نشان پر سیمرغ چیست؟',
            subtitle: 'معنای نماد برنامه',
          ),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SimorghFeatherMark(size: 42),
                  SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'پر سیمرغ بخشی از هویت بصری و نماد همراهی سیمرغ '
                      'در مسیر یادگیری است. این نشان به‌تنهایی ابزار '
                      'جداگانه، امتیاز یا شاخص سنجش پیشرفت نیست؛ '
                      'قابلیت‌های آموزشی را از بخش‌های معرفی‌شده در '
                      'همین راهنما دنبال کن.',
                      style: TextStyle(height: 1.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const _GuideSectionTitle(
            title: 'چند نکته مهم',
            subtitle: 'برای استفاده بهتر و مطمئن‌تر',
          ),
          const _GuideNote(
            icon: Icons.phone_android_outlined,
            text:
                'پروفایل، برنامه‌ها، نمره‌ها و فلش‌کارت‌ها روی همین دستگاه '
                'نگهداری می‌شوند. پیش از پاک‌کردن داده‌های برنامه یا حذف '
                'آن، بخش پشتیبان‌گیری را بررسی کن.',
          ),
          const _GuideNote(
            icon: Icons.privacy_tip_outlined,
            text:
                'برای دریافت پاسخ آنلاین، متن پیام و بخشی از گفت‌وگو '
                'به سرویس هوش مصنوعی ارسال می‌شود. نام، شماره تماس، '
                'نشانی و اطلاعات حساس را در پیام‌ها ننویس.',
          ),
          const _GuideNote(
            icon: Icons.school_outlined,
            text:
                'سیمرغ همراه یادگیری توست؛ پیشنهادهایش جایگزین معلم، '
                'مشاور مدرسه، کتاب درسی یا منابع رسمی نیست.',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('متوجه شدم'),
          ),
        ],
      ),
    );
  }
}

class _GuideSectionTitle extends StatelessWidget {
  const _GuideSectionTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: navy,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.6,
          ),
        ),
      ],
    ),
  );
}

class _GuideFeatureCard extends StatelessWidget {
  const _GuideFeatureCard({
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: teal, size: 25),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: navy,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(description, style: const TextStyle(height: 1.8)),
          if (onTap != null && actionLabel != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: Text(actionLabel!),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _GuideNote extends StatelessWidget {
  const _GuideNote({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: NoticeCard(text: text, icon: icon),
  );
}
