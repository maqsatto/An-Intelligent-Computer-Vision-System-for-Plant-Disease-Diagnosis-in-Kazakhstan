import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../app/ui.dart';
import '../../../core/error/failure.dart';
import '../../consult/consult_screen.dart';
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
                    Text(
                      mode == DiagnosisMode.server ? 'История (сервер)' : 'История (телефон)',
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: history.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Notice(
                        body: error is Failure ? error.message : 'Не удалось загрузить историю.',
                        tone: NoticeTone.bad,
                      ),
                    ),
                  ),
                  data: (entries) => entries.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.eco_outlined, size: 48, color: AgroColors.muted),
                                SizedBox(height: 12),
                                Text(
                                  'Пока нет сохранённых наблюдений.',
                                  style: TextStyle(color: AgroColors.muted, fontSize: 14),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () async => ref.invalidate(historyProvider),
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            itemCount: entries.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, index) => _HistoryCard(entry: entries[index]),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends ConsumerWidget {
  const _HistoryCard({required this.entry});

  final HistoryEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final crop = _cropName(ref, entry.cropId);
    final title = entry.conditionId == null ? 'Обработка не завершена' : humanCondition(entry.conditionId!);
    final card = SoftCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 56,
              height: 56,
              child: entry.imagePath == null
                  ? Container(
                      color: AgroColors.tint,
                      child: const Icon(Icons.eco_rounded, color: AgroColors.brand),
                    )
                  : Image.file(
                      File(entry.imagePath!),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: AgroColors.tint,
                        child: const Icon(Icons.eco_rounded, color: AgroColors.brand),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, height: 1.25),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  '$crop · ${DateFormat('dd.MM.yyyy HH:mm').format(entry.createdAt.toLocal())}',
                  style: const TextStyle(fontSize: 12, color: AgroColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (entry.probability != null)
                Text(
                  percent(entry.probability!),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
              IconButton(
                tooltip: 'Удалить',
                icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AgroColors.muted),
                onPressed: () => _delete(context, ref, entry),
              ),
            ],
          ),
        ],
      ),
    );
    final id = entry.assessmentId;
    if (id == null || entry.conditionId == null) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ConsultScreen(assessmentId: id)),
      ),
      child: card,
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
