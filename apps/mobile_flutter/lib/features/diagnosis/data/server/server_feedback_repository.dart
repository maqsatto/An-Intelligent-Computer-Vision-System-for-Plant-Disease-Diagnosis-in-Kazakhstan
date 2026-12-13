import '../../../../core/error/result.dart';
import '../../../../core/http/api_client.dart';
import '../../domain/feedback_repository.dart';

class ServerFeedbackRepository implements FeedbackRepository {
  ServerFeedbackRepository(this._api);

  final ApiClient _api;

  @override
  Future<Result<void>> submit({
    required String assessmentId,
    bool? helpful,
    bool suspectedError = false,
    String? note,
  }) =>
      guardResult(() async {
        await _api.postJson('/v1/assessments/$assessmentId/feedback', {
          'helpful': helpful,
          'suspected_error': suspectedError,
          'note': note,
        });
      });
}
