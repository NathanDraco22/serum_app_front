import 'package:flutter_test/flutter_test.dart';
import 'package:serum_app_front/src/cubits/cash_movement_cubit/write_cash_movements_cubit.dart';
import 'package:serum_business/serum_business.dart';

class _FakeCashMovementsRepository extends CashMovementsRepository {
  _FakeCashMovementsRepository() : super(CashMovementsDataSource());

  Object? errorToThrow;
  CashMovementInDb? createResult;
  CashMovementInDb? updateResult;
  CashMovementInDb? deleteResult;

  @override
  Future<CashMovementInDb> createCashMovement(
    CreateCashMovement createCashMovement,
  ) async {
    if (errorToThrow != null) throw errorToThrow!;
    return createResult!;
  }

  @override
  Future<CashMovementInDb?> updateCashMovementById(
    String cashMovementId,
    UpdateCashMovement cashMovement,
  ) async {
    if (errorToThrow != null) throw errorToThrow!;
    return updateResult;
  }

  @override
  Future<CashMovementInDb?> deleteCashMovementById(
    String cashMovementId,
  ) async {
    if (errorToThrow != null) throw errorToThrow!;
    return deleteResult;
  }
}

void main() {
  late _FakeCashMovementsRepository repository;
  late WriteCashMovementCubit cubit;

  final createPayload = CreateCashMovement(
    shiftId: 'shift-1',
    branchId: 'branch-1',
    movementType: 'withdrawal',
    amount: 10000,
    concept: 'Compra de insumos',
    performedBy: UserInfo(id: 'user-1', name: 'Operador'),
  );

  setUp(() {
    repository = _FakeCashMovementsRepository();
    cubit = WriteCashMovementCubit(cashMovementsRepository: repository);
  });

  tearDown(() async {
    await cubit.close();
  });

  group('WriteCashMovementCubit - ApiError y ErrorMessageMixin', () {
    test('emite WriteCashMovementError con mensaje amigable para código conocido',
        () async {
      repository.errorToThrow = BadRequestException(
        {
          'code': 'INSUFFICIENT_METHOD_BALANCE',
          'detail': 'Saldo insuficiente en efectivo',
        },
        400,
      );

      final result = await cubit.create(createPayload);

      expect(result, isNull);
      expect(cubit.state, isA<WriteCashMovementError>());
      final errorState = cubit.state as WriteCashMovementError;
      expect(errorState.error.code, 'INSUFFICIENT_METHOD_BALANCE');
      expect(
        errorState.message,
        defaultErrorMessages['INSUFFICIENT_METHOD_BALANCE'],
      );
    });

    test('usa reason del backend cuando el código no está en defaultErrorMessages',
        () async {
      repository.errorToThrow = BadRequestException(
        {
          'code': 'CUSTOM_MOVEMENT_ERROR',
          'reason': 'El movimiento supera el límite permitido por turno.',
        },
        400,
      );

      await cubit.create(createPayload);

      expect(cubit.state, isA<WriteCashMovementError>());
      final errorState = cubit.state as WriteCashMovementError;
      expect(errorState.error.code, 'CUSTOM_MOVEMENT_ERROR');
      expect(
        errorState.message,
        'El movimiento supera el límite permitido por turno.',
      );
    });

    test(
        'update emite CASH_MOVEMENT_NOT_FOUND cuando el repositorio devuelve null',
        () async {
      repository.updateResult = null;

      await cubit.update('mov-404', UpdateCashMovement(concept: 'Ajuste'));

      expect(cubit.state, isA<WriteCashMovementError>());
      final errorState = cubit.state as WriteCashMovementError;
      expect(errorState.error.code, 'CASH_MOVEMENT_NOT_FOUND');
      expect(
        errorState.message,
        defaultErrorMessages['CASH_MOVEMENT_NOT_FOUND'],
      );
    });

    test(
        'delete emite CASH_MOVEMENT_NOT_FOUND cuando el repositorio devuelve null',
        () async {
      repository.deleteResult = null;

      await cubit.delete('mov-404');

      expect(cubit.state, isA<WriteCashMovementError>());
      final errorState = cubit.state as WriteCashMovementError;
      expect(errorState.error.code, 'CASH_MOVEMENT_NOT_FOUND');
      expect(
        errorState.message,
        defaultErrorMessages['CASH_MOVEMENT_NOT_FOUND'],
      );
    });
  });
}
