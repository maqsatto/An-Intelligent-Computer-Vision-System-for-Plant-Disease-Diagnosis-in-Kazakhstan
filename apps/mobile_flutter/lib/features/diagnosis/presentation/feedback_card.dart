import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../app/ui.dart';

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
    if (_sent) {
      return const Notice(
        title: 'Спасибо',
        body: 'Отзыв отправлен. Он не меняет результат.',
        tone: NoticeTone.good,
      );
    }
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AgroColors.tint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.rate_review_outlined, size: 20, color: AgroColors.brand),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Помог ли результат?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Отзыв помогает команде, но не является разметкой и не меняет прогноз.',
            style: TextStyle(fontSize: 12.5, color: AgroColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLength: 1000,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Комментарий (необязательно)'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _sending ? null : () => _send(helpful: true, suspectedError: false),
                  icon: const Icon(Icons.thumb_up_alt_outlined, size: 18),
                  label: const Text('Похоже на правду'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AgroColors.dangerTint,
                    foregroundColor: AgroColors.danger,
                  ),
                  onPressed: _sending ? null : () => _send(helpful: false, suspectedError: true),
                  icon: const Icon(Icons.thumb_down_alt_outlined, size: 18),
                  label: const Text('Похоже на ошибку'),
                ),
              ),
            ],
          ),
          if (_sending) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(minHeight: 3),
          ],
        ],
      ),
    );
  }
}
