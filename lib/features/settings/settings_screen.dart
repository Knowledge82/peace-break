// R-SET-1..6: reset progress, delete account, change password, change
// username. Every action asks for confirmation and ends on the login screen.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/validators.dart';
import '../../widgets/common.dart';
import '../../widgets/messages.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  /// Runs [action], then logs out (R-SET-6). The router sees the session
  /// become null and goes to /login by itself.
  Future<void> _run(Future<void> Function() action, String doneMessage) async {
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      // Messenger survives the navigation: it lives above all screens.
      showMessage(context, doneMessage);
      await ref.read(sessionProvider.notifier).logout();
    } catch (e) {
      if (mounted) showMessage(context, failureMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeUsername() async {
    final values = await showFieldsDialog(
      context,
      title: 'Change username',
      confirmLabel: 'Change',
      fields: [
        FieldSpec('New username',
            validator: validatorOf(Validators.username), maxLength: 10),
      ],
    );
    if (values == null || !mounted) return;
    final ok = await confirm(context,
        title: 'Change username?',
        message: 'You will be logged out and must log in again.');
    if (!ok) return;
    await _run(() => ref.read(authRepoProvider).changeUsername(values[0]),
        'Username changed. Log in with your new username.');
  }

  Future<void> _changePassword() async {
    final values = await showFieldsDialog(
      context,
      title: 'Change password',
      confirmLabel: 'Change',
      fields: [
        FieldSpec('Current password', obscure: true,
            validator: (v) => (v ?? '').isEmpty ? 'Required' : null),
        FieldSpec('New password',
            obscure: true, validator: validatorOf(Validators.password)),
        FieldSpec('Confirm new password', obscure: true, matchesField: 1),
      ],
    );
    if (values == null || !mounted) return;
    final ok = await confirm(context,
        title: 'Change password?',
        message: 'You will be logged out and must log in again.');
    if (!ok) return;
    await _run(
      () => ref.read(authRepoProvider).changePassword(
          currentPassword: values[0], newPassword: values[1]),
      'Password changed. Log in with your new password.',
    );
  }

  Future<void> _resetProgress() async {
    final ok = await confirm(
      context,
      title: 'Delete game progress?',
      message: 'All stages, scores, coins, extra lives and skins will be '
          'lost. Your account stays. This cannot be undone.',
      confirmLabel: 'Delete progress',
      destructive: true,
    );
    if (!ok) return;
    await _run(() => ref.read(progressRepoProvider).resetProgress(),
        'Progress deleted.');
  }

  Future<void> _deleteAccount() async {
    final ok = await confirm(
      context,
      title: 'Delete your account?',
      message: 'Your account and ALL its data will be removed forever.',
      confirmLabel: 'Continue',
      destructive: true,
    );
    if (!ok || !mounted) return;
    // Asking the password again proves it is really the owner holding the
    // phone, not someone who found it unlocked.
    final values = await showFieldsDialog(
      context,
      title: 'Confirm with your password',
      confirmLabel: 'Delete account',
      destructive: true,
      fields: [
        FieldSpec('Password', obscure: true,
            validator: (v) => (v ?? '').isEmpty ? 'Required' : null),
      ],
    );
    if (values == null) return;
    await _run(
        () => ref.read(authRepoProvider).deleteAccount(password: values[0]),
        'Account deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(sessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (profile != null)
              ListTile(
                leading: const Icon(Icons.account_circle_outlined),
                title: Text(profile.username),
                subtitle: Text(profile.email),
              ),
            const Divider(),
            const _Section('Account'),
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Change username'),
              onTap: _changeUsername,
            ),
            ListTile(
              leading: const Icon(Icons.password),
              title: const Text('Change password'),
              onTap: _changePassword,
            ),
            const Divider(),
            const _Section('Danger zone'),
            ListTile(
              leading: const Icon(Icons.restart_alt, color: Colors.orange),
              title: const Text('Delete game progress'),
              onTap: _resetProgress,
            ),
            ListTile(
              leading: Icon(Icons.delete_forever,
                  color: Theme.of(context).colorScheme.error),
              title: const Text('Delete account'),
              onTap: _deleteAccount,
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                fontSize: 12,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                color: Colors.white54)),
      );
}

// ------------------------------------------------- dialog with text fields

class FieldSpec {
  const FieldSpec(
    this.label, {
    this.obscure = false,
    this.validator,
    this.maxLength,
    this.matchesField,
  });

  final String label;
  final bool obscure;
  final String? Function(String?)? validator;
  final int? maxLength;

  /// Index of another field this one must equal (password confirmation).
  final int? matchesField;
}

/// Returns the entered values, or null if cancelled.
Future<List<String>?> showFieldsDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required List<FieldSpec> fields,
  bool destructive = false,
}) {
  return showDialog<List<String>>(
    context: context,
    builder: (_) => _FieldsDialog(
      title: title,
      confirmLabel: confirmLabel,
      fields: fields,
      destructive: destructive,
    ),
  );
}

class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog({
    required this.title,
    required this.confirmLabel,
    required this.fields,
    required this.destructive,
  });

  final String title;
  final String confirmLabel;
  final List<FieldSpec> fields;
  final bool destructive;

  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final List<TextEditingController> _controllers = [
    for (final _ in widget.fields) TextEditingController(),
  ];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  String? _validate(int index, String? value) {
    final spec = widget.fields[index];
    final other = spec.matchesField;
    if (other != null) {
      final error = Validators.confirmPassword(
          _controllers[other].text, value ?? '');
      return error == null ? null : validationMessage(error);
    }
    return spec.validator?.call(value);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop([
      // Never trim a password: a space would be part of it.
      for (var i = 0; i < _controllers.length; i++)
        widget.fields[i].obscure
            ? _controllers[i].text
            : _controllers[i].text.trim(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.fields.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              TextFormField(
                controller: _controllers[i],
                obscureText: widget.fields[i].obscure,
                maxLength: widget.fields[i].maxLength,
                autofocus: i == 0,
                decoration: InputDecoration(labelText: widget.fields[i].label),
                validator: (v) => _validate(i, v),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(88, 44),
            backgroundColor:
                widget.destructive ? Theme.of(context).colorScheme.error : null,
          ),
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
