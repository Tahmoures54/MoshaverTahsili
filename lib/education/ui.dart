import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ai_advisor_service.dart';
import 'bazaar_billing_service.dart';
import 'education_store.dart';

const navy = Color(0xFF142D4E);
const blue = Color(0xFF236B9A);
/// Accessible deep teal for primary actions and text on white surfaces.
const primaryTeal = Color(0xFF087F79);
/// Brighter brand teal for accents, selected states, and visual highlights.
const simorghAccentTeal = Color(0xFF079E98);
const teal = Color(0xFF20B8AE);
const pale = Color(0xFFF5F8FC);
const simorghGold = Color(0xFFF2BE58);

const _persianDigits = '۰۱۲۳۴۵۶۷۸۹';
const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';

/// Converts ASCII and Arabic-Indic digits to Persian digits for display.
String faNumber(Object? value) {
  var text = value?.toString() ?? '';

  for (var i = 0; i < 10; i++) {
    text = text
        .replaceAll(i.toString(), _persianDigits[i])
        .replaceAll(_arabicDigits[i], _persianDigits[i]);
  }

  return text;
}

/// Normalizes Persian/Arabic digits and common numeric separators.
///
/// Examples:
/// ۱۲٫۵   -> 12.5
/// ۱٬۲۵۰  -> 1250
/// 1,250  -> 1250
/// ۱۲،۵   -> 12.5
///
/// Ambiguous comma-separated values such as "1,250" are treated as grouped
/// integers. Use a dot or Arabic decimal separator for an explicit decimal.
String digitsToEnglish(String value) {
  var result = value.trim();

  for (var i = 0; i < 10; i++) {
    result = result
        .replaceAll(_persianDigits[i], i.toString())
        .replaceAll(_arabicDigits[i], i.toString());
  }

  result = result
      .replaceAll('٫', '.')
      .replaceAll('٬', '')
      .replaceAll('،', ',')
      .replaceAll('−', '-')
      .replaceAll(RegExp(r'[\s\u00A0\u202F\u200E\u200F\u061C]'), '');

  // Supports grouped integers and grouped numbers with a decimal part.
  final grouped = RegExp(r'^[-+]?\d{1,3}(,\d{3})+(\.\d+)?$');

  if (grouped.hasMatch(result)) {
    return result.replaceAll(',', '');
  }

  // One comma without a dot may be a decimal separator.
  // Leave malformed input unchanged so numeric parsers can reject it.
  if (!result.contains('.') && ','.allMatches(result).length == 1) {
    return result.replaceAll(',', '.');
  }

  return result;
}

/// Keeps known, user-safe application errors and hides unexpected internals.
String friendlyError(Object error) {
  if (error is AiException ||
      error is LocalDataException ||
      error is BillingException) {
    final message = error.toString().trim();

    if (message.isNotEmpty) {
      return message;
    }
  }

  return 'این عملیات کامل نشد. فضای خالی گوشی و اتصال اینترنت '
      'را بررسی کن و دوباره تلاش کن.';
}

