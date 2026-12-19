import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../app/ui.dart';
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
  bool _showToken = false;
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
            ? ref.read(authControllerProvider.notifier).register(_email.text.trim(), _password.text)
            : ref.read(authControllerProvider.notifier).signInWithPassword(
                  _email.text.trim(),
                  _password.text,
                ),
      );

  Future<void> _signInWithToken() =>
      _run(() => ref.read(authControllerProvider.notifier).signInWithToken(_token.text.trim()));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        BrandMark(size: 54),
                        SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'AgroVision',
                              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.8),
                            ),
                            Text(
                              'KZ · диагностика растений',
                              style: TextStyle(fontSize: 12, color: AgroColors.muted, letterSpacing: 0.3),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    SoftCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _registerMode ? 'Создать аккаунт' : 'Вход',
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Наблюдения и история сохраняются на сервере. Результат — гипотеза, не диагноз.',
                            style: TextStyle(fontSize: 13, color: AgroColors.muted, height: 1.4),
                          ),
                          const SizedBox(height: 18),
                          TextField(
                            controller: _email,
                            decoration: const InputDecoration(labelText: 'Email'),
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _password,
                            decoration: const InputDecoration(labelText: 'Пароль'),
                            obscureText: true,
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Notice(body: _error!, tone: NoticeTone.bad),
                          ],
                          const SizedBox(height: 16),
                          GradientButton(
                            label: _registerMode ? 'Зарегистрироваться' : 'Войти',
                            icon: Icons.arrow_forward_rounded,
                            loading: _busy,
                            onPressed: _busy || _email.text.trim().isEmpty ? null : _signIn,
                          ),
                          const SizedBox(height: 4),
                          TextButton(
                            onPressed: _busy ? null : () => setState(() => _registerMode = !_registerMode),
                            child: Text(_registerMode ? 'У меня уже есть аккаунт' : 'Создать аккаунт'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SoftCard(
                      color: AgroColors.surfaceAlt,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: AgroColors.tint,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.smartphone_rounded, color: AgroColors.brand),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Локальный режим',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Без аккаунта и интернета: небольшая модель работает на телефоне, '
                            'история хранится на устройстве.',
                            style: TextStyle(fontSize: 13, color: AgroColors.muted, height: 1.4),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => ref
                                    .read(modeControllerProvider.notifier)
                                    .select(DiagnosisMode.onDevice),
                            icon: const Icon(Icons.eco_rounded, size: 19),
                            label: const Text('Продолжить без аккаунта'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: _busy ? null : () => showApiOriginDialog(context),
                      icon: const Icon(Icons.dns_outlined, size: 18),
                      label: Text(
                        'Адрес API: ${ref.watch(apiOriginProvider)}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => setState(() => _showToken = !_showToken),
                      child: Text(
                        _showToken ? 'Скрыть демонстрационный токен' : 'Демонстрационный токен',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    if (_showToken) ...[
                      TextField(
                        controller: _token,
                        decoration: const InputDecoration(labelText: 'Bearer-токен оператора'),
                        minLines: 1,
                        maxLines: 3,
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: _busy || _token.text.trim().isEmpty ? null : _signInWithToken,
                        child: const Text('Войти по токену'),
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Text(
                      'Данные фото не используются для обучения. Координаты для погоды не сохраняются.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: AgroColors.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
