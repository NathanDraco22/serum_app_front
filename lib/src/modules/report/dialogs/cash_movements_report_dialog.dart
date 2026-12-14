import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:serum_business/serum_business.dart';

import '../../../../config/app_theme.dart';
import '../../../cubits/app_session_cubit/app_session_cubit.dart';
import '../../../tools/exports/exports.dart';
import 'cash_movements_report_models.dart';

/// Abre la vista completa del sub-reporte de Movimientos de Caja (Entradas y Salidas).
Future<void> showCashMovementsReportDialog(
  BuildContext context, {
  required DateTime startDate,
  required DateTime endDate,
  String? branchId,
}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  SystemChannels.textInput.invokeMethod('TextInput.hide');

  await Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => CashMovementsReportDialog(
        initialStartDate: startDate,
        initialEndDate: endDate,
        branchId: branchId,
      ),
    ),
  );
}

class CashMovementsReportDialog extends StatefulWidget {
  final DateTime initialStartDate;
  final DateTime initialEndDate;
  final String? branchId;

  const CashMovementsReportDialog({
    super.key,
    required this.initialStartDate,
    required this.initialEndDate,
    this.branchId,
  });

  @override
  State<CashMovementsReportDialog> createState() =>
      _CashMovementsReportDialogState();
}

class _CashMovementsReportDialogState extends State<CashMovementsReportDialog> {
  late DateTime _startDate;
  late DateTime _endDate;
  late String? _branchId;

  bool _isLoading = true;
  bool _isExporting = false;
  String? _errorMessage;

