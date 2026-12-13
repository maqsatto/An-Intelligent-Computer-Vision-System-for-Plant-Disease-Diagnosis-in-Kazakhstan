import '../../../core/error/result.dart';
import '../../../core/http/api_client.dart';
import '../domain/model_info.dart';
import '../domain/model_repository.dart';

class ServerModelRepository implements ModelRepository {
  ServerModelRepository(this._api);

  final ApiClient _api;

  @override
  Future<Result<ModelInfo>> load() => guardResult(() async {
        final json = await _api.get('/v1/model');
        return ModelInfo(
          name: json['name'] as String? ?? 'KZ',
          version: json['version'] as String? ?? 'unknown',
          architecture: json['architecture'] as String? ?? '',
          trainedOn: json['trained_on'] as String?,
          metrics: (json['metrics'] as Map<String, dynamic>?) ?? const {},
          benchmark: [
            for (final row in (json['benchmark'] as List? ?? []))
              if (row is Map<String, dynamic>) row,
          ],
          thresholds: {
            for (final entry in ((json['thresholds'] as Map<String, dynamic>?) ?? const {}).entries)
              if (entry.value is num) entry.key: (entry.value as num).toDouble(),
          },
          limitations: [for (final item in (json['limitations'] as List? ?? [])) '$item'],
          canExplain: json['can_explain'] as bool? ?? false,
          crops: [
            for (final crop in (json['crops'] as List? ?? []).cast<Map<String, dynamic>>())
              ModelCrop(
                id: crop['id'] as String? ?? '',
                name: crop['name'] as String? ?? '',
                conditions: [
                  for (final condition
                      in (crop['conditions'] as List? ?? []).cast<Map<String, dynamic>>())
                    ModelCondition(
                      label: condition['label'] as String? ?? '',
                      cropId: condition['crop'] as String? ?? '',
                      cropName: condition['crop_name'] as String? ?? '',
                      conditionId: condition['condition'] as String? ?? '',
                      conditionName: condition['condition_name'] as String? ?? '',
                      healthy: condition['healthy'] as bool? ?? false,
                    ),
                ],
              ),
          ],
        );
      });
}
