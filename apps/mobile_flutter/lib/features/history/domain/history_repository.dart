import '../../../core/error/result.dart';
import 'history_entry.dart';

abstract interface class HistoryRepository {
  Future<Result<List<HistoryEntry>>> page({String? cursor});

  Future<Result<void>> delete(String id);
}
