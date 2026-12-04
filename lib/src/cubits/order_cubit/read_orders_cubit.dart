import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:serum_business/serum_business.dart';

part 'read_orders_state.dart';

class ReadOrderCubit extends Cubit<ReadOrderState> {
  final OrdersRepository ordersRepository;
  StreamSubscription<RepoEvent<OrderInDb>>? _subscription;

  ReadOrderCubit({required OrdersRepository ordersRepository})
      : ordersRepository = ordersRepository,
        super(ReadOrderInitial()) {
    _subscription = ordersRepository.eventStream.listen(_handleRepoEvent);
  }

  void _handleRepoEvent(RepoEvent<OrderInDb> event) {
    if (isClosed) return;
    if (event is RepoItemCreated<OrderInDb>) {
      markOrderCreated(event.item);
    } else if (event is RepoItemUpdated<OrderInDb>) {
      markOrderUpdated(event.item);
    } else if (event is RepoItemDeleted<OrderInDb>) {
      markOrderDeleted(event.item);
    }
  }

  Future<void> getAll([OrderQueryParams? queryParams]) async {
    final currentState = state;
    if (currentState is ReadOrderSuccess) {
      emit(ReadOrderRefreshing.fromSuccess(currentState));
    } else {
      emit(ReadOrderLoading());
    }
    try {
      final items = await ordersRepository.getAllOrders(queryParams: queryParams);
      if (isClosed) return;
      emit(ReadOrderSuccess(items));
    } catch (e) {
      if (isClosed) return;
      emit(ReadOrderError(ApiError.fromException(e)));
    }
  }

  /// Consulta el estado más reciente de una orden específica en el backend
  /// y actualiza el estado local en memoria sin recargar toda la lista.
  Future<OrderInDb?> refreshOrder(String orderId) async {
    try {
      final item = await ordersRepository.getOrderById(orderId);
      if (item != null && !isClosed) {
        markOrderUpdated(item);
      }
      return item;
    } catch (_) {
      return null;
    }
  }

  Future<void> getById(String orderId) async {
    emit(ReadOrderLoading());
    try {
      final item = await ordersRepository.getOrderById(orderId);
      if (isClosed) return;
      if (item != null) {
        emit(ReadOrderSuccess([item]));
      } else {
        emit(ReadOrderError(const ApiError(code: 'ORDER_NOT_FOUND')));
      }
    } catch (e) {
      if (isClosed) return;
      emit(ReadOrderError(ApiError.fromException(e)));
    }
  }

  void markOrderCreated(OrderInDb item) {
    if (isClosed) return;
    final currentState = state;
    if (currentState is ReadOrderSuccess) {
      final items = [item, ...currentState.items.where((u) => u.id != item.id)];
      final newItems = [...currentState.newItems, item];
      emit(ReadOrderSuccess(items, newItems: newItems));
    }
  }

  void markOrderUpdated(OrderInDb item) {
    if (isClosed) return;
    final currentState = state;
    if (currentState is ReadOrderSuccess) {
      final items = currentState.items.map((u) => u.id == item.id ? item : u).toList();
      final updatedItems = [...currentState.updatedItems, item];
      emit(ReadOrderSuccess(items, updatedItems: updatedItems));
    }
  }

  void markOrderDeleted(OrderInDb item) {
    if (isClosed) return;
    final currentState = state;
    if (currentState is ReadOrderSuccess) {
      final deletedItems = [...currentState.deletedItems, item];
      emit(ReadOrderSuccess(currentState.items, deletedItems: deletedItems));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
