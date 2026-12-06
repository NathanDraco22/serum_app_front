import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:serum_business/serum_business.dart';
import '../../../../tools/cache/app_image_cache.dart';
import '../../../formatters/thousands_separator_input_formatter.dart';
import '../pdf_font_helper.dart';
import '../pdf_template.dart';
import 'clinical_order_study_group.dart';

class SingleClinicalOrderTemplate implements PdfTemplate {
  final OrderInDb order;
  final BranchInDb branch;
  final PatientInfo? patientInfo;
  final DoctorInfo? doctorInfo;
  final BioanalystInfo? signer;
  final BioanalystInfo? secondarySigner;

  SingleClinicalOrderTemplate({
    required this.order,
    required this.branch,
    PatientInfo? patientInfo,
    DoctorInfo? doctorInfo,
    BioanalystInfo? signer,
    this.secondarySigner,
  }) : patientInfo = patientInfo ?? order.patientInfo,
       doctorInfo = doctorInfo ?? order.doctorInfo,
       signer = signer ?? branch.bioanalyst;

  String _formatGender(String gender) {
    final g = gender.trim().toLowerCase();
    if (g == 'm' || g == 'male' || g == 'masculino') return 'Masculino';
    if (g == 'f' || g == 'female' || g == 'femenino') return 'Femenino';
    return gender;
  }

  int? get _patientAgeInDays {
    final patient =
        patientInfo ??
        PatientInfo(
          name: 'Paciente #${order.patientId}',
          dateOfBirth: 0,
          gender: '',
        );
    return ReferenceValueResolver.tryAgeInDaysAt(
      dateOfBirthMs: patient.dateOfBirth,
      referenceDateMs: order.createdAt,
      fallbackAgeYears: patient.explicitAge,
    );
  }

  ClinicalEvaluationResult _evaluate(OrderTestResult r) {
    final patient =
        patientInfo ??
        PatientInfo(
          name: 'Paciente #${order.patientId}',
          dateOfBirth: 0,
          gender: '',
        );
    return const ClinicalEvaluationService().evaluate(
      ClinicalEvaluationInput(
        dateOfBirthMs: patient.dateOfBirth,
        explicitAgeYears: patient.explicitAge,
        referenceDateMs: order.createdAt,
        gender: patient.gender,
        dataType: r.dataType,
        resultValue: r.resultValue,
        expectedQualitativeValue: r.expectedQualitativeValue,
        referenceValues: r.referenceValues,
      ),
    );
  }

  /// Resuelve la edad en días usada para elegir el rango de referencia.
  ///
  /// Si el paciente no tiene fecha de nacimiento ni edad explícita, devuelve
  /// `null`: no se debe asumir una edad ni aplicar rangos por edad/género.
  static int? resolveReferenceAgeInDays({
    required PatientInfo? patient,
    required int? exactAgeInDays,
  }) {
    final hasAgeData = patient != null && (patient.dateOfBirth != 0 || patient.explicitAge != null);
    return hasAgeData ? exactAgeInDays : null;
  }

  /// Construye la etiqueta principal de referencia para un resultado.
  ///
  /// En numéricos sin rango aplicable la advertencia tiene prioridad sobre
  /// cualquier `referenceText`; el texto explicativo se conserva como segunda
  /// línea para no perder la escala del catálogo.
  static String resolveReferenceLabel({
    required String dataType,
    required String referenceText,
    required String unitOfMeasure,
    required String? expectedQualitativeValue,
    required ReferenceValue? reference,
    bool hasDemographics = true,
  }) {
    final customReference = referenceText.trim();

    if (dataType == 'numeric') {
      if (reference == null) {
        final message = hasDemographics
            ? 'Sin rango para esta edad/género'
            : 'Sin datos demográficos';
        return customReference.isNotEmpty ? '$message\n$customReference' : message;
      }
      if (customReference.isNotEmpty) return customReference;
      final unitSuffix = unitOfMeasure.isNotEmpty ? ' $unitOfMeasure' : '';
      return '${reference.minValue} - ${reference.maxValue}$unitSuffix';
    }

    if (customReference.isNotEmpty) return customReference;

    if (dataType == 'qualitative' || dataType == 'boolean') {
      if (expectedQualitativeValue != null && expectedQualitativeValue.isNotEmpty) {
        return 'Esperado: $expectedQualitativeValue';
      }
      return 'Negativo';
    }

    if (expectedQualitativeValue != null && expectedQualitativeValue.isNotEmpty) {
      return expectedQualitativeValue;
    }
    return '-';
  }