  List<CashMovementInDb> _allMovements = [];
  CashMovementReportScope _scope = CashMovementReportScope.all;
  String? _selectedPaymentMethod;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _startDate = DateTime(
      widget.initialStartDate.year,
      widget.initialStartDate.month,
      widget.initialStartDate.day,
    );
    _endDate = DateTime(
      widget.initialEndDate.year,
      widget.initialEndDate.month,
      widget.initialEndDate.day,
      23,
      59,
      59,
      999,
    );
    _branchId = widget.branchId;
    _loadMovements();
  }

  Future<void> _loadMovements() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final repo = context.read<CashMovementsRepository>();
      final startMs = DateTime(
        _startDate.year,
        _startDate.month,
        _startDate.day,
      ).millisecondsSinceEpoch;
      final endMs = DateTime(
        _endDate.year,
        _endDate.month,
        _endDate.day,
        23,
        59,
        59,
        999,
      ).millisecondsSinceEpoch;

      const pageSize = 500;
      int offset = 0;
      final collected = <CashMovementInDb>[];

      while (true) {
        final batch = await repo.getAllCashMovements(
          queryParams: CashMovementQueryParams(
            branchId: _branchId,
            allBranches: _branchId == null,
            startDate: startMs,
            endDate: endMs,
            offset: offset,
            limit: pageSize,
          ),
          updateCache: false,
        );
        collected.addAll(batch);
        if (batch.length < pageSize) break;
        offset += pageSize;
      }

      if (!mounted) return;
      setState(() {
        _allMovements = collected;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Error al cargar movimientos de caja: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      helpText: 'Seleccionar rango de fechas',
      confirmText: 'Aplicar',
      cancelText: 'Cancelar',
    );
    if (picked == null) return;

    setState(() {
      _startDate = DateTime(
        picked.start.year,
        picked.start.month,
        picked.start.day,
      );
      _endDate = DateTime(
        picked.end.year,
        picked.end.month,
        picked.end.day,
        23,
        59,
        59,
        999,
      );
    });
    _loadMovements();
  }

  ({String branchName, String? address, String? phone, String? operatorName})
      _resolveSessionMeta() {
    final sessionCubit = context.read<AppSessionCubit>();
    String branchName = 'Todas las sucursales (Consolidado)';
    String? branchAddress;
    String? branchPhone;

    if (_branchId != null) {
      final branch = sessionCubit.getBranchById(_branchId!);
      if (branch != null) {
        branchName = branch.name;
        branchAddress = branch.address;
        branchPhone = branch.phone;
      }
    }

    final user = sessionCubit.user;
    final operatorName = user != null
        ? (user.name.isNotEmpty ? user.name : user.username)
        : null;

    return (
      branchName: branchName,
      address: branchAddress,
      phone: branchPhone,
      operatorName: operatorName,
    );
  }

  List<CashMovementInDb> _movementsForScope(CashMovementReportScope scope) {
    return filterCashMovements(
      _allMovements,
      scope: scope,
      paymentMethod: _selectedPaymentMethod,
      searchQuery: _searchQuery,
    );
  }

  Future<void> _exportToExcel(CashMovementReportScope exportScope) async {
    if (_isLoading || _isExporting) return;
    setState(() => _isExporting = true);

    try {
      final meta = _resolveSessionMeta();
      final items = _movementsForScope(exportScope);
      final template = CashMovementsReportExcelTemplate(
        movements: items,
        scope: exportScope,
        startDate: _startDate,
        endDate: _endDate,
        branchName: meta.branchName,
        generatedBy: meta.operatorName,
      );

      final dateStr = DateFormat('yyyyMMdd').format(_startDate);
      final fileName =
          'movimientos_caja_${exportScope.fileSuffix}_$dateStr.xlsx';

      final saved = await ExcelExportTool.export(
        template,
        fileName: fileName,
        dialogTitle: 'Exportar Movimientos de Caja (${exportScope.shortLabel})',
      );

      if (!mounted) return;
      if (saved != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Excel exportado: $fileName'),
            backgroundColor: ColorPalette.deepNavy,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al exportar a Excel: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportToPdf(CashMovementReportScope exportScope) async {
    if (_isLoading || _isExporting) return;
    setState(() => _isExporting = true);

    try {
      final meta = _resolveSessionMeta();
      final items = _movementsForScope(exportScope);
      final template = CashMovementsReportPdfTemplate(
        movements: items,
        scope: exportScope,
        startDate: _startDate,
        endDate: _endDate,
        branchName: meta.branchName,
        branchAddress: meta.address,
        branchPhone: meta.phone,
        generatedBy: meta.operatorName,
      );

      final dateStr = DateFormat('yyyyMMdd').format(_startDate);
      final fileName =
          'movimientos_caja_${exportScope.fileSuffix}_$dateStr.pdf';

      await PdfExportTool.export(template, fileName: fileName);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al exportar a PDF: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateFmt = DateFormat('dd/MM/yyyy');
    final periodLabel =
        '${dateFmt.format(_startDate)} - ${dateFmt.format(_endDate)}';

    final filteredMovements = _movementsForScope(_scope);
    final summary = computeCashMovementsSummary(filteredMovements);

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: ColorPalette.deepNavy,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          tooltip: 'Volver a reportes',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.swap_vert_circle_outlined,
                color: Colors.white, size: 24),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Movimientos de Caja (Entradas y Salidas)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontSize: 16,
                  ),
                ),
                Text(
                  'Detalle de ingresos y egresos libres con totales y exportación selectiva',
                  style: TextStyle(
                    color: Colors.white.withAlpha(200),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.date_range, color: Colors.white, size: 18),
              label: Text(
                periodLabel,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.white.withAlpha(80)),
                backgroundColor: Colors.white.withAlpha(20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _isLoading ? null : _pickDateRange,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildQuickBar(theme),
          const Divider(height: 1),
          Expanded(
            child: _buildBody(theme, filteredMovements, summary),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickBar(ThemeData theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: theme.colorScheme.surface,
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<CashMovementReportScope>(
                key: const Key('cash_movements_scope_segmented'),
                segments: const [
                  ButtonSegment(
                    value: CashMovementReportScope.all,
                    label: Text('Ambas'),
                    icon: Icon(Icons.swap_vert, size: 16),
                  ),
                  ButtonSegment(
                    value: CashMovementReportScope.income,
                    label: Text('Entradas'),
                    icon: Icon(Icons.arrow_downward, size: 16),
                  ),
                  ButtonSegment(
                    value: CashMovementReportScope.withdrawal,
                    label: Text('Salidas'),
                    icon: Icon(Icons.arrow_upward, size: 16),
                  ),
                ],
                selected: {_scope},
                onSelectionChanged: (selection) {
                  setState(() => _scope = selection.first);
                },
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<String?>(
                  initialValue: _selectedPaymentMethod,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: 'Método',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  items: const [
                    DropdownMenuItem<String?>(value: null, child: Text('Todos')),
                    DropdownMenuItem<String?>(
                        value: 'cash', child: Text('Efectivo')),
                    DropdownMenuItem<String?>(
                        value: 'card', child: Text('Tarjeta')),
                    DropdownMenuItem<String?>(
                        value: 'transfer', child: Text('Transferencia')),
                  ],
                  onChanged: (value) {
                    setState(() => _selectedPaymentMethod = value);
                  },
                ),
              ),
              SizedBox(
                width: 240,
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Buscar concepto u operador...',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              PopupMenuButton<CashMovementReportScope>(
                key: const Key('cash_movements_export_excel_menu'),
                enabled: !_isLoading && !_isExporting,
                tooltip: 'Exportar a Excel',
                onSelected: _exportToExcel,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: CashMovementReportScope.all,
                    child: Text('Exportar Ambas (Entradas y Salidas)'),
                  ),
                  PopupMenuItem(
                    value: CashMovementReportScope.income,
                    child: Text('Exportar Solo Entradas'),
                  ),
                  PopupMenuItem(
                    value: CashMovementReportScope.withdrawal,
                    child: Text('Exportar Solo Salidas'),
                  ),
                ],
                child: IgnorePointer(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.table_view_outlined, size: 18),
                    label: const Text('Exportar Excel'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: (_isLoading || _isExporting) ? null : () {},
                  ),
                ),
              ),
              PopupMenuButton<CashMovementReportScope>(
                key: const Key('cash_movements_export_pdf_menu'),
                enabled: !_isLoading && !_isExporting,
                tooltip: 'Exportar a PDF',
                onSelected: _exportToPdf,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: CashMovementReportScope.all,
                    child: Text('Exportar Ambas (Entradas y Salidas)'),
                  ),
                  PopupMenuItem(
                    value: CashMovementReportScope.income,
                    child: Text('Exportar Solo Entradas'),
                  ),
                  PopupMenuItem(
                    value: CashMovementReportScope.withdrawal,
                    child: Text('Exportar Solo Salidas'),
                  ),
                ],
                child: IgnorePointer(
                  child: FilledButton.icon(
                    icon: _isExporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label:
                        Text(_isExporting ? 'Exportando...' : 'Exportar PDF'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: (_isLoading || _isExporting) ? null : () {},
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    List<CashMovementInDb> movements,
    CashMovementsReportSummary summary,
  ) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Reintentar'),
              onPressed: _loadMovements,
            ),
          ],
        ),
      );
    }

    final dateTimeFmt = DateFormat('dd/MM/yyyy HH:mm');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSummaryCards(theme, summary),
          const SizedBox(height: 20),
          if (movements.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(36),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withAlpha(80),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 44,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No hay movimientos de caja para los filtros seleccionados.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withAlpha(80),
                ),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 880),
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(
                      theme.colorScheme.surfaceContainerHigh.withAlpha(120),
                    ),
                    columns: const [
                      DataColumn(label: Text('Fecha / Hora')),
                      DataColumn(label: Text('Tipo')),
                      DataColumn(label: Text('Método')),
                      DataColumn(label: Text('Concepto')),
                      DataColumn(label: Text('Operador')),
                      DataColumn(label: Text('Monto'), numeric: true),
                    ],
                    rows: movements.map((m) {
                      final dt =
                          DateTime.fromMillisecondsSinceEpoch(m.createdAt);
                      final isIncome = m.isIncome;
                      final badgeColor = isIncome
                          ? const Color(0xFF2E7D32)
                          : theme.colorScheme.error;

                      return DataRow(
                        cells: [
                          DataCell(Text(dateTimeFmt.format(dt))),
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: badgeColor.withAlpha(24),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                isIncome ? 'Entrada' : 'Salida',
                                style: TextStyle(
                                  color: badgeColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                          DataCell(Text(
                              formatCashMovementPaymentMethod(m.paymentMethod))),
                          DataCell(
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 320),
                              child: Text(
                                m.concept,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          DataCell(Text(m.performedBy.name)),
                          DataCell(
                            Text(
                              NumberFormatter.convertToMoneyLike(m.amount),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: badgeColor,
                              ),
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSummaryCards(
    ThemeData theme,
    CashMovementsReportSummary summary,
  ) {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        if (_scope == CashMovementReportScope.all ||
            _scope == CashMovementReportScope.income)
          _MovementKpiCard(
            title: 'Total Entradas',
            value: NumberFormatter.convertToMoneyLike(summary.totalIncome),
            subtitle: '${summary.incomeCount} ingresos registrados',
            icon: Icons.arrow_downward_rounded,
            color: const Color(0xFF2E7D32),
          ),
        if (_scope == CashMovementReportScope.all ||
            _scope == CashMovementReportScope.withdrawal)
          _MovementKpiCard(
            title: 'Total Salidas',
            value: NumberFormatter.convertToMoneyLike(summary.totalWithdrawal),
            subtitle: '${summary.withdrawalCount} egresos registrados',
            icon: Icons.arrow_upward_rounded,
            color: theme.colorScheme.error,
          ),
        if (_scope == CashMovementReportScope.all)
          _MovementKpiCard(
            title: 'Balance Neto',
            value: NumberFormatter.convertToMoneyLike(summary.netBalance),
            subtitle: 'Entradas menos salidas (${summary.totalCount} mov.)',
            icon: Icons.account_balance_wallet_outlined,
            color: summary.netBalance >= 0
                ? ColorPalette.primary
                : ColorPalette.tertiary,
          ),
      ],
    );
  }
}

class _MovementKpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _MovementKpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 260,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withAlpha(80),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withAlpha(24),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
