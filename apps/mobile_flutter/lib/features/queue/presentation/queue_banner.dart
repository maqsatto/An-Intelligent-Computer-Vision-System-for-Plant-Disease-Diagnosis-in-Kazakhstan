import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../app/ui.dart';

/// Shows photos waiting for the network in server mode; sync runs automatically,
/// the button is for an immediate retry.
class QueueBanner extends ConsumerWidget {
  const QueueBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(queueControllerProvider).value ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();
    final failed = items.where((item) => item.lastError != null).length;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SoftCard(
        color: AgroColors.warning,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.cloud_off_rounded, size: 20, color: AgroColors.warningText),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Очередь: ${items.length} ${items.length == 1 ? 'снимок ждёт' : 'снимков ждут'} отправки',
                    style: const TextStyle(
                      color: AgroColors.warningText,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    failed > 0
                        ? 'Последняя попытка не удалась — повторим автоматически.'
                        : 'Отправятся сами, когда появится связь.',
                    style: const TextStyle(color: AgroColors.warningText, fontSize: 12, height: 1.3),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () async {
                final sent = await ref.read(queueControllerProvider.notifier).syncNow();
                if (context.mounted && sent > 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Отправлено из очереди: $sent')),
                  );
                }
              },
              child: const Text('Отправить'),
            ),
          ],
        ),
      ),
    );
  }
}
