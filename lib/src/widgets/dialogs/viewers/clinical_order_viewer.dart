import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:printing/printing.dart';
import 'package:serum_business/serum_business.dart';

import '../../../../config/service_locator.dart';
import '../../../cubits/app_session_cubit/app_session_cubit.dart';
import '../../../tools/exports/pdf/pdf_template.dart';
import '../../../tools/exports/pdf/templates/atopica_30i_helper.dart';
import '../../../tools/exports/pdf/templates/atopica_30i_pdf_template.dart';
import '../../../tools/exports/pdf/templates/clinical_order_pdf_template.dart';
import '../../../tools/exports/pdf/templates/clinical_order_study_group.dart';
import '../../../tools/exports/pdf/templates/curva_glucosa_helper.dart';
import '../../../tools/exports/pdf/templates/curva_glucosa_pdf_template.dart';
import '../../../tools/exports/pdf/templates/glucosuria_pdf_template.dart';
import '../../../tools/exports/pdf_export_tool.dart';
import '../../../tools/formatters/thousands_separator_input_formatter.dart';
import '../../common/app_cached_image.dart';
import 'order_envelope_viewer.dart';
import 'widgets/atopica_30i_special_view.dart';
import 'widgets/curva_glucosa_special_view.dart';
import 'widgets/glucosuria_special_view.dart';

Future<void> showClinicalOrderViewerDialog(
  BuildContext context,
  OrderInDb order, {
  PatientInfo? patientInfo,
  DoctorInfo? doctorInfo,
}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  SystemChannels.textInput.invokeMethod('TextInput.hide');

  // Obtener sucursal actual
  final appSession = sl<AppSessionCubit>();
  final branch =
      appSession.currentBranch ??
      BranchInDb(
        id: order.branchId.isNotEmpty ? order.branchId : 'BRANCH_DEFAULT',
        name: 'Laboratorio Clínico Serum',
        address: 'Sede Principal',
        phone: 'PBX: (505) 2222-0000',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );

  // Apertura INMEDIATA a 0 ms. No se espera ninguna llamada de red antes de abrir la pantalla.
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (context) {
        return ClinicalOrderViewer(
          order: order,
          branch: branch,
          patientInfo: patientInfo ?? order.patientInfo,
          doctorInfo: doctorInfo ?? order.doctorInfo,
        );
      },
    ),
  );
}

Future<void> showClinicalOrderViewerDialogFromId(
  BuildContext context,
  String orderId,
) async {
  FocusManager.instance.primaryFocus?.unfocus();
  SystemChannels.textInput.invokeMethod('TextInput.hide');

  final ordersRepo = context.read<OrdersRepository>();
  final order = await ordersRepo.getOrderById(orderId);

  if (!context.mounted) return;

  if (order == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se encontró la orden solicitada')),
    );
    return;
  }

  await showClinicalOrderViewerDialog(context, order);
}

class ClinicalOrderViewer extends StatefulWidget {
  const ClinicalOrderViewer({
    super.key,
    required this.order,
    required this.branch,
    this.patientInfo,
    this.doctorInfo,
  });

  final OrderInDb order;
  final BranchInDb branch;
  final PatientInfo? patientInfo;
  final DoctorInfo? doctorInfo;

  @override
  State<ClinicalOrderViewer> createState() => _ClinicalOrderViewerState();
}

class _ClinicalOrderViewerState extends State<ClinicalOrderViewer> {
  late PatientInfo? _patientInfo;
  late DoctorInfo? _doctorInfo;
  late List<BioanalystInfo> _selectedSigners;
  late List<SpecialReportFormat> _availableFormats;
  late SpecialReportFormat _selectedFormat;

  BioanalystInfo? get _primarySigner =>
      _selectedSigners.isNotEmpty ? _selectedSigners.first : widget.branch.bioanalyst;

  BioanalystInfo? get _secondarySigner =>
      _selectedSigners.length > 1 ? _selectedSigners[1] : null;

  static bool _isSameBioanalyst(BioanalystInfo a, BioanalystInfo b) {
    return identical(a, b) ||
        (a.name.trim() == b.name.trim() &&
            a.code.trim() == b.code.trim() &&
            a.title.trim() == b.title.trim());
  }