void showMessage(BuildContext context, String message) {
  if (!context.mounted) return;

  final text = message.trim();
  if (text.isEmpty) return;

  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text, maxLines: 4, overflow: TextOverflow.ellipsis),
        behavior: SnackBarBehavior.floating,
        showCloseIcon: true,
      ),
    );
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: navy,
    primary: primaryTeal,
    onPrimary: Colors.white,
    secondary: simorghAccentTeal,
    onSecondary: navy,
    tertiary: simorghGold,
    surface: const Color(0xFFFCFDFE),
    brightness: Brightness.light,
  );

  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Vazirmatn',
    colorScheme: scheme,
    scaffoldBackgroundColor: pale,
    visualDensity: VisualDensity.standard,
  );

  // Derive customized styles from the already font-applied theme.
  // Using base styles from before apply() would discard the custom font.
  final fontTheme = base.textTheme.apply(
    fontFamily: 'Vazirmatn',
    bodyColor: navy,
    displayColor: navy,
  );

  final textTheme = fontTheme.copyWith(
    headlineSmall: fontTheme.headlineSmall?.copyWith(
      fontSize: 26,
      fontWeight: FontWeight.w800,
      height: 1.45,
    ),
    titleLarge: fontTheme.titleLarge?.copyWith(
      fontSize: 22,
      fontWeight: FontWeight.w800,
      height: 1.45,
    ),
    titleMedium: fontTheme.titleMedium?.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      height: 1.5,
    ),
    bodyLarge: fontTheme.bodyLarge?.copyWith(fontSize: 17, height: 1.8),
    bodyMedium: fontTheme.bodyMedium?.copyWith(fontSize: 16, height: 1.75),
    bodySmall: fontTheme.bodySmall?.copyWith(fontSize: 15, height: 1.7),
    labelLarge: fontTheme.labelLarge?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w700,
    ),
    labelMedium: fontTheme.labelMedium?.copyWith(fontSize: 14),
    labelSmall: fontTheme.labelSmall?.copyWith(fontSize: 13),
  );

  return base.copyWith(
    textTheme: textTheme,
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Vazirmatn'),
    appBarTheme: const AppBarTheme(
      backgroundColor: pale,
      foregroundColor: navy,
      centerTitle: true,
      elevation: 0,
      scrolledUnderElevation: 1,
      titleTextStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        color: navy,
        fontSize: 19,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE3EAF2)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 17,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFD8E2ED)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFD8E2ED)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: primaryTeal, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFB3261E)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFB3261E), width: 1.7),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      elevation: 0,
      indicatorColor: simorghAccentTeal.withValues(alpha: .18),
      labelTextStyle: WidgetStatePropertyAll<TextStyle?>(
        textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primaryTeal,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: navy,
        minimumSize: const Size(48, 54),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontWeight: FontWeight.w700,
        ),
        side: const BorderSide(color: Color(0xFFD5E0EA)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: navy,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: navy,
      contentTextStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        color: Colors.white,
        height: 1.6,
      ),
      closeIconColor: Colors.white,
      behavior: SnackBarBehavior.floating,
      showCloseIcon: true,
    ),
    dividerTheme: const DividerThemeData(
      color: Color(0xFFE5EBF1),
      thickness: 1,
      space: 1,
    ),
    chipTheme: base.chipTheme.copyWith(
      labelStyle: textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: primaryTeal,
      linearTrackColor: Color(0xFFE5EEF3),
    ),
  );
}

/// Shared brand components. Keep the mascot expressive while learning content
/// remains the visual priority on small screens.
class SimorghHomeHero extends StatelessWidget {
  const SimorghHomeHero({
    super.key,
    required this.nickname,
    required this.gradeLine,
    required this.onChat,
  });

  final String nickname;
  final String gradeLine;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final name = nickname.trim();
    final grade = gradeLine.trim();

    final greeting = name.isEmpty ? 'درود بر جوینده دانایی!' : 'درود، $name!';

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

        final stacked = constraints.maxWidth < 280 || textScale > 1.5;

        final markSize = compact ? 62.0 : 76.0;

