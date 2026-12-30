import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_tickets/commande.dart';
import 'package:mobile_tickets/evenement.dart';
import 'package:mobile_tickets/fiche.dart';
import 'package:mobile_tickets/main.dart';
import 'package:mobile_tickets/paiement.dart';
import 'package:mobile_tickets/scene.dart';
import 'package:mobile_tickets/service.dart';
import 'package:mobile_tickets/vue_salle.dart';
import 'package:mobile_tickets/vendre.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agenda_test.dart' show sortie;
import 'paiement_test.dart' show FausseCloche, FauxPush;

const _liens = MethodChannel('8tickets/liens');
const _lanceur = MethodChannel('plugins.flutter.io/url_launcher');

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  final recues = <http.Request>[], ouverts = <String>[];
  final telephone = <MethodCall>[];
  String? depart;
  var sait = true;
  late Map<String, Object?> soiree;
  late http.Response Function(http.Request) reponse;

  http.Response dit(Object? j, [int code = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(j)), code);

  Map<String, Object?> commande({String? promo, int prix = 15000}) => {
    'token': 'JETON',
    'event': 'lagune-jazz',
    'status': 'pending',
    'expiresIn': 600,
    'feeXof': 0,
    'totalXof': prix * 2,
    'promos': true,
    'promo': promo,
    'discountXof': (15000 - prix) * 2,
    'seats': [
      for (final n in [1, 2])
        {
          'id': 'Libre A/$n',
          'category': 'Catégorie 0',
          'priceXof': prix,
          if (promo != null) 'fullXof': 15000,
        },
    ],
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    recues.clear();
    ouverts.clear();
    telephone.clear();
    depart = null;
    sait = true;
    soiree = sortie('Lagune Jazz', 20, libre: true);
    reponse = (_) => dit({'ok': true});
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(_liens, (a) async {
      if (a.method == 'depart') return depart;
      telephone.add(a);
      if (!sait) throw MissingPluginException();
      return true;
    });
    m.setMockMethodCallHandler(_lanceur, (a) async {
      if (a.method == 'launch') ouverts.add((a.arguments as Map)['url']);
      return true;
    });
  });

  Service service({bool accord = false}) => Service(
    MockClient((r) async {
      recues.add(r);
      if (r.url.path.endsWith('/api/events')) return dit([soiree]);
      if (r.url.path.endsWith('/options')) {
        return dit({
          'feeXof': 0,
          'methods': [
            {'code': 'orange', 'name': 'Orange Money', 'provider': 'FineoPay'},
          ],
        });
      }
      return reponse(r);
    }),
    FausseCloche(accord: accord),
    FauxPush(),
  );
  Evenement evenement() => Evenement.lire(jsonDecode(jsonEncode(soiree)));

  Future<void> passe(WidgetTester t, [int fois = 4]) async {
    for (var i = 0; i < fois; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> montrer(
    WidgetTester t,
    Service s,
    Widget? page, {
    Size taille = const Size(390, 844),
    double lettres = 1,
  }) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = lettres;
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(App(service: s));
    await passe(t);
    if (page == null) return;
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    await passe(t);
  }

  Future<void> toucher(WidgetTester t, String mot) async {
    // Au milieu : le bas de page est sous la barre d'achat.
    await Scrollable.ensureVisible(
      t.element(find.text(mot).last),
      alignment: .4,
    );
    await passe(t, 1);
    await t.tap(find.text(mot).last);
    await passe(t);
  }

  test('les liens du site : la sortie et le code suivi, rien d’autre', () {
    expect(lireLien('$site/evenement/lagune-jazz'), (
      slug: 'lagune-jazz',
      de: null,
    ));
    expect(lireLien('$site/evenement/lagune-jazz?de=ab12cd')?.de, 'ab12cd');
    expect(lireLien('$site/evenement/lagune-jazz?de=../x')?.de, isNull);
    for (final faux in [
      null,
      '',
      '$site/',
      '$site/evenement/',
      '$site/commande/JETON',
      'https://exemple.com/evenement/lagune-jazz',
    ]) {
      expect(lireLien(faux), isNull, reason: '$faux');
    }
  });

  testWidgets('partager, itinéraire et agenda', (t) async {
    final s = service();
    await montrer(t, s, PageFiche(evenement(), service: s));
    await toucher(t, 'Port-Bouët · Itinéraire');
    expect(
      Uri.parse(ouverts.last).queryParameters['destination'],
      endsWith('Port-Bouët, Côte d’Ivoire'),
    );
    await t.tap(find.bySemanticsLabel('Partager'));
    await passe(t);
    expect(telephone.last.method, 'partager');
    expect(
      (telephone.last.arguments as Map)['texte'],
      allOf(contains('Lagune Jazz'), endsWith('$site/evenement/lagune-jazz')),
    );
    await toucher(t, 'Ajouter à mon agenda');
    expect(telephone.last.method, 'agenda');
    expect(
      (telephone.last.arguments as Map)['debut'],
      evenement().debut.millisecondsSinceEpoch,
    );
    // Sans l'agenda du téléphone, le fichier du site.
    sait = false;
    await toucher(t, 'Ajouter à mon agenda');
    expect(ouverts.last, endsWith('/events/lagune-jazz/calendar.ics'));
    // Il y a des places : pas de liste d'attente.
    expect(find.text('Prévenez-moi'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  for (final (nom, taille, lettres) in [
    ('téléphone courant', const Size(390, 844), 1.0),
    ('petit téléphone, grands caractères', const Size(320, 568), 1.3),
  ]) {
    testWidgets('la fiche, $nom : affiche, prix et description', (t) async {
      soiree['description'] = 'Une longue soirée au bord de l’eau. ' * 12;
      final s = service();
      await montrer(
        t,
        s,
        PageFiche(evenement(), service: s),
        taille: taille,
        lettres: lettres,
      );
      // L'affiche s'ouvre en grand et se referme.
      await t.tap(find.bySemanticsLabel(RegExp('Voir l’affiche de')));
      await passe(t);
      expect(find.byType(AfficheEnGrand), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Fermer'));
      await passe(t);
      expect(find.byType(AfficheEnGrand), findsNothing);
      // Un prix touché passe dans la barre d'achat, et la salle se montre.
      final prix = find.text('Catégorie 0');
      expect(prix, findsOneWidget);
      await toucher(t, 'Catégorie 0');
      expect(prix, findsNWidgets(2));
      expect(t.getRect(find.byType(VueSalle)).top, lessThan(taille.height));
      await toucher(t, 'Lire la suite');
      expect(find.text('Réduire'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('complet : prévenu sur ce téléphone', (t) async {
    soiree['stock'] = 'none';
    final s = service(accord: true);
    await montrer(t, s, PageFiche(evenement(), service: s));
    await toucher(t, 'Prévenez-moi');
    final r = recues.last;
    expect(r.url.path, endsWith('/events/lagune-jazz/waitlist'));
    expect(jsonDecode(r.body), {'token': 'ADRESSE-1'});
    expect(find.text('C’est noté'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'complet, notifications refusées : l’e-mail, et le refus du site',
    (t) async {
      soiree['stock'] = 'none';
      final s = service();
      await montrer(
        t,
        s,
        PageFiche(evenement(), service: s),
        taille: const Size(320, 568),
        lettres: 1.3,
      );
      await toucher(t, 'Prévenez-moi');
      expect(recues.where((r) => r.url.path.endsWith('/waitlist')), isEmpty);
      await toucher(t, 'Prévenez-moi');
      expect(find.text('Entrez votre adresse e-mail.'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'awa@essai.test');
      await passe(t);
      expect(find.text('Entrez votre adresse e-mail.'), findsNothing);
      reponse = (_) => dit({'message': 'Il y a des places en ce moment.'}, 400);
      await toucher(t, 'Prévenez-moi');
      expect(find.text('Il y a des places en ce moment.'), findsOneWidget);
      reponse = (_) => dit({'ok': true});
      await toucher(t, 'Prévenez-moi');
      expect(jsonDecode(recues.last.body), {'email': 'awa@essai.test'});
      expect(find.text('C’est noté'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('code promo : refusé, appliqué, retiré', (t) async {
    reponse = (r) {
      final code = jsonDecode(r.body)['code'];
      return code == ''
          ? dit(commande())
          : code == 'AMIS20'
          ? dit(commande(promo: 'AMIS20', prix: 12000))
          : dit({'message': 'Ce code n’est pas valable.'}, 404);
    };
    final s = service();
    await montrer(
      t,
      s,
      PagePaiement(
        evenement(),
        commande: Commande.lire(jsonDecode(jsonEncode(commande()))),
        places: const ['2 × Catégorie 0'],
        service: s,
      ),
    );
    Finder champ() => find.byType(TextField).first;
    await t.ensureVisible(champ());
    await t.enterText(champ(), 'FAUX');
    await toucher(t, 'Appliquer le code');
    expect(find.text('Ce code n’est pas valable.'), findsOneWidget);
    await t.enterText(champ(), 'AMIS20');
    await toucher(t, 'Appliquer le code');
    expect(recues.last.url.path, endsWith('/orders/JETON/promo'));
    expect(find.text('Code AMIS20'), findsOneWidget);
    expect(find.text('−\u00a0${francs(6000)}'), findsOneWidget);
    expect(find.text(francs(24000)), findsWidgets);
    expect(s.portefeuille.enCours['lagune-jazz']?.total, 24000);
    await toucher(t, 'Retirer le code');
    expect(find.text('Code AMIS20'), findsNothing);
    expect(s.portefeuille.enCours['lagune-jazz']?.total, 30000);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('un lien touché ouvre la sortie et suit l’achat', (t) async {
    depart = '$site/evenement/lagune-jazz?de=ab12cd';
    reponse = (r) => r.url.path.endsWith('/orders')
        ? dit(commande(), 201)
        : dit({'ok': true});
    final s = service();
    await suivreLiens(s);
    await montrer(t, s, null);
    expect(find.byType(PageFiche), findsOneWidget);
    expect(
      recues.where((r) => r.url.path.endsWith('/links/ab12cd')),
      hasLength(1),
    );
    await s.reserver('lagune-jazz', ['Libre A/1']);
    expect(jsonDecode(recues.last.body)['from'], 'ab12cd');
    await s.reserver('autre', ['Libre A/1']);
    expect(jsonDecode(recues.last.body).containsKey('from'), isFalse);
    // Huit jours plus tard, le lien ne compte plus.
    final vieux = DateTime.now().subtract(const Duration(days: 8));
    (await SharedPreferences.getInstance()).setString(
      'liens-suivis',
      jsonEncode({
        'lagune-jazz': {'c': 'ab12cd', 't': vieux.millisecondsSinceEpoch},
      }),
    );
    expect(await s.suivi.de('lagune-jazz'), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
