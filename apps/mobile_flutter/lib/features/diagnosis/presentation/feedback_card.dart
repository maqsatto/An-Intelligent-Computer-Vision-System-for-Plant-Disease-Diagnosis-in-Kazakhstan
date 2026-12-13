import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';

/// Feedback never changes the prediction or becomes ground truth; it is only a note
/// for the team, so the wording stays neutral.
class FeedbackCard extends ConsumerStatefulWidget {
  const FeedbackCard({super.key, required this.assessmentId});

  final String assessmentId;

  @override
  ConsumerState<FeedbackCard> createState() => _FeedbackCardState();
}

class _FeedbackCardState extends ConsumerState<FeedbackCard> {
  final _note = TextEditingController();
  bool _sending = false;
  bool _sent = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send({required bool helpful, required bool suspectedError}) async {
    setState(() => _sending = true);
    final result = await ref.read(feedbackRepositoryProvider).submit(
          assessmentId: widget.assessmentId,
          helpful: helpful,
          suspectedError: suspectedError,
          note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _sent = result.isSuccess;
    });
    final failure = result.failureOrNull;
    if (failure != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_sent) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Спасибо, отзыв отправлен. Он не меняет результат.', style: theme.textTheme.bodyMedium),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Помог ли результат?', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Отзыв помогает команде, но не является разметкой и не меняет прогноз.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLength: 1000,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Комментарий (необязательно)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _sending ? null : () => _send(helpful: true, suspectedError: false),
                    icon: const Icon(Icons.thumb_up_outlined),
                    label: const Text('Похоже на правду'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _sending ? null : () => _send(helpful: false, suspectedError: true),
                    icon: const Icon(Icons.thumb_down_outlined),
                    label: const Text('Похоже на ошибку'),
                  ),
                ),
              ],
            ),
            if (_sending) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }
}
