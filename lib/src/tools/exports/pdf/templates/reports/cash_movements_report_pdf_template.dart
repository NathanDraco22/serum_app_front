import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:serum_business/serum_business.dart';

import '../../../../../modules/report/dialogs/cash_movements_report_models.dart';
import '../../pdf_template.dart';
import 'report_pdf_base.dart';

/// Plantilla de exportación a PDF para el sub-reporte de Movimientos de Caja.
class CashMovementsReportPdfTemplate implements PdfTemplate {
  final List<CashMovementInDb> movements;
  final CashMovementReportScope scope;
  final DateTime startDate;
  final DateTime endDate;
  final String branchName;
  final String? branchAddress;
  final String? branchPhone;
  final String? generatedBy;

  CashMovementsReportPdfTemplate({
    required this.movements,
    required this.scope,
    required this.startDate,
    required this.endDate,
    required this.branchName,
    this.branchAddress,
    this.branchPhone,
    this.generatedBy,
  });

  @override
  Future<pw.Document> buildDocument() async {
    final doc = pw.Document();
    final filtered = filterCashMovements(movements, scope: scope);
    final summary = computeCashMovementsSummary(filtered);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        header: (pw.Context context) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 10),
            child: ReportPdfHelper.buildHeader(
              reportTitle: 'Reporte de Movimientos de Caja',
              subtitle: 'Alcance: ${scope.label}',
              branchName: branchName,
              branchAddress: branchAddress,
              branchPhone: branchPhone,
              startDate: startDate,
              endDate: endDate,
              generatedBy: generatedBy,
            ),
          );
        },
        footer: (pw.Context context) => ReportPdfHelper.buildFooter(context),
        build: (pw.Context context) {
          return [
            _buildKpiRow(summary),
            pw.SizedBox(height: 16),
            if (filtered.isEmpty)
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: PdfColors.grey300),
                ),
                child: pw.Center(
                  child: pw.Text(
                    'No se encontraron movimientos de caja para el período y alcance seleccionados.',
                    style: const pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey700,
                    ),
                  ),
                ),
              )
            else ...[
              _buildMovementsTable(filtered),
              pw.SizedBox(height: 14),
              _buildTotalsBox(summary),
            ],
          ];
        },
      ),
    );

    return doc;
  }

  pw.Widget _buildKpiRow(CashMovementsReportSummary summary) {
    final cards = <pw.Widget>[];

    if (scope == CashMovementReportScope.all ||
        scope == CashMovementReportScope.income) {
      cards.add(
        pw.Expanded(
          child: ReportPdfHelper.buildKpiCard(
            label: 'Total Entradas',
            value: ReportPdfHelper.formatCurrency(summary.totalIncome),
            subtitle: '${summary.incomeCount} movimientos de ingreso',
            accentColor: PdfColors.green800,
            backgroundColor: PdfColors.green50,
          ),
        ),
      );
    }

    if (scope == CashMovementReportScope.all ||
        scope == CashMovementReportScope.withdrawal) {
      if (cards.isNotEmpty) cards.add(pw.SizedBox(width: 8));
      cards.add(
        pw.Expanded(
          child: ReportPdfHelper.buildKpiCard(
            label: 'Total Salidas',
            value: ReportPdfHelper.formatCurrency(summary.totalWithdrawal),
            subtitle: '${summary.withdrawalCount} movimientos de egreso',
            accentColor: PdfColors.red800,
            backgroundColor: PdfColors.red50,
          ),
        ),
      );
    }

    if (scope == CashMovementReportScope.all) {
      cards.add(pw.SizedBox(width: 8));
      final isPositive = summary.netBalance >= 0;
      cards.add(
        pw.Expanded(
          child: ReportPdfHelper.buildKpiCard(
            label: 'Balance Neto',
            value: ReportPdfHelper.formatCurrency(summary.netBalance),
            subtitle: 'Entradas menos salidas',
            accentColor: isPositive ? PdfColors.blue800 : PdfColors.orange900,
            backgroundColor: isPositive ? PdfColors.blue50 : PdfColors.orange50,
          ),
        ),
      );
    }

    return pw.Row(children: cards);
  }

  pw.Widget _buildMovementsTable(List<CashMovementInDb> items) {
    const headerStyle = pw.TextStyle(
      fontSize: 8.5,
      fontWeight: pw.FontWeight.bold,
      color: PdfColors.white,
    );
    const cellStyle = pw.TextStyle(fontSize: 8, color: PdfColors.grey900);

    return pw.TableHelper.fromTextArray(
      headers: const [
        'Fecha / Hora',
        'Tipo',
        'Método',
        'Concepto',
        'Operador',
        'Monto',
      ],
      data: items.map((m) {
        final dt = DateTime.fromMillisecondsSinceEpoch(m.createdAt);
        return [
          ReportPdfHelper.formatDateTime(dt),
          m.isIncome ? 'Entrada' : 'Salida',
          formatCashMovementPaymentMethod(m.paymentMethod),
          m.concept,
          m.performedBy.name,
          ReportPdfHelper.formatCurrency(m.amount),
        ];
      }).toList(),
      headerStyle: headerStyle,
      headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
      cellStyle: cellStyle,
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      rowDecoration: const pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
        ),
      ),
      oddRowDecoration: const pw.BoxDecoration(
        color: PdfColors.grey50,
        border: pw.Border(
          bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
        ),
      ),
      columnWidths: {
        0: const pw.FixedColumnWidth(78),
        1: const pw.FixedColumnWidth(46),
        2: const pw.FixedColumnWidth(64),
        3: const pw.FlexColumnWidth(3),
        4: const pw.FlexColumnWidth(1.6),
        5: const pw.FixedColumnWidth(68),
      },
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.center,
        2: pw.Alignment.center,
        3: pw.Alignment.centerLeft,
        4: pw.Alignment.centerLeft,
        5: pw.Alignment.centerRight,
      },
    );
  }

  pw.Widget _buildTotalsBox(CashMovementsReportSummary summary) {
    final rows = <pw.Widget>[];

    void addLine(String label, int cents, {bool bold = false, PdfColor? color}) {
      rows.add(
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                label,
                style: pw.TextStyle(
                  fontSize: bold ? 10 : 9,
                  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                  color: color ?? PdfColors.grey900,
                ),
              ),
              pw.Text(
                ReportPdfHelper.formatCurrency(cents),
                style: pw.TextStyle(
                  fontSize: bold ? 10 : 9,
                  fontWeight: pw.FontWeight.bold,
                  color: color ?? PdfColors.grey900,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (scope == CashMovementReportScope.all ||
        scope == CashMovementReportScope.income) {
      addLine(
        'Total Entradas (${summary.incomeCount}):',
        summary.totalIncome,
        color: PdfColors.green800,
      );
    }
    if (scope == CashMovementReportScope.all ||
        scope == CashMovementReportScope.withdrawal) {
      addLine(
        'Total Salidas (${summary.withdrawalCount}):',
        summary.totalWithdrawal,
        color: PdfColors.red800,
      );
    }
    if (scope == CashMovementReportScope.all) {
      rows.add(pw.Divider(color: PdfColors.grey400, height: 8));
      addLine(
        'Balance Neto (Entradas - Salidas):',
        summary.netBalance,
        bold: true,
        color: PdfColors.blue900,
      );
    }

    return pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Container(
        width: 260,
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: PdfColors.grey100,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(color: PdfColors.grey300),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
  }
}
