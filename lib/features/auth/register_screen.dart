// R-AUTH-1..7: e-mail, username, password + confirmation, validated live,
// then back to the login screen.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../domain/validators.dart';
import '../../widgets/common.dart';
import '../../widgets/messages.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Rebuild on every keystroke so the password checklist is live.
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_email, _username, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepoProvider).register(
            email: _email.text.trim(),
            username: _username.text.trim(),
            password: _password.text,
          );
      if (!mounted) return;
      showMessage(context, 'Account created. You can log in now.');
      context.go(Routes.login); // R-AUTH-7
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Register'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go(Routes.login),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'E-mail',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: validatorOf(Validators.email),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _username,
                  maxLength: Validators.usernameMax,
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    helperText: '3–10 letters or digits',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: validatorOf(Validators.username),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: validatorOf(Validators.password),
                ),
                const SizedBox(height: 8),
                _PasswordChecklist(_password.text),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirm,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                    prefixIcon: Icon(Icons.lock_reset),
                  ),
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  validator: (v) => validatorOf(
                    (c) => Validators.confirmPassword(_password.text, c),
                  )(v),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : const Text('Create account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows every password rule with a tick, updated while typing.
class _PasswordChecklist extends StatelessWidget {
  const _PasswordChecklist(this.password);

  final String password;

  static const _rules = [
    ValidationError.passwordTooShort,
    ValidationError.passwordNoUppercase,
    ValidationError.passwordNoLowercase,
    ValidationError.passwordNoDigit,
    ValidationError.passwordNoSpecial,
  ];

  @override
  Widget build(BuildContext context) {
    final problems = Validators.passwordProblems(password).toSet();
    final empty = password.isEmpty;
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final rule in _rules)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                !empty && !problems.contains(rule)
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                size: 16,
                color: !empty && !problems.contains(rule)
                    ? AppColors.good
                    : Colors.white38,
              ),
              const SizedBox(width: 4),
              Text(validationMessage(rule),
                  style: const TextStyle(fontSize: 12)),
            ],
          ),
      ],
    );
  }
}
