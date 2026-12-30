import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_tickets/avis.dart';
import 'package:mobile_tickets/briques.dart';
import 'package:mobile_tickets/commande.dart';
import 'package:mobile_tickets/evenement.dart';
import 'package:mobile_tickets/langue.dart';
import 'package:mobile_tickets/main.dart';
import 'package:mobile_tickets/service.dart';
import 'package:mobile_tickets/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agenda_test.dart' show ClocheFausse, sortie;

Map<String, Object?> _achat(String jeton, Map<String, Object?> e) => {
  'evenement': e,
  'date': '2026-12-01T10:00:00Z',
  'commande': {
    'token': jeton,
    'event': e['slug'],
    'status': 'paid',
    'feeXof': 0,
    'totalXof': 15000,
    'seats': [
      {
        'id': 'B3-4',
        'category': 'Catégorie 1',
        'priceXof': 15000,
        'code': '8TABCDEFGHJKLMNPQRSTUVWX1',
        'qr': 'M0 0h1v1h-1ZM24 0h1v1h-1ZM0 24h1v1h-1Z',
      },
    ],
  },
};

/// Contraste entre deux couleurs, comme le mesurent les règles d'accessibilité.
double _contraste(Color a, Color b) {
  final l = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (l[1] + .05) / (l[0] + .05);
}

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  tearDown(() {
    C.sombre = false;
    langue = 'fr';
  });

  test('une installation est comptée une seule fois, réseau revenu', () async {
    SharedPreferences.setMockInitialValues({});
    var reseau = false, recus = 0;
    final service = Service(
      MockClient((r) async {
        if (!reseau) throw http.ClientException('hors ligne');
        expect(r.url.path, '/api/app/installs');
        expect(jsonDecode(r.body), hasLength(1));
        recus++;
        return http.Response('{"ok":true}', 200);
      }),
    );
    await service.compterInstallation();
    reseau = true;
    await service.compterInstallation();
    await service.compterInstallation();
    expect(recus, 1);
  });

  final envois = <Map<String, dynamic>>[];
  Map<String, Object?> etat = {};

  Future<void> passe(WidgetTester t, [int n = 4]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> ouvrir(
    WidgetTester t, {
    Size taille = const Size(390, 1100),
    double lettres = 1,
    Map<String, Object> garde = const {},
    bool passes = false,
  }) async {
    envois.clear();
    etat = {'state': 'open', 'review': null};
    SharedPreferences.setMockInitialValues({
      'commandes': [
        jsonEncode(_achat('AVENIR', sortie('Lagune Jazz', 5))),
        jsonEncode(_achat('PASSE', sortie('Vieux Concert', -3))),
        jsonEncode(_achat('LOIN', sortie('Très Vieux', -90))),
      ],
      ...garde,
    });
    t.view.physicalSize = taille;
    t.platformDispatcher.textScaleFactorTestValue = lettres;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    http.Response dit(Object j, [int code = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(j)), code);
    final s = Service(
      MockClient((r) async {
        if (r.url.path.endsWith('/orders/PASSE/review')) {
          if (r.method == 'PUT') {
            final j = jsonDecode(r.body) as Map<String, dynamic>;
            envois.add(j);
            etat = {'state': 'open', 'review': j};
          }
          return dit(etat);
        }
        if (r.url.path.contains('/orders/')) return dit({'message': 'x'}, 503);
        return dit([sortie('Lagune Jazz', 5)]);
      }),
      ClocheFausse(),
    );
    await t.pumpWidget(App(service: s));
    await passe(t);
    s.portefeuille.onglet.value = 1;
    await passe(t);
    if (!passes) return;
    await t.tap(find.text(tr('Passés')));
    await passe(t);
  }

  Color fond(WidgetTester t) =>
      Theme.of(t.element(find.byType(Scaffold).first)).scaffoldBackgroundColor;

  test('Les textes restent lisibles dans les deux modes', () {
    for (final sombre in [false, true]) {
      C.sombre = sombre;
      for (final f in [C.fond, C.carte, C.poudre]) {
        for (final e in [C.vin, C.doux, C.alerte]) {
          expect(_contraste(e, f), greaterThan(4.5), reason: '$sombre $e $f');
        }
        // Le rouge du logo n'écrit que de gros textes sur la poudre claire.
        expect(_contraste(C.accent, f), greaterThan(3.8));
      }
      expect(_contraste(C.surChoix, C.choix), greaterThan(7));
      expect(_contraste(Colors.white, C.bandeau), greaterThan(7));
    }
    expect(_contraste(C.encre, Colors.white), greaterThan(15));
  });

  testWidgets('le mode sombre suit le téléphone, puis le choix', (t) async {
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await ouvrir(t);
    expect(C.sombre, isTrue);
    expect(fond(t), C.fond);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await passe(t);
    expect(C.sombre, isFalse);
    expect(fond(t), Colors.white);

    await t.tap(find.bySemanticsLabel('Réglages'));
    await passe(t);
    await t.tap(find.text('Sombre'));
    await passe(t);
    // Tout change sans quitter l'écran, même les textes déjà affichés.
    expect(C.sombre, isTrue);
    expect(
      t.widget<Text>(find.text('Mes billets').first).style!.color,
      const Color(0xFFFFF1F3),
    );
    expect((await SharedPreferences.getInstance()).getString('mode'), 'sombre');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('le QR code reste noir sur blanc en mode sombre', (t) async {
    await ouvrir(t, garde: {'mode': 'sombre'});
    await t.tap(find.text('Lagune Jazz').last);
    await passe(t);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).color == Colors.white &&
            w.padding == const EdgeInsets.all(8),
      ),
      findsOneWidget,
    );
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('l’anglais suit le téléphone, puis le choix', (t) async {
    t.platformDispatcher.localesTestValue = const [Locale('en', 'GB')];
    t.platformDispatcher.localeTestValue = const Locale('en', 'GB');
    await ouvrir(t, passes: true);
    expect(find.text('My tickets'), findsWidgets);
    expect(find.text('Leave a review'), findsOneWidget);
    // Le nom de la sortie est celui de l'organisateur.
    expect(find.text('Vieux Concert'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Settings'));
    await passe(t);
    await t.tap(find.text('Français'));
    await passe(t);
    expect(find.text('Mes billets'), findsWidgets);
    expect(find.text('Mode'), findsNothing);
    expect(find.text('Apparence'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('langue'), 'fr');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('une langue inconnue donne le français', (t) async {
    t.platformDispatcher.localesTestValue = const [Locale('de')];
    t.platformDispatcher.localeTestValue = const Locale('de');
    await ouvrir(t);
    expect(find.text('Mes billets'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('donner son avis, puis le changer', (t) async {
    await ouvrir(t, passes: true);
    // Ni à venir, ni après soixante jours.
    expect(find.text('Donner mon avis'), findsOneWidget);
    await t.tap(find.text('Donner mon avis'));
    await passe(t);
    expect(find.text('Comment était Vieux Concert ?'), findsOneWidget);
    await t.tap(find.text('Envoyer mon avis'));
    await passe(t);
    expect(find.text('Choisissez une note de 1 à 5 étoiles.'), findsOneWidget);
    expect(envois, isEmpty);
    await t.tap(find.bySemanticsLabel('4 étoiles, Très bien'));
    await t.enterText(find.byType(TextField), '  Très bon son  ');
    await passe(t);
    await t.tap(find.text('Envoyer mon avis'));
    await passe(t, 8);
    expect(envois.single, {'rating': 4, 'comment': 'Très bon son'});
    expect(find.text('Votre note : 4 sur 5'), findsOneWidget);
    await passe(t, 12);

    await t.tap(find.text('Votre note : 4 sur 5'));
    await passe(t);
    expect(find.text('Très bon son'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('2 étoiles, Moyen'));
    await passe(t);
    await t.tap(find.text('Changer mon avis'));
    await passe(t, 8);
    expect(envois.last['rating'], 2);
    expect(find.text('Votre note : 2 sur 5'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  for (final l in ['fr', 'en']) {
    testWidgets('petit écran, grands caractères : rien ne déborde ($l)', (
      t,
    ) async {
      await ouvrir(
        t,
        taille: const Size(320, 568),
        lettres: 1.3,
        garde: {'langue': l},
        passes: true,
      );
      await t.tap(find.bySemanticsLabel(tr('Réglages')));
      await passe(t);
      expect(find.text(tr('Langue')), findsOneWidget);
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await passe(t);
      for (final (lien, dedans) in [('Donner mon avis', 'Envoyer mon avis')]) {
        await t.scrollUntilVisible(
          find.text(tr(lien)),
          120,
          scrollable: find.byType(Scrollable).last,
        );
        await Scrollable.ensureVisible(
          t.element(find.text(tr(lien))),
          alignment: .3,
        );
        await passe(t);
        await t.tap(find.text(tr(lien)));
        await passe(t);
        expect(find.text(tr(dedans)), findsOneWidget);
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await passe(t);
      }
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('le site décide qui peut donner un avis', (t) async {
    await ouvrir(t, passes: true);
    etat = {'state': 'absent', 'review': null};
    await t.tap(find.text('Donner mon avis'));
    await passe(t);
    expect(
      find.text('Seules les personnes venues peuvent donner leur avis.'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.widgetWithText(Bouton, 'Envoyer mon avis'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  test('pas d’avis avant quatre heures après le début', () {
    Evenement e(Duration d) => Evenement.lire({
      ...sortie('Essai', 0),
      'startsAt': DateTime.now().toUtc().subtract(d).toIso8601String(),
    });
    final c = Commande.lire(
      _achat('X', sortie('Essai', 0))['commande']! as Map<String, dynamic>,
    );
    expect(avisPossible(e(const Duration(hours: 3)), c), isFalse);
    expect(avisPossible(e(const Duration(hours: 5)), c), isTrue);
    expect(avisPossible(e(const Duration(days: 61)), c), isFalse);
  });
}
