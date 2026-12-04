import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:serum_business/serum_business.dart';

import 'imports_state.dart';

class ImportsCubit extends Cubit<ImportsState> {
  final ImportsRepository importsRepository;

  ImportsCubit({required this.importsRepository}) : super(const ImportsInitial());

  ImportCatalogResult? get lastResult => importsRepository.lastResult;
  ImportBranchPricesResult? get lastPricesResult => importsRepository.lastPricesResult;
  UpdateImportResult? get lastUpdateResult => importsRepository.lastUpdateResult;
  ReferenceValuesMigrationResult? get lastReferenceValuesResult =>
      importsRepository.lastReferenceValuesResult;

  Future<ImportCatalogResult?> importDefaultCatalog() async {
    emit(const ImportsLoading(message: 'Importando catálogo clínico maestro por defecto...'));
    try {
      final result = await importsRepository.importDefaultCatalog();
      if (isClosed) return result;
      emit(ImportsSuccess(result));
      return result;
    } catch (e) {
      if (isClosed) return null;
      emit(ImportsFailure(ApiError.fromException(e)));
      return null;
    }
  }

  Future<ImportCatalogResult?> importLabTests() async {
    emit(const ImportsLoading(message: 'Importando pruebas de laboratorio por defecto...'));
    try {
      final result = await importsRepository.importLabTests();
      if (isClosed) return result;
      emit(ImportsSuccess(result));
      return result;
    } catch (e) {
      if (isClosed) return null;
      emit(ImportsFailure(ApiError.fromException(e)));
      return null;
    }
  }

  Future<ImportCatalogResult?> importNewLabTestsFile({
    required Uint8List bytes,
    required String fileName,
  }) async {
    emit(
      ImportsLoading(
        message: 'Importando pruebas nuevas desde "$fileName" (sin sobrescribir existentes)...',
      ),
    );
    try {
      final result = await importsRepository.importNewLabTestsFile(
        bytes: bytes,
        fileName: fileName,
      );
      if (isClosed) return result;
      emit(ImportsSuccess(result));
      return result;
    } catch (e) {
      if (isClosed) return null;
      emit(ImportsFailure(ApiError.fromException(e)));
      return null;
    }
  }

  Future<ImportBranchPricesResult?> importBranchPrices({
    required String sourceBranchId,
    required String targetBranchId,
    bool mustOverridePrice = false,
  }) async {
    emit(const ImportsLoading(message: 'Importando precios entre sucursales...'));
    try {
      final result = await importsRepository.importBranchPrices(
        sourceBranchId: sourceBranchId,
        targetBranchId: targetBranchId,
        mustOverridePrice: mustOverridePrice,
      );
      if (isClosed) return result;
      emit(ImportsPricesSuccess(result));
      return result;
    } catch (e) {
      if (isClosed) return null;
      emit(ImportsFailure(ApiError.fromException(e)));
      return null;
    }
  }

  Future<UpdateImportResult?> updateCatalog({
    bool overridePrice = false,
    bool updateLabTest = true,
    bool preserveReferenceValues = true,
  }) async {
    emit(const ImportsLoading(message: 'Actualizando y sincronizando catálogo clínico maestro...'));
    try {
      final result = await importsRepository.updateCatalog(
        overridePrice: overridePrice,
        updateLabTest: updateLabTest,
        preserveReferenceValues: preserveReferenceValues,
      );
      if (isClosed) return result;
      emit(ImportsUpdateSuccess(result));
      return result;
    } catch (e) {
      if (isClosed) return null;
      emit(ImportsFailure(ApiError.fromException(e)));
      return null;
    }
  }

  Future<ReferenceValuesMigrationResult?> migrateReferenceValues({
    required List<Map<String, dynamic>> tests,
    String? fileName,
  }) async {
    final label = fileName != null ? ' desde "$fileName"' : '';
    emit(ImportsLoading(message: 'Migrando rangos de referencia$label...'));
    try {
      final result = await importsRepository.migrateReferenceValues(tests: tests);
      if (isClosed) return result;
      emit(ImportsReferenceValuesSuccess(result));
      return result;
    } catch (e) {
      if (isClosed) return null;
      emit(ImportsFailure(ApiError.fromException(e)));
      return null;
    }
  }

  void reset() {
    emit(const ImportsInitial());
  }
}