  String _resolveReferenceText(OrderTestResult r) {
    final evaluation = _evaluate(r);

    return resolveReferenceLabel(
      dataType: r.dataType,
      referenceText: r.referenceText,
      unitOfMeasure: r.unitOfMeasure,
      expectedQualitativeValue: r.expectedQualitativeValue,
      reference: evaluation.reference,
      hasDemographics: evaluation.hasDemographics,
    );
  }

  /// Evalúa la alerta de un resultado para el informe impreso.
  ///
  /// No consulta `result.alertFlag`: la alerta se recalcula con el valor actual
  /// y el rango resuelto. `ABNORMAL` se representa con `*` en el PDF.
  static String? resolveResultAlert({
    required OrderTestResult result,
    required ReferenceValue? reference,
  }) {
    final flag = ClinicalAlertEvaluator.evaluateResult(
      dataType: result.dataType,
      resultValue: result.resultValue,
      expectedQualitativeValue: result.expectedQualitativeValue,
      reference: reference,
    );

    return flag == 'ABNORMAL' ? '*' : flag;
  }

  String? _resolveAlertFlag(OrderTestResult r) {
    final flag = _evaluate(r).alertFlag;
    return flag == 'ABNORMAL' ? '*' : flag;
  }

  /// Construye el indicador de alerta con la letra y un triángulo vectorial.
  ///
  /// La fuente OpenSans usada por el PDF no incluye los glifos `▲`/`▼`, por lo
  /// que el triángulo se dibuja con [pw.Polygon] para garantizar su impresión.
  pw.Widget _buildPdfAlertFlag(String flag) {
    final alertColor = PdfColor.fromHex('#D32F2F');
    final isHigh = flag == 'H';
    final isLow = flag == 'L';

    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          flag,
          style: pw.TextStyle(
            fontSize: 10,
            fontWeight: pw.FontWeight.bold,
            color: alertColor,
          ),
        ),
        if (isHigh || isLow) ...[
          pw.SizedBox(width: 2),
          pw.SizedBox(
            width: 6,
            height: 6,
            child: pw.Polygon(
              points: isHigh
                  ? const [
                      PdfPoint(3, 0),
                      PdfPoint(6, 6),
                      PdfPoint(0, 6),
                    ]
                  : const [
                      PdfPoint(3, 6),
                      PdfPoint(6, 0),
                      PdfPoint(0, 0),
                    ],
              fillColor: alertColor,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Future<pw.Document> buildDocument() async {
    await PdfFontHelper.ensureInitialized();
    final doc = pw.Document();

    final orderDate = DateTime.fromMillisecondsSinceEpoch(order.createdAt);
    final formattedDate =
        '${DateTimeTool.formatddMMyy(orderDate)} ${DateTimeTool.formatHHmm(orderDate)}';

    pw.MemoryImage? headerImage;
    pw.MemoryImage? watermarkImage;
    pw.MemoryImage? sealImage;
    pw.MemoryImage? secondarySealImage;

    final isIsoLogo = branch.isoLogoUrl != null && branch.isoLogoUrl!.isNotEmpty;
    final headerImageUrl = branch.effectiveIsoLogo;
    final watermarkImageUrl = branch.effectiveLogo ?? branch.effectiveIsoLogo;
    final effectiveSigner = signer ?? branch.bioanalyst;
    final sealImageUrl = effectiveSigner?.sealUrl;
    final secondarySealImageUrl = secondarySigner?.sealUrl;

    if (headerImageUrl != null && headerImageUrl.isNotEmpty) {
      final bytes = await AppImageCache.getImageBytes(headerImageUrl);
      if (bytes != null) {
        headerImage = pw.MemoryImage(bytes);
      }
    }

    if (watermarkImageUrl != null && watermarkImageUrl.isNotEmpty) {
      if (watermarkImageUrl == headerImageUrl && headerImage != null) {
        watermarkImage = headerImage;
      } else {
        final bytes = await AppImageCache.getImageBytes(watermarkImageUrl);
        if (bytes != null) {
          watermarkImage = pw.MemoryImage(bytes);
        }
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

    final pageTheme = pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 36, vertical: 26),
      buildBackground: (pw.Context context) {
        final bgImage = watermarkImage ?? headerImage;
        if (bgImage == null) return pw.SizedBox();
        return pw.FullPage(
          ignoreMargins: true,
          child: pw.Center(
            child: pw.Opacity(
              opacity: 0.08,
              child: pw.Image(
                bgImage,
                width: 280,
                fit: pw.BoxFit.contain,
              ),
            ),
          ),
        );
      },
    );

    final patient =
        patientInfo ??
        PatientInfo(
          name: 'Paciente #${order.patientId}',
          dateOfBirth: 0,
          gender: '',
        );
    final genderStr = _formatGender(patient.gender);

    doc.addPage(
      pw.MultiPage(
        pageTheme: pageTheme,
        header: (pw.Context context) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 8),
            child: _buildHeader(formattedDate, headerImage, isIsoLogo),
          );
        },
        footer: (pw.Context context) {
          return _buildFooter(context);
        },
        build: (pw.Context context) {
          return [
            _buildPatientAndDoctorInfo(patient, genderStr),
            pw.SizedBox(height: 14),
            _buildClinicalResultsSection(),
            pw.SizedBox(height: 20),
            _buildSignatureAndNotes(sealImage, secondarySealImage),
          ];
        },
      ),
    );

    return doc;
  }

