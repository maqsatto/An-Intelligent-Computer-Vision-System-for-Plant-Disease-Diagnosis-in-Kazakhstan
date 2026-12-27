import '../../consult/consult_screen.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../app/ui.dart';
import '../domain/diagnosis.dart';
import 'feedback_card.dart';
import 'widgets.dart';

class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key, required this.diagnosis});

  final Diagnosis diagnosis;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final best = diagnosis.best;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Row(
                children: [
                  SurfaceIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Назад',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Результат',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              StatusBadge(status: diagnosis.status),
              const SizedBox(height: 10),
              Text(
                conditionTitle(diagnosis),
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.15),
              ),
              if (best != null) ...[
                const SizedBox(height: 4),
                Text(cropLabel(ref, best.cropId), style: const TextStyle(color: AgroColors.muted, fontSize: 14)),
                const SizedBox(height: 14),
                SoftCard(
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            percent(best.probability),
                            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1),
                          ),
                          const Text(
                            'уверенность модели',
                            style: TextStyle(fontSize: 11.5, color: AgroColors.muted),
                          ),
                        ],
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Meter(
                          value: best.probability,
                          tone: diagnosis.status == DiagnosisStatus.confident ? MeterTone.good : MeterTone.warn,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (diagnosis.status == DiagnosisStatus.unrecognized) ...[
                const SizedBox(height: 12),
                const Notice(
                  body: 'Попробуйте снять один лист крупнее, при дневном свете, и выберите культуру вручную.',
                  tone: NoticeTone.warn,
                ),
              ],
              if (diagnosis.cropMismatch case final mismatch?) ...[
                const SizedBox(height: 12),
                Notice(
                  body: 'Фото больше похоже на культуру «${cropLabel(ref, mismatch.cropId)}» '
                      '(${percent(mismatch.probability)}). Проверьте выбранную культуру.',
                  tone: NoticeTone.warn,
                ),
              ],
              for (final flag in diagnosis.qualityFlags) ...[
                const SizedBox(height: 10),
                Notice(body: qualityLabels[flag] ?? 'Замечание: $flag', tone: NoticeTone.warn),
              ],
              if (diagnosis.candidates.length > 1) ...[
                const SizedBox(height: 20),
                const SectionTitle('Другие варианты'),
                for (final candidate in diagnosis.candidates.skip(1))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  conditionTitleFor(candidate),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                percent(candidate.probability),
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Meter(value: candidate.probability, tone: MeterTone.warn),
                        ],
                      ),
                    ),
                  ),
              ],
              if (_attentionBytes(diagnosis.attentionImage) case final bytes?) ...[
                const SizedBox(height: 18),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.memory(bytes, fit: BoxFit.cover),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Красным отмечены области, сильнее всего повлиявшие на результат. '
                  'Это подсказка, а не точная разметка поражения.',
                  style: TextStyle(fontSize: 12, color: AgroColors.muted, height: 1.4),
                ),
              ],
              if (diagnosis.advice case final advice?) ...[
                const SizedBox(height: 20),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        advice.name,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                      ),
                      if (advice.summary case final summary?) ...[
                        const SizedBox(height: 8),
                        Text(summary, style: const TextStyle(height: 1.4)),
                      ],
                      if (advice.symptoms case final symptoms?) ...[
                        const SizedBox(height: 14),
                        const SectionTitle('Признаки'),
                        Text(symptoms, style: const TextStyle(height: 1.4)),
                      ],
                      if (advice.actions.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        const SectionTitle('Что делать'),
                        for (final action in advice.actions)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 7, right: 8),
                                  child: Icon(Icons.circle, size: 5, color: AgroColors.brand),
                                ),
                                Expanded(child: Text(action, style: const TextStyle(height: 1.4))),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  const Tag('Модель'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      diagnosis.provenance.modelLabel,
                      style: const TextStyle(fontSize: 12, color: AgroColors.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                diagnosis.provenance.mode == DiagnosisMode.onDevice
                    ? 'Модель обучена на лабораторных фотографиях PlantVillage; в поле её точность ниже, это не диагноз.'
                    : 'Гипотеза модели по одному снимку, а не подтверждённый диагноз. '
                        'Решение об обработке принимает агроном.',
                style: const TextStyle(fontSize: 12, color: AgroColors.muted, height: 1.4),
              ),
              if (diagnosis.assessmentId != null && diagnosis.status != DiagnosisStatus.unrecognized) ...[
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ConsultScreen(assessmentId: diagnosis.assessmentId!),
                    ),
                  ),
                  child: const Text('Спросить консультанта'),
                ),
              ],
              if (diagnosis.assessmentId != null) ...[
                const SizedBox(height: 16),
                FeedbackCard(assessmentId: diagnosis.assessmentId!),
              ],
            ],
          ),
        ),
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
