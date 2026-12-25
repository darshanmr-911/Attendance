import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/exceptions/api_exception.dart';
import '../../../core/shared/widgets/brand_mark.dart';
import '../../../core/theme/theme_mode_controller.dart';
import '../data/auth_repository.dart';

class AccountForm extends ConsumerStatefulWidget {
  const AccountForm({super.key, this.reset = false, this.email = ''});
  final bool reset;
  final String email;

  @override
  ConsumerState<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<AccountForm> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _data = <String, String>{};
  bool _sending = false;
  String? _error;
  String? _result;

  @override
  void dispose() {
    _email.dispose();
    _data.clear();
    super.dispose();
  }

  Widget _field(String name, String label, {TextInputType? keyboard}) {
    final secret = name.endsWith('password');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        key: Key('account-$name'),
        enabled: !_sending,
        controller: name == 'email' ? _email : null,
        obscureText: secret,
        autocorrect: false,
        enableSuggestions: !secret,
        keyboardType: keyboard,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: label,
          helperText: name == 'phone'
              ? 'Include country code, e.g. +919876543210'
              : null,
        ),
        onChanged: (value) => _data[name] = value,
        validator: (value) {
          final text = value?.trim() ?? '';
          if (text.isEmpty) return 'Required';
          if (name == 'email' &&
              !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
            return 'Enter a valid email address';
          }
          if (name == 'phone' &&
              !RegExp(r'^\+[1-9]\d{7,14}$')
                  .hasMatch(text.replaceAll(RegExp(r'[\s()-]'), ''))) {
            return 'Include a valid country code and phone number';
          }
          if (name == 'password' && value!.length < 8) {
            return 'Use at least 8 characters';
          }
          if (name == 'confirm_password' && value != _data['password']) {
            return 'Passwords do not match';
          }
          return null;
        },
        onSaved: (value) => _data[name] = secret ? value! : value!.trim(),
      ),
    );
  }

  Future<void> _submit() async {
    if (_sending || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(authRepositoryProvider)
          .requestEmail(
            reset: widget.reset,
            fields: {
              ..._data,
              if (!widget.reset)
                'phone': _data['phone']!.replaceAll(RegExp(r'[\s()-]'), ''),
            },
          );
      if (mounted) {
        setState(() {
          _result = result;
          _data.clear();
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is ApiException
              ? error.message
              : 'Unable to connect. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(actions: const [ThemeModeAction()]),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const BrandMark(),
                  const SizedBox(height: 24),
                  Text(
                    _result != null
                        ? 'Check your email'
                        : widget.reset
                        ? 'Forgot password'
                        : 'Create Account',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 20),
                  if (_result != null)
                    Text(_result!)
                  else ...[
                    if (!widget.reset) _field('full_name', 'Full name'),
                    _field(
                      'email',
                      'Email address',
                      keyboard: TextInputType.emailAddress,
                    ),
                    if (!widget.reset) ...[
                      _field(
                        'phone',
                        'Phone number',
                        keyboard: TextInputType.phone,
                      ),
                      _field('institution', 'College or institution name'),
                      _field('password', 'Password'),
                      _field('confirm_password', 'Confirm password'),
                    ],
                    if (_error != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const Key('submit-account'),
                      onPressed: _sending ? null : _submit,
                      child: Text(
                        _sending
                            ? 'Sending…'
                            : widget.reset
                            ? 'Send reset link'
                            : 'Create Account',
                      ),
                    ),
                  ],
                  TextButton(
                    onPressed: () => Navigator.pop(context, _email.text.trim()),
                    child: Text(
                      widget.reset
                          ? 'Back to Sign In'
                          : 'Already have an account? Sign In',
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
