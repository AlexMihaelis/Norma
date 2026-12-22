import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/password_rules.dart';
import '../../core/theme.dart';

/// Шаги экрана входа. Регистрация и сброс пароля идут одинаково: почта ->
/// код из письма -> пароль, поэтому стадии просто перечислены подряд.
enum _Stage {
  login,
  registerEmail,
  registerCode,
  registerPassword,
  resetEmail,
  resetCode,
  resetPassword,
}

extension on _Stage {
  bool get isReset =>
      this == _Stage.resetEmail ||
      this == _Stage.resetCode ||
      this == _Stage.resetPassword;

  int get step => switch (this) {
    _Stage.registerEmail => 0,
    _Stage.registerCode => 1,
    _Stage.registerPassword => 2,
    _Stage.resetEmail => 0,
    _Stage.resetCode => 1,
    _Stage.resetPassword => 2,
    _Stage.login => -1,
  };
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  /// Сколько секунд ждать до повторной отправки кода: сервер не пускает чаще.
  static const _resendSeconds = 180;

  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();

  _Stage _stage = _Stage.login;
  String? _ticket;
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  String? _notice;
  int _resendLeft = 0;
  Timer? _resendTimer;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _code.dispose();
    super.dispose();
  }

  AppState get _app => AppScope.of(context);

  void _reset({_Stage stage = _Stage.login, String? notice}) {
    _resendTimer?.cancel();
    _ticket = null;
    _code.clear();
    _password.clear();
    _confirm.clear();

    setState(() {
      _stage = stage;
      _resendLeft = 0;
      _error = null;
      _notice = notice;
      _busy = false;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await action();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Не получилось: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    final email = _email.text.trim();
    final password = _password.text;

    if (!email.contains('@')) {
      setState(() => _error = 'Введи email полностью');
      return;
    }

    if (password.isEmpty) {
      setState(() => _error = 'Введи пароль');
      return;
    }

    await _run(() => _app.login(email, password));
  }

  Future<void> _requestCode() async {
    final email = _email.text.trim();

    if (!email.contains('@')) {
      setState(() => _error = 'Введи email полностью');
      return;
    }

    await _run(() async {
      if (_stage.isReset) {
        await _app.requestPasswordCode(email);
      } else {
        await _app.requestRegisterCode(email);
      }

      if (!mounted) return;

      setState(() {
        _stage = _stage.isReset ? _Stage.resetCode : _Stage.registerCode;
        _ticket = null;
        _notice = 'Код отправлен на $email. Он живёт 10 минут.';
        _startResendCountdown();
      });
    });
  }

  Future<void> _verifyCode() async {
    final email = _email.text.trim();
    final code = _code.text.trim();

    if (code.length != 6) {
      setState(() => _error = 'Код состоит из 6 цифр');
      return;
    }

    await _run(() async {
      final ticket = _stage.isReset
          ? await _app.confirmPasswordCode(email, code)
          : await _app.confirmRegisterCode(email, code);

      if (!mounted) return;

      _resendTimer?.cancel();

      setState(() {
        _ticket = ticket;
        _stage = _stage.isReset
            ? _Stage.resetPassword
            : _Stage.registerPassword;
        _notice = null;
      });
    });
  }

  Future<void> _submitPassword() async {
    final passwordProblem = describePasswordProblem(
      _password.text,
      _confirm.text,
    );

    if (passwordProblem != null) {
      setState(() => _error = passwordProblem);
      return;
    }

    final ticket = _ticket;

    if (ticket == null) {
      setState(() => _error = 'Подтверждение потеряно - начни заново');
      return;
    }

    await _run(() async {
      if (_stage.isReset) {
        await _app.resetPassword(ticket, _password.text);

        if (!mounted) return;

        _reset(notice: 'Пароль обновлён. Войди с новым паролем.');
      } else {
        await _app.register(ticket, _password.text);
      }
    });
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    _resendLeft = _resendSeconds;

    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      setState(() => _resendLeft -= 1);

      if (_resendLeft <= 0) {
        timer.cancel();
      }
    });
  }

  String get _countdown {
    final minutes = _resendLeft ~/ 60;
    final seconds = (_resendLeft % 60).toString().padLeft(2, '0');

    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final app = AppScope.of(context);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? [const Color(0xFF221E36), const Color(0xFF15131F)]
                : [const Color(0xFFEFECFF), const Color(0xFFF6F5FC)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [NormaColors.violet, NormaColors.leaf],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'N',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: Text(
                        'Норма',
                        style: titleStyle(
                          context,
                          size: 30,
                        ).copyWith(letterSpacing: -0.8),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: Text(
                        'Твой день в цифрах',
                        style: mutedStyle(context, size: 15),
                      ),
                    ),
                    const SizedBox(height: 30),
                    AppCard(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_stage == _Stage.login ||
                              _stage == _Stage.registerEmail) ...[
                            _modeSwitch(dark),
                            const SizedBox(height: 22),
                          ] else ...[
                            _stepHeader(),
                            const SizedBox(height: 18),
                          ],
                          ..._fields(),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                                fontSize: 13,
                              ),
                            ),
                          ],
                          if (_notice != null) ...[
                            const SizedBox(height: 12),
                            _noticeBox(),
                          ],
                          const SizedBox(height: 20),
                          ElevatedButton(
                            onPressed: _busy ? null : _primaryAction,
                            child: _busy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(_primaryLabel),
                          ),
                          // «Назад» нужен на любом шаге, кроме самого входа:
                          // иначе из сброса пароля нельзя выйти без перезапуска.
                          if (_stage != _Stage.login) ...[
                            const SizedBox(height: 6),
                            TextButton(
                              onPressed: _busy ? null : () => _back(),
                              child: const Text('Назад'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: Text(
                        'API: ${app.apiClient.baseUrl}',
                        textAlign: TextAlign.center,
                        style: mutedStyle(context, size: 11),
                      ),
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

  VoidCallback get _primaryAction {
    switch (_stage) {
      case _Stage.login:
        return _login;
      case _Stage.registerEmail:
      case _Stage.resetEmail:
        return _requestCode;
      case _Stage.registerCode:
      case _Stage.resetCode:
        return _verifyCode;
      case _Stage.registerPassword:
      case _Stage.resetPassword:
        return _submitPassword;
    }
  }

  String get _primaryLabel {
    switch (_stage) {
      case _Stage.login:
        return 'Войти';
      case _Stage.registerEmail:
      case _Stage.resetEmail:
        return 'Получить код';
      case _Stage.registerCode:
      case _Stage.resetCode:
        return 'Подтвердить код';
      case _Stage.registerPassword:
        return 'Создать аккаунт';
      case _Stage.resetPassword:
        return 'Сохранить пароль';
    }
  }

  void _back() {
    switch (_stage) {
      case _Stage.registerCode:
      case _Stage.registerPassword:
        _reset(stage: _Stage.registerEmail);
        break;
      case _Stage.resetCode:
      case _Stage.resetPassword:
        _reset(stage: _Stage.resetEmail);
        break;
      default:
        _reset();
    }
  }
  List<Widget> _fields() {
    switch (_stage) {
      case _Stage.login:
        return [
          _emailField(),
          const SizedBox(height: 12),
          _passwordField(
            controller: _password,
            label: 'Пароль',
            action: TextInputAction.done,
            onSubmitted: (_) => _login(),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _busy ? null : () => _reset(stage: _Stage.resetEmail),
              child: const Text('Забыли пароль?'),
            ),
          ),
        ];

      case _Stage.registerEmail:
      case _Stage.resetEmail:
        return [
          _emailField(),
          const SizedBox(height: 8),
          Text(
            _stage == _Stage.resetEmail
                ? 'Пришлём код на этот адрес, если аккаунт с ним есть.'
                : 'На этот адрес придёт код подтверждения: 6 цифр, живут 10 минут.',
            style: mutedStyle(context, size: 12.5),
          ),
        ];

      case _Stage.registerCode:
      case _Stage.resetCode:
        return [
          _codeField(),
          const SizedBox(height: 10),
          if (_resendLeft > 0)
            Text(
              'Отправить ещё раз можно через $_countdown',
              style: mutedStyle(context, size: 12.5),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy ? null : _requestCode,
                child: const Text('Отправить ещё раз'),
              ),
            ),
        ];

      case _Stage.registerPassword:
      case _Stage.resetPassword:
        return [
          _passwordField(
            controller: _password,
            label: _stage == _Stage.resetPassword ? 'Новый пароль' : 'Пароль',
            action: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          _passwordField(
            controller: _confirm,
            label: 'Повтори пароль',
            action: TextInputAction.done,
            onSubmitted: (_) => _submitPassword(),
          ),
          const SizedBox(height: 8),
          Text(
            'Минимум 8 символов, латинская буква и цифра.',
            style: mutedStyle(context, size: 12.5),
          ),
        ];
    }
  }

  Widget _emailField() => TextField(
    controller: _email,
    keyboardType: TextInputType.emailAddress,
    textInputAction: TextInputAction.next,
    autofillHints: const [AutofillHints.email],
    decoration: const InputDecoration(
      labelText: 'Email',
      prefixIcon: Icon(Icons.alternate_email),
    ),
  );

  Widget _codeField() => TextField(
    controller: _code,
    keyboardType: TextInputType.number,
    textInputAction: TextInputAction.done,
    autofillHints: const [AutofillHints.oneTimeCode],
    textAlign: TextAlign.center,
    maxLength: 6,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    style: const TextStyle(fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.w700),
    decoration: const InputDecoration(
      labelText: 'Код из письма',
      counterText: '',
      prefixIcon: Icon(Icons.mark_email_read_outlined),
    ),
    onSubmitted: (_) => _verifyCode(),
  );

  Widget _passwordField({
    required TextEditingController controller,
    required String label,
    required TextInputAction action,
    ValueChanged<String>? onSubmitted,
  }) => TextField(
    controller: controller,
    obscureText: _obscure,
    textInputAction: action,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        onPressed: () => setState(() => _obscure = !_obscure),
        icon: Icon(
          _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    ),
  );

  Widget _modeSwitch(bool dark) {
    final register = _stage == _Stage.registerEmail;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2A2740) : const Color(0xFFF2F1F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          Expanded(
            child: _tab('Вход', !register, () {
              if (register) _reset();
            }),
          ),
          Expanded(
            child: _tab('Регистрация', register, () {
              if (!register) _reset(stage: _Stage.registerEmail);
            }),
          ),
        ],
      ),
    );
  }

  /// Заголовок шага и полоска «1 из 3» - видно, что регистрация не в один экран.
  Widget _stepHeader() {
    final title = switch (_stage) {
      _Stage.resetEmail || _Stage.resetCode || _Stage.resetPassword =>
        'Сброс пароля',
      _ => 'Регистрация',
    };

    final captions = [
      'Укажи почту - пришлём код.',
      'Введи код из письма.',
      _stage.isReset ? 'Придумай новый пароль.' : 'Придумай пароль.',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var index = 0; index < 3; index++) ...[
              Expanded(
                child: Container(
                  height: 5,
                  margin: EdgeInsets.only(right: index == 2 ? 0 : 6),
                  decoration: BoxDecoration(
                    color: index <= _stage.step
                        ? NormaColors.violet
                        : Theme.of(context).dividerColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Text('$title · шаг ${_stage.step + 1} из 3', style: titleStyle(context, size: 15)),
        const SizedBox(height: 4),
        Text(captions[_stage.step], style: mutedStyle(context, size: 12.5)),
      ],
    );
  }

  Widget _noticeBox() {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: NormaColors.violet.withValues(alpha: dark ? 0.22 : 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _notice!,
        style: TextStyle(
          fontSize: 12.5,
          color: dark ? const Color(0xFFE4DEFF) : const Color(0xFF3B2FA0),
        ),
      ),
    );
  }

  Widget _tab(String label, bool selected, VoidCallback onTap) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: selected
          ? (dark ? const Color(0xFF1F1C2B) : Colors.white)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected
                  ? (dark ? Colors.white : const Color(0xFF1B1B33))
                  : mutedStyle(context).color,
            ),
          ),
        ),
      ),
    );
  }
}
