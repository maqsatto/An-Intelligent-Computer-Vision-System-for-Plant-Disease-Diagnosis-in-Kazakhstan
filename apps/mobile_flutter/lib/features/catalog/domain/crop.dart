class CropClass {
  const CropClass({required this.classId, required this.conditionId});

  /// `potato__late_blight` on the server, `potato_late_blight` for a bundled model.
  final String classId;
  final String conditionId;
}

class Crop {
  const Crop({
    required this.id,
    required this.name,
    required this.canAssess,
    required this.supportStatus,
    required this.classes,
  });

  final String id;
  final String name;
  final bool canAssess;

  /// `development`, `validated` or `unavailable` (server vocabulary).
  final String supportStatus;
  final List<CropClass> classes;

  bool get isAuto => id == 'auto';
  bool get supportsAnalysis => canAssess && classes.isNotEmpty;
}
