import 'package:flutter/material.dart';

/// Displays common Markdown structure while keeping answer text selectable.
class AdvisorAnswerText extends StatelessWidget {
  const AdvisorAnswerText({
    super.key,
    required this.text,
    required this.style,
    required this.accent,
    required this.muted,
  });

  final String text;
  final TextStyle style;
  final Color accent;
  final Color muted;

  List<TextSpan> _inline(String value) {
    final result = <TextSpan>[];
    final pattern = RegExp(r'(\*\*[^*]+\*\*|__[^_]+__)');
    var offset = 0;
    for (final match in pattern.allMatches(value)) {
      if (match.start > offset) {
        result.add(
          TextSpan(text: value.substring(offset, match.start), style: style),
        );
      }
      final token = match.group(0)!;
      result.add(
        TextSpan(
          text: token.substring(2, token.length - 2),
          style: style.copyWith(fontWeight: FontWeight.w800, color: accent),
        ),
      );
      offset = match.end;
    }
    if (offset < value.length) {
      result.add(TextSpan(text: value.substring(offset), style: style));
    }
    return result;
  }

  List<TextSpan> _formatted() {
    final spans = <TextSpan>[];
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }

    for (var index = 0; index < lines.length; index++) {
      final raw = lines[index];
      final line = raw.trim();
      final lineBreak = index < lines.length - 1 ? '\n' : '';
      if (line.isEmpty) {
        spans.add(TextSpan(text: lineBreak));
        continue;
      }

      final heading = RegExp(r'^#{1,3}\s+').firstMatch(line);
      if (heading != null) {
        final title = line.substring(heading.end);
        spans.add(
          TextSpan(
            text: title + lineBreak,
            style: style.copyWith(
              fontSize:
                  (style.fontSize ?? 15) + (line.startsWith('###') ? 1 : 3),
              fontWeight: FontWeight.w900,
              color: accent,
              height: 2,
            ),
          ),
        );
        continue;
      }

      if (line == '---' || line == '***' || line == '___') {
        spans.add(
          TextSpan(
            text: '━━━━━━━━━━━━━━━━' + lineBreak,
            style: style.copyWith(color: muted.withValues(alpha: .6)),
          ),
        );
        continue;
      }

      final bullet = RegExp(r'^[-*+•]\s+').firstMatch(line);
      final numbered = RegExp(r'^\d+[.)،]\s+').firstMatch(line);
      final marker = bullet ?? numbered;
      if (marker != null) {
        final prefix = bullet != null ? '•  ' : line.substring(0, marker.end);
        spans.add(
          TextSpan(
            children: [
              TextSpan(
                text: prefix,
                style: style.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w900,
                ),
              ),
              ..._inline(line.substring(marker.end)),
              TextSpan(text: lineBreak),
            ],
          ),
        );
        continue;
      }

      spans.add(
        TextSpan(
          children: [
            ..._inline(line),
            const TextSpan(text: '\n'),
          ],
        ),
      );
    }

    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      child: Text.rich(
        TextSpan(children: _formatted()),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.start,
      ),
    );
  }
}
