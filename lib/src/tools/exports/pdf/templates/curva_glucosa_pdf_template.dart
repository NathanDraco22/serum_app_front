import 'dart:math' as math;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:serum_business/serum_business.dart';

import '../../../../tools/cache/app_image_cache.dart';
import '../pdf_font_helper.dart';
import '../pdf_template.dart';
import 'curva_glucosa_helper.dart';

class CurvaGlucosaPdfTemplate implements PdfTemplate {
  final OrderInDb order;
  final BranchInDb branch;
  final PatientInfo? patientInfo;
  final DoctorInfo? doctorInfo;
  final BioanalystInfo? signer;
  final BioanalystInfo? secondarySigner;

  CurvaGlucosaPdfTemplate({
    required this.order,
    required this.branch,
    PatientInfo? patientInfo,
    DoctorInfo? doctorInfo,
    BioanalystInfo? signer,
    this.secondarySigner,
  }) : patientInfo = patientInfo ?? order.patientInfo,
       doctorInfo = doctorInfo ?? order.doctorInfo,
       signer = signer ?? branch.bioanalyst;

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
  Future<pw.Document> buildDocument() async {
    await PdfFontHelper.ensureInitialized();
    final doc = pw.Document();

    final orderDate = DateTime.fromMillisecondsSinceEpoch(order.createdAt);
    final formattedDate =
        '${DateTimeTool.formatddMMyy(orderDate)} ${DateTimeTool.formatHHmm(orderDate)}';

    pw.MemoryImage? headerImage;
    pw.MemoryImage? sealImage;
    pw.MemoryImage? secondarySealImage;

    final headerImageUrl = branch.effectiveIsoLogo;
    final effectiveSigner = signer ?? branch.bioanalyst;
    final sealImageUrl = effectiveSigner?.sealUrl;
    final secondarySealImageUrl = secondarySigner?.sealUrl;

    if (headerImageUrl != null && headerImageUrl.isNotEmpty) {
      final bytes = await AppImageCache.getImageBytes(headerImageUrl);
      if (bytes != null) {
        headerImage = pw.MemoryImage(bytes);
      }
    }
    if (sealImageUrl != null && sealImageUrl.isNotEmpty) {
      final bytes = await AppImageCache.getImageBytes(sealImageUrl);
      if (bytes != null) {
        sealImage = pw.MemoryImage(bytes);
      }
    }
    if (secondarySealImageUrl != null && secondarySealImageUrl.isNotEmpty) {
      if (secondarySealImageUrl == sealImageUrl && sealImage != null) {
        secondarySealImage = sealImage;
      } else {
        final bytes = await AppImageCache.getImageBytes(secondarySealImageUrl);
        if (bytes != null) {
          secondarySealImage = pw.MemoryImage(bytes);
        }
      }
    }

    final patient =
        patientInfo ??
        PatientInfo(
          name: 'Paciente #${order.patientId}',
          dateOfBirth: 0,
          gender: '',
        );

    final split = CurvaGlucosaHelper.splitResults(order);
    final maxVal = split.points
        .map((p) => p.numericValue ?? 0.0)
        .fold<double>(400.0, math.max);
    final yMax = maxVal <= 400.0 ? 400.0 : ((maxVal / 100.0).ceil() * 100.0);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildHeader(headerImage),
              pw.SizedBox(height: 12),
              _buildPatientAndCodeRow(patient, formattedDate),
              pw.SizedBox(height: 18),
              _buildGlucoseChart(split.points, yMax),
              pw.SizedBox(height: 18),
              _buildSummaryTable(split.points),
              pw.Spacer(),
              _buildSignatureAndFooter(
              effectiveSigner,
              sealImage,
              secondarySigner,
              secondarySealImage,
            ),
            ],
          );
        },
      ),
    );

    if (split.others.isNotEmpty) {
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          build: (_) => [
            pw.Text(
              'Pruebas Adicionales de la Orden',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            _buildRemainingResultsTable(split.others),
          ],
        ),
      );
    }

    return doc;
  }

  pw.Widget _buildHeader(pw.MemoryImage? headerImage) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Row(
          children: [
            if (headerImage != null) ...[
              pw.Image(headerImage, height: 42, fit: pw.BoxFit.contain),
              pw.SizedBox(width: 10),
            ],
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  branch.name,
                  style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
                ),
                if (branch.address.trim().isNotEmpty)
                  pw.Text(
                    branch.address.trim(),
                    style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                  ),
              ],
            ),
          ],
        ),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF0F4C81),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
          ),
          child: pw.Text(
            'Curva de Glucosa 2h (3 pts)',
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ),
      ],
    );
  }

  pw.Widget _buildPatientAndCodeRow(PatientInfo patient, String formattedDate) {
    final shortId = order.id.length > 8
        ? order.id.substring(order.id.length - 8).toUpperCase()
        : order.id.toUpperCase();
    final doctorName = doctorInfo?.name.trim().isNotEmpty == true
        ? doctorInfo!.name.trim()
        : 'Particular / Sin médico';

    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromInt(0xFFF8FAFC),
        border: pw.Border.all(color: PdfColor.fromInt(0xFFE2E8F0), width: 0.8),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            flex: 3,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'PACIENTE: ${patient.name.toUpperCase()}',
                  style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'DOCTOR  : ${doctorName.toUpperCase()}',
                  style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey800),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            flex: 2,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'CÓDIGO: $shortId',
                  style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'FECHA : $formattedDate',
                  style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey800),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildGlucoseChart(List<CurvePointData> points, double yMax) {
    const totalW = 520.0;
    const totalH = 260.0;
    const leftPad = 64.0;
    const rightPad = 20.0;
    const topPad = 22.0;
    const bottomPad = 32.0;

    const plotW = totalW - leftPad - rightPad;
    const plotH = totalH - topPad - bottomPad;

    return pw.SizedBox(
      width: totalW,
      height: totalH,
      child: pw.Stack(
        children: [
          pw.CustomPaint(
            size: const PdfPoint(totalW, totalH),
            painter: (PdfGraphics canvas, PdfPoint size) {
              const plotBottom = bottomPad;

              canvas
                ..setFillColor(PdfColor.fromInt(0xFFF8FAFC))
                ..drawRRect(leftPad, plotBottom, plotW, plotH, 6, 6)
                ..fillPath();

              canvas
                ..setStrokeColor(PdfColor.fromInt(0xFFE2E8F0))
                ..setLineWidth(0.9)
                ..drawRRect(leftPad, plotBottom, plotW, plotH, 6, 6)
                ..strokePath();

              // Líneas horizontales suaves
              canvas
                ..setStrokeColor(PdfColor.fromInt(0xFFE2E8F0))
                ..setLineWidth(0.7);
              for (var i = 1; i < 4; i++) {
                final y = plotBottom + (i / 4.0) * plotH;
                canvas
                  ..moveTo(leftPad, y)
                  ..lineTo(leftPad + plotW, y)
                  ..strokePath();
              }

              final coords = <PdfPoint?>[];
              for (var i = 0; i < 3; i++) {
                final x = leftPad + plotW * ((i + 0.5) / 3.0);
                canvas
                  ..setStrokeColor(PdfColor.fromInt(0xFFF1F5F9))
                  ..setLineWidth(0.8)
                  ..moveTo(x, plotBottom)
                  ..lineTo(x, plotBottom + plotH)
                  ..strokePath();

                final val = points[i].numericValue;
                if (val != null) {
                  final clamped = val.clamp(0.0, yMax);
                  final y = plotBottom + (clamped / yMax) * plotH;
                  coords.add(PdfPoint(x, y));
                } else {
                  coords.add(null);
                }
              }

              final validPts = coords.whereType<PdfPoint>().toList();
              if (validPts.length >= 2) {
                canvas
                  ..setFillColor(PdfColor.fromInt(0xFFEFF6FF))
                  ..moveTo(validPts.first.x, plotBottom);
                for (final pt in validPts) {
                  canvas.lineTo(pt.x, pt.y);
                }
                canvas
                  ..lineTo(validPts.last.x, plotBottom)
                  ..closePath()
                  ..fillPath();
              }

              // Curva azul clínica
              canvas
                ..setStrokeColor(PdfColor.fromInt(0xFF1D4ED8))
                ..setLineWidth(2.2);
              PdfPoint? prev;
              for (final pt in coords) {
                if (pt != null) {
                  if (prev != null) {
                    canvas
                      ..moveTo(prev.x, prev.y)
                      ..lineTo(pt.x, pt.y)
                      ..strokePath();
                  }
                  prev = pt;
                }
              }

              // Nodos circulares con halo blanco
              for (var i = 0; i < 3; i++) {
                final pt = coords[i];
                if (pt == null) continue;
                final elevated = _isElevated(i, points[i].numericValue);
                final color = elevated
                    ? PdfColor.fromInt(0xFFDC2626)
                    : PdfColor.fromInt(0xFF1D4ED8);

                canvas
                  ..setFillColor(PdfColors.white)
                  ..drawEllipse(pt.x, pt.y, 6, 6)
                  ..fillPath()
                  ..setFillColor(color)
                  ..drawEllipse(pt.x, pt.y, 4.2, 4.2)
                  ..fillPath();
              }
            },
          ),
          // Etiqueta eje Y
          pw.Positioned(
            left: 2,
            top: topPad + plotH / 2 - 12,
            child: pw.Transform.rotateBox(
              angle: math.pi / 2,
              child: pw.Text(
                'Glucosa (mg/dL)',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromInt(0xFF475569),
                ),
              ),
            ),
          ),
          // Valores eje Y
          for (var i = 0; i <= 4; i++)
            pw.Positioned(
              left: 18,
              top: topPad + plotH * (1 - i / 4.0) - 5,
              child: pw.SizedBox(
                width: 38,
                child: pw.Text(
                  (yMax * (i / 4.0)).toStringAsFixed(0),
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColor.fromInt(0xFF64748B),
                  ),
                ),
              ),
            ),
          // Etiquetas eje X
          for (var i = 0; i < 3; i++)
            pw.Positioned(
              left: leftPad + plotW * ((i + 0.5) / 3.0) - 30,
              top: topPad + plotH + 8,
              child: pw.SizedBox(
                width: 60,
                child: pw.Text(
                  points[i].shortLabel,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColor.fromInt(0xFF334155),
                  ),
                ),
              ),
            ),
          // Pills numéricos sobre puntos
          for (var i = 0; i < 3; i++)
            if (points[i].numericValue != null)
              pw.Positioned(
                left: leftPad + plotW * ((i + 0.5) / 3.0) - 28,
                top: topPad +
                    plotH *
                        (1 - (points[i].numericValue!.clamp(0.0, yMax) / yMax)) -
                    20,
                child: pw.Container(
                  width: 56,
                  padding: const pw.EdgeInsets.symmetric(vertical: 2),
                  decoration: pw.BoxDecoration(
                    color: _isElevated(i, points[i].numericValue)
                        ? PdfColor.fromInt(0xFFFEF2F2)
                        : PdfColor.fromInt(0xFFEFF6FF),
                    border: pw.Border.all(
                      color: _isElevated(i, points[i].numericValue)
                          ? PdfColor.fromInt(0xFFFCA5A5)
                          : PdfColor.fromInt(0xFFBFDBFE),
                      width: 0.6,
                    ),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                  ),
                  child: pw.Text(
                    '${points[i].numericValue!.toStringAsFixed(points[i].numericValue!.truncateToDouble() == points[i].numericValue! ? 0 : 1)} mg/dL',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 7.5,
                      fontWeight: pw.FontWeight.bold,
                      color: _isElevated(i, points[i].numericValue)
                          ? PdfColor.fromInt(0xFFB91C1C)
                          : PdfColor.fromInt(0xFF1D4ED8),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  pw.Widget _buildSummaryTable(List<CurvePointData> points) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColor.fromInt(0xFFE2E8F0), width: 0.6),
      columnWidths: const {
        0: pw.FlexColumnWidth(2.0),
        1: pw.FlexColumnWidth(1.2),
        2: pw.FlexColumnWidth(0.9),
        3: pw.FlexColumnWidth(1.5),
        4: pw.FlexColumnWidth(1.2),
      },
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFF8FAFC)),
          children: [
            _cell('Tiempo', bold: true, color: PdfColor.fromInt(0xFF475569)),
            _cell('Resultado', bold: true, color: PdfColor.fromInt(0xFF475569)),
            _cell('Unidad', bold: true, color: PdfColor.fromInt(0xFF475569)),
            _cell('Referencia', bold: true, color: PdfColor.fromInt(0xFF475569)),
            _cell('Estado', bold: true, color: PdfColor.fromInt(0xFF475569)),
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
          final statusText = p.numericValue == null
              ? 'Pendiente'
              : (elevated ? 'Elevado' : 'Normal');

          return pw.TableRow(
            children: [
              _cell(p.shortLabel, bold: true),
              _cell(
                valStr,
                bold: p.numericValue != null,
                color: elevated ? PdfColor.fromInt(0xFFDC2626) : null,
              ),
              _cell(unit),
              _cell(ref),
              _cell(
                statusText,
                bold: true,
                color: p.numericValue == null
                    ? PdfColors.grey600
                    : (elevated
                          ? PdfColor.fromInt(0xFFB91C1C)
                          : PdfColor.fromInt(0xFF15803D)),
              ),
            ],
          );
        }),
      ],
    );
  }

  pw.Widget _cell(String text, {bool bold = false, PdfColor? color}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color ?? PdfColors.black,
        ),
      ),
    );
  }

  pw.Widget _buildRemainingResultsTable(List<OrderTestResult> others) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            _cell('Parámetro', bold: true),
            _cell('Resultado', bold: true),
            _cell('Unidad', bold: true),
          ],
        ),
        ...others.map(
          (r) => pw.TableRow(
            children: [
              _cell(r.parameterName),
              _cell(r.resultValue ?? '-'),
              _cell(r.unitOfMeasure),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildSignatureAndFooter(
    BioanalystInfo? effectiveSigner,
    pw.MemoryImage? sealImage,
    BioanalystInfo? secondSigner,
    pw.MemoryImage? secondarySealImage,
  ) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Expanded(
          child: pw.Text(
            branch.phone.trim().isNotEmpty
                ? 'Tel: ${branch.phone.trim()}${branch.email?.trim().isNotEmpty == true ? ' | ${branch.email!.trim()}' : ''}'
                : (branch.email?.trim() ?? ''),
            style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
          ),
        ),
        pw.SizedBox(width: 12),
        if (secondSigner == null)
          _buildPdfSignerBlock(effectiveSigner, sealImage, lineWidth: 150)
        else
          pw.Row(
            mainAxisSize: pw.MainAxisSize.min,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              _buildPdfSignerBlock(effectiveSigner, sealImage, lineWidth: 125),
              pw.SizedBox(width: 14),
              _buildPdfSignerBlock(secondSigner, secondarySealImage, lineWidth: 125),
            ],
          ),
      ],
    );
  }

  pw.Widget _buildPdfSignerBlock(
    BioanalystInfo? effectiveSigner,
    pw.MemoryImage? sealImage, {
    double lineWidth = 150,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (sealImage != null)
          pw.Image(sealImage, height: 34, fit: pw.BoxFit.contain)
        else
          pw.SizedBox(height: 26),
        pw.Container(width: lineWidth, height: 0.7, color: PdfColors.black),
        pw.SizedBox(height: 2),
        pw.Text(
          effectiveSigner?.name.trim().isNotEmpty == true
              ? effectiveSigner!.name.trim()
              : 'Responsable de Laboratorio',
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
        ),
        if (effectiveSigner?.title.trim().isNotEmpty == true)
          pw.Text(
            effectiveSigner!.title.trim(),
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
          ),
      ],
    );
  }
}
