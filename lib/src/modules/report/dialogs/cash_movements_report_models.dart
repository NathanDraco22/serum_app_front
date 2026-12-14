import 'package:serum_business/serum_business.dart';

/// Alcance de visualización y exportación para el sub-reporte de movimientos de caja.
enum CashMovementReportScope {
  all,
  income,
  withdrawal,
}

extension CashMovementReportScopeX on CashMovementReportScope {
  String get label {
    switch (this) {
      case CashMovementReportScope.all:
        return 'Ambas (Entradas y Salidas)';
      case CashMovementReportScope.income:
        return 'Solo Entradas';
      case CashMovementReportScope.withdrawal:
        return 'Solo Salidas';
    }
  }

  String get shortLabel {
    switch (this) {
      case CashMovementReportScope.all:
        return 'Ambas';
      case CashMovementReportScope.income:
        return 'Entradas';
      case CashMovementReportScope.withdrawal:
        return 'Salidas';
    }
  }

  String get fileSuffix {
    switch (this) {
      case CashMovementReportScope.all:
        return 'entradas_y_salidas';
      case CashMovementReportScope.income:
        return 'solo_entradas';
      case CashMovementReportScope.withdrawal:
        return 'solo_salidas';
    }
  }
}

/// Resumen agregado de movimientos de caja en centavos.
class CashMovementsReportSummary {
  final int totalIncome;
  final int totalWithdrawal;
  final int incomeCount;
  final int withdrawalCount;
  final int cashIncome;
  final int cardIncome;
  final int transferIncome;
  final int cashWithdrawal;
  final int cardWithdrawal;
  final int transferWithdrawal;

  const CashMovementsReportSummary({
    required this.totalIncome,
    required this.totalWithdrawal,
    required this.incomeCount,
    required this.withdrawalCount,
    required this.cashIncome,
    required this.cardIncome,
    required this.transferIncome,
    required this.cashWithdrawal,
    required this.cardWithdrawal,
    required this.transferWithdrawal,
  });

  int get netBalance => totalIncome - totalWithdrawal;
  int get totalCount => incomeCount + withdrawalCount;
}

/// Etiqueta legible para el método de pago de un movimiento.
String formatCashMovementPaymentMethod(String method) {
  switch (method.toLowerCase()) {
    case 'cash':
      return 'Efectivo';
    case 'card':
      return 'Tarjeta';
    case 'transfer':
      return 'Transferencia';
    default:
      return method;
  }
}

/// Filtra movimientos por alcance, método de pago y búsqueda de texto,
/// ordenando del más reciente al más antiguo.
List<CashMovementInDb> filterCashMovements(
  List<CashMovementInDb> movements, {
  CashMovementReportScope scope = CashMovementReportScope.all,
  String? paymentMethod,
  String searchQuery = '',
}) {
  final query = searchQuery.trim().toLowerCase();

  final filtered = movements.where((movement) {
    if (movement.isDeleted) return false;

    switch (scope) {
      case CashMovementReportScope.all:
        break;
      case CashMovementReportScope.income:
        if (!movement.isIncome) return false;
      case CashMovementReportScope.withdrawal:
        if (!movement.isWithdrawal) return false;
    }

    if (paymentMethod != null &&
        paymentMethod.isNotEmpty &&
        movement.paymentMethod.toLowerCase() != paymentMethod.toLowerCase()) {
      return false;
    }

    if (query.isNotEmpty) {
      final concept = movement.concept.toLowerCase();
      final operatorName = movement.performedBy.name.toLowerCase();
      final methodLabel =
          formatCashMovementPaymentMethod(movement.paymentMethod).toLowerCase();
      if (!concept.contains(query) &&
          !operatorName.contains(query) &&
          !methodLabel.contains(query)) {
        return false;
      }
    }

    return true;
  }).toList();

  filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return filtered;
}

/// Calcula los totales (en centavos) y conteos de una lista de movimientos.
CashMovementsReportSummary computeCashMovementsSummary(
  List<CashMovementInDb> movements,
) {
  int totalIncome = 0;
  int totalWithdrawal = 0;
  int incomeCount = 0;
  int withdrawalCount = 0;
  int cashIncome = 0;
  int cardIncome = 0;
  int transferIncome = 0;
  int cashWithdrawal = 0;
  int cardWithdrawal = 0;
  int transferWithdrawal = 0;

  for (final movement in movements) {
    if (movement.isDeleted) continue;
    final method = movement.paymentMethod.toLowerCase();

    if (movement.isIncome) {
      totalIncome += movement.amount;
      incomeCount++;
      if (method == 'cash') {
        cashIncome += movement.amount;
      } else if (method == 'card') {
        cardIncome += movement.amount;
      } else if (method == 'transfer') {
        transferIncome += movement.amount;
      }
    } else if (movement.isWithdrawal) {
      totalWithdrawal += movement.amount;
      withdrawalCount++;
      if (method == 'cash') {
        cashWithdrawal += movement.amount;
      } else if (method == 'card') {
        cardWithdrawal += movement.amount;
      } else if (method == 'transfer') {
        transferWithdrawal += movement.amount;
      }
    }
  }

  return CashMovementsReportSummary(
    totalIncome: totalIncome,
    totalWithdrawal: totalWithdrawal,
    incomeCount: incomeCount,
    withdrawalCount: withdrawalCount,
    cashIncome: cashIncome,
    cardIncome: cardIncome,
    transferIncome: transferIncome,
    cashWithdrawal: cashWithdrawal,
    cardWithdrawal: cardWithdrawal,
    transferWithdrawal: transferWithdrawal,
  );
}
