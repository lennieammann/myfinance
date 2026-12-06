import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/setup_screen.dart';
import 'state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  app = await AppState.create();
  runApp(const MyFinanceApp());
  app.init();
}

class MyFinanceApp extends StatelessWidget {
  const MyFinanceApp({super.key});

  ThemeData _theme(Brightness b) => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B6B5A), brightness: b),
      );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'myFinance',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: ThemeMode.system,
      locale: const Locale('de', 'CH'),
      supportedLocales: const [Locale('de', 'CH'), Locale('de')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          if (app.booting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (!app.loggedIn) return const LoginScreen();
          if (app.household == null) {
            if (app.loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
            if (app.error != null) {
              return Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(app.error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: app.loadAll, child: const Text('Erneut versuchen')),
                      TextButton(onPressed: app.logout, child: const Text('Abmelden')),
                    ]),
                  ),
                ),
              );
            }
            return const SetupScreen();
          }
          return const HomeScreen();
        },
      ),
    );
  }
}
