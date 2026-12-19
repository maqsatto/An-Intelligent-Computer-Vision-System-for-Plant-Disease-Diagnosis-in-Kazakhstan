import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../app/ui.dart';
import '../domain/diagnosis.dart';

const Map<String, String> qualityLabels = {
  'blurry': 'Снимок может быть нерезким — переснимите лист крупнее.',
  'dark': 'Слишком темно — снимите лист при дневном свете.',
  'overexposed': 'Пересвет — избегайте прямого солнца и бликов.',
  'low_resolution': 'Низкое разрешение — нужен снимок от 224 px по короткой стороне.',
  'no_vegetation': 'В кадре мало листвы — заполните кадр листом.',
};

const Map<String, String> _conditionFallback = {
  'early_blight': 'Возможный альтернариоз',
  'late_blight': 'Возможный фитофтороз',
  'stripe_rust': 'Возможная жёлтая ржавчина',
  'septoria_source_label': 'Пятнистость листа',
  'healthy_appearance': 'Предположительно здоровый вид',
  'healthy': 'Предположительно здоровый вид',
};

String humanCondition(String id) =>
    _conditionFallback[id] ?? 'Гипотеза модели: ${id.replaceAll('_', ' ')}';

String conditionTitle(Diagnosis diagnosis) {
  final best = diagnosis.best;
  if (best == null) return 'Результат наблюдения';
  return diagnosis.advice?.name ?? humanCondition(best.conditionId);
}

String percent(double probability) => '${(probability.clamp(0, 0.999) * 100).toStringAsFixed(1)}%';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final DiagnosisStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color, background) = switch (status) {
      DiagnosisStatus.confident => ('Предварительное совпадение', AgroColors.brandDark, AgroColors.tint),
      DiagnosisStatus.uncertain => ('Неуверенный результат', AgroColors.warningText, AgroColors.warning),
      DiagnosisStatus.unrecognized => ('Не удалось распознать', AgroColors.danger, AgroColors.dangerTint),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.2),
          ),
        ],
      ),
    );
  }
}

class ProbabilityBar extends StatelessWidget {
  const ProbabilityBar({super.key, required this.value, this.color});

  final double value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tone = color == null
        ? MeterTone.good
        : color == AgroColors.warningText
            ? MeterTone.warn
            : MeterTone.bad;
    return Meter(value: value, tone: tone);
  }
}
