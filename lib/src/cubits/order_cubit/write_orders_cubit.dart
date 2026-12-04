import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:serum_business/serum_business.dart';

part 'write_orders_state.dart';

class WriteOrderCubit extends Cubit<WriteOrderState> {
  final OrdersRepository ordersRepository;

  WriteOrderCubit({required this.ordersRepository}) : super(WriteOrderInitial());

  Future<void> create(CreateOrder createOrder) async {
    emit(WritingOrder());
    try {
      final item = await ordersRepository.createOrder(createOrder);
      emit(OrderCreated(item));
    } catch (e) {
      emit(WriteOrderError(ApiError.fromException(e)));
    }
  }

  Future<void> update(String orderId, UpdateOrder order) async {
    emit(WritingOrder());
    try {
      final item = await ordersRepository.updateOrderById(orderId, order);
      if (item != null) {
        emit(OrderUpdated(item));
      } else {
        emit(WriteOrderError(const ApiError(code: 'ORDER_NOT_FOUND')));
      }
    } catch (e) {
      emit(WriteOrderError(ApiError.fromException(e)));
    }
  }

  Future<void> delete(String orderId, {String? reason}) async {
    emit(WritingOrder());
    try {
      final item = await ordersRepository.deleteOrderById(
        orderId,
        reason: reason,
      );
      if (item != null) {
        emit(OrderDeleted(item));
      } else {
        emit(WriteOrderError(const ApiError(code: 'ORDER_NOT_FOUND')));
      }
    } catch (e) {
      emit(WriteOrderError(ApiError.fromException(e)));
    }
  }

  Future<void> payOrder(String orderId, OrderPayRequest request) async {
    emit(WritingOrder());
    try {
      final item = await ordersRepository.payOrder(orderId, request);
      emit(OrderPaid(item));
    } catch (e) {
      emit(WriteOrderError(ApiError.fromException(e)));
    }
  }

  Future<void> approveOrder(String orderId, OrderApproveRequest request) async {
    emit(WritingOrder());
    try {
      final item = await ordersRepository.approveOrder(orderId, request);
      emit(OrderApproved(item));
    } catch (e) {
      emit(WriteOrderError(ApiError.fromException(e)));
    }
  }

  Future<void> finalizeOrder(String orderId) async {
    emit(WritingOrder());
    try {
      final item = await ordersRepository.finalizeOrder(orderId);
      emit(OrderFinalized(item));
    } catch (e) {
      emit(WriteOrderError(ApiError.fromException(e)));
    }
  }

  Future<void> reopenOrder(String orderId, OrderReopenRequest request) async {
    emit(WritingOrder());
    try {
      final item = await ordersRepository.reopenOrder(orderId, request);
      emit(OrderReopened(item));
    } catch (e) {
      emit(WriteOrderError(ApiError.fromException(e)));
    }
  }
}
