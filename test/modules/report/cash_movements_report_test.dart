import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:serum_app_front/src/cubits/report_cubit/report_cubit.dart';
import 'package:serum_app_front/src/cubits/report_cubit/report_state.dart';
import 'package:serum_app_front/src/modules/report/dialogs/cash_movements_report_models.dart';
import 'package:serum_app_front/src/modules/report/widgets/financial_report_view.dart';
import 'package:serum_app_front/src/tools/exports/exports.dart';
import 'package:serum_business/serum_business.dart';

class _FakeReportCubit extends Cubit<ReportState> implements ReportCubit {
  _FakeReportCubit()
      : super(
          ReportState(
            startDate: DateTime(2026, 12, 1),
            endDate: DateTime(2026, 12, 12),
          ),
        );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CashMovementInDb _makeMovement({
  required String id,
  required String movementType,
  required int amount,
  String paymentMethod = 'cash',
  String concept = 'Movimiento de prueba',
  String operatorName = 'Ana López',
  bool isDeleted = false,
  int? createdAt,
}) {
  return CashMovementInDb(
    id: id,
    shiftId: 'shift-1',
    branchId: 'branch-1',
    movementType: movementType,
    paymentMethod: paymentMethod,
    amount: amount,
    concept: concept,
    performedBy: UserInfo(id: 'user-1', name: operatorName),
    createdAt: createdAt ?? DateTime(2026, 12, 10, 10, 30).millisecondsSinceEpoch,
    isDeleted: isDeleted,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleMovements = <CashMovementInDb>[
    _makeMovement(
      id: 'm1',
      movementType: 'income',
      amount: 150000, // 1500.00
      paymentMethod: 'cash',
      concept: 'Reposición de caja chica',
      operatorName: 'Carlos Ruiz',
      createdAt: DateTime(2026, 12, 10, 9, 0).millisecondsSinceEpoch,
    ),
    _makeMovement(
      id: 'm2',
      movementType: 'withdrawal',
      amount: 45000, // 450.00
      paymentMethod: 'cash',
      concept: 'Compra de papelería',
      operatorName: 'Ana López',
      createdAt: DateTime(2026, 12, 10, 11, 0).millisecondsSinceEpoch,
    ),
    _makeMovement(
      id: 'm3',
      movementType: 'income',
      amount: 80000, // 800.00
      paymentMethod: 'transfer',
      concept: 'Aporte extraordinario',
      operatorName: 'Carlos Ruiz',
      createdAt: DateTime(2026, 12, 11, 14, 15).millisecondsSinceEpoch,
    ),
    _makeMovement(
      id: 'm4',
      movementType: 'withdrawal',
      amount: 20000, // 200.00
      paymentMethod: 'card',
      concept: 'Mensajería urgente',
      operatorName: 'Ana López',
      isDeleted: true,
    ),
  ];

  group('CashMovementsReportModels', () {
    test('filtra correctamente por alcance (Ambas, Solo Entradas, Solo Salidas) excluyendo anulados', () {
      final all = filterCashMovements(
        sampleMovements,
        scope: CashMovementReportScope.all,
      );
      expect(all.map((e) => e.id).toList(), ['m3', 'm2', 'm1']);

      final incomes = filterCashMovements(
        sampleMovements,
        scope: CashMovementReportScope.income,
      );
      expect(incomes.map((e) => e.id).toList(), ['m3', 'm1']);

      final withdrawals = filterCashMovements(
        sampleMovements,
        scope: CashMovementReportScope.withdrawal,
      );
      expect(withdrawals.map((e) => e.id).toList(), ['m2']);
    });

    test('filtra por método de pago y búsqueda de texto', () {
      final transferOnly = filterCashMovements(
        sampleMovements,
        paymentMethod: 'transfer',
      );
      expect(transferOnly.map((e) => e.id).toList(), ['m3']);

      final byConcept = filterCashMovements(
        sampleMovements,
        searchQuery: 'papelería',
      );
      expect(byConcept.map((e) => e.id).toList(), ['m2']);

      final byOperator = filterCashMovements(
        sampleMovements,
        searchQuery: 'carlos',
      );
      expect(byOperator.map((e) => e.id).toList(), ['m3', 'm1']);
    });

    test('calcula totales de entradas, salidas y balance neto en centavos', () {
      final summary = computeCashMovementsSummary(sampleMovements);

      expect(summary.totalIncome, 230000); // 150000 + 80000
      expect(summary.totalWithdrawal, 45000); // m4 está isDeleted
      expect(summary.netBalance, 185000);
      expect(summary.incomeCount, 2);
      expect(summary.withdrawalCount, 1);
      expect(summary.totalCount, 3);
      expect(summary.cashIncome, 150000);
      expect(summary.transferIncome, 80000);
      expect(summary.cashWithdrawal, 45000);
    });
  });

  group('Exportación Excel y PDF por alcance', () {
    for (final scope in CashMovementReportScope.values) {
      test('genera bytes Excel válidos para alcance ${scope.name}', () async {
        final template = CashMovementsReportExcelTemplate(
          movements: sampleMovements,
          scope: scope,
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 12),
          branchName: 'Matriz',
          generatedBy: 'Admin',
        );

        final bytes = await template.buildBytes();
        expect(bytes, isNotNull);
        expect(bytes!.isNotEmpty, isTrue);
      });

      test('genera documento PDF válido para alcance ${scope.name}', () async {
        final template = CashMovementsReportPdfTemplate(
          movements: sampleMovements,
          scope: scope,
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 12),
          branchName: 'Matriz',
          generatedBy: 'Admin',
        );

        final doc = await template.buildDocument();
        final pdfBytes = await doc.save();
        expect(pdfBytes.isNotEmpty, isTrue);
      });
    }
  });

  group('FinancialReportView', () {
    testWidgets('muestra el botón de Movimientos de caja en la vista financiera',
        (tester) async {
      final report = FinancialReportResponse(
        startDate: DateTime(2026, 12, 1).millisecondsSinceEpoch,
        endDate: DateTime(2026, 12, 12).millisecondsSinceEpoch,
        summary: FinancialSummaryReport(
          totalBilled: 500000,
          totalCollected: 450000,
          pendingReceivables: 50000,
          ordersCount: 10,
          transactionsCount: 9,
          paymentMethods: PaymentMethodsBreakdown(
            cash: 300000,
            card: 100000,
            transfer: 50000,
          ),
        ),
        byBranch: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BlocProvider<ReportCubit>(
              create: (_) => _FakeReportCubit(),
              child: FinancialReportView(report: report),
            ),
          ),
        ),
      );

      expect(
        find.byKey(const Key('cash_movements_report_button')),
        findsOneWidget,
      );
      expect(find.text('Movimientos de caja'), findsOneWidget);
    });
  });
}