  @override
  void initState() {
    super.initState();
    _patientInfo = widget.patientInfo ?? widget.order.patientInfo;
    _doctorInfo = widget.doctorInfo ?? widget.order.doctorInfo;
    _selectedSigners = [
      if (widget.branch.bioanalyst != null) widget.branch.bioanalyst!,
    ];
    _availableFormats = SpecialReportRegistry.resolveAvailableFormats(widget.order);
    _selectedFormat = _availableFormats.first;

    // Solo si se trata de una orden previa que no guardó snapshots, resolver en background sin trabar la UI
    if (_patientInfo == null ||
        (_doctorInfo == null &&
            widget.order.doctorId != null &&
            widget.order.doctorId!.isNotEmpty)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _resolveMissingSnapshotsInBackground();
      });
    }
  }

  Future<void> _resolveMissingSnapshotsInBackground() async {
    final patientsRepo = context.read<PatientsRepository>();
    final doctorsRepo = context.read<DoctorsRepository>();

    if (_patientInfo == null) {
      try {
        final p = await patientsRepo.getPatientById(widget.order.patientId);
        if (p != null && mounted) {
          setState(() {
            _patientInfo = PatientInfo(
              name: p.name,
              dateOfBirth: p.dateOfBirth,
              gender: p.gender,
              phone: p.phone,
              address: p.address ?? '',
              cardId: p.cardId,
              email: p.email,
              age: p.explicitAge,
            );
          });
        }
      } catch (_) {}
    }

    if (_doctorInfo == null && widget.order.doctorId != null && widget.order.doctorId!.isNotEmpty) {
      try {
        final d = await doctorsRepo.getDoctorById(widget.order.doctorId!);
        if (d != null && mounted) {
          setState(() {
            _doctorInfo = DoctorInfo(
              name: d.name,
              specialty: d.specialty,
              phone: d.phone ?? '',
              cardId: d.cardId,
              email: d.email,
            );
          });
        }
      } catch (_) {}
    }
  }

  PdfTemplate _buildActiveTemplate() {
    final primary = _primarySigner;
    final secondary = _secondarySigner;
    if (_selectedFormat.id == SpecialReportFormat.atopica30i.id) {
      return Atopica30iPdfTemplate(
        order: widget.order,
        branch: widget.branch,
        patientInfo: _patientInfo,
        doctorInfo: _doctorInfo,
        signer: primary,
        secondarySigner: secondary,
      );
    }
    if (_selectedFormat.id == SpecialReportFormat.curvaGlucosa2h3pts.id) {
      return CurvaGlucosaPdfTemplate(
        order: widget.order,
        branch: widget.branch,
        patientInfo: _patientInfo,
        doctorInfo: _doctorInfo,
        signer: primary,
        secondarySigner: secondary,
      );
    }
    if (_selectedFormat.id == SpecialReportFormat.glucosuria2h3pts.id) {
      return GlucosuriaPdfTemplate(
        order: widget.order,
        branch: widget.branch,
        patientInfo: _patientInfo,
        doctorInfo: _doctorInfo,
        signer: primary,
        secondarySigner: secondary,
      );
    }
    return SingleClinicalOrderTemplate(
      order: widget.order,
      branch: widget.branch,
      patientInfo: _patientInfo,
      doctorInfo: _doctorInfo,
      signer: primary,
      secondarySigner: secondary,
    );
  }

  Future<void> _exportPdf(BuildContext context) async {
    final template = _buildActiveTemplate();
    final fileName =
        'orden_clinica_${widget.order.id.length > 8 ? widget.order.id.substring(widget.order.id.length - 8) : widget.order.id}.pdf';
    await PdfExportTool.export(template, fileName: fileName);
  }

  Future<void> _printDocument(BuildContext context) async {
    final template = _buildActiveTemplate();
    final doc = await template.buildDocument();
    await Printing.layoutPdf(
      onLayout: (_) => doc.save(),
      name: 'orden_clinica_${widget.order.id}.pdf',
    );
  }

  Future<void> _shareDocument(BuildContext context) async {
    final template = _buildActiveTemplate();
    final doc = await template.buildDocument();
    final fileName =
        'orden_clinica_${widget.order.id.length > 8 ? widget.order.id.substring(widget.order.id.length - 8) : widget.order.id}.pdf';
    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: fileName,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shortId = widget.order.id.length > 8
        ? widget.order.id.substring(widget.order.id.length - 8).toUpperCase()
        : widget.order.id.toUpperCase();

    final resolvedPatient =
        _patientInfo ??
        PatientInfo(
          name: 'Paciente #${widget.order.patientId}',
          dateOfBirth: 0,
          gender: '',
        );

    final auxBioList = widget.branch.auxBio ?? [];
    final hasAuxBio = auxBioList.isNotEmpty;

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      appBar: AppBar(
        title: Text('Informe Clínico - Folio #$shortId'),
        actions: [
          if (_availableFormats.length > 1) ...[
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: theme.colorScheme.secondary.withValues(alpha: 0.4),
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<SpecialReportFormat>(
                  value: _selectedFormat,
                  isDense: true,
                  icon: Icon(
                    Icons.arrow_drop_down,
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                  onChanged: (format) {
                    if (format == null) return;
                    setState(() {
                      _selectedFormat = format;
                    });
                  },
                  items: _availableFormats.map((f) {
                    return DropdownMenuItem<SpecialReportFormat>(
                      value: f,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            f.isSpecial ? Icons.auto_awesome_outlined : Icons.list_alt_outlined,
                            size: 16,
                            color: theme.colorScheme.onSecondaryContainer,
                          ),
                          const SizedBox(width: 6),
                          Text(f.label),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          if (hasAuxBio) ...[
            PopupMenuButton<void>(
              tooltip: 'Seleccionar Bioanalista Firmante (hasta 2)',
              itemBuilder: (context) {
                final candidates = <({BioanalystInfo info, String label, bool isTitular})>[
                  if (widget.branch.bioanalyst != null)
                    (
                      info: widget.branch.bioanalyst!,
                      label: '${widget.branch.bioanalyst!.name} (Titular)',
                      isTitular: true,
                    ),
                  ...auxBioList.map(
                    (aux) => (
                      info: aux.bioanalyst,
                      label:
                          '${aux.bioanalyst.name.isNotEmpty ? aux.bioanalyst.name : aux.user.name} (Auxiliar)',
                      isTitular: false,
                    ),
                  ),
                ];

                return [
                  PopupMenuItem<void>(
                    enabled: false,
                    padding: EdgeInsets.zero,
                    child: StatefulBuilder(
                      builder: (context, setMenuState) {
                        return ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 250, maxWidth: 320),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                                child: Text(
                                  'Firmantes (${_selectedSigners.length}/2)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                              ),
                              const Divider(height: 1),
                              ...candidates.map((candidate) {
                                final selectedIndex = _selectedSigners.indexWhere(
                                  (s) => _isSameBioanalyst(s, candidate.info),
                                );
                                final isSelected = selectedIndex != -1;
                                final canAddMore = _selectedSigners.length < 2;
                                final isEnabled = isSelected || canAddMore;

                                void toggleCandidate() {
                                  if (!isEnabled) return;
                                  setMenuState(() {
                                    setState(() {
                                      if (isSelected) {
                                        if (_selectedSigners.length > 1) {
                                          _selectedSigners.removeAt(selectedIndex);
                                        }
                                      } else if (_selectedSigners.length < 2) {
                                        _selectedSigners.add(candidate.info);
                                      }
                                    });
                                  });
                                }

                                return InkWell(
                                  onTap: isEnabled ? toggleCandidate : null,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      children: [
                                        Checkbox(
                                          value: isSelected,
                                          onChanged: isEnabled ? (_) => toggleCandidate() : null,
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        Icon(
                                          candidate.isTitular
                                              ? Icons.verified_user_outlined
                                              : Icons.badge_outlined,
                                          size: 18,
                                          color: isEnabled
                                              ? (candidate.isTitular
                                                    ? Colors.teal.shade700
                                                    : Colors.blue.shade700)
                                              : Colors.grey.shade400,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            candidate.label,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: candidate.isTitular
                                                  ? FontWeight.bold
                                                  : FontWeight.normal,
                                              color: isEnabled
                                                  ? Colors.black87
                                                  : Colors.grey.shade500,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ];
              },
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _selectedSigners.length > 1
                          ? Icons.group_outlined
                          : Icons.draw_outlined,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 190),
                      child: Text(
                        _selectedSigners.length > 1
                            ? '${_selectedSigners[0].name} + ${_selectedSigners[1].name}'
                            : (_primarySigner?.name.isNotEmpty == true
                                  ? _primarySigner!.name
                                  : 'Seleccionar Firmante'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_drop_down, size: 18, color: theme.colorScheme.primary),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          IconButton(
            tooltip: 'Exportar PDF (A4)',
            onPressed: () => _exportPdf(context),
            icon: const Icon(Icons.picture_as_pdf),
          ),
          IconButton(
            tooltip: 'Imprimir Sobre',
            onPressed: () => showOrderEnvelopeViewerDialog(
              context,
              widget.order,
              patientInfo: _patientInfo,
              doctorInfo: _doctorInfo,
            ),
            icon: const Icon(Icons.mail_outline),
          ),
          IconButton(
            tooltip: 'Imprimir Informe',
            onPressed: () => _printDocument(context),
            icon: const Icon(Icons.print),
          ),
          IconButton(
            tooltip: 'Compartir Informe',
            onPressed: () => _shareDocument(context),
            icon: const Icon(Icons.share),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 850),
              child: Card(
                elevation: 3,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.shade300),
                ),
                child: Stack(
                  children: [
                    Builder(
                      builder: (context) {
                        final watermarkImg =
                            widget.branch.effectiveLogo ?? widget.branch.effectiveIsoLogo;
                        if (watermarkImg == null || watermarkImg.isEmpty) {
                          return const SizedBox();
                        }

                        return Positioned.fill(
                          child: IgnorePointer(
                            child: Center(
                              child: Opacity(
                                opacity: 0.12,
                                child: AppCachedImage(
                                  imageUrl: watermarkImg,
                                  width: 340,
                                  fit: BoxFit.contain,
                                  fallbackWidget: const SizedBox(),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: ClinicalOrderViewerContent(
                        order: widget.order,
                        branch: widget.branch,
                        patientInfo: resolvedPatient,
                        doctorInfo: _doctorInfo,
                        signer: _primarySigner,
                        secondarySigner: _secondarySigner,
                        selectedFormat: _selectedFormat,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ClinicalOrderViewerContent extends StatelessWidget {
  const ClinicalOrderViewerContent({
    super.key,
    required this.order,
    required this.branch,
    required this.patientInfo,
    this.doctorInfo,
    this.signer,
    this.secondarySigner,
    this.selectedFormat = SpecialReportFormat.standard,
  });

  final OrderInDb order;
  final BranchInDb branch;
  final PatientInfo patientInfo;
  final DoctorInfo? doctorInfo;
  final BioanalystInfo? signer;
  final BioanalystInfo? secondarySigner;
  final SpecialReportFormat selectedFormat;

  String _formatGender(String gender) {
    final g = gender.trim().toLowerCase();
    if (g == 'm' || g == 'male' || g == 'masculino') return 'Masculino';
    if (g == 'f' || g == 'female' || g == 'femenino') return 'Femenino';
    return gender;
  }

  ClinicalEvaluationResult _evaluate(OrderTestResult r) {
    return const ClinicalEvaluationService().evaluate(
      ClinicalEvaluationInput(
        dateOfBirthMs: patientInfo.dateOfBirth,
        explicitAgeYears: patientInfo.explicitAge,
        referenceDateMs: order.createdAt,
        gender: patientInfo.gender,
        dataType: r.dataType,
        resultValue: r.resultValue,
        expectedQualitativeValue: r.expectedQualitativeValue,
        referenceValues: r.referenceValues,
      ),
    );
  }

  /// Construye el indicador de alerta con la letra y un triángulo direccional.
  ///
  /// `H` se acompaña de un triángulo hacia arriba y `L` de uno hacia abajo,
  /// ambos en rojo. `ABNORMAL` conserva el asterisco sin triángulo.
  Widget _buildAlertFlag(String flag) {
    const alertColor = Color(0xFFD32F2F);
    final isHigh = flag == 'H';
    final isLow = flag == 'L';

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          flag,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: alertColor,
          ),
        ),
        if (isHigh || isLow) ...[
          const SizedBox(width: 1),
          Icon(
            isHigh ? Icons.arrow_drop_up : Icons.arrow_drop_down,
            key: ValueKey('clinical-alert-arrow-$flag'),
            size: 18,
            color: alertColor,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final orderDate = DateTime.fromMillisecondsSinceEpoch(order.createdAt);
    final formattedDate =
        '${DateTimeTool.formatddMMyy(orderDate)} ${DateTimeTool.formatHHmm(orderDate)}';
    final patientAgeInDays = ReferenceValueResolver.tryAgeInDaysAt(
      dateOfBirthMs: patientInfo.dateOfBirth,
      referenceDateMs: order.createdAt,
      fallbackAgeYears: patientInfo.explicitAge,
    );
    final genderStr = _formatGender(patientInfo.gender);
    final patientAgeLabel = patientAgeInDays != null
        ? ReferenceValueResolver.formatAgeDays(patientAgeInDays)
        : 'N/D';
    final shortId = order.id.length > 8
        ? order.id.substring(order.id.length - 8).toUpperCase()
        : order.id.toUpperCase();

    final totalPrice = order.totalPrice > 0 ? order.totalPrice : order.salePriceApplied;
    final isFullyPaid = order.isFullyPaid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Membrete de Laboratorio / Sucursal
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 6,
              child: Builder(
                builder: (context) {
                  final isIsoLogo = branch.isoLogoUrl != null && branch.isoLogoUrl!.isNotEmpty;
                  final headerImg = branch.effectiveIsoLogo;

                  if (isIsoLogo && headerImg != null && headerImg.isNotEmpty) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppCachedImage(
                          imageUrl: headerImg,
                          height: 48,
                          fit: BoxFit.contain,
                          alignment: Alignment.centerLeft,
                          fallbackWidget: Text(
                            branch.displayName.toUpperCase(),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue.shade900,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (branch.address.isNotEmpty)
                          Text(
                            'Dirección: ${branch.address}',
                            style: TextStyle(fontSize: 11, color: Colors.grey.shade800),
                          ),
                        Wrap(
                          spacing: 12,
                          children: [
                            if (branch.phone.isNotEmpty)
                              Text(
                                'Tel: ${branch.phone}',
                                style: TextStyle(fontSize: 11, color: Colors.grey.shade800),
                              ),
                            if (branch.email != null && branch.email!.isNotEmpty)
                              Text(
                                'Email: ${branch.email!}',
                                style: TextStyle(fontSize: 11, color: Colors.grey.shade800),
                              ),
                          ],
                        ),
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(8),
                              image: headerImg != null && headerImg.isNotEmpty
                                  ? DecorationImage(
                                      image: CachedNetworkImageProvider(headerImg),
                                      fit: BoxFit.contain,
                                    )
                                  : null,
                            ),
                            child: headerImg == null || headerImg.isEmpty
                                ? Icon(Icons.biotech, size: 28, color: Colors.blue.shade800)
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  branch.displayName.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blue.shade900,
                                  ),
                                ),
                                Text(
                                  'Laboratorio Clínico y Diagnóstico Especializado',
                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (branch.address.isNotEmpty)
                        Text(
                          'Dirección: ${branch.address}',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
                        ),
                      Wrap(
                        spacing: 12,
                        children: [
                          if (branch.phone.isNotEmpty)
                            Text(
                              'Teléfono: ${branch.phone}',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
                            ),
                          if (branch.email != null && branch.email!.isNotEmpty)
                            Text(
                              'Email: ${branch.email!}',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Text(
                      'INFORME CLÍNICO',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Folio: #$shortId',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Fecha: $formattedDate',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: order.status == 'completed'
                          ? Colors.green.shade50
                          : Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: order.status == 'completed'
                            ? Colors.green.shade300
                            : Colors.amber.shade300,
                      ),
                    ),
                    child: Text(
                      order.isInReview
                          ? 'EN REVISIÓN'
                          : order.status == 'completed'
                          ? 'FINALIZADA'
                          : order.status == 'cancelled'
                          ? 'CANCELADA'
                          : 'PENDIENTE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: order.status == 'completed'
                            ? Colors.green.shade800
                            : Colors.amber.shade900,
                      ),
                    ),
                  ),
                  if (order.isInReview || order.status == 'completed') ...[
                    const SizedBox(height: 4),
                    Builder(
                      builder: (context) {
                        if (order.isInReview) {
                          return Text(
                            'Estado: En revisión',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade700,
                              fontStyle: FontStyle.italic,
                            ),
                          );
                        }
                        final name = order.finalizedBy?.name.trim();
                        final hasName = name != null && name.isNotEmpty;
                        final formatted = order.finalizedAt != null
                            ? () {
                                final date = DateTime.fromMillisecondsSinceEpoch(
                                  order.finalizedAt!,
                                );
                                return '${DateTimeTool.formatddMMyy(date)} ${DateTimeTool.formatHHmm(date)}';
                              }()
                            : null;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              hasName ? 'Finalizado por: $name' : 'Estado: Finalizada',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade700,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                            if (formatted != null)
                              Text(
                                formatted,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: Colors.grey.shade600,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),
        const Divider(color: Colors.black54, thickness: 1.2),
        const SizedBox(height: 12),

        // 2. Ficha del Paciente y Médico Referente
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Datos del Paciente
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.person, size: 16, color: Colors.blue.shade900),
                        const SizedBox(width: 6),
                        Text(
                          'DATOS DEL PACIENTE',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (order.patientId.isNotEmpty)
                      _buildDataRow('Código Paciente:', '#${order.patientId}', isBold: true),
                    _buildDataRow('Nombre:', patientInfo.name, isBold: true),
                    _buildDataRow(
                      'Edad / Sexo:',
                      '$patientAgeLabel | $genderStr',
                    ),
                    if (patientInfo.cardId != null && patientInfo.cardId!.isNotEmpty)
                      _buildDataRow('Identificación:', patientInfo.cardId!),
                    if (patientInfo.phone.isNotEmpty) _buildDataRow('Teléfono:', patientInfo.phone),
                    if (patientInfo.address.isNotEmpty)
                      _buildDataRow('Dirección:', patientInfo.address),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Container(width: 1, height: 100, color: Colors.grey.shade300),
              const SizedBox(width: 16),
              // Datos del Médico Referente
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.medical_services_outlined,
                          size: 16,
                          color: Colors.blue.shade900,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'MÉDICO REFERENTE',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (doctorInfo != null) ...[
                      _buildDataRow('Médico:', doctorInfo!.name, isBold: true),
                      _buildDataRow('Especialidad:', doctorInfo!.specialty),
                      if (doctorInfo!.cardId != null && doctorInfo!.cardId!.isNotEmpty)
                        _buildDataRow('Colegiatura:', doctorInfo!.cardId!),
                      if (doctorInfo!.phone.isNotEmpty)
                        _buildDataRow('Contacto:', doctorInfo!.phone),
                    ] else ...[
                      _buildDataRow('Médico:', 'Particular / Sin médico asignado', isBold: true),
                      _buildDataRow('Atención:', 'Directa en ventanilla'),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 4. Encabezado de Área Clínica y Resultados Agrupados por Estudio
        if (selectedFormat.id == SpecialReportFormat.atopica30i.id) ...[
          Atopica30iSpecialView(order: order),
          if (Atopica30iHelper.splitResults(order).others.isNotEmpty) ...[
            const SizedBox(height: 20),
          ],
        ] else if (selectedFormat.id == SpecialReportFormat.curvaGlucosa2h3pts.id) ...[
          CurvaGlucosaSpecialView(order: order),
          if (CurvaGlucosaHelper.splitResults(order).others.isNotEmpty) ...[
            const SizedBox(height: 20),
          ],
        ] else if (selectedFormat.id == SpecialReportFormat.glucosuria2h3pts.id) ...[
          GlucosuriaSpecialView(order: order),
          if (Glucosuria2hHelper.splitResults(order).others.isNotEmpty) ...[
            const SizedBox(height: 20),
          ],
        ],
        if (!selectedFormat.isSpecial ||
            (selectedFormat.id == SpecialReportFormat.atopica30i.id &&
                Atopica30iHelper.splitResults(order).others.isNotEmpty) ||
            (selectedFormat.id == SpecialReportFormat.curvaGlucosa2h3pts.id &&
                CurvaGlucosaHelper.splitResults(order).others.isNotEmpty) ||
            (selectedFormat.id == SpecialReportFormat.glucosuria2h3pts.id &&
                Glucosuria2hHelper.splitResults(order).others.isNotEmpty))
          Builder(
            builder: (context) {
              final effectiveOrder =
                  selectedFormat.id == SpecialReportFormat.atopica30i.id
                  ? Atopica30iHelper.filterOrder(order, Atopica30iHelper.splitResults(order).others)
                  : selectedFormat.id == SpecialReportFormat.curvaGlucosa2h3pts.id
                  ? CurvaGlucosaHelper.filterOrder(order, CurvaGlucosaHelper.splitResults(order).others)
                  : selectedFormat.id == SpecialReportFormat.glucosuria2h3pts.id
                  ? Glucosuria2hHelper.filterOrder(order, Glucosuria2hHelper.splitResults(order).others)
                  : order;
              final studyGroups = ClinicalOrderGrouper.groupResultsByStudy(effectiveOrder);
              final overallArea = ClinicalOrderGrouper.determineOverallClinicalArea(studyGroups);

            TableRow buildTableRow(OrderTestResult r, bool hasGroupHeader) {
              final isNumeric = r.dataType == 'numeric';

              final evaluation = _evaluate(r);
              final resolvedRef = evaluation.reference;
              final computedFlag = evaluation.alertFlag;
              final alertFlag = computedFlag == 'ABNORMAL' ? '*' : computedFlag;
              final hasAlert = alertFlag != null;

              final customReference = r.referenceText.trim();
              String referenceText = '—';
              if (isNumeric) {
                if (resolvedRef == null) {
                  final message = evaluation.hasDemographics
                      ? 'Sin rango para esta edad/género'
                      : 'Sin datos demográficos';
                  referenceText = customReference.isNotEmpty
                      ? '$message\n$customReference'
                      : message;
                } else if (customReference.isNotEmpty) {
                  referenceText = customReference;
                } else {
                  final unit = r.unitOfMeasure.isNotEmpty ? ' ${r.unitOfMeasure}' : '';
                  referenceText = '${resolvedRef.minValue} - ${resolvedRef.maxValue}$unit';
                }
              } else if (customReference.isNotEmpty) {
                referenceText = customReference;
              } else if (r.dataType == 'boolean' && r.expectedQualitativeValue != null) {
                referenceText = 'Esperado: ${r.expectedQualitativeValue}';
              } else if (r.expectedQualitativeValue != null) {
                referenceText = r.expectedQualitativeValue!;
              }

              final isTotalRow = r.parameterName.trim().toUpperCase() == 'TOTAL';
              final isSubParam = ClinicalOrderGrouper.isSubParameter(r);
              final double leftIndent = isSubParam
                  ? (hasGroupHeader ? 28.0 : 20.0)
                  : (hasGroupHeader ? 12.0 : 4.0);

              return TableRow(
                decoration: isTotalRow
                    ? BoxDecoration(
                        border: Border(
                          top: BorderSide(color: Colors.grey.shade300, width: 0.8),
                        ),
                      )
                    : null,
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      left: leftIndent,
                      top: 4,
                      bottom: 4,
                      right: 4,
                    ),
                    child: Text(
                      r.parameterName,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: isTotalRow ? FontWeight.bold : FontWeight.normal,
                        color: isSubParam ? Colors.grey.shade900 : Colors.black87,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            isNumeric && r.resultValue != null
                                ? ThousandsSeparatorInputFormatter.formatText(r.resultValue!)
                                : (r.resultValue ?? '—'),
                            softWrap: true,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: hasAlert || isTotalRow
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        if (hasAlert) ...[
                          const SizedBox(width: 8),
                          _buildAlertFlag(alertFlag),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(
                      left: 8,
                      top: 4,
                      bottom: 4,
                      right: 2,
                    ),
                    child: Text(
                      r.unitOfMeasure.isNotEmpty ? r.unitOfMeasure : '',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      referenceText,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: referenceText.contains('\n') ? 11.5 : 12,
                        height: referenceText.contains('\n') ? 1.25 : null,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              );
            }

            Widget buildTextResultBlock(OrderTestResult r, bool hasGroupHeader) {
              final hasContent = r.resultValue != null && r.resultValue!.trim().isNotEmpty;
              final displayValue = hasContent ? r.resultValue!.trim() : '—';
              final refText = r.referenceText.trim();
              final isSubParam = ClinicalOrderGrouper.isSubParameter(r);
              final double leftIndent = isSubParam
                  ? (hasGroupHeader ? 28.0 : 20.0)
                  : (hasGroupHeader ? 12.0 : 4.0);

              return Padding(
                padding: EdgeInsets.only(
                  left: leftIndent,
                  top: 6,
                  bottom: 8,
                  right: 4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.parameterName,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.grey.shade300, width: 0.8),
                      ),
                      child: Text(
                        displayValue,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                    if (refText.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(
                          'Criterio / Valor de Referencia: $refText',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontStyle: FontStyle.italic,
                            height: 1.25,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }

            List<Widget> buildStudySectionWidgets(
              ClinicalStudyGroup study,
              bool isFirst,
              bool isLast,
            ) {
              final List<Widget> studyWidgets = [];

              // 1. Separador visual entre estudios
              if (!isFirst) {
                studyWidgets.add(const SizedBox(height: 18));
                studyWidgets.add(
                  Divider(color: Colors.grey.shade400, thickness: 1.0, height: 1),
                );
                studyWidgets.add(const SizedBox(height: 16));
              }

              // 2. Título destacado del estudio (ej. BIOMETRÍA HEMÁTICA COMPLETA)
              studyWidgets.add(
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          study.studyTitle,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                      ),
                      if (studyGroups.length > 1 && study.clinicalArea != overallArea)
                        Text(
                          study.clinicalArea,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.blueGrey.shade700,
                          ),
                        ),
                    ],
                  ),
                ),
              );

              // 3. Encabezados de tabla si contiene pruebas tabulares
              if (study.hasTabularTests) {
                studyWidgets.add(
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 1.0),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Expanded(
                          flex: 42,
                          child: Text(
                            'Nombre del Test',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 31,
                          child: Text(
                            'Resultado',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 27,
                          child: Text(
                            'Valores de Referencia',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
                studyWidgets.add(const SizedBox(height: 6));
              }

              // 4. Subclasificaciones y parámetros del estudio
              for (final entry in study.subclassificationGroups.entries) {
                final groupTitle = entry.key;
                final items = entry.value;
                final bool hasGroupHeader =
                    groupTitle.isNotEmpty &&
                    groupTitle != study.studyTitle &&
                    groupTitle != overallArea;

                final List<Widget> groupWidgets = [];
                List<OrderTestResult> currentTabularChunk = [];

                void flushTabularChunk() {
                  if (currentTabularChunk.isEmpty) return;
                  final chunk = List<OrderTestResult>.from(currentTabularChunk);
                  currentTabularChunk.clear();
                  groupWidgets.add(
                    Table(
                      columnWidths: const {
                        0: FlexColumnWidth(4.2),
                        1: FlexColumnWidth(1.8),
                        2: FlexColumnWidth(1.3),
                        3: FlexColumnWidth(2.7),
                      },
                      children: chunk.map((r) => buildTableRow(r, hasGroupHeader)).toList(),
                    ),
                  );
                }

                for (final r in items) {
                  if (ClinicalOrderGrouper.shouldRenderInTable(r)) {
                    currentTabularChunk.add(r);
                  } else {
                    flushTabularChunk();
                    groupWidgets.add(buildTextResultBlock(r, hasGroupHeader));
                  }
                }
                flushTabularChunk();

                studyWidgets.add(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasGroupHeader) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                          margin: const EdgeInsets.only(top: 6, bottom: 4),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            groupTitle,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.blueGrey.shade800,
                            ),
                          ),
                        ),
                      ],
                      ...groupWidgets,
                      const SizedBox(height: 4),
                    ],
                  ),
                );
              }

              return studyWidgets;
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Encabezado de área clínica general
                Text(
                  overallArea,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 4),
                const Divider(color: Colors.black, thickness: 1.2, height: 1),
                const SizedBox(height: 10),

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
          },
        ),

        const SizedBox(height: 20),

        // 4.5 Observaciones Clínicas / Notas del Bioanalista
        if (order.notes != null && order.notes!.trim().isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blueGrey.shade50,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.blueGrey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.rate_review_outlined, size: 16, color: Colors.blueGrey.shade800),
                    const SizedBox(width: 6),
                    Text(
                      'OBSERVACIONES / NOTAS CLÍNICAS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.blueGrey.shade900,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  order.notes!.trim(),
                  style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade900, height: 1.3),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 5. Resumen Financiero
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Estado de Pago: ${isFullyPaid ? 'PAGADO' : 'PENDIENTE'}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isFullyPaid ? Colors.green.shade800 : Colors.orange.shade800,
                ),
              ),
              Text(
                'Total Orden: ${NumberFormatter.convertToMoneyLike(totalPrice)}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),

        const SizedBox(height: 28),

        // 6. Firma y Sello del Responsable
        Builder(
          builder: (context) {
            final effectiveSigner = signer ?? branch.bioanalyst;
            final second = secondarySigner;

            if (second == null) {
              return Center(child: _buildSignerBlock(effectiveSigner));
            }

            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: _buildSignerBlock(effectiveSigner)),
                const SizedBox(width: 24),
                Expanded(child: _buildSignerBlock(second)),
              ],
            );
          },
        ),

        const SizedBox(height: 36),

        // 7. Pie de Página Institucional (Dirección y Contactos)
        _buildViewerFooter(branch),
      ],
    );
  }

  Widget _buildSignerBlock(BioanalystInfo? effectiveSigner) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (effectiveSigner?.sealUrl != null &&
            effectiveSigner!.sealUrl!.trim().isNotEmpty) ...[
          Transform.rotate(
            angle: -0.087, // ~ -5 grados de inclinación realista
            child: AppCachedImage(
              imageUrl: effectiveSigner.sealUrl!,
              width: 125,
              height: 95,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(height: 6),
        ] else ...[
          const SizedBox(height: 48), // Espacio para firma manuscrita y sello manual
        ],
        Container(
          width: 220,
          height: 1,
          color: Colors.black87,
        ),
        const SizedBox(height: 6),
        if (effectiveSigner != null && effectiveSigner.name.trim().isNotEmpty) ...[
          Text(
            effectiveSigner.name.trim(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (effectiveSigner.title.trim().isNotEmpty)
            Text(
              effectiveSigner.title.trim(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.blueGrey.shade800,
              ),
            ),
          if (effectiveSigner.code.trim().isNotEmpty)
            Text(
              effectiveSigner.code.trim(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.grey.shade700,
              ),
            ),
        ] else ...[
          const Text(
            'Responsable de Laboratorio',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            'Firma y Sello de Validación Clínica',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildViewerFooter(BranchInDb branch) {
    final contactItems = <Widget>[];

    // Facebook
    if (branch.facebook != null && branch.facebook!.trim().isNotEmpty) {
      contactItems.add(
        _buildViewerContactItem(
          label: 'f',
          text: branch.facebook!.trim(),
          color: Colors.blue.shade700,
        ),
      );
    }

    // Teléfono / WhatsApp
    if (branch.phone.trim().isNotEmpty) {
      if (contactItems.isNotEmpty) contactItems.add(const SizedBox(width: 16));
      contactItems.add(
        _buildViewerContactItem(
          label: 'W',
          text: branch.phone.trim(),
          color: Colors.teal,
        ),
      );
    }

    // Correo electrónico
    if (branch.email != null && branch.email!.trim().isNotEmpty) {
      if (contactItems.isNotEmpty) contactItems.add(const SizedBox(width: 16));
      contactItems.add(
        _buildViewerContactItem(
          label: '@',
          text: branch.email!.trim(),
          color: Colors.blue.shade600,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.grey.shade300, width: 1),
        ),
      ),
      child: Column(
        children: [
          if (branch.address.trim().isNotEmpty) ...[
            Text(
              branch.address.trim(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade800,
              ),
            ),
            const SizedBox(height: 6),
          ],
          if (contactItems.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: contactItems,
            ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'Página 1 de 1',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: Colors.grey.shade600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewerContactItem({
    required String label,
    required String text,
    required Color color,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            color: Colors.grey.shade800,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildDataRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
