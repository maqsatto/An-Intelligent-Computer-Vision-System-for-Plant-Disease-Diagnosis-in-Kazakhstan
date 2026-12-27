import '../../../core/error/result.dart';
import '../../../core/http/api_client.dart';
import '../domain/history_entry.dart';
import '../domain/history_repository.dart';

class ServerHistoryRepository implements HistoryRepository {
  ServerHistoryRepository(this._api);

  final ApiClient _api;

  @override
  Future<Result<List<HistoryEntry>>> page({String? cursor}) => guardResult(() async {
        final query = cursor == null ? '' : '&cursor=${Uri.encodeComponent(cursor)}';
        final json = await _api.get('/v1/observations?limit=20$query');
        return [
          for (final item in (json['items'] as List).cast<Map<String, dynamic>>())
            _entry(item),
        ];
      });

  static HistoryEntry _entry(Map<String, dynamic> item) {
    final assessments = (item['assessments'] as List? ?? []).cast<Map<String, dynamic>>();
    final completed = assessments.where((a) => a['status'] == 'completed').toList();
    final result = completed.isEmpty
        ? null
        : completed.last['result'] as Map<String, dynamic>?;
    final candidates = (result?['candidates'] as List? ?? []).cast<Map<String, dynamic>>();
    final candidate = candidates.isNotEmpty
        ? candidates.first
        : result?['prediction'] as Map<String, dynamic>?;
    return HistoryEntry(
      id: item['id'] as String,
      assessmentId: completed.isEmpty ? null : completed.last['id'] as String?,
      createdAt: DateTime.tryParse(item['created_at'] as String? ?? '') ?? DateTime.now(),
      cropId: item['crop_id'] as String? ?? 'auto',
      status: result?['model_status'] as String? ?? (completed.isEmpty ? 'pending' : 'unknown'),
      conditionId: candidate?['condition_id'] as String?,
      probability: (candidate?['score'] as num?)?.toDouble(),
    );
  }

  @override
  Future<Result<void>> delete(String id) => guardResult(() => _api.delete('/v1/observations/$id'));
}
