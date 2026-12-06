import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../state.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _server = TextEditingController(text: app.server);
  final _email = TextEditingController(text: app.prefs.getString('lastEmail') ?? '');
  final _password = TextEditingController();
  bool _busy = false;
  bool _showPw = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await app.prefs.setString('lastEmail', _email.text.trim());
      await app.login(_server.text, _email.text, _password.text);
    } catch (e) {
      setState(() => _error = e.toString().contains('authenticate') ? 'E-Mail oder Passwort falsch.' : e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.account_balance_wallet_outlined, size: 56, color: theme.colorScheme.primary),
                    const SizedBox(height: 12),
                    Text('myFinance', textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
                    const SizedBox(height: 32),
                    if (!kIsWeb) ...[
                      TextField(
                        controller: _server,
                        decoration: const InputDecoration(labelText: 'Server', prefixIcon: Icon(Icons.dns_outlined), border: OutlineInputBorder()),
                        keyboardType: TextInputType.url,
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextField(
                      controller: _email,
                      decoration: const InputDecoration(labelText: 'E-Mail', prefixIcon: Icon(Icons.mail_outline), border: OutlineInputBorder()),
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email, AutofillHints.username],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _password,
                      obscureText: !_showPw,
                      decoration: InputDecoration(
                        labelText: 'Passwort',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(_showPw ? Icons.visibility_off : Icons.visibility),
                          onPressed: () => setState(() => _showPw = !_showPw),
                        ),
                      ),
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => _busy ? null : _submit(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: _busy
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Anmelden'),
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
}
