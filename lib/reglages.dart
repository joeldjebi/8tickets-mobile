import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'langue.dart';
import 'theme.dart';

/// Un choix, ou « comme le téléphone ».
enum Mode { auto, clair, sombre }

enum Parler { auto, fr, en }

/// Mode sombre et langue de l'app, gardés sur ce téléphone.
class Reglages extends ChangeNotifier with WidgetsBindingObserver {
  static const _cleMode = 'mode', _cleLangue = 'langue';
  Mode _mode = Mode.auto;
  Parler _parler = Parler.auto;
  Mode get mode => _mode;
  Parler get parler => _parler;

  /// Suit le téléphone tout de suite, puis lit les choix gardés.
  Future<void> charger() async {
    WidgetsBinding.instance.addObserver(this);
    _appliquer();
    final garde = await SharedPreferences.getInstance();
    _mode = Mode.values.asNameMap()[garde.getString(_cleMode)] ?? Mode.auto;
    _parler =
        Parler.values.asNameMap()[garde.getString(_cleLangue)] ?? Parler.auto;
    _appliquer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> choisirMode(Mode m) async {
    _mode = m;
    _appliquer();
    await (await SharedPreferences.getInstance()).setString(_cleMode, m.name);
  }

  Future<void> choisirLangue(Parler p) async {
    _parler = p;
    _appliquer();
    await (await SharedPreferences.getInstance()).setString(_cleLangue, p.name);
  }

  @override
  void didChangePlatformBrightness() => _appliquer();
  @override
  void didChangeLocales(List<Locale>? locales) => _appliquer();

  void _appliquer() {
    final tel = WidgetsBinding.instance.platformDispatcher;
    C.sombre = switch (_mode) {
      Mode.auto => tel.platformBrightness == Brightness.dark,
      Mode.clair => false,
      Mode.sombre => true,
    };
    langue = switch (_parler) {
      // La première langue du téléphone que l'app connaît ; sinon le français.
      Parler.auto =>
        [
              for (final l in [tel.locale, ...tel.locales]) l.languageCode,
            ].where((l) => l == 'fr' || l == 'en').firstOrNull ??
            'fr',
      Parler.fr => 'fr',
      Parler.en => 'en',
    };
    notifyListeners();
  }
}

/// Donne les réglages à toute l'app.
class LesReglages extends InheritedNotifier<Reglages> {
  const LesReglages({super.key, required super.notifier, required super.child});
  static Reglages? de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LesReglages>()?.notifier;
}

/// Redessine tout ce qui est à l'écran : couleurs et textes changent partout à la fois.
void toutRefaire(Element racine) {
  void refaire(Element e) {
    e.markNeedsBuild();
    if (e is RenderObjectElement) e.renderObject.markNeedsPaint();
    e.visitChildren(refaire);
  }

  racine.visitChildren(refaire);
}
