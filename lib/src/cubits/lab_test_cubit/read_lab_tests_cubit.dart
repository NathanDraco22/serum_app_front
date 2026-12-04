import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:serum_business/serum_business.dart';

part 'read_lab_tests_state.dart';

class ReadLabTestCubit extends Cubit<ReadLabTestState> {
  final LabTestsRepository labTestsRepository;
  StreamSubscription<RepoEvent<LabTestInDb>>? _subscription;

  ReadLabTestCubit({required LabTestsRepository labTestsRepository})
      : labTestsRepository = labTestsRepository,
        super(ReadLabTestInitial()) {
    _subscription = labTestsRepository.eventStream.listen(_handleRepoEvent);
  }

  void _handleRepoEvent(RepoEvent<LabTestInDb> event) {
    if (isClosed) return;
    if (event is RepoItemCreated<LabTestInDb>) {
      markLabTestCreated(event.item);
    } else if (event is RepoItemUpdated<LabTestInDb>) {
      markLabTestUpdated(event.item);
    } else if (event is RepoItemDeleted<LabTestInDb>) {
      markLabTestDeleted(event.item);
    }
  }

  /// Carga las pruebas solo si el estado actual aún no es exitoso ([ReadLabTestSuccess]).
  /// Si ya se cargaron con éxito o se encuentran en proceso de carga, no realiza peticiones adicionales.
  Future<void> loadIfNotLoaded({String? branchId}) async {
    if (state is ReadLabTestSuccess ||
        state is ReadLabTestRefreshing ||
        state is ReadLabTestLoading) {
      return;
    }
    await getAll(branchId: branchId);
  }

  Future<void> getAll({String? branchId}) async {
    final currentState = state;
    if (currentState is ReadLabTestSuccess) {
      emit(ReadLabTestRefreshing.fromSuccess(currentState));
    } else {
      emit(ReadLabTestLoading());
    }
    try {
      final items = await labTestsRepository.getAllLabTests(branchId: branchId);
      if (isClosed) return;
      final sortedItems = List<LabTestInDb>.from(items)
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      emit(ReadLabTestSuccess(sortedItems));
    } catch (e) {
      if (isClosed) return;
      emit(ReadLabTestError(ApiError.fromException(e)));
    }
  }

  Future<void> getById(String labTestId, {String? branchId}) async {
    emit(ReadLabTestLoading());
    try {
      final item =
          await labTestsRepository.getLabTestById(labTestId, branchId: branchId);
      if (isClosed) return;
      if (item != null) {
        emit(ReadLabTestSuccess([item]));
      } else {
        emit(ReadLabTestError(const ApiError(code: 'ENTITY_NOT_FOUND')));
      }
    } catch (e) {
      if (isClosed) return;
      emit(ReadLabTestError(ApiError.fromException(e)));
    }
  }

  void markLabTestCreated(LabTestInDb item) {
    if (isClosed) return;
    final currentState = state;
    if (currentState is ReadLabTestSuccess) {
      final items = [item, ...currentState.items.where((u) => u.id != item.id)];
      final newItems = [...currentState.newItems, item];
      emit(ReadLabTestSuccess(items, newItems: newItems));
    }
  }

  void markLabTestUpdated(LabTestInDb item) {
    if (isClosed) return;
    final currentState = state;
    if (currentState is ReadLabTestSuccess) {
      final items = currentState.items.map((u) => u.id == item.id ? item : u).toList();
      final updatedItems = [...currentState.updatedItems, item];
      emit(ReadLabTestSuccess(items, updatedItems: updatedItems));
    }
  }

  void markLabTestDeleted(LabTestInDb item) {
    if (isClosed) return;
    final currentState = state;
    if (currentState is ReadLabTestSuccess) {
      final deletedItems = [...currentState.deletedItems, item];
      emit(ReadLabTestSuccess(currentState.items, deletedItems: deletedItems));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
