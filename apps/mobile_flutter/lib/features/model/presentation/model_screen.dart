import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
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
      appBar: AppBar(title: const Text('О модели')),
      body: info.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  error is Failure ? error.message : 'Не удалось загрузить сведения о модели.',
                  textAlign: TextAlign.center,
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
    );
  }
}

class _ModelBody extends StatelessWidget {
  const _ModelBody({required this.model});

  final ModelInfo model;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(model.name, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text('Версия: ${model.version}', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (model.architecture.isNotEmpty) Chip(label: Text(model.architecture)),
            Chip(label: Text(model.canExplain ? 'Карта внимания доступна' : 'Без карты внимания')),
          ],
        ),
        if (model.trainedOn case final trainedOn?) ...[
          const SizedBox(height: 12),
          Text('Обучение', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(trainedOn),
        ],
        if (model.limitations.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ограничения', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final item in model.limitations)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('• $item'),
                    ),
                ],
              ),
            ),
          ),
        ],
        if (model.thresholds.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Пороги решения', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final entry in model.thresholds.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Expanded(child: Text(entry.key)),
                          Text(entry.value.toStringAsFixed(2)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
        if (model.benchmark.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Бенчмарк (полевые фото)', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final row in model.benchmark.take(5))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${row['run'] ?? row['model'] ?? '—'}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          if (model.benchmarkFieldAccuracy(row) case final accuracy?)
                            Text('${(accuracy * 100).toStringAsFixed(1)} %'),
                        ],
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    'Лабораторная точность выше полевой; цифры — ориентир, а не гарантия.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text('Культуры и состояния', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final crop in model.crops)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(
              title: Text(crop.name),
              subtitle: Text('${crop.conditions.length} состояний'),
              children: [
                for (final condition in crop.conditions)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      condition.healthy ? Icons.eco_outlined : Icons.warning_amber_outlined,
                      size: 20,
                    ),
                    title: Text(condition.conditionName),
                    subtitle: Text(condition.label, style: theme.textTheme.bodySmall),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(
          'Модель возвращает исследовательские гипотезы. Это не подтверждённый диагноз, '
          'и точность в Казахстане не установлена.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
