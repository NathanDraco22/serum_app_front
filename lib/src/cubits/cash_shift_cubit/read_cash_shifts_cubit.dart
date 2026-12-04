import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:serum_business/serum_business.dart';

part 'read_cash_shifts_state.dart';

class ReadCashShiftCubit extends Cubit<ReadCashShiftState> {
  ReadCashShiftCubit({required CashShiftsRepository cashShiftsRepository})
      : _repository = cashShiftsRepository,
        super(ReadCashShiftInitial()) {
    _subscription = _repository.eventStream.listen(_handleRepoEvent);
  }

  final CashShiftsRepository _repository;
  StreamSubscription<RepoEvent<CashShiftInDb>>? _subscription;

  Future<void> getAll({
    String? branchId,
    String? userId,
    String? status,
  }) async {
    final currentState = state;
    if (currentState is ReadCashShiftSuccess) {
      emit(ReadCashShiftRefreshing.fromSuccess(currentState));
    } else {
      emit(ReadCashShiftLoading());
    }
    try {
      final items = await _repository.getAllCashShifts(
        branchId: branchId,
        userId: userId,
        status: status,
      );
      if (isClosed) return;
      emit(ReadCashShiftSuccess(items));
    } catch (error) {
      if (isClosed) return;
      emit(ReadCashShiftError(ApiError.fromException(error)));
    }
  }

  Future<void> getById(String shiftId) async {
    emit(ReadCashShiftLoading());
    try {
      final item = await _repository.getCashShiftById(shiftId);
      if (isClosed) return;
      if (item == null) {
        emit(ReadCashShiftError(const ApiError(code: 'CASH_SHIFT_NOT_FOUND')));
      } else {
        emit(ReadCashShiftSuccess([item]));
      }
    } catch (error) {
      if (isClosed) return;
      emit(ReadCashShiftError(ApiError.fromException(error)));
    }
  }

  void _handleRepoEvent(RepoEvent<CashShiftInDb> event) {
    if (isClosed) return;
    switch (event) {
      case RepoItemCreated(:final item):
        markCashShiftCreated(item);
      case RepoItemUpdated(:final item):
        markCashShiftUpdated(item);
      case RepoItemDeleted(:final item):
        markCashShiftDeleted(item);
    }
  }

  void markCashShiftCreated(CashShiftInDb item) {
    if (isClosed) return;
    final currentState = state;
    if (currentState is ReadCashShiftSuccess) {
      final items = [
        item,
        ...currentState.items.where((u) => u.id != item.id)
      ];
      final newItems = [...currentState.newItems, item];
      emit(ReadCashShiftSuccess(items, newItems: newItems));
    }
  }

  void markCashShiftUpdated(CashShiftInDb item) {
    if (isClosed) return;
    final currentState = state;
    if (currentState is ReadCashShiftSuccess) {
      final items =
          currentState.items.map((u) => u.id == item.id ? item : u).toList();
      final updatedItems = [...currentState.updatedItems, item];
      emit(ReadCashShiftSuccess(items, updatedItems: updatedItems));
    }
  }

  void markCashShiftDeleted(CashShiftInDb item) {
    if (isClosed) return;
    final currentState = state;
    if (currentState is ReadCashShiftSuccess) {
      final deletedItems = [...currentState.deletedItems, item];
      emit(ReadCashShiftSuccess(currentState.items, deletedItems: deletedItems));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
