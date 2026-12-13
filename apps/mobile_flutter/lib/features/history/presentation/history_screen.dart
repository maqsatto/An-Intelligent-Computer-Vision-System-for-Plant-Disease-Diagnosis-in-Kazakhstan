import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/error/failure.dart';
import '../../diagnosis/domain/diagnosis.dart';
import '../../diagnosis/presentation/widgets.dart';
import '../domain/history_entry.dart';

final historyProvider = FutureProvider.autoDispose<List<HistoryEntry>>((ref) async {
  final repository = ref.watch(historyRepositoryProvider);
  final result = await repository.page();
  return result.fold((entries) => entries, (failure) => throw failure);
});

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(modeControllerProvider);
    final history = ref.watch(historyProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          mode == DiagnosisMode.server ? 'РСЃС‚РѕСЂРёСЏ (СЃРµСЂРІРµСЂ)' : 'Рстория (телефон)',
        ),
      ),
      body: history.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              error is Failure ? error.message : 'Не удалось загрузить историю.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (entries) => entries.isEmpty
            ? const Center(child: Text('Пока нет сохранённых наблюдений.'))
            : RefreshIndicator(
                onRefresh: () async => ref.invalidate(historyProvider),
                child: ListView.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return ListTile(
                      leading: entry.imagePath == null
                          ? const Icon(Icons.eco_outlined)
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(
                                File(entry.imagePath!),
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(Icons.eco_outlined),
                              ),
                            ),
                      title: Text(entry.conditionId == null
                          ? 'Обработка не завершена'
                          : humanCondition(entry.conditionId!)),
                      subtitle: Text(
                        '${_cropName(ref, entry.cropId)} · '
                        '${DateFormat('dd.MM.yyyy HH:mm').format(entry.createdAt.toLocal())}',
                        style: theme.textTheme.bodySmall,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (entry.probability != null)
                            Text(percent(entry.probability!), style: theme.textTheme.bodySmall),
                          IconButton(
                            tooltip: 'Удалить',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _delete(context, ref, entry),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, HistoryEntry entry) async {
    final result = await ref.read(historyRepositoryProvider).delete(entry.id);
    if (!context.mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.message)));
      return;
    }
    ref.invalidate(historyProvider);
  }
}

String _cropName(WidgetRef ref, String cropId) {
  final crops = ref.watch(catalogControllerProvider).value ?? const [];
  for (final crop in crops) {
    if (crop.id == cropId) return crop.name;
  }
  return cropId == 'auto' ? 'Авто' : cropId;
}
