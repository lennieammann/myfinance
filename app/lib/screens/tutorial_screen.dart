import 'package:flutter/material.dart';

import '../state.dart';

class _Page {
  final IconData icon;
  final String title;
  final String text;
  final List<String> tips;
  const _Page(this.icon, this.title, this.text, [this.tips = const []]);
}

const _pages = [
  _Page(
    Icons.account_balance_wallet_outlined,
    'Willkommen bei myFinance',
    'Hier erfasst du alle Einnahmen, Ausgaben und Umbuchungen – für dich, für Ilenia und für eure gemeinsamen Konten. '
        'Die Daten liegen auf deinem eigenen Server.',
    ['Diese Einführung findest du jederzeit wieder unter Einstellungen → Tutorial oder über das ?-Symbol oben.'],
  ),
  _Page(
    Icons.account_balance_outlined,
    'Konten und Startsaldo',
    'Im Tab «Konten» siehst du alle Konten mit aktuellem Saldo, gruppiert nach Gemeinsam und Person.',
    [
      'Konto antippen → ⋮ → «Startsaldo bearbeiten», um den Saldo per 1. Januar einzutragen.',
      'Im Tab «Planen» findest du Lohntag, Lohnabrechnung, Budgets, Daueraufträge, Rückstellungen, Gemeinsam und Statistiken.',
    ],
  ),
  _Page(
    Icons.add_circle_outline,
    'Buchung erfassen',
    'Mit «+ Buchung» erfasst du eine Ausgabe, Einnahme oder Umbuchung. Erfasse jede Ausgabe auf dem Konto, von dem sie bezahlt wurde.',
    [
      'Händler eintippen: myFinance schlägt bekannte Händler vor und übernimmt die Kategorie der letzten Buchung.',
      'Vorlagen: häufige Buchungen über ⋮ → «Als Vorlage speichern», danach mit einem Tipp oben auswählen.',
      'Aufteilen: ein Einkauf oder ein Lohn auf mehrere Kategorien verteilen.',
      'Beleg: Quittung fotografieren und anhängen.',
    ],
  ),
  _Page(
    Icons.lock_outline,
    'Privat und Diskret',
    'Grundsätzlich seht ihr beide alles. Mit dem Schalter «Privat» ist eine Buchung oder ein Konto nur für dich sichtbar.',
    ['Das Auge oben rechts blendet alle Beträge aus – praktisch, wenn jemand mitschaut.', 'Gelöscht? Unten erscheint kurz «Rückgängig».'],
  ),
  _Page(
    Icons.document_scanner_outlined,
    'Quittungen und Rechnungen scannen',
    'Beim Erfassen einer Buchung oben «Quittung oder Rechnung scannen» antippen. Bei Quittungen füllt myFinance Betrag, Datum und Händler aus. '
        'QR-Rechnungen landen unter Planen → Rechnungen als offene Rechnung.',
    [
      'Tipp fürs Foto: Quittung flach hinlegen, gut beleuchtet, ganz im Bild.',
      'Nach dem Bezahlen im E-Banking in der Rechnung auf «Bezahlt» tippen – die Ausgabe wird gebucht.',
    ],
  ),
  _Page(
    Icons.receipt_long_outlined,
    'Lohnabrechnung',
    'Lade deine Swissport-Lohnabrechnung als PDF hoch. myFinance liest Grundlohn, Zulagen, De-Icing und Abzüge aus und bucht alles mit einem Tipp.',
    [
      'Neue Positionen ordnest du einmal einer Kategorie zu – die App merkt sich das.',
      'Zulagen, De-Icing, Bonus und 13. Lohn erscheinen in der Übersicht als «Extra-Einnahmen».',
    ],
  ),
  _Page(
    Icons.repeat,
    'Daueraufträge und Lohntag',
    'Aktive Daueraufträge bucht der Server jeden Morgen automatisch – so stimmen die Salden mit der Bank überein.',
    ['Der Lohntag-Assistent hilft dir am Zahltag: Lohn erfassen, Daueraufträge abhaken, Hauptkonto kontrollieren.'],
  ),
  _Page(
    Icons.savings_outlined,
    'Budgets und Rückstellungen',
    'Budgets zeigen pro Kategorie, wie viel diesen Monat noch übrig ist. Rückstellungen zeigen, ob genug für die kommenden Jahresrechnungen angespart ist.',
    [
      'Beim Speichern warnt die App, wenn ein Budget zu 80 % oder 100 % verbraucht ist.',
      'Rückstellungen: einmal «Aus der Master-Datei übernehmen» antippen.',
    ],
  ),
  _Page(
    Icons.people_outline,
    'Gemeinsam',
    'Markiere gemeinsame Ausgaben als «geteilt» – 50/50 oder nach Einkommen. myFinance rechnet aus, wer wem wie viel schuldet.',
    ['Unter Gemeinsam → Einkommen trägst du Nettolohn und 12 oder 13 Löhne ein; die Aufteilung kann automatisch nach Jahreslohn erfolgen.'],
  ),
  _Page(
    Icons.bar_chart,
    'Übersicht, Statistiken und Export',
    'Die Übersicht zeigt den Monat auf einen Blick. Unter Statistiken findest du Jahresverlauf, Vorjahresvergleich und die Exporte.',
    ['Export nach Excel, PowerPoint (Jahresrückblick), PDF und CSV.'],
  ),
  _Page(
    Icons.cloud_off_outlined,
    'Offline und Updates',
    'Ohne Internet speichert die App neue Buchungen auf dem Handy und überträgt sie automatisch, sobald wieder Netz da ist.',
    ['Neue Versionen spielt der Server nachts automatisch ein. Die Versionsnummer steht unter Einstellungen.'],
  ),
];

/// Einführung: beim ersten Start automatisch, danach jederzeit über Einstellungen oder das ?-Symbol.
class TutorialScreen extends StatefulWidget {
  const TutorialScreen({super.key});

  static Future<void> open(BuildContext context) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TutorialScreen(), fullscreenDialog: true));
    await app.prefs.setBool('tutorialSeen', true);
  }

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen> {
  final _controller = PageController();
  int _page = 0;

  void _next() {
    if (_page == _pages.length - 1) {
      Navigator.of(context).pop();
    } else {
      _controller.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = _page == _pages.length - 1;
    return Scaffold(
      appBar: AppBar(
        title: Text('Einführung ${_page + 1}/${_pages.length}'),
        actions: [if (!last) TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Überspringen'))],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: _pages.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) {
                final p = _pages[i];
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        CircleAvatar(
                          radius: 44,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Icon(p.icon, size: 44, color: theme.colorScheme.onPrimaryContainer),
                        ),
                        const SizedBox(height: 24),
                        Text(p.title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
                        const SizedBox(height: 16),
                        Text(p.text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 20),
                        for (final t in p.tips)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Icon(Icons.lightbulb_outline, size: 18, color: theme.colorScheme.primary),
                              const SizedBox(width: 8),
                              Expanded(child: Text(t, style: theme.textTheme.bodyMedium)),
                            ]),
                          ),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Row(children: [
              for (var i = 0; i < _pages.length; i++)
                Container(
                  width: i == _page ? 18 : 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: i == _page ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              const Spacer(),
              if (_page > 0)
                TextButton(
                  onPressed: () => _controller.previousPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                  child: const Text('Zurück'),
                ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _next, child: Text(last ? 'Los geht’s' : 'Weiter')),
            ]),
          ),
        ]),
      ),
    );
  }
}
