import '../../../core/error/result.dart';

abstract interface class FeedbackRepository {
  Future<Result<void>> submit({
    required String assessmentId,
    bool? helpful,
    bool suspectedError = false,
    String? note,
  });
}
