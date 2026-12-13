import '../../../core/error/result.dart';
import 'model_info.dart';

abstract interface class ModelRepository {
  Future<Result<ModelInfo>> load();
}
