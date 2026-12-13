import 'package:agrovision/app/providers.dart';
import 'package:agrovision/features/catalog/domain/crop.dart';
import 'package:agrovision/features/diagnosis/domain/diagnosis.dart';
import 'package:agrovision/features/diagnosis/presentation/result_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeCatalogController extends CatalogController {
  _FakeCatalogController(this._crops);

  final List<Crop> _crops;

  @override
  Future<List<Crop>> build() async => _crops;
}

const _crops = [
  Crop(id: 'potato', name: 'Картофель', canAssess: true, supportStatus: 'development', classes: []),
  Crop(id: 'tomato', name: 'Томат', canAssess: true, supportStatus: 'development', classes: []),
];

Candidate candidate(String conditionId, double probability) => Candidate(
      classId: 'potato__$conditionId',
      cropId: 'potato',
      conditionId: conditionId,
      probability: probability,
    );

Diagnosis diagnosis({
  DiagnosisStatus status = DiagnosisStatus.confident,
  List<Candidate>? candidates,
  List<String> qualityFlags = const [],
  DiagnosisMode mode = DiagnosisMode.server,
  String? assessmentId,
}) =>
    Diagnosis(
      status: status,
      candidates: candidates ?? [candidate('late_blight', 0.82)],
      qualityFlags: qualityFlags,
      provenance: Provenance(mode: mode, modelName: 'kz', modelVersion: 'kz-v2', latencyMs: 900),
      assessmentId: assessmentId,
    );

Future<void> pumpResult(WidgetTester tester, Diagnosis value) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [catalogControllerProvider.overrideWith(() => _FakeCatalogController(_crops))],
      child: MaterialApp(home: ResultScreen(diagnosis: value)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('candidates keep their order under the best one', (tester) async {
    await pumpResult(
      tester,
      diagnosis(
        status: DiagnosisStatus.uncertain,
        candidates: [candidate('late_blight', 0.62), candidate('early_blight', 0.31), candidate('scab', 0.04)],
      ),
    );

    expect(find.text('Возможный фитофтороз'), findsOneWidget);
    expect(find.text('Другие варианты'), findsOneWidget);
    final early = tester.getTopLeft(find.text('Возможный альтернариоз'));
    final scab = tester.getTopLeft(find.text('Гипотеза модели: scab'));
    expect(early.dy, lessThan(scab.dy), reason: 'candidate order must follow the model ranking');
  });

  testWidgets('the on-device result carries the field disclaimer', (tester) async {
    await pumpResult(tester, diagnosis(mode: DiagnosisMode.onDevice, candidates: [candidate('late_blight', 0.7)]));

    expect(find.textContaining('PlantVillage'), findsWidgets);
    expect(find.textContaining('это не диагноз'), findsOneWidget);
  });

  testWidgets('unrecognized shows the retake guidance', (tester) async {
    await pumpResult(
      tester,
      diagnosis(
        status: DiagnosisStatus.unrecognized,
        candidates: [candidate('late_blight', 0.2)],
      ),
    );

    expect(find.text('Не удалось распознать'), findsOneWidget);
    expect(find.textContaining('снять один лист крупнее'), findsOneWidget);
  });

  testWidgets('quality flags render their Russian warnings', (tester) async {
    await pumpResult(
      tester,
      diagnosis(qualityFlags: ['blurry', 'dark']),
    );

    expect(find.textContaining('нерезким'), findsOneWidget);
    expect(find.textContaining('Слишком темно'), findsOneWidget);
  });

  testWidgets('feedback is offered only for a stored server assessment', (tester) async {
    await pumpResult(tester, diagnosis(assessmentId: 'a-1'));
    expect(find.text('Помог ли результат?'), findsOneWidget);
  });

  testWidgets('no feedback card without an assessment id', (tester) async {
    await pumpResult(tester, diagnosis(mode: DiagnosisMode.onDevice));
    expect(find.text('Помог ли результат?'), findsNothing);
  });
}
