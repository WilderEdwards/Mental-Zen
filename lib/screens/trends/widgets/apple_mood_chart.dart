import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/models/mood_entry.dart';

/// Apple Health Sleep–inspired mood timeline chart.
///
/// Renders rounded pill blocks at each logged day's mood level (1–5) using
/// the app's plum/rose/blush palette (`#512D38`, `#B27092`, `#F4BFDB`),
/// connected by translucent vertical/stepped ribbons between consecutive
/// logged days and leaving clean gaps on missed days.
class AppleMoodChart extends StatelessWidget {
  const AppleMoodChart({
    super.key,
    required this.days,
    required this.moods,
    required this.selectedDayIndex,
    required this.onSelectDay,
  });

  final List<DateTime> days;
  final Map<String, MoodEntry> moods;
  final int? selectedDayIndex;
  final ValueChanged<int> onSelectDay;

  static Color colorForRating(int rating) {
    switch (rating) {
      case 1:
        return AppColors.primary; // #512D38
      case 2:
        return const Color(0xFF814E64);
      case 3:
        return AppColors.secondary; // #B27092
      case 4:
        return const Color(0xFFD397B6);
      case 5:
        return AppColors.tertiary; // #F4BFDB
      default:
        return AppColors.secondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 210,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const leftAxisWidth = 26.0;
              final plotWidth = constraints.maxWidth - leftAxisWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) {
                  final dx = details.localPosition.dx - leftAxisWidth;
                  if (dx < 0 || days.isEmpty) return;
                  final colWidth = plotWidth / days.length;
                  final idx = (dx / colWidth).floor().clamp(0, days.length - 1);
                  onSelectDay(idx);
                },
                child: CustomPaint(
                  size: Size(constraints.maxWidth, 210),
                  painter: _AppleMoodPainter(
                    days: days,
                    moods: moods,
                    selectedDayIndex: selectedDayIndex,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 26),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: _buildBottomLabels(context),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildBottomLabels(BuildContext context) {
    if (days.isEmpty) return const [];
    final step = days.length > 7 ? 3 : 1;
    final labels = <Widget>[];
    for (var i = 0; i < days.length; i += step) {
      labels.add(
        Text(
          DateFormat('M/d').format(days[i]),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
        ),
      );
    }
    return labels;
  }
}

class _AppleMoodPainter extends CustomPainter {
  _AppleMoodPainter({
    required this.days,
    required this.moods,
    required this.selectedDayIndex,
  });

  final List<DateTime> days;
  final Map<String, MoodEntry> moods;
  final int? selectedDayIndex;

  @override
  void paint(Canvas canvas, Size size) {
    const leftAxisWidth = 26.0;
    const verticalPad = 12.0;
    final plotWidth = size.width - leftAxisWidth;
    final plotHeight = size.height - verticalPad * 2;
    final rowHeight = plotHeight / 5;
    final colWidth = plotWidth / days.length;

    final gridPaint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 0.8;

    // 1. Horizontal band lines & Y-axis labels (5 down to 1)
    for (var level = 1; level <= 5; level++) {
      final yCenter = verticalPad + (5 - level) * rowHeight + rowHeight / 2;
      final lineY = verticalPad + (5 - level) * rowHeight;
      canvas.drawLine(
        Offset(leftAxisWidth, lineY),
        Offset(size.width, lineY),
        gridPaint,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: '$level',
          style: const TextStyle(
            fontFamily: AppTheme.serifFont,
            fontSize: 11.5,
            color: AppColors.mutedInk,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, yCenter - tp.height / 2));
    }
    // Bottom band line
    canvas.drawLine(
      Offset(leftAxisWidth, verticalPad + plotHeight),
      Offset(size.width, verticalPad + plotHeight),
      gridPaint,
    );

    // 2. Subtle vertical dashed guides
    final dashPaint = Paint()
      ..color = AppColors.border.withValues(alpha: 0.7)
      ..strokeWidth = 0.8;
    for (var i = 0; i < days.length; i += (days.length > 7 ? 3 : 1)) {
      final x = leftAxisWidth + i * colWidth;
      for (var y = verticalPad; y < verticalPad + plotHeight; y += 7) {
        canvas.drawLine(Offset(x, y), Offset(x, (y + 3).clamp(0, verticalPad + plotHeight)), dashPaint);
      }
    }

    // 3. Draw translucent connectors ONLY between consecutive logged days
    for (var i = 0; i < days.length - 1; i++) {
      final curr = moods[MoodEntry.formatLocalDate(days[i])];
      final next = moods[MoodEntry.formatLocalDate(days[i + 1])];
      if (curr == null || next == null) continue;

      final x1 = leftAxisWidth + i * colWidth + colWidth / 2;
      final y1 = verticalPad + (5 - curr.rating) * rowHeight + rowHeight / 2;
      final x2 = leftAxisWidth + (i + 1) * colWidth + colWidth / 2;
      final y2 = verticalPad + (5 - next.rating) * rowHeight + rowHeight / 2;

      final c1 = AppleMoodChart.colorForRating(curr.rating).withValues(alpha: 0.35);
      final c2 = AppleMoodChart.colorForRating(next.rating).withValues(alpha: 0.35);

      final ribbonPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [c1, c2],
        ).createShader(Rect.fromPoints(Offset(x1, y1), Offset(x2, y2)))
        ..strokeWidth = rowHeight * 0.42
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final path = Path()
        ..moveTo(x1, y1)
        ..cubicTo(
          (x1 + x2) / 2,
          y1,
          (x1 + x2) / 2,
          y2,
          x2,
          y2,
        );
      canvas.drawPath(path, ribbonPaint);
    }

    // 4. Draw rounded Apple Sleep–style capsule blocks for each logged day
    for (var i = 0; i < days.length; i++) {
      final entry = moods[MoodEntry.formatLocalDate(days[i])];
      if (entry == null) continue;

      final xCenter = leftAxisWidth + i * colWidth + colWidth / 2;
      final yCenter =
          verticalPad + (5 - entry.rating) * rowHeight + rowHeight / 2;
      final blockWidth = (colWidth * 0.68).clamp(12.0, 32.0);
      final blockHeight = rowHeight * 0.68;

      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(xCenter, yCenter),
          width: blockWidth,
          height: blockHeight,
        ),
        const Radius.circular(8),
      );

      final color = AppleMoodChart.colorForRating(entry.rating);
      final fillPaint = Paint()..color = color;
      canvas.drawRRect(rect, fillPaint);

      if (selectedDayIndex == i) {
        final highlightPaint = Paint()
          ..color = AppColors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2;
        canvas.drawRRect(rect, highlightPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AppleMoodPainter oldDelegate) {
    return oldDelegate.moods != moods ||
        oldDelegate.days != days ||
        oldDelegate.selectedDayIndex != selectedDayIndex;
  }
}