        final introduction = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              greeting,
              style: TextStyle(
                color: const Color(0xFFFFE8B2),
                fontSize: compact ? 17 : 20,
                fontWeight: FontWeight.w900,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'همراه دانای راه آینده',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                height: 1.6,
              ),
            ),
            if (grade.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                grade,
                style: const TextStyle(
                  color: Color(0xFFD9E7F2),
                  fontSize: 13,
                  height: 1.7,
                ),
              ),
            ],
          ],
        );

        return Container(
          width: double.infinity,
          padding: EdgeInsets.all(compact ? 14 : 18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                Color(0xFF1D4770),
                Color(0xFF142D4E),
                Color(0xFF10233F),
              ],
            ),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: simorghGold.withValues(alpha: .42)),
            boxShadow: [
              BoxShadow(
                color: navy.withValues(alpha: .12),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stacked)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SimorghMark(size: markSize, compact: true),
                    const SizedBox(height: 12),
                    introduction,
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SimorghMark(size: markSize, compact: true),
                    SizedBox(width: compact ? 10 : 14),
                    Expanded(child: introduction),
                  ],
                ),
              const SizedBox(height: 14),
              const Text(
                'من مسیر را روشن‌تر می‌کنم؛ پرواز را خودت '
                'انجام می‌دهی. امروز با یک قدم کوچک شروع کنیم.',
                style: TextStyle(
                  color: Colors.white,
                  height: 1.8,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  onPressed: onChat,
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: const Text('گفت‌وگو با سیمرغ'),
                  style: FilledButton.styleFrom(
                    backgroundColor: simorghGold,
                    foregroundColor: navy,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class SimorghSectionTitle extends StatelessWidget {
  const SimorghSectionTitle({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final description = subtitle?.trim() ?? '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 22,
                decoration: BoxDecoration(
                  color: teal,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 13),
              child: Text(
                description,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: const Color(0xFF617387),
                  height: 1.6,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.text,
    this.icon = Icons.info_outline,
    this.warning = false,
  });

  final String text;
  final IconData icon;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final background = warning
        ? const Color(0xFFFFF5E5)
        : const Color(0xFFEAF6F4);

    final foreground = warning ? const Color(0xFF8A4B12) : navy;

    return Card(
      color: background,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(
                warning && icon == Icons.info_outline
                    ? Icons.warning_amber_rounded
                    : icon,
                size: 21,
                color: warning ? const Color(0xFFB65D19) : teal,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: foreground,
                  height: 1.8,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SimorghFeatherMark extends StatelessWidget {
  const SimorghFeatherMark({super.key, this.size = 28})
    : assert(size > 0 && size < double.infinity);

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'پر سیمرغ',
    child: ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size * 1.15,
        child: CustomPaint(painter: _SimorghFeatherPainter()),
      ),
    ),
  );
}

class _SimorghFeatherPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final feather = Path()
      ..moveTo(size.width * .15, size.height * .88)
      ..cubicTo(
        size.width * .12,
        size.height * .55,
        size.width * .30,
        size.height * .16,
        size.width * .84,
        size.height * .08,
      )
      ..cubicTo(
        size.width * .82,
        size.height * .49,
        size.width * .61,
        size.height * .79,
        size.width * .15,
        size.height * .88,
      )
      ..close();

    canvas.drawPath(feather, Paint()..color = simorghGold);

    final shaft = Paint()
      ..color = navy.withValues(alpha: .72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .045
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(size.width * .13, size.height * .90),
      Offset(size.width * .85, size.height * .07),
      shaft,
    );

    for (var index = 1; index <= 4; index++) {
      final t = index / 6;
      final x = size.width * (.13 + .72 * t);
      final y = size.height * (.90 - .83 * t);

      canvas.drawLine(
        Offset(x, y),
        Offset(x - size.width * .13, y + size.height * .035),
        shaft,
      );

      canvas.drawLine(
        Offset(x, y),
        Offset(x + size.width * .08, y + size.height * .025),
        shaft,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SimorghFeatherPainter oldDelegate) => false;
}

class CreditSummary extends StatelessWidget {
  const CreditSummary({super.key, required this.store, this.onShop});

  final EducationStore store;
  final VoidCallback? onShop;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final walletError = store.walletError;

      if (walletError != null) {
        return NoticeCard(text: walletError, warning: true);
      }

      final remainingFree = store.freeAiUsesRemaining;
      final feathers = store.feathers;

      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textScale =
                  MediaQuery.textScalerOf(context).scale(14) / 14;

              final stacked = constraints.maxWidth < 280 || textScale > 1.4;

              final balance = Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SimorghFeatherMark(size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'پرهای سیمرغ',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${faNumber(feathers)} پر',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (stacked) ...[
                    balance,
                    if (onShop != null) ...[
                      const SizedBox(height: 12),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton.tonal(
                          onPressed: onShop,
                          child: const Text('تهیه پر'),
                        ),
                      ),
                    ],
                  ] else
                    Row(
                      children: [
                        Expanded(child: balance),
                        if (onShop != null) ...[
                          const SizedBox(width: 12),
                          FilledButton.tonal(
                            onPressed: onShop,
                            child: const Text('تهیه پر'),
                          ),
                        ],
                      ],
                    ),
                  const SizedBox(height: 10),
                  Text(
                    remainingFree > 0
                        ? '${faNumber(remainingFree)} پرسش '
                              'رایگان باقی مانده است.'
                        : 'هر پرسش جدید: یک پر · '
                              'پاسخ ناموفق: بدون هزینه',
                    style: const TextStyle(
                      color: Colors.blueGrey,
                      height: 1.6,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
    child: Column(
      children: [
        ExcludeSemantics(
          child: Icon(icon, size: 46, color: Colors.blueGrey.shade300),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.bold, color: navy),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.blueGrey, height: 1.7),
        ),
      ],
    ),
  );
}

class LoadingPage extends StatelessWidget {
  const LoadingPage({
    super.key,
    this.message = 'در حال آماده‌سازی اطلاعات روی گوشی…',
  });

  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 20),
              Semantics(
                liveRegion: true,
                child: Text(message, textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Brand mark for Simorgh: a rising, guiding bird inspired by the Shahnameh.
/// Living vector mascot used in the dashboard hero.
///
/// Motion is intentionally subtle and pauses when the app is backgrounded,
/// animations are disabled, or this part of the tree is not active.
class SimorghMark extends StatefulWidget {
  const SimorghMark({super.key, this.size = 96, this.compact = false})
    : assert(size > 0 && size < double.infinity);

  final double size;
  final bool compact;

  @override
  State<SimorghMark> createState() => _SimorghMarkState();
}

class _SimorghMarkState extends State<SimorghMark>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _animation;
  bool _foreground = true;
  bool _motionEnabled = false;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (mounted) setState(_syncAnimation);
  }

  void _syncAnimation() {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    _motionEnabled = _foreground && !reduceMotion && TickerMode.of(context);

    if (_motionEnabled) {
      if (!_animation.isAnimating) _animation.repeat();
    } else {
      _animation.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'نشان زنده سیمرغ',
    child: ExcludeSemantics(
      child: RepaintBoundary(
        child: Container(
          width: widget.size,
          height: widget.size,
          padding: EdgeInsets.all(widget.size * .08),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1D4770), Color(0xFF10233F)],
            ),
            borderRadius: BorderRadius.circular(
              widget.size * (widget.compact ? .28 : .31),
            ),
            border: Border.all(
              color: simorghGold.withValues(alpha: .55),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: navy.withValues(alpha: .18),
                blurRadius: 18,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: CustomPaint(
            painter: _SimorghMarkPainter(
              animation: _motionEnabled ? _animation : null,
            ),
          ),
        ),
      ),
    ),
  );
}

class _SimorghMarkPainter extends CustomPainter {
  _SimorghMarkPainter({this.animation}) : super(repaint: animation);

  final Animation<double>? animation;

  static const _cream = Color(0xFFFFE8B2);

  void _drawWing(
    Canvas canvas, {
    required bool mirrored,
    required double flap,
    required double lift,
  }) {
    canvas.save();
    if (mirrored) canvas.scale(-1, 1);
    canvas
      ..translate(-7, -5)
      ..rotate(flap)
      ..translate(7, 5);

    final silhouette = Path()
      ..moveTo(7, 5)
      ..cubicTo(12, -10 - lift, 26, -37 - lift, 43, -39 - lift)
      ..cubicTo(45, -24, 34, -8, 23, 4)
      ..cubicTo(35, -2, 39, 8, 28, 17)
      ..cubicTo(19, 13, 12, 11, 7, 5)
      ..close();
    canvas.drawShadow(silhouette, navy.withValues(alpha: .24), 3, false);
    canvas.drawPath(
      silhouette,
      Paint()..color = mirrored ? simorghAccentTeal : primaryTeal,
    );

    for (var i = 0; i < 6; i++) {
      final feather = Path()
        ..moveTo(11 + i * 1.4, 5 + i * 1.3)
        ..cubicTo(
          24 + i * 2.5,
          -9 - lift,
          34 + i * 1.2,
          -27 - lift,
          41 - i * 2.4,
          -36 + i * 1.4,
        )
        ..cubicTo(
          35 - i * 1.8,
          -17,
          24 - i * 1.2,
          -3,
          11 + i * 1.4,
          5 + i * 1.3,
        )
        ..close();
      canvas.drawPath(
        feather,
        Paint()
          ..color = i.isEven
              ? simorghGold.withValues(alpha: .92)
              : _cream.withValues(alpha: .72),
      );
    }
    canvas.restore();
  }

  void _drawTail(Canvas canvas, double sway) {
    const feathers = [
      Color(0xFF079E98),
      Color(0xFFF2BE58),
      Color(0xFF087F79),
      Color(0xFFFFE8B2),
      Color(0xFF236B9A),
    ];

    for (var i = 0; i < feathers.length; i++) {
      final offset = (i - 2) * 7.0;
      final shift = sway * (i.isEven ? 1 : -1);
      final feather = Path()
        ..moveTo(offset * .18, 12)
        ..cubicTo(
          offset - 12 + shift,
          22,
          offset - 11 + shift,
          39,
          offset + shift,
          43,
        )
        ..cubicTo(
          offset + 12 + shift,
          35,
          offset + 9 + shift,
          20,
          offset * .18 + 3,
          12,
        )
        ..close();
      canvas.drawPath(feather, Paint()..color = feathers[i]);
      canvas.drawLine(
        Offset(offset * .18 + 1, 15),
        Offset(offset + shift, 39),
        Paint()
          ..color = _cream.withValues(alpha: .58)
          ..strokeWidth = 1
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || !size.width.isFinite || !size.height.isFinite) {
      return;
    }

    final phase = animation?.value ?? .18;
    final angle = phase * math.pi * 2;
    final wave = math.sin(angle);
    final blink = (1 - (phase - .73).abs() / .025).clamp(0.0, 1.0);
    final scale = math.min(size.width / 100, size.height / 100);

    canvas.save();
    canvas.translate(
      size.width / 2,
      size.height / 2 + 8 * scale + wave * 1.4,
    );
    canvas.scale(scale);

    canvas.drawCircle(
      Offset.zero,
      47,
      Paint()
        ..shader = RadialGradient(
          colors: [
            simorghGold.withValues(alpha: .20),
            simorghAccentTeal.withValues(alpha: .12),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 47)),
    );

    _drawTail(canvas, wave * 1.8);

    final flap = wave * .075;
    final lift = wave * 2.0;
    _drawWing(canvas, mirrored: true, flap: -flap, lift: lift);
    _drawWing(canvas, mirrored: false, flap: flap, lift: lift);

    final body = Path()
      ..moveTo(-13, -13)
      ..cubicTo(-19, 2, -13, 23, 0, 29)
      ..cubicTo(13, 23, 19, 2, 13, -13)
      ..cubicTo(8, -24, -8, -24, -13, -13)
      ..close();
    canvas.drawShadow(body, navy.withValues(alpha: .3), 4, false);
    canvas.drawPath(body, Paint()..color = simorghGold);
    canvas.drawPath(
      Path()
        ..moveTo(-6, -13)
        ..cubicTo(-11, 2, -5, 19, 1, 23)
        ..cubicTo(8, 11, 7, -5, 2, -14)
        ..close(),
      Paint()..color = _cream,
    );

    final neck = Path()
      ..moveTo(1, -15)
      ..cubicTo(7, -28, 5, -36, 13, -39)
      ..cubicTo(22, -42, 28, -35, 25, -28)
      ..cubicTo(17, -32, 14, -26, 16, -18)
      ..cubicTo(14, -12, 8, -8, 4, -7)
      ..close();
    canvas.drawPath(neck, Paint()..color = simorghGold);

    canvas.drawCircle(const Offset(20, -34), 9, Paint()..color = _cream);
    canvas.drawCircle(
      const Offset(18.5, -34),
      7.4,
      Paint()..color = simorghGold,
    );

    final beak = Path()
      ..moveTo(27, -36)
      ..cubicTo(39, -38, 39, -31, 28, -29)
      ..close();
    canvas.drawPath(beak, Paint()..color = simorghAccentTeal);

    if (blink > .72) {
      canvas.drawLine(
        const Offset(21, -35),
        const Offset(25, -35),
        Paint()
          ..color = navy
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round,
      );
    } else {
      canvas.drawCircle(const Offset(23, -35), 1.8, Paint()..color = navy);
      canvas.drawCircle(
        const Offset(23.5, -35.5),
        .55,
        Paint()..color = Colors.white,
      );
    }

    const crestColors = [
      Color(0xFF236B9A),
      Color(0xFF079E98),
      Color(0xFFF2BE58),
    ];
    for (var i = 0; i < crestColors.length; i++) {
      final x = 15.0 + i * 5.0;
      final crest = Path()
        ..moveTo(x - 2, -40)
        ..cubicTo(x - 9, -51 - i * 1.5, x - 1, -57, x + 2, -61 - i)
        ..cubicTo(x + 3, -51, x + 8, -47, x + 4, -40)
        ..close();
      canvas.drawPath(crest, Paint()..color = crestColors[i]);
      canvas.drawPath(
        crest,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..color = _cream.withValues(alpha: .7),
      );
    }

    final feet = Paint()
      ..color = navy
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final x in const [-5.0, 5.0]) {
      canvas.drawLine(Offset(x, 25), Offset(x, 31), feet);
      canvas.drawLine(Offset(x, 31), Offset(x - 3, 33), feet);
      canvas.drawLine(Offset(x, 31), Offset(x + 3, 33), feet);
    }

    canvas.drawCircle(
      const Offset(-35, -23),
      2,
      Paint()..color = simorghGold.withValues(alpha: .9),
    );
    canvas.drawCircle(
      const Offset(37, -17),
      1.6,
      Paint()..color = simorghAccentTeal.withValues(alpha: .9),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SimorghMarkPainter oldDelegate) =>
      oldDelegate.animation != animation;
}
