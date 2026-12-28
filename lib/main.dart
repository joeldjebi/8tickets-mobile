import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'accueil.dart';
import 'service.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([
    initializeDateFormatting('fr'),
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
  ]);
  runApp(App(service: Service()));
}

class App extends StatelessWidget {
  const App({super.key, required this.service});
  final Service service;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '8Tickets',
    debugShowCheckedModeBanner: false,
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      fontFamily: 'Inter',
      scaffoldBackgroundColor: Colors.white,
      colorScheme: ColorScheme.fromSeed(
        seedColor: C.rouge,
        primary: C.rouge,
        surface: Colors.white,
      ),
    ),
    // Les grands caractères du téléphone sont suivis, sans casser le calendrier.
    builder: (context, page) =>
        MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: page!),
    home: Accueil(service: service),
  );
}
