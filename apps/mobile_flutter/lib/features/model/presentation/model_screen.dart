import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../app/ui.dart';
import '../../../core/error/failure.dart';
import '../domain/model_info.dart';

final modelInfoProvider = FutureProvider.autoDispose<ModelInfo>((ref) async {
  final result = await ref.watch(modelRepositoryProvider).load();
  return result.fold((info) => info, (failure) => throw failure);
});

class ModelScreen extends ConsumerWidget {
  const ModelScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(modelInfoProvider);
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    SurfaceIconButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: 'Назад',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'О модели',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: info.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Notice(
                            body: error is Failure ? error.message : 'Не удалось загрузить сведения о модели.',
                            tone: NoticeTone.bad,
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () => ref.invalidate(modelInfoProvider),
                            child: const Text('Повторить'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  data: (model) => _ModelBody(model: model),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModelBody extends StatelessWidget {
  const _ModelBody({required this.model});

  final ModelInfo model;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2C8F55), AgroColors.brandDark],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Tag('KZ-ансамбль'),
              const SizedBox(height: 10),
              Text(
                model.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Версия ${model.version}',
                style: const TextStyle(color: Color(0xDBFFFFFF), fontSize: 13),
              ),
              if (model.architecture.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  model.architecture,
                  style: const TextStyle(color: Color(0xCFFFFFFF), fontSize: 11.5, height: 1.35),
                ),
              ],
            ],
          ),
        ),
        if (model.trainedOn case final trainedOn?) ...[
          const SizedBox(height: 16),
          const SectionTitle('Обучение'),
          SoftCard(
            child: Text(trainedOn, style: const TextStyle(fontSize: 13.5, height: 1.4)),
          ),
        ],
        if (model.limitations.isNotEmpty) ...[
          const SizedBox(height: 16),
          const SectionTitle('Ограничения'),
          SoftCard(
            child: Column(
              children: [
                for (final item in model.limitations)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2, right: 8),
                          child: Icon(Icons.warning_amber_rounded, size: 17, color: AgroColors.warningText),
                        ),
                        Expanded(child: Text(item, style: const TextStyle(fontSize: 13, height: 1.4))),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (model.thresholds.isNotEmpty) ...[
          const SizedBox(height: 16),
          const SectionTitle('Пороги решения'),
          SoftCard(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in model.thresholds.entries)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AgroColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${entry.key} ${entry.value.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (model.crops.isNotEmpty) ...[
          const SizedBox(height: 16),
          const SectionTitle('Культуры и состояния'),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final crop in model.crops)
                  ExpansionTile(
                    shape: const Border(),
                    collapsedShape: const Border(),
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AgroColors.tint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.eco_rounded, size: 19, color: AgroColors.brand),
                    ),
                    title: Text(crop.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${crop.conditions.length} состояний', style: const TextStyle(fontSize: 12)),
                    children: [
                      for (final condition in crop.conditions)
                        ListTile(
                          dense: true,
                          leading: Icon(
                            condition.healthy ? Icons.check_circle_outline_rounded : Icons.grain_rounded,
                            size: 19,
                            color: condition.healthy ? AgroColors.brand : AgroColors.warningText,
                          ),
                          title: Text(condition.conditionName, style: const TextStyle(fontSize: 13.5)),
                          subtitle: Text(condition.label, style: const TextStyle(fontSize: 11)),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
        if (model.benchmark.isNotEmpty) ...[
          const SizedBox(height: 16),
          const SectionTitle('Бенчмарк (полевые фото)'),
          SoftCard(
            child: Column(
              children: [
                for (final row in model.benchmark.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${row['run'] ?? row['model'] ?? '—'}',
                            style: const TextStyle(fontSize: 12, color: AgroColors.muted),
                          ),
                        ),
                        if (model.benchmarkFieldAccuracy(row) case final accuracy?)
                          Text(
                            '${(accuracy * 100).toStringAsFixed(1)} %',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                      ],
                    ),
                  ),
                const Text(
                  'Лабораторная точность выше полевой; цифры — ориентир, а не гарантия.',
                  style: TextStyle(fontSize: 11.5, color: AgroColors.muted, height: 1.35),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        const Text(
          'Модель возвращает исследовательские гипотезы. Это не подтверждённый диагноз, '
          'и точность в Казахстане не установлена.',
          style: TextStyle(fontSize: 12, color: AgroColors.muted, height: 1.4),
        ),
      ],
    );
  }
}