  pw.Widget _buildHeader(String formattedDate, pw.MemoryImage? headerImage, bool isIsoLogo) {
    final shortId = order.id.length > 8
        ? order.id.substring(order.id.length - 8).toUpperCase()
        : order.id.toUpperCase();

    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          flex: 6,
          child: isIsoLogo && headerImage != null
              ? pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Container(
                      height: 48,
                      margin: const pw.EdgeInsets.only(bottom: 6),
                      child: pw.Image(headerImage, fit: pw.BoxFit.contain),
                    ),
                    if (branch.address.isNotEmpty)
                      pw.Text(
                        branch.address,
                        style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                      ),
                    pw.Row(
                      children: [
                        if (branch.phone.isNotEmpty)
                          pw.Text(
                            'Tel: ${branch.phone}',
                            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                          ),
                        if (branch.phone.isNotEmpty &&
                            branch.email != null &&
                            branch.email!.isNotEmpty)
                          pw.Text(
                            ' | ',
                            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey500),
                          ),
                        if (branch.email != null && branch.email!.isNotEmpty)
                          pw.Text(
                            branch.email!,
                            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                          ),
                      ],
                    ),
                  ],
                )
              : pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    if (headerImage != null) ...[
                      pw.Container(
                        width: 48,
                        height: 48,
                        margin: const pw.EdgeInsets.only(right: 12),
                        child: pw.Image(headerImage, fit: pw.BoxFit.contain),
                      ),
                    ],
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            branch.displayName.toUpperCase(),
                            style: pw.TextStyle(
                              fontSize: 14,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blueGrey900,
                            ),
                          ),
                          if (branch.address.isNotEmpty)
                            pw.Text(
                              branch.address,
                              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                            ),
                          if (branch.phone.isNotEmpty)
                            pw.Text(
                              'Teléfono: ${branch.phone}',
                              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                            ),
                          if (branch.email != null && branch.email!.isNotEmpty)
                            pw.Text(
                              'Email: ${branch.email!}',
                              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        pw.Expanded(
          flex: 4,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'INFORME DE RESULTADOS',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blueGrey800,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Folio: #$shortId',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
              ),
              pw.Text(
                'Fecha: $formattedDate',
                style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildPatientAndDoctorInfo(
    PatientInfo patient,
    String genderStr,
  ) {
    final doctor = doctorInfo;
    final patientAgeLabel = _patientAgeInDays != null
        ? ReferenceValueResolver.formatAgeDays(_patientAgeInDays!)
        : 'N/D';

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
          bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
        ),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          // Datos del Paciente
          pw.Expanded(
            flex: 5,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (order.patientId.isNotEmpty)
                  _buildCompactInfoLine('Código Paciente:', '#${order.patientId}'),
                _buildCompactInfoLine('Paciente:', patient.name, isBold: true),
                _buildCompactInfoLine(
                  'Edad / Sexo:',
                  '$patientAgeLabel | $genderStr',
                ),
                if (patient.cardId != null && patient.cardId!.isNotEmpty)
                  _buildCompactInfoLine('Identificación:', patient.cardId!),
              ],
            ),
          ),
          pw.SizedBox(width: 12),
          // Datos del Médico Referente
          pw.Expanded(
            flex: 5,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _buildCompactInfoLine(
                  'Médico:',
                  doctor?.name ?? 'Particular / Sin médico asignado',
                  isBold: true,
                ),
                if (doctor != null && doctor.specialty.isNotEmpty)
                  _buildCompactInfoLine('Especialidad:', doctor.specialty),
                if (doctor != null && doctor.cardId != null && doctor.cardId!.isNotEmpty)
                  _buildCompactInfoLine('Colegiatura:', doctor.cardId!),
              ],
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildCompactInfoLine(String label, String value, {bool isBold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 76,
            child: pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildClinicalResultsSection() {
    final studyGroups = ClinicalOrderGrouper.groupResultsByStudy(order);
    final overallArea = ClinicalOrderGrouper.determineOverallClinicalArea(studyGroups);

    pw.TableRow buildPdfTableRow(OrderTestResult r, bool hasGroupHeader) {
      final alertFlag = _resolveAlertFlag(r);
      final hasAlert = alertFlag != null && alertFlag.isNotEmpty;
      final refText = _resolveReferenceText(r);
      final isTotalRow = r.parameterName.trim().toUpperCase() == 'TOTAL';
      final isSubParam = ClinicalOrderGrouper.isSubParameter(r);
      final double leftIndent = isSubParam
          ? (hasGroupHeader ? 22.0 : 14.0)
          : (hasGroupHeader ? 10.0 : 2.0);

      return pw.TableRow(
        decoration: isTotalRow
            ? const pw.BoxDecoration(
                border: pw.Border(
                  top: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
                ),
              )
            : null,
        children: [
          // Nombre del parámetro con indentación
          pw.Padding(
            padding: pw.EdgeInsets.only(
              left: leftIndent,
              top: 3.0,
              bottom: 3.0,
              right: 4,
            ),
            child: pw.Text(
              r.parameterName,
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: isTotalRow ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: isSubParam ? PdfColors.grey900 : PdfColors.black,
              ),
            ),
          ),

          // Resultado con letra H / L y triángulo direccional en rojo
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3.0, horizontal: 2),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    r.dataType == 'numeric' && r.resultValue != null
                        ? ThousandsSeparatorInputFormatter.formatText(r.resultValue!)
                        : (r.resultValue ?? '-'),
                    style: pw.TextStyle(
                      fontSize: 10,
                      lineSpacing: 1.15,
                      fontWeight: hasAlert || isTotalRow
                          ? pw.FontWeight.bold
                          : pw.FontWeight.normal,
                      color: PdfColors.black,
                    ),
                  ),
                ),
                if (hasAlert) ...[
                  pw.SizedBox(width: 4),
                  _buildPdfAlertFlag(alertFlag),
                ],
              ],
            ),
          ),

          // Unidad de medida
          pw.Padding(
            padding: const pw.EdgeInsets.only(
              left: 8,
              top: 3.0,
              bottom: 3.0,
              right: 2,
            ),
            child: pw.Text(
              r.unitOfMeasure.isNotEmpty ? r.unitOfMeasure : '',
              style: const pw.TextStyle(
                fontSize: 8.5,
                color: PdfColors.grey800,
              ),
            ),
          ),

          // Valores de referencia (alineados a la derecha)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3.0, horizontal: 2),
            child: pw.Text(
              refText,
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(
                fontSize: refText.contains('\n') ? 8.5 : 9.0,
                lineSpacing: refText.contains('\n') ? 1.2 : 1.0,
                color: PdfColors.grey700,
              ),
            ),
          ),
        ],
      );
    }

    pw.Widget buildPdfTextResultBlock(OrderTestResult r, bool hasGroupHeader) {
      final hasContent = r.resultValue != null && r.resultValue!.trim().isNotEmpty;
      final displayValue = hasContent ? r.resultValue!.trim() : '-';
      final refText = _resolveReferenceText(r);
      final isSubParam = ClinicalOrderGrouper.isSubParameter(r);
      final double leftIndent = isSubParam
          ? (hasGroupHeader ? 22.0 : 14.0)
          : (hasGroupHeader ? 10.0 : 2.0);

      return pw.Padding(
        padding: pw.EdgeInsets.only(
          left: leftIndent,
          top: 4.0,
          bottom: 5.0,
          right: 2,
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              r.parameterName,
              style: const pw.TextStyle(
                fontSize: 9.5,
                color: PdfColors.black,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F9FAFB'),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(2)),
                border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
              ),
              child: pw.Text(
                displayValue,
                style: const pw.TextStyle(
                  fontSize: 9.0,
                  lineSpacing: 1.25,
                  color: PdfColors.black,
                ),
              ),
            ),
            if (refText.isNotEmpty && refText != '—' && refText != '-') ...[
              pw.SizedBox(height: 2),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 2),
                child: pw.Text(
                  'Criterio / Valor de Referencia: $refText',
                  style: pw.TextStyle(
                    fontSize: 8.0,
                    fontStyle: pw.FontStyle.italic,
                    lineSpacing: 1.15,
                    color: PdfColors.grey700,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    List<pw.Widget> buildStudySectionWidgets(
      ClinicalStudyGroup study,
      bool isFirst,
      bool isLast,
    ) {
      final List<pw.Widget> studyWidgets = [];

      // 1. Separador visual entre estudios
      if (!isFirst) {
        studyWidgets.add(pw.SizedBox(height: 12));
        studyWidgets.add(
          pw.Container(
            height: 0.8,
            color: PdfColor.fromHex('#B0BEC5'),
          ),
        );
        studyWidgets.add(pw.SizedBox(height: 10));
      }

      // 2. Nombre del Estudio (ej. BIOMETRÍA HEMÁTICA COMPLETA, EXAMEN GENERAL DE ORINA)
      studyWidgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 5),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Expanded(
                child: pw.Text(
                  study.studyTitle,
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.black,
                  ),
                ),
              ),
              if (studyGroups.length > 1 && study.clinicalArea != overallArea)
                pw.Text(
                  study.clinicalArea,
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColors.grey700,
                  ),
                ),
            ],
          ),
        ),
      );

      // 3. Encabezados de tabla si contiene pruebas tabulares
      if (study.hasTabularTests) {
        studyWidgets.add(
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(color: PdfColors.black, width: 0.8),
                bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
              ),
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  flex: 42,
                  child: pw.Text(
                    'Nombre del Test',
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.black,
                    ),
                  ),
                ),
                pw.Expanded(
                  flex: 31,
                  child: pw.Text(
                    'Resultado',
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.black,
                    ),
                  ),
                ),
                pw.Expanded(
                  flex: 27,
                  child: pw.Text(
                    'Valores de Referencia',
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.black,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        studyWidgets.add(pw.SizedBox(height: 5));
      }

      // 4. Subclasificaciones clínicas y resultados
      for (final entry in study.subclassificationGroups.entries) {
        final groupTitle = entry.key;
        final items = entry.value;
        final bool hasGroupHeader =
            groupTitle.isNotEmpty && groupTitle != study.studyTitle && groupTitle != overallArea;

        final List<pw.Widget> groupWidgets = [];
        List<OrderTestResult> currentTabularChunk = [];

        void flushTabularChunk() {
          if (currentTabularChunk.isEmpty) return;
          final chunk = List<OrderTestResult>.from(currentTabularChunk);
          currentTabularChunk.clear();
          groupWidgets.add(
            pw.Table(
              columnWidths: {
                0: const pw.FlexColumnWidth(4.2),
                1: const pw.FlexColumnWidth(1.8),
                2: const pw.FlexColumnWidth(1.3),
                3: const pw.FlexColumnWidth(2.7),
              },
              children: chunk.map((r) => buildPdfTableRow(r, hasGroupHeader)).toList(),
            ),
          );
        }

        for (final r in items) {
          if (ClinicalOrderGrouper.shouldRenderInTable(r)) {
            currentTabularChunk.add(r);
          } else {
            flushTabularChunk();
            groupWidgets.add(buildPdfTextResultBlock(r, hasGroupHeader));
          }
        }
        flushTabularChunk();

        studyWidgets.add(
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (hasGroupHeader) ...[
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.symmetric(vertical: 2.5, horizontal: 5),
                  margin: const pw.EdgeInsets.only(top: 4, bottom: 2),
                  decoration: pw.BoxDecoration(
                    color: PdfColor.fromHex('#F4F6F6'),
                    borderRadius: pw.BorderRadius.circular(2),
                  ),
                  child: pw.Text(
                    groupTitle,
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blueGrey900,
                    ),
                  ),
                ),
              ],
              ...groupWidgets,
              pw.SizedBox(height: 2),
            ],
          ),
        );
      }

      return studyWidgets;
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // 1. Encabezado de área clínica general
        pw.Text(
          overallArea,
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.black,
            letterSpacing: 0.5,
          ),
        ),
        pw.SizedBox(height: 3),
        pw.Container(
          height: 1.2,
          color: PdfColors.black,
        ),
        pw.SizedBox(height: 8),

        // 2. Renderizar cada estudio clínico con sus clasificaciones y separadores
        for (int i = 0; i < studyGroups.length; i++) ...[
          ...buildStudySectionWidgets(
            studyGroups[i],
            i == 0,
            i == studyGroups.length - 1,
          ),
        ],
      ],
    );
  }

  pw.Widget _buildSignatureAndNotes(
    pw.MemoryImage? sealImage,
    pw.MemoryImage? secondarySealImage,
  ) {
    final effectiveSigner = signer ?? branch.bioanalyst;
    final second = secondarySigner;
    final hasClinicalNotes = order.notes != null && order.notes!.trim().isNotEmpty;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        if (hasClinicalNotes) ...[
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            margin: const pw.EdgeInsets.only(bottom: 8),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#F8F9FA'),
              border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
              borderRadius: pw.BorderRadius.circular(3),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'OBSERVACIONES / NOTAS CLÍNICAS:',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blueGrey900,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  order.notes!.trim(),
                  style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.black),
                ),
              ],
            ),
          ),
        ],
        pw.SizedBox(height: 10),
        if (second == null)
          pw.Center(child: _buildPdfSignerBlock(effectiveSigner, sealImage))
        else
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Expanded(child: _buildPdfSignerBlock(effectiveSigner, sealImage)),
              pw.SizedBox(width: 24),
              pw.Expanded(child: _buildPdfSignerBlock(second, secondarySealImage)),
            ],
          ),
      ],
    );
  }

  pw.Widget _buildPdfSignerBlock(
    BioanalystInfo? effectiveSigner,
    pw.MemoryImage? sealImage,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (sealImage != null) ...[
          pw.Transform.rotateBox(
            angle: -0.087, // ~ -5 grados de inclinación de tinta
            child: pw.Image(
              sealImage,
              width: 100,
              height: 75,
              fit: pw.BoxFit.contain,
            ),
          ),
          pw.SizedBox(height: 4),
        ] else ...[
          pw.SizedBox(height: 38), // Espacio para firma manuscrita y sello manual
        ],
        pw.Container(
          width: 190,
          height: 0.5,
          color: PdfColors.black,
        ),
        pw.SizedBox(height: 4),
        if (effectiveSigner != null && effectiveSigner.name.trim().isNotEmpty) ...[
          pw.Text(
            effectiveSigner.name.trim(),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          if (effectiveSigner.title.trim().isNotEmpty)
            pw.Text(
              effectiveSigner.title.trim(),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blueGrey800,
              ),
            ),
          if (effectiveSigner.code.trim().isNotEmpty)
            pw.Text(
              effectiveSigner.code.trim(),
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(
                fontSize: 7.5,
                color: PdfColors.grey700,
              ),
            ),
        ] else ...[
          pw.Text(
            'Responsable de Laboratorio',
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            'Firma y Sello de Validación',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ],
      ],
    );
  }

  pw.Widget _buildFooter(pw.Context context) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 8),
      padding: const pw.EdgeInsets.only(top: 4),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.grey300, width: 0.6),
        ),
      ),
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          // 1. Dirección física de la sucursal
          if (branch.address.trim().isNotEmpty) ...[
            pw.Text(
              branch.address.trim(),
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(
                fontSize: 8,
                color: PdfColors.black,
              ),
              maxLines: 1,
            ),
            pw.SizedBox(height: 3),
          ],

          // 2. Canales de contacto con iconos circulares (Facebook, WhatsApp, Email)
          _buildFooterContactItems(),

          pw.SizedBox(height: 3),

          // 3. Paginación alineada a la derecha
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Página ${context.pageNumber} de ${context.pagesCount}',
              style: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.grey700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildFooterContactItems() {
    final contactItems = <pw.Widget>[];

    // Facebook
    if (branch.facebook != null && branch.facebook!.trim().isNotEmpty) {
      contactItems.add(
        _buildContactItem(
          label: 'f',
          text: branch.facebook!.trim(),
          iconColor: PdfColors.blue700,
        ),
      );
    }

    // Teléfono / WhatsApp
    if (branch.phone.trim().isNotEmpty) {
      if (contactItems.isNotEmpty) contactItems.add(pw.SizedBox(width: 14));
      contactItems.add(
        _buildContactItem(
          label: 'W',
          text: branch.phone.trim(),
          iconColor: PdfColors.teal,
        ),
      );
    }

    // Correo electrónico
    if (branch.email != null && branch.email!.trim().isNotEmpty) {
      if (contactItems.isNotEmpty) contactItems.add(pw.SizedBox(width: 14));
      contactItems.add(
        _buildContactItem(
          label: '@',
          text: branch.email!.trim(),
          iconColor: PdfColors.blue500,
        ),
      );
    }

    if (contactItems.isEmpty) return pw.SizedBox();

    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.center,
      children: contactItems,
    );
  }

  pw.Widget _buildContactItem({
    required String label,
    required String text,
    required PdfColor iconColor,
  }) {
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Container(
          width: 12,
          height: 12,
          decoration: pw.BoxDecoration(
            color: iconColor,
            shape: pw.BoxShape.circle,
          ),
          alignment: pw.Alignment.center,
          child: pw.Text(
            label,
            style: pw.TextStyle(
              color: PdfColors.white,
              fontSize: 6.8,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.SizedBox(width: 4),
        pw.Text(
          text,
          style: const pw.TextStyle(
            fontSize: 7.8,
            color: PdfColors.black,
          ),
        ),
      ],
    );
  }
}
