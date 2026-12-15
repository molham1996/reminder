import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'screens/app_lock_gate.dart';
import 'screens/home_page.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  await NotificationService.instance.init();
  runApp(const App());
}

/// الجذر: اللغة العربية (اتجاه من اليمين لليسار تلقائيًا) والألوان.
class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'منبّه المهام',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF5577F2),
        scaffoldBackgroundColor: const Color(0xFFF4F6FC),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF4F6FC),
          foregroundColor: Color(0xFF17213D),
          centerTitle: false,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF7894FF),
        scaffoldBackgroundColor: const Color(0xFF101729),
      ),
      home: const AppLockGate(child: HomePage()),
    );
  }
}
