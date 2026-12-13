import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';

Future<void> showApiOriginDialog(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const ApiOriginDialog(),
    );

/// Lets a tester point the app at a laptop on the same network without rebuilding.
class ApiOriginDialog extends ConsumerStatefulWidget {
  const ApiOriginDialog({super.key});

  @override
  ConsumerState<ApiOriginDialog> createState() => _ApiOriginDialogState();
}

class _ApiOriginDialogState extends ConsumerState<ApiOriginDialog> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ref.read(apiOriginProvider));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await ref.read(apiOriginProvider.notifier).setOrigin(_controller.text);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _saving = false;
        _error = 'Нужен адрес вида http://192.168.0.10:8010';
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Адрес API'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Укажите адрес компьютера, где запущены API и worker. Телефон и компьютер '
            'должны быть в одной сети.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'http://192.168.0.10:8010',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(), child: const Text('Отмена')),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Сохранить'),
        ),
      ],
    );
  }
}
