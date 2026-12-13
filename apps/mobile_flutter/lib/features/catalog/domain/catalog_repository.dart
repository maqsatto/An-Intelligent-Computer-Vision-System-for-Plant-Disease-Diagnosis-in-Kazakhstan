import '../../../core/error/result.dart';
import 'crop.dart';

class ConditionInfo {
  const ConditionInfo({
    required this.name,
    this.summary,
    this.symptoms,
    this.actions = const [],
    this.healthy = false,
  });

  final String name;
  final String? summary;
  final String? symptoms;
  final List<String> actions;
  final bool healthy;
}

abstract interface class CatalogRepository {
  /// [bundled] selects the on-device config instead of the server catalog.
  Future<Result<List<Crop>>> load({required bool bundled});
}

abstract interface class ConditionCatalog {
  /// Accepts a server condition id or a bundled class id, depending on the source.
  Future<ConditionInfo?> info(String key);
}
