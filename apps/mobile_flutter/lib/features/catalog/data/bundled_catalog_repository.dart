import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../domain/catalog_repository.dart';
import '../domain/crop.dart';
import 'label_mapper.dart';

/// Bundled per-crop config: the class order in this file is the model's output order.
class BundledCatalogRepository implements CatalogRepository {
  const BundledCatalogRepository();

  @override
  Future<Result<List<Crop>>> load({required bool bundled}) async {
    try {
      final raw = await rootBundle.loadString('assets/data/crops.json');
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final crops = <Crop>[
        for (final item in (json['crops'] as List).cast<Map<String, dynamic>>())
          Crop(
            id: item['id'] as String,
            name: item['name'] as String,
            canAssess: false,
            supportStatus: 'local',
            classes: [
              for (final cls in (item['classes'] as List).cast<Map<String, dynamic>>())
                CropClass(
                  classId: cls['id'] as String,
                  conditionId: conditionIdFromLocalClass(cls['id'] as String),
                ),
            ],
          ),
      ];
      return Success(crops);
    } on Exception {
      return const FailureResult(ValidationFailure('Не удалось прочитать локальный каталог культур.'));
    }
  }
}

class BundledConditionCatalog implements ConditionCatalog {
  const BundledConditionCatalog();

  @override
  Future<ConditionInfo?> info(String key) async {
    try {
      final raw = await rootBundle.loadString('assets/data/diseases.json');
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final item = json[key];
      if (item is! Map<String, dynamic>) return null;
      final actions = <String>[
        ...?(item['treatment'] as List?)?.map((x) => '$x'),
        ...?(item['prevention'] as List?)?.map((x) => '$x'),
      ];
      return ConditionInfo(
        name: item['name'] as String? ?? key,
        summary: item['about'] as String?,
        symptoms: (item['symptoms'] as List?)?.map((x) => '$x').join(' '),
        actions: actions,
        healthy: item['healthy'] as bool? ?? false,
      );
    } on Exception {
      return null;
    }
  }
}
