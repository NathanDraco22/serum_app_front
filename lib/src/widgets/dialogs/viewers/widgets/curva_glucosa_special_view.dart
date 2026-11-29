import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:serum_business/serum_business.dart';

import '../../../../tools/exports/pdf/templates/curva_glucosa_helper.dart';

class CurvaGlucosaSpecialView extends StatelessWidget {
  final OrderInDb order;

  const CurvaGlucosaSpecialView({
    super.key,
    required this.order,
  });

  static double _thresholdForIndex(int index) {
    switch (index) {
      case 0:
        return 100.0;
      case 1:
        return 180.0;
      default:
        return 140.0;
    }
  }

  static bool _isElevated(int index, double? value) {
    if (value == null) return false;
    return value >= _thresholdForIndex(index);
  }

  @override
  Widget build(BuildContext context) {
    final split = CurvaGlucosaHelper.splitResults(order);
    final maxVal = split.points
        .map((p) => p.numericValue ?? 0.0)
        .fold<double>(400.0, math.max);
    final yMax = maxVal <= 400.0 ? 400.0 : ((maxVal / 100.0).ceil() * 100.0);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF0F4C81), Color(0xFF1D4ED8)],
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.show_chart_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Curva de Glucosa 2 Horas (3 Puntos)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'mg/dL',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 20, 12),
            child: SizedBox(
              height: 270,
              child: CustomPaint(
                painter: _ModernGlucoseCurvePainter(
                  points: split.points,
                  yMax: yMax,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: _buildSummaryTable(split.points),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryTable(List<CurvePointData> points) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFE2E8F0)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Table(
          columnWidths: const {
            0: FlexColumnWidth(2.0),
            1: FlexColumnWidth(1.3),
            2: FlexColumnWidth(0.9),
            3: FlexColumnWidth(1.5),
            4: FlexColumnWidth(1.3),
          },
          border: const TableBorder(
            horizontalInside: BorderSide(color: Color(0xFFF1F5F9)),
          ),
          children: [
            const TableRow(
              decoration: BoxDecoration(color: Color(0xFFF8FAFC)),
              children: [
                _HeaderCell('Tiempo'),
                _HeaderCell('Resultado'),
                _HeaderCell('Unidad'),
                _HeaderCell('Referencia'),
                _HeaderCell('Estado'),
              ],
            ),
            ...List.generate(points.length, (i) {
              final p = points[i];
              final res = p.result;
              final valStr = res?.resultValue?.trim().isNotEmpty == true
                  ? res!.resultValue!.trim()
                  : 'Pendiente';
              final unit =
                  res?.unitOfMeasure.isNotEmpty == true ? res!.unitOfMeasure : 'mg/dL';
              final ref = res?.referenceText.trim().isNotEmpty == true
                  ? res!.referenceText.trim()
                  : '< ${_thresholdForIndex(i).toInt()} mg/dL';
              final elevated = _isElevated(i, p.numericValue);

              return TableRow(
                decoration: BoxDecoration(
                  color: i.isOdd ? const Color(0xFFFCFDFF) : Colors.white,
                ),
                children: [
                  _BodyCell(p.shortLabel, bold: true),
                  _BodyCell(
                    valStr,
                    bold: p.numericValue != null,
                    color: elevated ? const Color(0xFFDC2626) : const Color(0xFF0F172A),
                  ),
                  _BodyCell(unit, color: const Color(0xFF64748B)),
                  _BodyCell(ref, color: const Color(0xFF475569)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _StatusChip(
                        hasValue: p.numericValue != null,
                        elevated: elevated,
                      ),
                    ),
                  ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final bool hasValue;
  final bool elevated;

  const _StatusChip({required this.hasValue, required this.elevated});

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final String label;
    if (!hasValue) {
      bg = const Color(0xFFF1F5F9);
      fg = const Color(0xFF64748B);
      label = 'Pendiente';
    } else if (elevated) {
      bg = const Color(0xFFFEE2E2);
      fg = const Color(0xFFB91C1C);
      label = 'Elevado';
    } else {
      bg = const Color(0xFFDCFCE7);
      fg = const Color(0xFF15803D);
      label = 'Normal';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  final String text;
  const _HeaderCell(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF475569),
        ),
      ),
    );
  }
}

class _BodyCell extends StatelessWidget {
  final String text;
  final bool bold;
  final Color? color;

  const _BodyCell(this.text, {this.bold = false, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
          color: color ?? const Color(0xFF1E293B),
        ),
      ),
    );
  }
}

class _ModernGlucoseCurvePainter extends CustomPainter {
  final List<CurvePointData> points;
  final double yMax;

  const _ModernGlucoseCurvePainter({
    required this.points,
    required this.yMax,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 62.0;
    const rightPad = 24.0;
    const topPad = 22.0;
    const bottomPad = 36.0;

    final chartRect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(10, size.width - leftPad - rightPad),
      math.max(10, size.height - topPad - bottomPad),
    );

    final rrect = RRect.fromRectAndRadius(chartRect, const Radius.circular(8));
    canvas.drawRRect(rrect, Paint()..color = const Color(0xFFF8FAFC));
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFE2E8F0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Líneas horizontales suaves y etiquetas Y
    const steps = 4;
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1.0;

    for (var i = 0; i <= steps; i++) {
      final frac = i / steps;
      final y = chartRect.bottom - frac * chartRect.height;
      final value = yMax * frac;

      if (i > 0 && i < steps) {
        canvas.drawLine(
          Offset(chartRect.left, y),
          Offset(chartRect.right, y),
          gridPaint,
        );
      }

      final tp = TextPainter(
        text: TextSpan(
          text: value.toStringAsFixed(0),
          style: const TextStyle(
            color: Color(0xFF64748B),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(chartRect.left - tp.width - 10, y - tp.height / 2));
    }

    // Título eje Y
    canvas.save();
    canvas.translate(14, chartRect.center.dy);
    canvas.rotate(-math.pi / 2);
    final yAxisTitle = TextPainter(
      text: const TextSpan(
        text: 'Glucosa (mg/dL)',
        style: TextStyle(
          color: Color(0xFF475569),
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    yAxisTitle.paint(canvas, Offset(-yAxisTitle.width / 2, -yAxisTitle.height / 2));
    canvas.restore();

    final offsets = <Offset?>[];
    for (var i = 0; i < 3; i++) {
      final x = chartRect.left + chartRect.width * ((i + 0.5) / 3.0);

      // Guía vertical sutil
      canvas.drawLine(
        Offset(x, chartRect.top),
        Offset(x, chartRect.bottom),
        Paint()
          ..color = const Color(0xFFF1F5F9)
          ..strokeWidth = 1.0,
      );

      final xTp = TextPainter(
        text: TextSpan(
          text: points[i].shortLabel,
          style: const TextStyle(
            color: Color(0xFF334155),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      xTp.paint(canvas, Offset(x - xTp.width / 2, chartRect.bottom + 10));

      final val = points[i].numericValue;
      if (val != null) {
        final clamped = val.clamp(0.0, yMax);
        final y = chartRect.bottom - (clamped / yMax) * chartRect.height;
        offsets.add(Offset(x, y));
      } else {
        offsets.add(null);
      }
    }

    final validPts = offsets.whereType<Offset>().toList();
    if (validPts.length >= 2) {
      final areaPath = Path()..moveTo(validPts.first.dx, chartRect.bottom);
      for (final pt in validPts) {
        areaPath.lineTo(pt.dx, pt.dy);
      }
      areaPath
        ..lineTo(validPts.last.dx, chartRect.bottom)
        ..close();

      canvas.drawPath(
        areaPath,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, chartRect.top),
            Offset(0, chartRect.bottom),
            [
              const Color(0x381D4ED8),
              const Color(0x051D4ED8),
            ],
          ),
      );
    }

    final linePaint = Paint()
      ..color = const Color(0xFF1D4ED8)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    Offset? prev;
    for (final pt in offsets) {
      if (pt != null) {
        if (prev != null) {
          canvas.drawLine(prev, pt, linePaint);
        }
        prev = pt;
      }
    }

    // Nodos circulares con halo blanco + pill con valor
    for (var i = 0; i < 3; i++) {
      final pt = offsets[i];
      final val = points[i].numericValue;
      if (pt == null || val == null) continue;

      final elevated = CurvaGlucosaSpecialView._isElevated(i, val);
      final nodeColor =
          elevated ? const Color(0xFFDC2626) : const Color(0xFF1D4ED8);

      canvas.drawCircle(pt, 7.5, Paint()..color = Colors.white);
      canvas.drawCircle(
        pt,
        5.5,
        Paint()..color = nodeColor,
      );

      final labelText = val.toStringAsFixed(val.truncateToDouble() == val ? 0 : 1);
      final valTp = TextPainter(
        text: TextSpan(
          text: '$labelText mg/dL',
          style: TextStyle(
            color: nodeColor,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final pillW = valTp.width + 12;
      final pillH = valTp.height + 6;
      final rawTop = pt.dy - pillH - 11;
      final pillTop = rawTop < chartRect.top + 2 ? pt.dy + 11 : rawTop;
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(pt.dx - pillW / 2, pillTop, pillW, pillH),
        const Radius.circular(10),
      );

      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = elevated ? const Color(0xFFFEF2F2) : const Color(0xFFEFF6FF),
      );
      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = elevated ? const Color(0xFFFCA5A5) : const Color(0xFFBFDBFE)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9,
      );
      valTp.paint(canvas, Offset(pt.dx - valTp.width / 2, pillTop + 3));
    }
  }

  @override
  bool shouldRepaint(covariant _ModernGlucoseCurvePainter oldDelegate) => true;
}
