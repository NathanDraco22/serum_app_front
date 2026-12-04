import 'package:flutter_test/flutter_test.dart';
import 'package:serum_app_front/src/cubits/receipt_cubit/write_receipts_cubit.dart';
import 'package:serum_business/serum_business.dart';

class _FakeReceiptsRepository extends ReceiptsRepository {
  _FakeReceiptsRepository() : super(ReceiptsDataSource());

  Object? errorToThrow;
  ReceiptInDb? createResult;
  ReceiptInDb? updateResult;
  ReceiptInDb? deleteResult;

  @override
  Future<ReceiptInDb> createReceipt(CreateReceipt createReceipt) async {
    if (errorToThrow != null) throw errorToThrow!;
    return createResult!;
  }

  @override
  Future<ReceiptInDb?> updateReceiptById(
    String receiptId,
    UpdateReceipt receipt,
  ) async {
    if (errorToThrow != null) throw errorToThrow!;
    return updateResult;
  }

  @override
  Future<ReceiptInDb?> deleteReceiptById(String receiptId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return deleteResult;
  }
}

void main() {
  late _FakeReceiptsRepository repository;
  late WriteReceiptCubit cubit;

  final createPayload = CreateReceipt(
    orderId: 'order-1',
    branchId: 'branch-1',
    amount: 25000,
    performedBy: UserInfo(id: 'user-1', name: 'Cajero'),
  );

  setUp(() {
    repository = _FakeReceiptsRepository();
    cubit = WriteReceiptCubit(receiptsRepository: repository);
  });

  tearDown(() async {
    await cubit.close();
  });

  group('WriteReceiptCubit - ApiError y ErrorMessageMixin', () {
    test('emite WriteReceiptError con mensaje amigable para código conocido',
        () async {
      repository.errorToThrow = BadRequestException(
        {
          'code': 'CASH_SHIFT_NOT_OPEN',
          'detail': 'No hay turno abierto',
        },
        400,
      );

      await cubit.create(createPayload);

      expect(cubit.state, isA<WriteReceiptError>());
      final errorState = cubit.state as WriteReceiptError;
      expect(errorState.error.code, 'CASH_SHIFT_NOT_OPEN');
      expect(
        errorState.message,
        defaultErrorMessages['CASH_SHIFT_NOT_OPEN'],
      );
    });

    test('emite WriteReceiptError para UnauthorizedException', () async {
      repository.errorToThrow = UnauthorizedException({});

      await cubit.create(createPayload);

      expect(cubit.state, isA<WriteReceiptError>());
      final errorState = cubit.state as WriteReceiptError;
      expect(errorState.error.code, 'UNAUTHORIZED');
      expect(errorState.message, defaultErrorMessages['UNAUTHORIZED']);
    });

    test('usa reason del backend cuando el código no está en defaultErrorMessages',
        () async {
      repository.errorToThrow = BadRequestException(
        {
          'code': 'CUSTOM_RECEIPT_ERROR',
          'reason': 'El monto excede el saldo pendiente de la orden.',
        },
        400,
      );

      await cubit.create(createPayload);

      expect(cubit.state, isA<WriteReceiptError>());
      final errorState = cubit.state as WriteReceiptError;
      expect(errorState.error.code, 'CUSTOM_RECEIPT_ERROR');
      expect(
        errorState.message,
        'El monto excede el saldo pendiente de la orden.',
      );
    });

    test('update emite RECEIPT_NOT_FOUND cuando el repositorio devuelve null',
        () async {
      repository.updateResult = null;

      await cubit.update('rec-404', UpdateReceipt(concept: 'Ajuste'));

      expect(cubit.state, isA<WriteReceiptError>());
      final errorState = cubit.state as WriteReceiptError;
      expect(errorState.error.code, 'RECEIPT_NOT_FOUND');
      expect(errorState.message, 'No se encontró el recibo.');
    });

    test('delete emite RECEIPT_NOT_FOUND cuando el repositorio devuelve null',
        () async {
      repository.deleteResult = null;

      await cubit.delete('rec-404');

      expect(cubit.state, isA<WriteReceiptError>());
      final errorState = cubit.state as WriteReceiptError;
      expect(errorState.error.code, 'RECEIPT_NOT_FOUND');
      expect(errorState.message, 'No se encontró el recibo.');
    });
  });
}
