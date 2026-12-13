class ModelCondition {
  const ModelCondition({
    required this.label,
    required this.cropId,
    required this.cropName,
    required this.conditionId,
    required this.conditionName,
    required this.healthy,
  });

  final String label;
  final String cropId;
  final String cropName;
  final String conditionId;
  final String conditionName;
  final bool healthy;
}

class ModelCrop {
  const ModelCrop({required this.id, required this.name, required this.conditions});

  final String id;
  final String name;
  final List<ModelCondition> conditions;
}

class ModelInfo {
  const ModelInfo({
    required this.name,
    required this.version,
    required this.architecture,
    required this.canExplain,
    required this.thresholds,
    required this.limitations,
    required this.crops,
    this.trainedOn,
    this.metrics = const {},
    this.benchmark = const [],
  });

  final String name;
  final String version;
  final String architecture;
  final String? trainedOn;
  final Map<String, dynamic> metrics;
  final List<Map<String, dynamic>> benchmark;
  final Map<String, double> thresholds;
  final List<String> limitations;
  final bool canExplain;
  final List<ModelCrop> crops;

  double? benchmarkFieldAccuracy(Map<String, dynamic> row) {
    final value = row['field_acc'];
    return value is num ? value.toDouble() : null;
  }
}
