/// Crop-id and label translation between the server bundle and the bundled models.
const Map<String, String> _cropAliases = {'corn': 'maize'};

String canonicalCropId(String cropId) => _cropAliases[cropId] ?? cropId;

/// `potato_late_blight` -> `late_blight` (crop ids are single tokens).
String conditionIdFromLocalClass(String classId) {
  final index = classId.indexOf('_');
  return index < 0 ? classId : classId.substring(index + 1);
}

/// Server label: `potato__late_blight`.
String serverLabel(String cropId, String conditionId) =>
    '${canonicalCropId(cropId)}__$conditionId';

/// Bundled class id: `potato_late_blight`.
String localClassId(String cropId, String conditionId) => '${canonicalCropId(cropId)}_$conditionId';
