import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../domain/diagnosis.dart';
import 'feedback_card.dart';
import 'widgets.dart';

class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key, required this.diagnosis});

  final Diagnosis diagnosis;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final best = diagnosis.best;
    return Scaffold(
      appBar: AppBar(title: const Text('Результат')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          StatusBadge(status: diagnosis.status),
          const SizedBox(height: 12),
          Text(conditionTitle(diagnosis), style: theme.textTheme.headlineSmall),
          if (best != null) ...[
            const SizedBox(height: 4),
            Text(cropLabel(ref, best.cropId), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            ProbabilityBar(value: best.probability),
            const SizedBox(height: 6),
            Text('Уверенность модели: ${percent(best.probability)}', style: theme.textTheme.bodySmall),
          ],
          if (diagnosis.status == DiagnosisStatus.unrecognized) ...[
            const SizedBox(height: 12),
            Text(
              'Попробуйте снять один лист крупнее, при дневном свете, и выберите культуру вручную.',
              style: theme.textTheme.bodyMedium,
            ),
          ],
          if (diagnosis.cropMismatch case final mismatch?) ...[
            const SizedBox(height: 12),
            _Warning(
              text: 'Фото больше похоже на культуру «${cropLabel(ref, mismatch.cropId)}» '
                  '(${percent(mismatch.probability)}). Проверьте выбранную культуру.',
            ),
          ],
          if (diagnosis.qualityFlags.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final flag in diagnosis.qualityFlags) _Warning(text: qualityLabels[flag] ?? 'Замечание: $flag'),
          ],
          if (diagnosis.candidates.length > 1) ...[
            const SizedBox(height: 20),
            Text('Другие варианты', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final candidate in diagnosis.candidates.skip(1))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(conditionTitleFor(candidate))),
                        Text(percent(candidate.probability), style: theme.textTheme.bodySmall),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ProbabilityBar(value: candidate.probability, color: const Color(0xFFB26A00)),
                  ],
                ),
              ),
          ],
          if (_attentionBytes(diagnosis.attentionImage) case final bytes?) ...[
            const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(bytes, fit: BoxFit.cover),
            ),
            const SizedBox(height: 6),
            Text(
              'Красным отмечены области, сильнее всего повлиявшие на результат. '
              'Это подсказка, а не точная разметка поражения.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (diagnosis.advice case final advice?) ...[
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(advice.name, style: theme.textTheme.titleMedium),
                    if (advice.summary case final summary?) ...[
                      const SizedBox(height: 8),
                      Text(summary),
                    ],
                    if (advice.symptoms case final symptoms?) ...[
                      const SizedBox(height: 12),
                      Text('Признаки', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 4),
                      Text(symptoms),
                    ],
                    if (advice.actions.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Что делать', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 4),
                      for (final action in advice.actions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text('• $action'),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(diagnosis.provenance.modelLabel, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          if (diagnosis.assessmentId != null) ...[
            const SizedBox(height: 8),
            FeedbackCard(assessmentId: diagnosis.assessmentId!),
          ],
          Text(
            diagnosis.provenance.mode == DiagnosisMode.onDevice
                ? 'Модель обучена на лабораторных фотографиях PlantVillage; в поле её точность ниже, '
                    'это не диагноз.'
                : 'Гипотеза модели по одному снимку, а не подтверждённый диагноз. '
                    'Решение об обработке принимает агроном.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  static Uint8List? _attentionBytes(String? image) {
    if (image == null || image.isEmpty) return null;
    final data = image.contains(',') ? image.split(',').last : image;
    try {
      return base64Decode(data);
    } on FormatException {
      return null;
    }
  }

  String cropLabel(WidgetRef ref, String cropId) {
    final crops = ref.watch(catalogControllerProvider).value ?? const [];
    for (final crop in crops) {
      if (crop.id == cropId) return crop.name;
    }
    return cropId == 'auto' ? 'Культура определена автоматически' : cropId;
  }

  String conditionTitleFor(Candidate candidate) {
    if (diagnosis.best?.classId == candidate.classId) return conditionTitle(diagnosis);
    return humanCondition(candidate.conditionId);
  }
}

class _Warning extends StatelessWidget {
  const _Warning({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E0),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_outlined, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }
}
