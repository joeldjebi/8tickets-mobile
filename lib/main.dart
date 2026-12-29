import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'accueil.dart';
import 'langue.dart';
import 'reglages.dart';
import 'service.dart';
import 'theme.dart';
import 'vendre.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final reglages = Reglages();
  await Future.wait([
    initializeDateFormatting('fr'),
    initializeDateFormatting('en'),
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    reglages.charger(),
  ]);
  final service = Service();
  unawaited(suivreLiens(service));
  // Les essais du développeur ne comptent pas.
  if (kReleaseMode && !essai) unawaited(service.compterInstallation());
  runApp(App(service: service, reglages: reglages));
}

class App extends StatefulWidget {
  const App({super.key, required this.service, this.reglages});
  final Service service;
  final Reglages? reglages;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final _reglages = widget.reglages ?? (Reglages()..charger());

  @override
  void initState() {
    super.initState();
    _reglages.addListener(_change);
  }

  @override
  void dispose() {
    _reglages.removeListener(_change);
    if (widget.reglages == null) _reglages.dispose();
    super.dispose();
  }

  void _change() {
    if (!mounted) return;
    setState(() {});
    toutRefaire(context as Element);
  }

  @override
  Widget build(BuildContext context) => LesReglages(
    notifier: _reglages,
    child: MaterialApp(
      title: '8Tickets',
      debugShowCheckedModeBanner: false,
      locale: Locale(langue),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      themeAnimationDuration: Duration.zero,
      theme: ThemeData(
        fontFamily: 'Inter',
        scaffoldBackgroundColor: C.fond,
        colorScheme: ColorScheme.fromSeed(
          seedColor: C.rouge,
          brightness: C.sombre ? Brightness.dark : Brightness.light,
          primary: C.accent,
          surface: C.fond,
        ),
      ),
      // Les grands caractères du téléphone sont suivis, sans casser le calendrier.
      builder: (context, page) =>
          MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: page!),
      home: Accueil(service: widget.service),
    ),
  );
}
