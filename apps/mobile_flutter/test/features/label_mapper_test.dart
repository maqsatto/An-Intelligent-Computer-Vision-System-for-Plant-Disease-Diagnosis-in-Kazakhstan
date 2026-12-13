import 'package:agrovision/features/catalog/data/label_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps server labels to condition ids', () {
    expect(conditionIdFromLocalClass('potato_late_blight'), 'late_blight');
    expect(conditionIdFromLocalClass('tomato_yellow_leaf_curl_virus'), 'yellow_leaf_curl_virus');
  });

  test('builds both label shapes', () {
    expect(serverLabel('potato', 'late_blight'), 'potato__late_blight');
    expect(localClassId('potato', 'late_blight'), 'potato_late_blight');
  });

  test('corn is the same crop as maize', () {
    expect(canonicalCropId('corn'), 'maize');
    expect(serverLabel('corn', 'common_rust'), 'maize__common_rust');
    expect(localClassId('corn', 'common_rust'), 'maize_common_rust');
    expect(canonicalCropId('wheat'), 'wheat');
  });
}
