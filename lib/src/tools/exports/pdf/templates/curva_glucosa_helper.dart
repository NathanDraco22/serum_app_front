import 'package:serum_business/serum_business.dart';

import 'atopica_30i_helper.dart';

/// Punto ordenado de una curva de 2 horas / 3 puntos (Ayunas, 60 Min, 120 Min).
class CurvePointData {
  final int index;
  final String shortLabel;
  final OrderTestResult? result;
  final double? numericValue;

  const CurvePointData({
    required this.index,
    required this.shortLabel,
    required this.result,
    this.numericValue,
  });

  static const List<String> glucosuriaLevels = [
    'Negativo',
    'Trazas',
    '+',
    '++',
    '+++',
    '++++',
  ];

  /// Nivel semicuantitativo 0..5 para Glucosuria en cinta reactiva, o null si no hay valor.
  int? get glucosuriaLevelIndex {
    final val = (result?.resultValue ?? '').trim().toLowerCase();
    if (val.isEmpty) return null;
    if (val == 'negativo' || val == 'negative' || val == 'normal' || val == '-') {
      return 0;
    }
    if (val == 'trazas' || val == 'trace') return 1;
    if (val == '+' || val == '1+' || val == 'positivo' || val == 'positive') return 2;
    if (val == '++' || val == '2+') return 3;
    if (val == '+++' || val == '3+') return 4;
    if (val == '++++' || val == '4+') return 5;
    return null;
  }

  bool get isPositive {
    final idx = glucosuriaLevelIndex;
    return idx != null && idx > 0;
  }

  bool get isNegative => glucosuriaLevelIndex == 0;

  bool get hasValue => (result?.resultValue ?? '').trim().isNotEmpty;
}

class CurvaSplitResults {
  final List<CurvePointData> points;
  final List<OrderTestResult> matchedResults;
  final List<OrderTestResult> others;

  const CurvaSplitResults({
    required this.points,
    required this.matchedResults,
    required this.others,
  });
}

/// Helper para extraer y ordenar los 3 puntos de "Curva de Glucosa 2 Horas (3 Puntos)".
class CurvaGlucosaHelper {
  static const String packCode = 'CURVA-GLU-2H3P';
  static const List<String> pointLabels = ['Ayunas', '60 Min', '120 Min'];

  static bool matchesResult(OrderTestResult r) {
    final parent = (r.parentExamName ?? '').trim().toLowerCase();
    if (parent.contains('curva de glucosa 2 horas') ||
        parent.contains('curva de glucosa 2hrs')) {
      return true;
    }
    final name = r.parameterName.trim().toLowerCase();
    return name == 'glucosa basal (ayunas)' ||
        name == 'glucosa 60 minutos' ||
        name == 'glucosa 120 minutos';
  }

  static int? _pointIndex(OrderTestResult r) {
    final name = r.parameterName.trim().toLowerCase();
    if (name.contains('ayunas') || name.contains('basal')) return 0;
    if (name.contains('60') || name.contains('1 hora')) return 1;
    if (name.contains('120') || name.contains('2 hora')) return 2;
    return null;
  }

  static CurvaSplitResults splitResults(OrderInDb order) {
    final matched = <OrderTestResult>[];
    final others = <OrderTestResult>[];
    final byIndex = <int, OrderTestResult>{};

    for (final r in order.results) {
      if (matchesResult(r)) {
        matched.add(r);
        final idx = _pointIndex(r);
        if (idx != null && !byIndex.containsKey(idx)) {
          byIndex[idx] = r;
        }
      } else {
        others.add(r);
      }
    }

    final points = List<CurvePointData>.generate(3, (i) {
      final res = byIndex[i];
      final raw = (res?.resultValue ?? '').trim().replaceAll(',', '.');
      return CurvePointData(
        index: i,
        shortLabel: pointLabels[i],
        result: res,
        numericValue: double.tryParse(raw),
      );
    });

    return CurvaSplitResults(
      points: points,
      matchedResults: matched,
      others: others,
    );
  }

  static OrderInDb filterOrder(OrderInDb order, List<OrderTestResult> subset) {
    return Atopica30iHelper.filterOrder(order, subset);
  }
}

/// Helper para extraer y ordenar los 3 puntos de "Glucosuria 2 Horas (3 Puntos)".
class Glucosuria2hHelper {
  static const String packCode = 'CURVA-GLUCOSURIA-2H3P';
  static const List<String> pointLabels = ['Ayunas', '60 Min', '120 Min'];

  static bool matchesResult(OrderTestResult r) {
    final parent = (r.parentExamName ?? '').trim().toLowerCase();
    if (parent.contains('glucosuria 2 horas') ||
        parent.contains('glucosuria 2hrs')) {
      return true;
    }
    final name = r.parameterName.trim().toLowerCase();
    return name == 'glucosuria basal (ayunas)' ||
        name == 'glucosuria 60 minutos' ||
        name == 'glucosuria 120 minutos';
  }

  static int? _pointIndex(OrderTestResult r) {
    final name = r.parameterName.trim().toLowerCase();
    if (name.contains('ayunas') || name.contains('basal')) return 0;
    if (name.contains('60') || name.contains('1 hora')) return 1;
    if (name.contains('120') || name.contains('2 hora')) return 2;
    return null;
  }

  static CurvaSplitResults splitResults(OrderInDb order) {
    final matched = <OrderTestResult>[];
    final others = <OrderTestResult>[];
    final byIndex = <int, OrderTestResult>{};

    for (final r in order.results) {
      if (matchesResult(r)) {
        matched.add(r);
        final idx = _pointIndex(r);
        if (idx != null && !byIndex.containsKey(idx)) {
          byIndex[idx] = r;
        }
      } else {
        others.add(r);
      }
    }

    final points = List<CurvePointData>.generate(3, (i) {
      final res = byIndex[i];
      return CurvePointData(
        index: i,
        shortLabel: pointLabels[i],
        result: res,
      );
    });

    return CurvaSplitResults(
      points: points,
      matchedResults: matched,
      others: others,
    );
  }

  static OrderInDb filterOrder(OrderInDb order, List<OrderTestResult> subset) {
    return Atopica30iHelper.filterOrder(order, subset);
  }
}
