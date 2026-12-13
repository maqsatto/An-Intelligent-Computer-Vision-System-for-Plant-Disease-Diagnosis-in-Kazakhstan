import '../../../core/error/result.dart';
import 'catalog_repository.dart';
import 'crop.dart';

class LoadCatalog {
  const LoadCatalog(this._repository);

  final CatalogRepository _repository;

  Future<Result<List<Crop>>> call({required bool bundled}) => _repository.load(bundled: bundled);
}
