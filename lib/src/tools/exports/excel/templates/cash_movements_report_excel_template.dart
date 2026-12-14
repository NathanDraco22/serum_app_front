import 'package:excel_plus/excel_plus.dart';
import 'package:intl/intl.dart';
import 'package:serum_business/serum_business.dart';

import '../../../../modules/report/dialogs/cash_movements_report_models.dart';
import '../excel_template.dart';

/// Plantilla de exportación a Excel (.xlsx) para el sub-reporte de Movimientos de Caja.
class CashMovementsReportExcelTemplate extends ExcelTemplate {
  final List<CashMovementInDb> movements;
  final CashMovementReportScope scope;
  final DateTime startDate;
  final DateTime endDate;
  final String branchName;
  final String? generatedBy;

  CashMovementsReportExcelTemplate({
    required this.movements,
    required this.scope,
    required this.startDate,
    required this.endDate,
    required this.branchName,
    this.generatedBy,
  });

  @override
  Future<Excel> buildExcel() async {
    final excel = Excel.createExcel();
    const sheetName = 'Movimientos de Caja';
    final sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);
    if (excel.sheets.containsKey('Sheet1') && sheetName != 'Sheet1') {
      excel.delete('Sheet1');
    }

    final deepNavy = ExcelColor.fromHexString('#0B1E36');
    final softBlue = ExcelColor.fromHexString('#E8EEF5');
    final greenBg = ExcelColor.fromHexString('#E8F5E9');
    final greenText = ExcelColor.fromHexString('#1B5E20');
    final redBg = ExcelColor.fromHexString('#FFEBEE');
    final redText = ExcelColor.fromHexString('#B71C1C');
    final yellowTotal = ExcelColor.fromHexString('#FFF2CC');
    final lightBorder = ExcelColor.fromHexString('#D9D9D9');

    final thinBorder = Border(
      borderStyle: BorderStyle.Thin,
      borderColorHex: lightBorder,
    );

    final titleStyle = CellStyle(
      bold: true,
      fontSize: 13,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: deepNavy,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );

    final metaLabelStyle = CellStyle(
      bold: true,
      fontSize: 10,
      fontColorHex: ExcelColor.black,
      backgroundColorHex: softBlue,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    final metaValueStyle = CellStyle(
      fontSize: 10,
      fontColorHex: ExcelColor.black,
      backgroundColorHex: softBlue,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    final headerStyle = CellStyle(
      bold: true,
      fontSize: 10,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: deepNavy,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    final cellTextStyle = CellStyle(
      fontSize: 10,
      fontColorHex: ExcelColor.black,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    final cellCenterStyle = CellStyle(
      fontSize: 10,
      fontColorHex: ExcelColor.black,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    final incomeBadgeStyle = CellStyle(
      bold: true,
      fontSize: 10,
      fontColorHex: greenText,
      backgroundColorHex: greenBg,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    final withdrawalBadgeStyle = CellStyle(
      bold: true,
      fontSize: 10,
      fontColorHex: redText,
      backgroundColorHex: redBg,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    final amountStyle = CellStyle(
      fontSize: 10,
      fontColorHex: ExcelColor.black,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    final totalLabelStyle = CellStyle(
      bold: true,
      fontSize: 10,
      fontColorHex: ExcelColor.black,
      backgroundColorHex: yellowTotal,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    final totalValueStyle = CellStyle(
      bold: true,
      fontSize: 10,
      fontColorHex: ExcelColor.black,
      backgroundColorHex: yellowTotal,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    // Anchos de columna
    sheet.setColumnWidth(0, 20.0); // Fecha y Hora
    sheet.setColumnWidth(1, 14.0); // Tipo
    sheet.setColumnWidth(2, 16.0); // Método
    sheet.setColumnWidth(3, 42.0); // Concepto
    sheet.setColumnWidth(4, 24.0); // Operador
    sheet.setColumnWidth(5, 16.0); // Monto

    final dateFmt = DateFormat('dd/MM/yyyy');
    final dateTimeFmt = DateFormat('dd/MM/yyyy HH:mm');
    int row = 0;

    // Título principal
    sheet.setRowHeight(row, 28.0);
    for (int col = 0; col <= 5; col++) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
        TextCellValue(col == 0 ? 'REPORTE DE MOVIMIENTOS DE CAJA' : ''),
        cellStyle: titleStyle,
      );
    }
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
      CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: row),
    );
    row++;

    // Metadatos
    final metaRows = <(String, String)>[
      ('Sucursal:', branchName),
      ('Período:', '${dateFmt.format(startDate)} al ${dateFmt.format(endDate)}'),
      ('Alcance:', scope.label),
      if (generatedBy != null && generatedBy!.isNotEmpty)
        ('Generado por:', generatedBy!),
    ];

    for (final (label, value) in metaRows) {
      sheet.setRowHeight(row, 20.0);
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue(label),
        cellStyle: metaLabelStyle,
      );
      for (int col = 1; col <= 5; col++) {
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
          TextCellValue(col == 1 ? value : ''),
          cellStyle: metaValueStyle,
        );
      }
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
        CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: row),
      );
      row++;
    }

    row++; // Fila separadora

    // Encabezados de tabla
    const headers = [
      'Fecha y Hora',
      'Tipo',
      'Método de Pago',
      'Concepto',
      'Operador',
      'Monto',
    ];
    sheet.setRowHeight(row, 24.0);
    for (int col = 0; col < headers.length; col++) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
        TextCellValue(headers[col]),
        cellStyle: headerStyle,
      );
    }
    row++;

