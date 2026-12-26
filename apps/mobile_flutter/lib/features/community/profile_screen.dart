import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/http/api_client.dart';
import '../auth/presentation/auth_controller.dart';

const _path = '/v1/communities/profile';

const _fields = [
  ('name', 'Имя', 80),
  ('city', 'Город или село', 80),
  ('crops', 'Что выращиваете', 200),
  ('about', 'О себе', 500),
];

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _controllers = {for (final (key, _, _) in _fields) key: TextEditingController()};
  bool _loaded = false;
  bool _busy = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _status = null);
    try {
      final body = await ref.read(apiClientProvider).get(_path);
      if (!mounted) return;
      for (final (key, _, _) in _fields) {
        _controllers[key]!.text = body[key] as String? ?? '';
      }
      setState(() => _loaded = true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _status = error.message);
    } catch (_) {
      if (mounted) setState(() => _status = 'Нет связи с сервером');
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _status = null;
    });
    var status = 'Сохранено';
    try {
      await ref.read(apiClientProvider).postJson(_path, {
        for (final (key, _, _) in _fields) key: _controllers[key]!.text.trim(),
      });
    } on ApiException catch (error) {
      status = error.message;
    } catch (_) {
      status = 'Нет связи с сервером';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _status = status;
      });
    }
  }

  void _logout() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    ref.read(authControllerProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Профиль')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Все поля необязательны. Их видят участники чата.'),
          const SizedBox(height: 16),
          for (final (key, label, length) in _fields) ...[
            TextField(
              controller: _controllers[key],
              enabled: _loaded,
              maxLength: length,
              maxLines: key == 'about' ? 4 : 1,
              decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
          ],
          if (_status != null) Text(_status!),
          const SizedBox(height: 8),
          if (_loaded)
            FilledButton(onPressed: _busy ? null : _save, child: const Text('Сохранить'))
          else
            FilledButton(onPressed: _load, child: const Text('Загрузить ещё раз')),
          const SizedBox(height: 24),
          TextButton(onPressed: _logout, child: const Text('Выйти из аккаунта')),
        ],
      ),
    );
  }
}
