import 'package:flutter_test/flutter_test.dart';
import 'package:serum_app_front/src/cubits/cash_shift_cubit/write_cash_shifts_cubit.dart';
import 'package:serum_business/serum_business.dart';

class _FakeCashShiftsRepository extends CashShiftsRepository {
  _FakeCashShiftsRepository() : super(CashShiftsDataSource());

  Object? errorToThrow;
  CashShiftInDb? openResult;
  CashShiftInDb? closeResult;
  CashShiftInDb? updateResult;
  CashShiftInDb? deleteResult;

  @override
  Future<CashShiftInDb> openShift(CreateCashShift createCashShift) async {
    if (errorToThrow != null) throw errorToThrow!;
    return openResult!;
  }

  @override
  Future<CashShiftInDb> closeShift(
    String shiftId,
    CloseCashShift closeShift, {
    String? userId,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return closeResult!;
  }

  @override
  Future<CashShiftInDb?> updateCashShiftById(
    String shiftId,
    UpdateCashShift cashShift,
  ) async {
    if (errorToThrow != null) throw errorToThrow!;
    return updateResult;
  }

  @override
  Future<CashShiftInDb?> deleteCashShiftById(String shiftId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return deleteResult;
  }
}

void main() {
  late _FakeCashShiftsRepository repository;
  late WriteCashShiftCubit cubit;

  final createPayload = CreateCashShift(
    userId: 'user-1',
    branchId: 'branch-1',
    initialBalance: 50000,
  );

  final closePayload = CloseCashShift(declaredCash: 50000);

  setUp(() {
    repository = _FakeCashShiftsRepository();
    cubit = WriteCashShiftCubit(cashShiftsRepository: repository);
  });

  tearDown(() async {
    await cubit.close();
  });

  group('WriteCashShiftCubit - ApiError y ErrorMessageMixin', () {
    test('emite WriteCashShiftError con mensaje amigable para código conocido',
        () async {
      repository.errorToThrow = BadRequestException(
        {
          'code': 'CASH_SHIFT_NOT_OPEN',
          'detail': 'El turno ya se encuentra cerrado en BD',
        },
        400,
      );

      final result = await cubit.openShift(createPayload);

      expect(result, isNull);
      expect(cubit.state, isA<WriteCashShiftError>());
      final errorState = cubit.state as WriteCashShiftError;
      expect(errorState.error.code, 'CASH_SHIFT_NOT_OPEN');
      expect(
        errorState.message,
        defaultErrorMessages['CASH_SHIFT_NOT_OPEN'],
      );
    });

    test('emite WriteCashShiftError para UnauthorizedException', () async {
      repository.errorToThrow = UnauthorizedException({});

      final result = await cubit.closeShift('shift-1', closePayload);

      expect(result, isNull);
      expect(cubit.state, isA<WriteCashShiftError>());
      final errorState = cubit.state as WriteCashShiftError;
      expect(errorState.error.code, 'UNAUTHORIZED');
      expect(errorState.message, defaultErrorMessages['UNAUTHORIZED']);
    });

    test('usa reason del backend cuando el código no está en defaultErrorMessages',
        () async {
      repository.errorToThrow = BadRequestException(
        {
          'code': 'CUSTOM_SHIFT_RULE',
          'reason': 'No puedes abrir turno sin caja asignada.',
        },
        400,
      );

      await cubit.openShift(createPayload);

      expect(cubit.state, isA<WriteCashShiftError>());
      final errorState = cubit.state as WriteCashShiftError;
      expect(errorState.error.code, 'CUSTOM_SHIFT_RULE');
      expect(errorState.message, 'No puedes abrir turno sin caja asignada.');
    });

    test('update emite CASH_SHIFT_NOT_FOUND cuando el repositorio devuelve null',
        () async {
      repository.updateResult = null;

      await cubit.update('shift-404', UpdateCashShift(notes: 'Nota'));

      expect(cubit.state, isA<WriteCashShiftError>());
      final errorState = cubit.state as WriteCashShiftError;
      expect(errorState.error.code, 'CASH_SHIFT_NOT_FOUND');
      expect(
        errorState.message,
        defaultErrorMessages['CASH_SHIFT_NOT_FOUND'],
      );
    });

    test('delete emite CASH_SHIFT_NOT_FOUND cuando el repositorio devuelve null',
        () async {
      repository.deleteResult = null;

      await cubit.delete('shift-404');

      expect(cubit.state, isA<WriteCashShiftError>());
      final errorState = cubit.state as WriteCashShiftError;
      expect(errorState.error.code, 'CASH_SHIFT_NOT_FOUND');
      expect(
        errorState.message,
        defaultErrorMessages['CASH_SHIFT_NOT_FOUND'],
      );
    });
  });
}
