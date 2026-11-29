import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:serum_business/serum_business.dart';

import '../../../../tools/exports/pdf/templates/curva_glucosa_helper.dart';

class GlucosuriaSpecialView extends StatelessWidget {
  final OrderInDb order;

  const GlucosuriaSpecialView({
    super.key,
    required this.order,
  });

  @override
  Widget build(BuildContext context) {
    final split = Glucosuria2hHelper.splitResults(order);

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
                colors: [Color(0xFF0F766E), Color(0xFF0D9488)],
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.timeline_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Glucosuria 2 Horas (3 Puntos)',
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
                    'Cinta Reactiva',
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
              height: 240,
              child: CustomPaint(
                painter: _ModernGlucosuriaPainter(points: split.points),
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
            1: FlexColumnWidth(1.5),
            2: FlexColumnWidth(1.5),
          },
          border: const TableBorder(
            horizontalInside: BorderSide(color: Color(0xFFF1F5F9)),
          ),
          children: [
            const TableRow(
              decoration: BoxDecoration(color: Color(0xFFF8FAFC)),
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Text(
                    'Tiempo',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Text(
                    'Resultado',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Text(
                    'Valor Esperado',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
            ...List.generate(points.length, (i) {
              final p = points[i];
              final valStr = p.hasValue ? p.result!.resultValue!.trim() : 'Pendiente';
              final level = p.glucosuriaLevelIndex;
              final Color bg;
              final Color fg;
              if (level == null) {
                bg = const Color(0xFFF1F5F9);
                fg = const Color(0xFF64748B);
              } else if (level == 0) {
                bg = const Color(0xFFDCFCE7);
                fg = const Color(0xFF15803D);
              } else if (level <= 2) {
                bg = const Color(0xFFFEF3C7);
                fg = const Color(0xFFB45309);
              } else {
                bg = const Color(0xFFFEE2E2);
                fg = const Color(0xFFB91C1C);
              }

              return TableRow(
                decoration: BoxDecoration(
                  color: i.isOdd ? const Color(0xFFFCFDFF) : Colors.white,
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    child: Text(
                      p.shortLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          valStr,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: fg,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    child: Text(
                      'Negativo',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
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

class _ModernGlucosuriaPainter extends CustomPainter {
  final List<CurvePointData> points;

  const _ModernGlucosuriaPainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 78.0;
    const rightPad = 24.0;
    const topPad = 20.0;
    const bottomPad = 36.0;

    final chartRect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(10, size.width - leftPad - rightPad),
      math.max(10, size.height - topPad - bottomPad),
    );

    const levels = CurvePointData.glucosuriaLevels; // 6 niveles: 0..5
    final maxIdx = levels.length - 1; // 5
    final stepH = chartRect.height / levels.length;

    double yForLevel(int idx) {
      return chartRect.bottom - (idx + 0.5) * stepH;
    }

    // Banda inferior verde tenue para Negativo (nivel 0), resto neutro/coral muy suave
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(chartRect, const Radius.circular(8)));
    canvas.drawRect(chartRect, Paint()..color = const Color(0xFFF8FAFC));
    canvas.drawRect(
      Rect.fromLTWH(
        chartRect.left,
        chartRect.bottom - stepH,
        chartRect.width,
        stepH,
      ),
      Paint()..color = const Color(0xFFECFDF5),
    );
    canvas.drawRect(
      Rect.fromLTWH(
        chartRect.left,
        chartRect.top,
        chartRect.width,
        chartRect.height - stepH * 2,
      ),
      Paint()..color = const Color(0xFFFFF7F7),
    );
    canvas.restore();

    canvas.drawRRect(
      RRect.fromRectAndRadius(chartRect, const Radius.circular(8)),
      Paint()
        ..color = const Color(0xFFE2E8F0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Líneas horizontales y etiquetas de escala de cruces
    for (var i = 0; i <= maxIdx; i++) {
      final y = yForLevel(i);
      canvas.drawLine(
        Offset(chartRect.left, y),
        Offset(chartRect.right, y),
        Paint()
          ..color = const Color(0xFFE2E8F0)
          ..strokeWidth = 0.9,
      );

      final labelColor = i == 0
          ? const Color(0xFF15803D)
          : (i <= 2 ? const Color(0xFFB45309) : const Color(0xFFB91C1C));
      final tp = TextPainter(
        text: TextSpan(
          text: levels[i],
          style: TextStyle(
            color: labelColor,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(chartRect.left - tp.width - 10, y - tp.height / 2));
    }

    final offsets = <Offset?>[];
    for (var i = 0; i < 3; i++) {
      final x = chartRect.left + chartRect.width * ((i + 0.5) / 3.0);

      canvas.drawLine(
        Offset(x, chartRect.top),
        Offset(x, chartRect.bottom),
        Paint()
          ..color = const Color(0x2264748B)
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

      final lvl = points[i].glucosuriaLevelIndex;
      offsets.add(lvl != null ? Offset(x, yForLevel(lvl)) : null);
    }

    final linePaint = Paint()
      ..color = const Color(0xFF0F766E)
      ..strokeWidth = 2.6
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

    for (var i = 0; i < 3; i++) {
      final pt = offsets[i];
      final lvl = points[i].glucosuriaLevelIndex;
      if (pt == null || lvl == null) continue;

      final Color nodeColor;
      final Color pillBg;
      final Color pillBorder;
      if (lvl == 0) {
        nodeColor = const Color(0xFF059669);
        pillBg = const Color(0xFFECFDF5);
        pillBorder = const Color(0xFFA7F3D0);
      } else if (lvl <= 2) {
        nodeColor = const Color(0xFFD97706);
        pillBg = const Color(0xFFFEF3C7);
        pillBorder = const Color(0xFFFCD34D);
      } else {
        nodeColor = const Color(0xFFDC2626);
        pillBg = const Color(0xFFFEF2F2);
        pillBorder = const Color(0xFFFCA5A5);
      }

      canvas.drawCircle(pt, 7.5, Paint()..color = Colors.white);
      canvas.drawCircle(pt, 5.5, Paint()..color = nodeColor);

      final labelText = points[i].result?.resultValue?.trim() ?? levels[lvl];
      final valTp = TextPainter(
        text: TextSpan(
          text: labelText,
          style: TextStyle(
            color: nodeColor,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final pillW = valTp.width + 12;
      final pillH = valTp.height + 5;
      final rawTop = pt.dy - pillH - 10;
      final pillTop = rawTop < chartRect.top + 2 ? pt.dy + 10 : rawTop;
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(pt.dx - pillW / 2, pillTop, pillW, pillH),
        const Radius.circular(10),
      );
      canvas.drawRRect(pillRect, Paint()..color = pillBg);
      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = pillBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9,
      );
      valTp.paint(canvas, Offset(pt.dx - valTp.width / 2, pillTop + 2.5));
    }
  }

  @override
  bool shouldRepaint(covariant _ModernGlucosuriaPainter oldDelegate) => true;
}
