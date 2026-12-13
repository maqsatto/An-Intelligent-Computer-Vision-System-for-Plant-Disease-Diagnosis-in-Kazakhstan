import 'package:material_ui/material_ui.dart';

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
    final (label, color) = switch (status) {
      DiagnosisStatus.confident => ('Предварительное совпадение', const Color(0xFF2E7D32)),
      DiagnosisStatus.uncertain => ('Неуверенный результат', const Color(0xFFB26A00)),
      DiagnosisStatus.unrecognized => ('Не удалось распознать', const Color(0xFFB3261E)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.4),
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1),
        minHeight: 8,
        backgroundColor: const Color(0xFFE6ECE0),
        color: color ?? Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class ModeSwitch extends StatelessWidget {
  const ModeSwitch({super.key, required this.mode, required this.onChanged});

  final DiagnosisMode mode;
  final ValueChanged<DiagnosisMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<DiagnosisMode>(
      segments: const [
        ButtonSegment(
          value: DiagnosisMode.server,
          label: Text('Онлайн'),
          icon: Icon(Icons.cloud_outlined),
        ),
        ButtonSegment(
          value: DiagnosisMode.onDevice,
          label: Text('Локально'),
          icon: Icon(Icons.smartphone),
        ),
      ],
      selected: {mode},
      onSelectionChanged: (selection) => onChanged(selection.first),
    );
  }
}
