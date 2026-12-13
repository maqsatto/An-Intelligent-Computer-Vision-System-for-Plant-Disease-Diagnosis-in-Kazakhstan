import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/error/result.dart';
import '../../diagnosis/domain/diagnosis.dart';
import '../../settings/presentation/api_origin_dialog.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _token = TextEditingController();
  bool _busy = false;
  bool _registerMode = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email.addListener(_rebuild);
    _token.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _run(Future<Result<dynamic>> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.failureOrNull?.message;
    });
  }

  Future<void> _signIn() => _run(
        () => _registerMode
            ? ref.read(authControllerProvider.notifier).register(
                  _email.text.trim(),
                  _password.text,
                )
            : ref.read(authControllerProvider.notifier).signInWithPassword(
                  _email.text.trim(),
                  _password.text,
                ),
      );

  Future<void> _signInWithToken() =>
      _run(() => ref.read(authControllerProvider.notifier).signInWithToken(_token.text.trim()));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('AgroVision KZ', style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Text(
                    'Войдите, чтобы сохранять наблюдения и получать историю с фотографиями. '
                    'Результат — исследовательская гипотеза, а не диагноз.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _email,
                    decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    decoration: const InputDecoration(labelText: 'Пароль', border: OutlineInputBorder()),
                    obscureText: true,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy || _email.text.trim().isEmpty ? null : _signIn,
                    child: _busy
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_registerMode ? 'Зарегистрироваться' : 'Войти'),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _registerMode = !_registerMode),
                    child: Text(_registerMode ? 'У меня уже есть аккаунт' : 'Создать аккаунт'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 24),
                  const Divider(),
                  const SizedBox(height: 12),
                  Text('Демонстрационный токен', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _token,
                    decoration: const InputDecoration(
                      labelText: 'Bearer-токен оператора',
                      border: OutlineInputBorder(),
                    ),
                    minLines: 1,
                    maxLines: 3,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _busy || _token.text.trim().isEmpty ? null : _signInWithToken,
                    child: const Text('Войти по токену'),
                  ),
                  const SizedBox(height: 20),
                  const Divider(),
                  const SizedBox(height: 8),
                  Text(
                    'Без аккаунта доступен только локальный режим: модель работает на телефоне, '
                    'история хранится на устройстве.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => ref.read(modeControllerProvider.notifier).select(DiagnosisMode.onDevice),
                    child: const Text('Продолжить без аккаунта — локальная модель'),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _busy ? null : () => showApiOriginDialog(context),
                    icon: const Icon(Icons.dns_outlined),
                    label: Text('Адрес API: ${ref.watch(apiOriginProvider)}'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
