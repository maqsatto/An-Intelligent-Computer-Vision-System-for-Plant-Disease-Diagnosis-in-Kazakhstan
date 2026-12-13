import 'package:agrovision/features/diagnosis/domain/diagnosis.dart';
import 'package:agrovision/features/diagnosis/presentation/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('status badge shows the confidence wording', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              StatusBadge(status: DiagnosisStatus.confident),
              StatusBadge(status: DiagnosisStatus.uncertain),
              StatusBadge(status: DiagnosisStatus.unrecognized),
              ProbabilityBar(value: 0.42),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Предварительное совпадение'), findsOneWidget);
    expect(find.text('Неуверенный результат'), findsOneWidget);
    expect(find.text('Не удалось распознать'), findsOneWidget);
  });

  test('condition copy never invents a diagnosis', () {
    expect(humanCondition('late_blight'), contains('Возможный'));
    expect(humanCondition('unknown_thing'), contains('Гипотеза модели'));
    expect(percent(0.915), '91.5%');
  });
}
