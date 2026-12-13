import '../../../core/error/result.dart';
import '../../../core/http/api_client.dart';
import '../domain/catalog_repository.dart';
import '../domain/crop.dart';

class ServerCatalogRepository implements CatalogRepository {
  ServerCatalogRepository(this._api);

  final ApiClient _api;

  @override
  Future<Result<List<Crop>>> load({required bool bundled}) {
    if (bundled) return Future.value(const Success([]));
    return guardResult(() async {
      final json = await _api.get('/v1/catalog');
      return [
        for (final item in (json['crops'] as List).cast<Map<String, dynamic>>())
          Crop(
            id: item['id'] as String,
            name: item['name_ru'] as String,
            canAssess: item['can_assess'] as bool? ?? false,
            supportStatus: item['support_status'] as String? ?? 'unavailable',
            classes: [
              for (final cls in (item['classes'] as List? ?? []).cast<Map<String, dynamic>>())
                CropClass(
                  classId: cls['class_id'] as String,
                  conditionId: cls['condition_id'] as String,
                ),
            ],
          ),
      ];
    });
  }
}

class ServerConditionCatalog implements ConditionCatalog {
  ServerConditionCatalog(this._api);

  final ApiClient _api;

  @override
  Future<ConditionInfo?> info(String key) async {
    try {
      final json = await _api.get('/v1/knowledge');
      final condition = (json['conditions'] as Map<String, dynamic>)[key];
      if (condition is! Map<String, dynamic>) return null;
      return ConditionInfo(
        name: condition['name'] as String? ?? key,
        summary: condition['summary'] as String?,
        symptoms: condition['symptoms'] as String?,
        actions: (condition['actions'] as List? ?? []).map((x) => '$x').toList(),
        healthy: condition['healthy'] as bool? ?? false,
      );
    } on ApiException {
      return null;
    }
  }
}
