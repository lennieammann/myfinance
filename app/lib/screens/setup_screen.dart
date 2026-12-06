import 'package:flutter/material.dart';

import '../state.dart';
import '../widgets.dart';

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _household = TextEditingController(text: 'Haushalt Ammann & Taverna');
  final _self = TextEditingController(text: app.userName.isEmpty ? 'Lennie' : app.userName);
  final _partner = TextEditingController(text: 'Ilenia');
  bool _busy = false;

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await app.setupHousehold(householdName: _household.text.trim(), selfName: _self.text.trim(), partnerName: _partner.text.trim());
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Haushalt einrichten'),
        actions: [IconButton(onPressed: app.logout, icon: const Icon(Icons.logout), tooltip: 'Abmelden')],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Willkommen! Beim Einrichten übernimmt myFinance alle Kategorien und Konten aus deiner Master-Datei. '
                  'Die Startsaldi per 1. Januar 2027 trägst du danach bei jedem Konto ein.',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 24),
                TextField(controller: _household, decoration: const InputDecoration(labelText: 'Name des Haushalts', border: OutlineInputBorder())),
                const SizedBox(height: 16),
                TextField(controller: _self, decoration: const InputDecoration(labelText: 'Dein Name', border: OutlineInputBorder())),
                const SizedBox(height: 16),
                TextField(controller: _partner, decoration: const InputDecoration(labelText: 'Name deiner Partnerin', border: OutlineInputBorder())),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _busy ? null : _submit,
                  icon: const Icon(Icons.check),
                  label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Haushalt einrichten')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
