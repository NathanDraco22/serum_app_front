import 'package:serum_business/serum_business.dart';

abstract class ImportsState {
  const ImportsState();
}

class ImportsInitial extends ImportsState {
  const ImportsInitial();
}

class ImportsLoading extends ImportsState {
  final String? message;

  const ImportsLoading({this.message});
}

class ImportsSuccess extends ImportsState {
  final ImportCatalogResult result;

  const ImportsSuccess(this.result);
}

class ImportsPricesSuccess extends ImportsState {
  final ImportBranchPricesResult result;

  const ImportsPricesSuccess(this.result);
}

class ImportsUpdateSuccess extends ImportsState {
  final UpdateImportResult result;

  const ImportsUpdateSuccess(this.result);
}

class ImportsReferenceValuesSuccess extends ImportsState {
  final ReferenceValuesMigrationResult result;

  const ImportsReferenceValuesSuccess(this.result);
}

class ImportsFailure extends ImportsState with ErrorMessageMixin {
  @override
  final ApiError error;

  const ImportsFailure(this.error);
}