    // Filas de movimientos
    final filtered = filterCashMovements(movements, scope: scope);
    final summary = computeCashMovementsSummary(filtered);

    for (final m in filtered) {
      sheet.setRowHeight(row, 20.0);
      final dt = DateTime.fromMillisecondsSinceEpoch(m.createdAt);

      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue(dateTimeFmt.format(dt)),
        cellStyle: cellCenterStyle,
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
        TextCellValue(m.isIncome ? 'Entrada' : 'Salida'),
        cellStyle: m.isIncome ? incomeBadgeStyle : withdrawalBadgeStyle,
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
        TextCellValue(formatCashMovementPaymentMethod(m.paymentMethod)),
        cellStyle: cellCenterStyle,
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
        TextCellValue(m.concept),
        cellStyle: cellTextStyle,
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row),
        TextCellValue(m.performedBy.name),
        cellStyle: cellTextStyle,
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: row),
        DoubleCellValue(NumberFormatter.convertFromCentsToDouble(m.amount)),
        cellStyle: amountStyle,
      );
      row++;
    }

    row++; // Separador antes de totales

    // Bloque de totales según alcance
    void addTotalRow(String label, int amountCents) {
      sheet.setRowHeight(row, 22.0);
      for (int col = 0; col <= 4; col++) {
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
          TextCellValue(col == 0 ? label : ''),
          cellStyle: totalLabelStyle,
        );
      }
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: row),
        DoubleCellValue(NumberFormatter.convertFromCentsToDouble(amountCents)),
        cellStyle: totalValueStyle,
      );
      row++;
    }

    if (scope == CashMovementReportScope.all ||
        scope == CashMovementReportScope.income) {
      addTotalRow('TOTAL ENTRADAS (${summary.incomeCount})', summary.totalIncome);
    }
    if (scope == CashMovementReportScope.all ||
        scope == CashMovementReportScope.withdrawal) {
      addTotalRow(
        'TOTAL SALIDAS (${summary.withdrawalCount})',
        summary.totalWithdrawal,
      );
    }
    if (scope == CashMovementReportScope.all) {
      addTotalRow(
        'BALANCE NETO (ENTRADAS - SALIDAS)',
        summary.netBalance,
      );
    }

    return excel;
  }
}
