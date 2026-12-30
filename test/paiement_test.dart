import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_tickets/billet.dart';
import 'package:mobile_tickets/briques.dart';
import 'package:mobile_tickets/cle.dart';
import 'package:mobile_tickets/commande.dart';
import 'package:mobile_tickets/ecran.dart';
import 'package:mobile_tickets/essai.dart';
import 'package:mobile_tickets/evenement.dart';
import 'package:mobile_tickets/favoris.dart';
import 'package:mobile_tickets/main.dart';
import 'package:mobile_tickets/paiement.dart';
import 'package:mobile_tickets/places.dart';
import 'package:mobile_tickets/prestataire.dart';
import 'package:mobile_tickets/push.dart';
import 'package:mobile_tickets/service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agenda_test.dart' show sortie;

final signes = <String>[];

String nomDe(String cle) =>
    sha256.convert(utf8.encode(cle)).toString().substring(0, 16);

/// Le téléphone, sans Apple ni Google.
class FausseCloche extends Cloche {
  FausseCloche({this.accord = true});
  final bool accord;
  int demandes = 0;
  @override
  Future<bool> demander() async {
    demandes++;
    return accord;
  }

  @override
  Future<void> poser(List<Rappel> liste) async {}
}

class FauxPush implements Push {
  String? donnee = 'ADRESSE-1';
  void Function()? change;
  @override
  Future<bool> ouvrir({void Function()? change}) async {
    this.change = change ?? this.change;
    return true;
  }

  @override
  Future<String?> adresse() async => donnee;
}

/// Le site, tel que l'app le voit : une seule commande à la fois.
class Site {
  Map<String, dynamic>? commande;
  final recues = <http.Request>[];
  Object? refusReserver, refusPayer;
  bool coupe = false, gratuit = false, emailExige = false;
  List<String> moyens = ['orange', 'card'];
  bool noms = true;
  String? logo;
  String statut = 'pending';
  bool echec = false;
  String? annule;
  bool rendu = false;
  int restent = 600;
  List<String?> entrees = [null, null];

  // Billets renforcés.
  /// Billet reçu : de qui.
  String? recuDe;
  bool renforce = false;
  String? porteur, revele;
  final envois = <String, Map<String, Object?>>{};
  static const refs = ['00112233445566a1', '00112233445566a2'];

  Map<String, Object?> _etat() => {
    'secured': renforce,
    if (renforce) ...{
      'now': DateTime.now().toUtc().toIso8601String(),
      'revealAt': revele,
      'device': porteur,
    },
    'tickets': [
      for (final (i, h) in entrees.indexed)
        {'usedAt': h, 'ref': refs[i], 'sent': envois[refs[i]]},
    ],
  };
  late final evenement = sortie(
    'Lagune Jazz',
    20,
    libre: true,
    prix: gratuit ? [0] : [15000, 8000],
  );

  Map<String, Object?> _vue() => {
    'token': 'JETON',
    'event': 'lagune-jazz',
    'status': statut,
    'expiresIn': restent,
    'feeXof': 0,
    'totalXof': gratuit ? 0 : 30000,
    'failed': echec,
    'cancelled': annule,
    if (statut == 'refund') 'refund': {'amountXof': 30000, 'done': rendu},
    'emailRequired': emailExige,
    if (recuDe != null) ...{'received': true, 'receivedFrom': recuDe},
    if (renforce) ...{'secured': true, 'revealAt': revele, 'device': porteur},
    'seats': [
      for (final n in [1, 2])
        {
          'id': 'Libre A/$n',
          'category': 'Catégorie 0',
          'priceXof': gratuit ? 0 : 15000,
          'entrance': 'Entrée Business et First, sortie Parking',
          if (statut == 'paid' && renforce) ...{
            'ref': refs[n - 1],
            'sent': envois[refs[n - 1]],
          } else if (statut == 'paid') ...{
            'code': '8TABCDEFGHJKLMNPQRSTUVWX$n',
            'qr': 'M0 0h1v1h-1ZM24 0h1v1h-1ZM0 24h1v1h-1Z',
          },
        },
    ],
  };

  Future<http.Response> repond(http.Request r) async {
    recues.add(r);
    if (coupe) throw http.ClientException('coupé');
    http.Response dit(Object? j, [int code = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(j)), code);
    final p = r.url.path;
    if (p.endsWith('/news') || p.endsWith('/news/off')) {
      return dit({'ok': true});
    }
    if (p.endsWith('/events')) return dit([evenement]);
    if (p.endsWith('/seats')) {
      return dit({
        'taken': <String>[],
        'left': {
          'Libre A': recues.any((r) => r.url.path.endsWith('/orders'))
              ? 298
              : 300,
          'Libre B': 300,
        },
      });
    }
    if (p.endsWith('/retrievals')) {
      return jsonDecode(r.body)['contact'] == '0101010101'
          ? dit({'message': 'Aucun billet à venir avec ce numéro.'}, 404)
          : dit({
              'id': 'DEMANDE',
              'sentTo': ['a•••@essai.test'],
              'sure': true,
            });
    }
    if (p.endsWith('/retrievals/DEMANDE')) {
      return jsonDecode(r.body)['code'] == '123456'
          ? dit({
              'orders': [
                {'token': 'JETON', 'event': 'lagune-jazz'},
              ],
            })
          : dit({'message': 'Ce code n’est pas le bon.'}, 400);
    }
    if (p.endsWith('/events/lagune-jazz')) return dit(evenement);
    if (p.endsWith('/options')) {
      return dit({
        'feeXof': 0,
        'methods': [
          for (final m in moyens)
            {
              'code': m,
              'name':
                  const {'card': 'Carte bancaire', 'wave': 'Wave CI'}[m] ??
                  'Orange Money',
              'showLabel': noms,
              'logoFile': m == 'wave' ? logo : null,
              'provider': 'FineoPay',
              'test': false,
            },
        ],
      });
    }
    if (p.endsWith('/tickets/screen')) {
      if (annule != null) return dit({'message': 'Annulé.'}, 409);
      return dit(_etat());
    }
    if (p.endsWith('/device/code')) {
      return dit({'id': 'CHANGE', 'sentTo': 'a•••@essai.test'});
    }
    if (p.endsWith('/device')) {
      final j = jsonDecode(r.body) as Map;
      if (porteur != null && j['code'] != '123456') {
        return dit({'message': 'Ce code n’est pas le bon.'}, 400);
      }
      porteur = nomDe(j['key'] as String);
      return dit(_etat());
    }
    if (p.endsWith('/send')) {
      final j = jsonDecode(r.body) as Map;
      envois[j['ref'] as String] = {
        'to': 'k•••@essai.test',
        'canTakeBack': true,
      };
      return dit(_etat());
    }
    if (p.endsWith('/take-back')) {
      envois.remove((jsonDecode(r.body) as Map)['ref']);
      return dit(_etat());
    }
    if (p.endsWith('/orders')) {
      return refusReserver != null
          ? dit({'message': refusReserver}, 409)
          : dit(_vue(), 201);
    }
    if (p.endsWith('/pay')) {
      if (refusPayer != null) return dit({'message': refusPayer}, 409);
      if (gratuit) statut = 'paid';
      return dit({'url': gratuit ? null : 'https://pay.fineopay.com/x'});
    }
    return dit(_vue());
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  const canalCle = MethodChannel('8tickets/cle');

  /// Un téléphone sans vraie puce : sa clé et ses signatures sont inventées.
  void telephone(String? cle) {
    Cle.oublier();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalCle, (a) async {
          if (a.method == 'publique') return cle;
          signes.add(a.arguments as String);
          return Uint8List(64);
        });
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    signes.clear();
    telephone(null);
  });

  void ecran(
    WidgetTester t, {
    Size taille = const Size(390, 844),
    double lettres = 1,
  }) {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = lettres;
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
  }

  /// Laisse avancer sans attendre l'arrêt : le compte à rebours tourne toujours.
  Future<void> passe(WidgetTester t, [int fois = 4]) async {
    for (var i = 0; i < fois; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  /// De l'agenda au paiement, avec deux places à 15 000 F.
  Future<Service> jusquAuPaiement(
    WidgetTester t,
    http.Client client, {
    Size taille = const Size(390, 844),
    double lettres = 1,
  }) async {
    ecran(t, taille: taille, lettres: lettres);
    final s = Service(client);
    await t.pumpWidget(App(service: s));
    await passe(t);
    final carte = find.text('Lagune Jazz').last;
    await Scrollable.ensureVisible(t.element(carte), alignment: .4);
    await passe(t, 1);
    await t.tap(carte);
    await passe(t);
    await t.tap(find.textContaining('mes places').last);
    await passe(t);
    for (var i = 0; i < 2; i++) {
      final plus = find.bySemanticsLabel('Ajouter une place Catégorie 0');
      await t.ensureVisible(plus);
      await t.tap(plus);
      await passe(t, 1);
    }
    await t.tap(find.text('Continuer'));
    await passe(t);
    return s;
  }

  Future<void> composer(WidgetTester t, String numero) async {
    for (final c in numero.split('')) {
      await t.tap(find.bySemanticsLabel(c).last);
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  /// La page de paiement seule, avec un prestataire simulé.
  Future<Service> paiementSeul(
    WidgetTester t,
    Site site,
    Future<String?> Function(Uri) ouvrir, {
    Map<String, Object> garde = const {},
  }) async {
    ecran(t);
    if (garde.isNotEmpty) SharedPreferences.setMockInitialValues(garde);
    final s = Service(MockClient(site.repond));
    final e = Evenement.lire(jsonDecode(jsonEncode(site.evenement)));
    await t.pumpWidget(App(service: s));
    await passe(t);
    t
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => PagePaiement(
              e,
              commande: Commande.lire(jsonDecode(jsonEncode(site._vue()))),
              places: const ['2 × Catégorie 0'],
              service: s,
              ouvrir: ouvrir,
            ),
          ),
        );
    await passe(t);
    return s;
  }

  Future<void> payerOrange(WidgetTester t) async {
    await t.ensureVisible(find.text('Orange Money'));
    await t.pump();
    await t.tap(find.text('Orange Money'));
    await passe(t);
    await composer(t, '0707070707');
    await t.tap(find.textContaining('Payer 30'));
    await passe(t);
  }

  testWidgets('des places au paiement, puis retour sans perdre ses places', (
    t,
  ) async {
    final site = Site();
    await jusquAuPaiement(t, MockClient(site.repond));
    expect(find.byType(PagePaiement), findsOneWidget);
    final post = site.recues.lastWhere((r) => r.method == 'POST');
    expect(
      post.headers['origin'] ?? post.headers['Origin'],
      startsWith('http'),
    );
    expect(jsonDecode(post.body)['seats'], hasLength(2));
    expect(find.textContaining('gardées encore'), findsOneWidget);
    expect(find.text('2 ×'), findsOneWidget);
    expect(find.text('Catégorie 0'), findsOneWidget);
    await t.ensureVisible(find.text('Orange Money'));
    await t.pump();
    await t.tap(find.text('Orange Money'));
    await passe(t);
    // Mauvais début de numéro.
    await composer(t, '09');
    expect(find.text('Le numéro commence par 01, 05 ou 07.'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Fermer').last);
    await passe(t);
    await t.tap(
      find.byWidgetPredicate((w) => w is Appui && w.label == 'Retour'),
    );
    await passe(t);
    expect(find.byType(PagePaiement), findsNothing);
    // Même choix : la commande sert encore, sans en créer une autre.
    await t.tap(find.text('Continuer'));
    await passe(t);
    expect(find.byType(PagePaiement), findsOneWidget);
    expect(site.recues.where((r) => r.url.path.endsWith('/orders')).length, 1);
  });

  testWidgets('places parties au moment de continuer', (t) async {
    final site = Site()
      ..refusReserver = 'Une de ces places vient d’être prise.';
    await jusquAuPaiement(t, MockClient(site.repond));
    expect(find.byType(PagePlaces), findsOneWidget);
    expect(find.byType(PagePaiement), findsNothing);
    expect(find.text('Une de ces places vient d’être prise.'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('payé : le billet sort, reste sur le téléphone et se rouvre', (
    t,
  ) async {
    final site = Site();
    final s = await paiementSeul(t, site, (u) async {
      expect(u.host, 'pay.fineopay.com');
      site.statut = 'paid';
      return 'REF1';
    });
    await payerOrange(t);
    await passe(t, 8);
    final corps = [
      for (final r in site.recues)
        if (r.method == 'POST') r.body,
    ];
    expect(corps.first, contains('0707070707'));
    expect(corps.last, contains('REF1'));
    expect(find.byType(PageBillet), findsOneWidget);
    expect(find.text('BILLET 1/2'), findsOneWidget);
    expect(find.text('PAYÉ'), findsOneWidget);
    expect(find.text('8T-STU-VWX1'), findsOneWidget);
    expect(
      find.text('Entrée Business et First, sortie Parking'),
      findsOneWidget,
    );
    await t.drag(find.byType(PageView), const Offset(-380, 0));
    await passe(t);
    expect(find.text('BILLET 2/2'), findsOneWidget);
    await t.tap(find.text('Mes billets'));
    await passe(t);
    expect(s.portefeuille.onglet.value, 1);
    expect(find.text('2 places prêtes, même sans connexion'), findsOneWidget);
    // L'app est relancée sans réseau : le billet est toujours là.
    site.coupe = true;
    await t.pumpWidget(const SizedBox());
    final deux = Service(MockClient(site.repond));
    await t.pumpWidget(App(service: deux));
    await passe(t);
    deux.portefeuille.onglet.value = 1;
    await passe(t);
    await t.tap(find.text('Lagune Jazz').last);
    await passe(t);
    expect(find.text('BILLET 1/2'), findsOneWidget);
    expect(find.text('PAYÉ'), findsNothing);
  });

  /// Un achat à 30 000 F où le paiement en plusieurs fois est proposé.
  Future<Service> enPlusieursFois(
    WidgetTester t, {
    Size taille = const Size(390, 844),
    double lettres = 1,
  }) async {
    ecran(t, taille: taille, lettres: lettres);
    final site = Site();
    final s = Service(ClientEssai(MockClient(site.repond), false, true));
    final c = await s.reserver('lagune-jazz', ['Libre A/1', 'Libre A/2']);
    await t.pumpWidget(App(service: s));
    await passe(t);
    unawaited(
      t
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<void>(
              builder: (_) => PagePaiement(
                Evenement.lire(jsonDecode(jsonEncode(site.evenement))),
                commande: c,
                places: const ['2 × Catégorie 0'],
                service: s,
                ouvrir: (_) async => 'ESSAI-OUI',
              ),
            ),
          ),
    );
    await passe(t);
    return s;
  }

  Future<void> toucher(WidgetTester t, Finder f) async {
    // Un champ rempli fait défiler la page : on attend qu'elle s'arrête.
    await passe(t);
    await t.ensureVisible(f);
    await passe(t);
    await t.tap(f);
    await passe(t);
  }

  Future<void> verser(WidgetTester t, String somme) async {
    await toucher(t, find.text('Orange Money'));
    if (find.text('0700000000').evaluate().isEmpty) {
      await composer(t, '0707070707');
    }
    await t.tap(find.text('Verser $somme'));
    await passe(t, 6);
  }

  testWidgets('plusieurs fois : premier versement, suivi, puis le billet', (
    t,
  ) async {
    final s = await enPlusieursFois(t);
    await toucher(t, find.text('En plusieurs fois'));
    await t.enterText(find.byType(TextField).last, 'awa@exemple.com');
    // Sans accepter les conditions, rien ne s'ouvre.
    await toucher(t, find.text('Orange Money'));
    expect(find.textContaining('Verser'), findsNothing);
    await toucher(t, find.textContaining('J’ai lu ces conditions'));
    await t.enterText(find.byType(TextField).first, '500');
    await toucher(t, find.text('Orange Money'));
    expect(find.textContaining('Entrez une somme de'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '10000');
    await verser(t, francs(10000));

    expect(find.text('Versement reçu. Merci !'), findsOneWidget);
    expect(find.text(francs(20000)), findsOneWidget);
    expect(find.textContaining('n’est pas réservée'), findsOneWidget);
    expect(s.portefeuille.billets.single.commande.enPlan, isTrue);

    // Retrouvé dans « Mes billets », avec ce qui reste.
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    s.portefeuille.onglet.value = 1;
    await passe(t);
    expect(find.text('à payer'), findsOneWidget);
    await t.tap(find.text('Continuer le paiement'));
    await passe(t);
    await t.enterText(find.byType(TextField).first, '20000');
    s.portefeuille.telephone = '';
    await toucher(t, find.text('Orange Money'));
    expect(find.text('Verser ${francs(20000)}'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Fermer').last);
    await passe(t);

    // Réglé ailleurs : la page le voit et sort le billet.
    final jeton = s.portefeuille.billets.single.commande.jeton;
    await s.verser(jeton, 20000, 'orange', '0707070707');
    await s.confirmer(jeton, 'ESSAI-OUI');
    await t.pump(const Duration(seconds: 31));
    await passe(t, 8);
    expect(find.byType(PageBillet), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('plusieurs fois : retour à l’accueil, sans rien perdre', (
    t,
  ) async {
    final s = await enPlusieursFois(t);
    await toucher(t, find.text('En plusieurs fois'));
    await toucher(t, find.textContaining('J’ai lu ces conditions'));
    await t.enterText(find.byType(EditableText).last, 'awa@essai.test');
    await verser(t, francs(9000));
    s.portefeuille.onglet.value = 1;
    await toucher(t, find.text('Retour à l’accueil'));
    expect(find.text('Reste à payer'), findsNothing);
    expect(s.portefeuille.onglet.value, 0);
    expect(s.portefeuille.billets.single.commande.enPlan, isTrue);
  });

  testWidgets('plusieurs fois : arrêter demande deux appuis', (t) async {
    final s = await enPlusieursFois(t);
    await toucher(t, find.text('En plusieurs fois'));
    await t.enterText(find.byType(TextField).last, 'awa@exemple.com');
    await toucher(t, find.textContaining('J’ai lu ces conditions'));
    await verser(t, francs(9000));
    await toucher(t, find.text('Arrêter mon paiement'));
    expect(s.portefeuille.billets.single.commande.enPlan, isTrue);
    await toucher(t, find.text('Appuyez encore pour confirmer'));
    expect(find.text('Votre paiement est arrêté.'), findsWidgets);
    expect(find.textContaining(francs(8775)), findsWidgets);
    expect(s.portefeuille.billets.single.commande.arretee, isTrue);
    await toucher(t, find.text('Aller à Mes billets'));
    expect(find.text('à rembourser'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  for (final (nom, taille, lettres) in [
    ('petit téléphone', const Size(320, 568), 1.0),
    ('grands caractères', const Size(360, 640), 1.3),
  ]) {
    testWidgets('plusieurs fois, $nom : rien ne déborde', (t) async {
      final s = await enPlusieursFois(t, taille: taille, lettres: lettres);
      await toucher(t, find.text('En plusieurs fois'));
      await t.enterText(find.byType(TextField).last, 'awa@exemple.com');
      await toucher(t, find.textContaining('J’ai lu ces conditions'));
      await verser(t, francs(9000));
      expect(find.text('Versement reçu. Merci !'), findsOneWidget);
      await toucher(t, find.text('Les conditions'));
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      s.portefeuille.onglet.value = 1;
      await passe(t);
      expect(find.text('à payer'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('paiement refusé : on peut réessayer', (t) async {
    final site = Site();
    await paiementSeul(t, site, (_) async {
      site.echec = true;
      return 'REF2';
    });
    await payerOrange(t);
    expect(find.textContaining('n’a pas abouti'), findsOneWidget);
    expect(find.byType(PageBillet), findsNothing);
    site.echec = false;
  });

  testWidgets('page fermée sans payer, puis validé dans une autre app', (
    t,
  ) async {
    final site = Site();
    await paiementSeul(t, site, (_) async => null);
    await payerOrange(t);
    expect(find.text('Vérification du paiement'), findsOneWidget);
    await passe(t, 12);
    expect(find.text('Pas encore de paiement reçu'), findsOneWidget);
    expect(find.text('Reprendre le paiement'), findsOneWidget);
    site.statut = 'paid';
    await passe(t, 16);
    expect(find.byType(PageBillet), findsOneWidget);
  });

  testWidgets('autre moyen choisi, mais le premier paiement est arrivé', (
    t,
  ) async {
    final site = Site();
    await paiementSeul(t, site, (_) async => null);
    await payerOrange(t);
    await passe(t, 12);
    await t.tap(find.text('Choisir un autre moyen'));
    await passe(t, 1);
    site
      ..statut = 'paid'
      ..refusPayer = 'Le temps est écoulé.';
    await t.ensureVisible(find.text('Carte bancaire'));
    await t.pump();
    await t.tap(find.text('Carte bancaire'));
    await passe(t, 1);
    await t.tap(find.textContaining('Payer 30'));
    await passe(t, 6);
    expect(find.text('Le temps est écoulé'), findsNothing);
    expect(find.byType(PageBillet), findsOneWidget);
  });

  testWidgets('argent arrivé trop tard : le remboursement est annoncé', (
    t,
  ) async {
    final site = Site();
    final s = await paiementSeul(t, site, (_) async {
      site.statut = 'refund';
      return 'REF3';
    });
    await payerOrange(t);
    expect(find.text('Ces places ne sont plus libres'), findsOneWidget);
    await t.tap(find.text('Choisir d’autres places'));
    await passe(t);
    s.portefeuille.onglet.value = 1;
    await passe(t);
    expect(find.textContaining('nous allons vous rembourser'), findsOneWidget);
  });

  testWidgets('app fermée pendant le paiement : le billet se retrouve', (
    t,
  ) async {
    final site = Site();
    // Le prestataire ne revient jamais.
    await paiementSeul(
      t,
      site,
      (_) => Future.delayed(const Duration(hours: 9), () => null),
    );
    await payerOrange(t);
    await t.pumpWidget(const SizedBox());
    site.statut = 'paid';
    final s = Service(MockClient(site.repond));
    await t.pumpWidget(App(service: s));
    await passe(t);
    expect(s.portefeuille.billets.single.commande.payee, isTrue);
    await t.pump(const Duration(hours: 10));
  });

  testWidgets('dix minutes passées : retour aux places', (t) async {
    final site = Site()..restent = 0;
    await paiementSeul(t, site, (_) async => null);
    await passe(t);
    expect(find.byType(PagePaiement), findsNothing);
  });

  testWidgets('places gratuites : aucun moyen de paiement', (t) async {
    final site = Site()..gratuit = true;
    await paiementSeul(t, site, (_) => throw StateError('rien à payer'));
    expect(find.text('Orange Money'), findsNothing);
    await t.tap(find.text('Recevoir mes billets'));
    await passe(t, 6);
    expect(find.byType(PageBillet), findsOneWidget);
    expect(find.text('OFFERT'), findsOneWidget);
  });

  testWidgets('e-mail exigé : rien ne part sans une adresse complète', (
    t,
  ) async {
    final site = Site()..emailExige = true;
    await paiementSeul(t, site, (_) async => null);
    Future<void> orange() async {
      await t.ensureVisible(find.text('Orange Money'));
      await t.pump();
      await t.tap(find.text('Orange Money'));
      await passe(t);
    }

    await orange();
    expect(find.text('Entrez votre adresse e-mail.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'awa@');
    await orange();
    expect(find.text('Cette adresse n’est pas complète.'), findsOneWidget);
    await t.enterText(find.byType(TextField), ' awa@essai.test ');
    await payerOrange(t);
    final corps = jsonDecode(
      site.recues.lastWhere((r) => r.url.path.endsWith('/pay')).body,
    );
    expect(corps['email'], 'awa@essai.test');
    expect(corps['phone'], '0707070707');
    site.statut = 'paid';
    await passe(t, 12);
    expect(find.byType(PageBillet), findsOneWidget);
  });

  testWidgets('e-mail et numéro : déjà écrits au paiement suivant', (t) async {
    await paiementSeul(t, Site(), (_) async => null);
    await t.enterText(find.byType(TextField), 'awa@essai.test');
    await payerOrange(t);
    await passe(t, 2);
    final garde = await SharedPreferences.getInstance();
    expect(garde.getString('dernier-email'), 'awa@essai.test');
    expect(garde.getString('dernier-numero'), '0707070707');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 5));

    // L'app a été fermée : tout revient.
    final p = Service(MockClient(Site().repond)).portefeuille;
    await p.charger();
    expect((p.email, p.telephone), ('awa@essai.test', '0707070707'));
    // Un paiement par carte ne touche pas au numéro ; un e-mail effacé est oublié.
    await p.retenir(email: '');
    final apres = Service(MockClient(Site().repond)).portefeuille;
    await apres.charger();
    expect((apres.email, apres.telephone), ('', '0707070707'));
  });

  testWidgets('e-mail et numéro : une croix vide tout le champ', (t) async {
    await paiementSeul(
      t,
      Site(),
      (_) async => null,
      garde: {
        'dernier-email': 'awa@essai.test',
        'dernier-numero': '0707070707',
      },
    );
    expect(find.text('awa@essai.test'), findsOneWidget);
    await t.ensureVisible(find.text('Orange Money'));
    await t.pump();
    await t.tap(find.text('Orange Money'));
    await passe(t);
    expect(find.text('07 07 07 07 07'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Effacer le numéro'));
    await passe(t);
    expect(find.text('07 07 07 07 07'), findsNothing);
    expect(find.bySemanticsLabel('Effacer le numéro'), findsNothing);
    await t.tap(find.bySemanticsLabel('Fermer').last);
    await passe(t);
    await t.ensureVisible(find.bySemanticsLabel('Effacer l’e-mail'));
    await t.pump();
    await t.tap(find.bySemanticsLabel('Effacer l’e-mail'));
    await passe(t);
    expect(find.text('awa@essai.test'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('nouveau téléphone : le billet revient avec le code', (t) async {
    ecran(t, taille: const Size(320, 568), lettres: 1.3);
    final site = Site()..statut = 'paid';
    final s = Service(MockClient(site.repond));
    await t.pumpWidget(App(service: s));
    await passe(t);
    await t.tap(find.text('Mes billets'));
    await passe(t);
    await t.ensureVisible(find.text('J’ai déjà un billet'));
    await t.pump();
    await t.tap(find.text('J’ai déjà un billet'));
    await passe(t);
    Future<void> bouton(String nom) async {
      await t.ensureVisible(find.text(nom));
      await t.pump();
      await t.tap(find.text(nom));
      await passe(t);
    }

    await t.enterText(find.byType(TextField), '0101010101');
    await bouton('Recevoir le code');
    expect(find.textContaining('Aucun billet à venir'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'awa@essai.test');
    await bouton('Recevoir le code');
    expect(find.textContaining('a•••@essai.test'), findsOneWidget);
    await t.enterText(find.byType(TextField), '000000');
    await passe(t);
    expect(find.text('Ce code n’est pas le bon.'), findsOneWidget);
    expect(s.portefeuille.billets, isEmpty);
    await t.enterText(find.byType(TextField), '123456');
    await passe(t, 8);
    expect(find.byType(PageBillet), findsOneWidget);
    expect(s.portefeuille.billets.single.commande.jeton, 'JETON');
  });

  testWidgets('événement annulé : le billet le dit, et le remboursement', (
    t,
  ) async {
    final site = Site();
    final s = await paiementSeul(t, site, (_) async {
      site.statut = 'paid';
      return 'REF1';
    });
    await payerOrange(t);
    await passe(t, 6);
    expect(find.byType(PageBillet), findsOneWidget);
    site
      ..annule = 'La salle est fermée.'
      ..statut = 'refund';
    await passe(t, 24);
    expect(find.text('Événement annulé'), findsWidgets);
    expect(
      find.textContaining('La salle est fermée. Nous vous remboursons'),
      findsWidgets,
    );
    site.rendu = true;
    await s.portefeuille.reprendre();
    expect(s.portefeuille.billets.single.commande.rendu, isTrue);
    Navigator.of(t.element(find.byType(PageBillet))).popUntil((r) => r.isFirst);
    s.portefeuille.onglet.value = 1;
    await passe(t);
    expect(find.text('remboursé'), findsOneWidget);
    expect(find.textContaining('La salle est fermée.'), findsOneWidget);
  });

  testWidgets('billet d’un événement sorti de l’agenda : on redemande', (
    t,
  ) async {
    final site = Site()..statut = 'paid';
    final s = Service(MockClient(site.repond));
    final e = Evenement.lire(site.evenement);
    await s.portefeuille.garder(e, await s.commande('JETON'));
    site
      ..annule = 'La salle est fermée.'
      ..statut = 'cancelled';
    await s.portefeuille.rafraichir([e]);
    expect(s.portefeuille.billets.single.commande.annulee, isFalse);
    await s.portefeuille.rafraichir([]);
    await t.pump(const Duration(seconds: 1));
    expect(s.portefeuille.billets.single.commande.annulee, isTrue);
  });

  testWidgets('paiement fermé par le super admin', (t) async {
    final site = Site()..moyens = [];
    await paiementSeul(t, site, (_) async => null);
    expect(find.textContaining('momentanément indisponible'), findsOneWidget);
  });

  for (final (nom, taille, lettres) in [
    ('petit téléphone', const Size(320, 568), 1.0),
    ('grands caractères', const Size(360, 640), 1.3),
    ('tablette', const Size(1024, 1366), 1.0),
  ]) {
    testWidgets('$nom : rien ne déborde', (t) async {
      final site = Site();
      await jusquAuPaiement(
        t,
        MockClient(site.repond),
        taille: taille,
        lettres: lettres,
      );
      await t.ensureVisible(find.text('Orange Money'));
      await t.pump();
      await t.tap(find.text('Orange Money'));
      await passe(t);
      await composer(t, '0707');
      await t.tap(find.bySemanticsLabel('Fermer').last);
      await passe(t);
      site.statut = 'paid';
      final nav = t.state<NavigatorState>(find.byType(Navigator));
      final s = Service(MockClient(site.repond));
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => PageBillet(
            evenement: Evenement.lire(jsonDecode(jsonEncode(site.evenement))),
            commande: Commande.lire(jsonDecode(jsonEncode(site._vue()))),
            portefeuille: s.portefeuille,
            imprime: true,
          ),
        ),
      );
      await passe(t);
      expect(find.text('BILLET 1/2'), findsOneWidget);
    });
  }

  /// Un achat déjà rangé sur le téléphone, dans `dans` jours.
  Future<Service> avecBillets(WidgetTester t, Site site, List<int> dans) async {
    ecran(t);
    final s = Service(MockClient(site.repond));
    site.statut = 'paid';
    for (final d in dans) {
      final e = sortie('Sortie $d', d, libre: true, prix: [15000]);
      await s.portefeuille.garder(
        Evenement.lire(jsonDecode(jsonEncode(e))),
        Commande.lire({...jsonDecode(jsonEncode(site._vue())), 'token': 'J$d'}),
      );
    }
    s.portefeuille.onglet.value = 1;
    await t.pumpWidget(App(service: s));
    await passe(t);
    return s;
  }

  testWidgets('luminosité : au maximum sur le billet, rendue ensuite', (
    t,
  ) async {
    final feux = <Object?>[];
    const canal = MethodChannel('8tickets/ecran');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (a) async {
      feux.add(a.arguments);
      return true;
    });
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        canal,
        null,
      ),
    );
    final site = Site();
    await avecBillets(t, site, [3]);
    expect(feux, isEmpty);
    await t.tap(find.text('Sortie 3'));
    await passe(t);
    expect(feux, [true]);
    expect(find.text('Luminosité au maximum'), findsOneWidget);
    // Un seul des deux billets scanné : l'autre reste à montrer.
    site.entrees = ['2030-01-05T19:42:00.000Z', null];
    await passe(t, 24);
    expect(find.text('Bienvenue !'), findsOneWidget);
    expect(find.text('Entré à 19\u00a0h\u00a042'), findsOneWidget);
    expect(feux, [true]);
    site.entrees = ['2030-01-05T19:42:00.000Z', '2030-01-05T19:43:00.000Z'];
    await passe(t, 24);
    expect(feux, [true, false]);
    expect(find.text('Luminosité au maximum'), findsNothing);
    await t.tap(find.bySemanticsLabel('Fermer le billet'));
    await passe(t);
    expect(feux.last, false);
    expect(find.text('Entré'), findsOneWidget);
    expect(find.text('Vous êtes entré. Bonne soirée !'), findsOneWidget);
  });

  testWidgets('sans réseau ni réglage de lumière, le billet s’ouvre', (
    t,
  ) async {
    final site = Site();
    await avecBillets(t, site, [3]);
    site.coupe = true;
    await t.tap(find.text('Sortie 3'));
    await passe(t, 24);
    expect(find.text('BILLET 1/2'), findsOneWidget);
    expect(find.text('Luminosité au maximum'), findsNothing);
    expect(find.text('Marche sans connexion'), findsOneWidget);
  });

  /// Ouvre un billet renforcé rangé sur ce téléphone.
  Future<void> ouvrirRenforce(WidgetTester t, Site site) async {
    site.renforce = true;
    await avecBillets(t, site, [3]);
    await t.tap(find.text('Sortie 3'));
    await passe(t, 6);
  }

  Finder qrCode() => find.bySemanticsLabel(RegExp('QR code du billet 1'));

  testWidgets('billet renforcé : le téléphone le prend et le QR change', (
    t,
  ) async {
    telephone('CLE-A');
    final site = Site();
    await ouvrirRenforce(t, site);
    expect(site.porteur, nomDe('CLE-A'));
    expect(qrCode(), findsOneWidget);
    expect(signes.last, startsWith('8tickets/entree/${Site.refs[0]}/'));
    final avant = signes.length;
    Horloge.decalage += const Duration(seconds: 15);
    await passe(t, 4);
    expect(signes.length, greaterThan(avant));
    expect(signes.toSet().length, greaterThan(1));
    // Écran filmé : plus rien à recopier.
    filme.value = true;
    await passe(t, 1);
    expect(qrCode(), findsNothing);
    expect(find.text('Écran filmé'), findsOneWidget);
    filme.value = false;
    // Sans réseau, il s'ouvre et tourne encore.
    site.coupe = true;
    await passe(t, 24);
    expect(qrCode(), findsOneWidget);
    Horloge.decalage = Duration.zero;
  });

  testWidgets('billet renforcé : le QR attend l’heure choisie', (t) async {
    telephone('CLE-A');
    await ouvrirRenforce(t, Site()..revele = '2099-01-05T12:00:00.000Z');
    expect(find.text('Le QR code arrive'), findsOneWidget);
    expect(qrCode(), findsNothing);
    expect(signes, isEmpty);
  });

  testWidgets('billet renforcé : changer de téléphone demande le code', (
    t,
  ) async {
    telephone('CLE-B');
    final site = Site()..porteur = nomDe('CLE-A');
    await ouvrirRenforce(t, site);
    expect(find.text('Billet lié à un autre appareil'), findsOneWidget);
    expect(find.text('Envoyer ce billet à un ami'), findsNothing);
    await t.tap(find.text('Utiliser ce téléphone'));
    await passe(t);
    expect(find.textContaining('a•••@essai.test'), findsOneWidget);
    await t.enterText(find.byType(TextField), '000000');
    await t.tap(find.text('Mettre sur ce téléphone'));
    await passe(t);
    expect(find.text('Ce code n’est pas le bon.'), findsOneWidget);
    await t.enterText(find.byType(TextField), '123456');
    await t.tap(find.text('Mettre sur ce téléphone'));
    await passe(t, 6);
    expect(site.porteur, nomDe('CLE-B'));
    expect(qrCode(), findsOneWidget);
  });

  testWidgets('billet renforcé : envoyé à un ami, puis repris', (t) async {
    telephone('CLE-A');
    final site = Site();
    await ouvrirRenforce(t, site);
    await t.tap(find.text('Envoyer ce billet à un ami'));
    await passe(t);
    await t.enterText(find.byType(TextField), 'kofi@');
    await t.tap(find.text('Envoyer le billet'));
    await passe(t, 1);
    expect(find.text('Cette adresse n’est pas complète.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Kofi@essai.test');
    await t.tap(find.text('Envoyer le billet'));
    await passe(t, 6);
    expect(
      signes.where(
        (s) => s.startsWith('8tickets/envoi/${Site.refs[0]}/kofi@essai.test/'),
      ),
      hasLength(1),
    );
    expect(find.text('Billet envoyé'), findsOneWidget);
    expect(qrCode(), findsNothing);
    await t.tap(find.text('Le reprendre'));
    await passe(t, 6);
    expect(site.envois, isEmpty);
    expect(qrCode(), findsOneWidget);
  });

  testWidgets('billet renforcé : petit écran, grands caractères', (t) async {
    telephone('CLE-B');
    final site = Site()
      ..renforce = true
      ..statut = 'paid'
      ..porteur = nomDe('CLE-A');
    ecran(t, taille: const Size(320, 568), lettres: 1.3);
    final s = Service(MockClient(site.repond));
    await t.pumpWidget(App(service: s));
    await passe(t);
    t
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => PageBillet(
              evenement: Evenement.lire(jsonDecode(jsonEncode(site.evenement))),
              commande: Commande.lire(jsonDecode(jsonEncode(site._vue()))),
              portefeuille: s.portefeuille,
            ),
          ),
        );
    await passe(t);
    await t.tap(find.text('Utiliser ce téléphone'));
    await passe(t);
    await t.enterText(find.byType(TextField), '123456');
    await t.ensureVisible(find.text('Mettre sur ce téléphone'));
    await t.pump();
    await t.tap(find.text('Mettre sur ce téléphone'));
    await passe(t, 6);
    expect(qrCode(), findsOneWidget);
  });

  testWidgets('billet reçu, billet envoyé : la liste dit qui', (t) async {
    telephone('CLE-A');
    final site = Site()
      ..renforce = true
      ..recuDe = 'j•••@essai.test';
    await avecBillets(t, site, [3]);
    expect(find.text('Reçu de j•••@essai.test'), findsOneWidget);
    await t.tap(find.text('Sortie 3'));
    await passe(t, 6);
    expect(find.text('Reçu de j•••@essai.test'), findsWidgets);
    await t.pumpWidget(const SizedBox());

    final parti = Site()..renforce = true;
    parti.envois[Site.refs[0]] = {'to': 'k•••@essai.test', 'canTakeBack': true};
    await avecBillets(t, parti, [3]);
    // La place gardée et la place envoyée sont chacune à un seul endroit.
    expect(find.text('1 place'), findsOneWidget);
    expect(find.textContaining('Envoyé à'), findsNothing);
    await t.tap(find.text('Envoyés'));
    await passe(t);
    expect(find.text('Envoyé à k•••@essai.test'), findsOneWidget);
    expect(find.textContaining('Reçu'), findsNothing);
    await t.pumpWidget(const SizedBox());

    // Sans e-mail connu, ou gardé avant cette indication.
    Commande lue(Map<String, Object?> j) => Commande.lire({
      ...jsonDecode(jsonEncode(Site()._vue())) as Map<String, dynamic>,
      ...j,
    });
    expect(lue({'receivedFrom': ''}).provenance, 'Reçu d’un ami');
    expect(lue({'received': true}).provenance, 'Reçu d’un ami');
    // Juste après un paiement : c'est l'argent qui est reçu, pas le billet.
    expect(lue({'received': true, 'receivedFrom': null}).provenance, isNull);
    expect(lue({'received': false}).provenance, isNull);
  });

  testWidgets('les sorties passées ont leur onglet', (t) async {
    await avecBillets(t, Site(), [-9, 30, 3, -2]);
    double y(String mot) => t.getTopLeft(find.text(mot)).dy;
    // La prochaine sortie est en grand, avant les autres.
    expect(find.text('Dans 3 jours'), findsOneWidget);
    expect(find.text('Voir mes billets'), findsOneWidget);
    expect(y('Sortie 3'), lessThan(y('Sortie 30')));
    expect(find.text('Sortie -2'), findsNothing);
    expect(find.text('Envoyés'), findsNothing);
    expect(find.textContaining('4 places prêtes'), findsOneWidget);
    await t.tap(find.text('Passés'));
    await passe(t);
    expect(find.text('Sortie 3'), findsNothing);
    expect(y('Sortie -2'), lessThan(y('Sortie -9')));
    // En revenant de l'agenda, on retrouve ses prochains billets.
    await t.tap(find.text('Agenda'));
    await passe(t);
    await t.tap(find.text('Mes billets').last);
    await passe(t);
    expect(find.text('Dans 3 jours'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    // Un seul billet : pas d'onglet.
    SharedPreferences.setMockInitialValues({});
    await avecBillets(t, Site(), [1]);
    expect(find.text('Demain'), findsOneWidget);
    expect(find.text('À venir'), findsNothing);
  });

  testWidgets('les onglets restent en haut, et on glisse de l’un à l’autre', (
    t,
  ) async {
    await avecBillets(t, Site(), [
      for (var i = 3; i < 13; i++) i,
      for (var i = 2; i < 12; i++) -i,
    ]);
    double y(String mot) => t.getTopLeft(find.text(mot)).dy;
    final avant = y('Passés');
    await t.drag(find.text('Sortie 4'), const Offset(0, -900));
    await passe(t);
    expect(find.text('Sortie 3'), findsNothing);
    final colle = y('Passés');
    expect(colle, lessThan(avant));
    expect(colle, inInclusiveRange(0, 40));
    await t.drag(find.byType(PageView), const Offset(0, -300));
    await passe(t);
    expect(y('Passés'), colle);

    // Vers la gauche : les sorties passées, depuis la première.
    await t.fling(find.byType(PageView), const Offset(-300, 0), 1200);
    await passe(t, 6);
    expect(find.text('Sortie -2'), findsOneWidget);
    expect(y('Sortie -2'), greaterThan(colle + 40));
    // Et retour vers la droite.
    await t.fling(find.byType(PageView), const Offset(300, 0), 1200);
    await passe(t, 6);
    expect(find.text('Sortie -2'), findsNothing);
    expect(y('À venir'), colle);
    expect(t.takeException(), isNull);
  });

  testWidgets('horaire changé par l’organisateur : le billet suit', (t) async {
    final site = Site();
    final s = await avecBillets(t, site, []);
    final vieux = {...site.evenement, 'title': 'Ancien titre'};
    await s.portefeuille.garder(
      Evenement.lire(jsonDecode(jsonEncode(vieux))),
      Commande.lire(jsonDecode(jsonEncode(site._vue()))),
    );
    await s.agenda();
    await passe(t);
    expect(s.portefeuille.billets.single.evenement.nom, 'Lagune Jazz');
  });

  test('le mode essai va jusqu’au billet sans rien envoyer au site', () async {
    final site = Site();
    final s = Service(ClientEssai(MockClient(site.repond)));
    var c = await s.reserver('lagune-jazz', ['Libre A/1', 'Libre B/2']);
    expect(c.total, 23000);
    final page = (await s.payer(c.jeton, 'wave', '0707070707'))!;
    expect(page.isScheme('data'), isTrue);
    expect((await s.confirmer(c.jeton, 'ESSAI-NON')).echec, isTrue);
    c = await s.confirmer(c.jeton, 'ESSAI-OUI');
    expect(c.payee, isTrue);
    expect(Qr.lire(c.sieges.first.qr!).taille, 25);
    expect(site.recues.every((r) => r.method == 'GET'), isTrue);
    final liens = RegExp(
      'href="([^"]+)"',
    ).allMatches(page.data!.contentAsString(encoding: utf8));
    expect(
      [for (final l in liens) referenceDeRetour(Uri.parse(l[1]!), c.jeton)],
      ['ESSAI-OUI', 'ESSAI-NON'],
    );
  });

  test('messages : ce téléphone est donné au site une seule fois', () async {
    final site = Site()..statut = 'paid';
    final push = FauxPush()..donnee = null;
    final s = Service(MockClient(site.repond), FausseCloche(), push);
    final e = Evenement.lire(jsonDecode(jsonEncode(site.evenement)));
    final c = Commande.lire(jsonDecode(jsonEncode(site._vue())));
    List<Map> donnees() => [
      for (final r in site.recues)
        if (r.url.path.endsWith('/orders/JETON/push'))
          jsonDecode(r.body) as Map,
    ];
    final p = s.portefeuille;
    // Apple n'a pas encore donné d'adresse : rien ne part, rien ne casse.
    await p.garder(e, c);
    await p.prevenir();
    expect(donnees(), isEmpty);
    push.donnee = 'ADRESSE-1';
    // Le site ne répond pas : ce sera pour la prochaine fois.
    site.coupe = true;
    await p.prevenir();
    site.coupe = false;
    site.recues.clear();
    await p.prevenir();
    await p.prevenir();
    expect(donnees(), hasLength(1));
    expect(donnees().single['token'], 'ADRESSE-1');
    // Nouvelle adresse : le site doit la connaître.
    push.donnee = 'ADRESSE-2';
    push.change!();
    await p.prevenir();
    expect(donnees(), hasLength(2));
    expect(donnees().last['token'], 'ADRESSE-2');
  });

  test('messages : ce qu’un message touché ouvre', () {
    expect(cible({'canal': 'billets', 'billet': 'abc'}), 'billet:abc');
    expect(cible({'canal': 'nouveautes', 'sortie': 'jazz'}), 'jazz');
    expect(cible({'canal': 'nouveautes'}), isNull);
    expect(cible({'billet': '', 'sortie': ''}), isNull);
    final c = Cloche();
    c.aller('billet:abc');
    expect((c.billet.value, c.touche.value), ('abc', null));
  });

  test(
    'nouveautés : éteintes au départ, puis dites au site une fois',
    () async {
      final site = Site();
      final push = FauxPush();
      final client = MockClient(site.repond);
      final s = Service(client, FausseCloche(), push);
      List<(String, Object?)> dites() => [
        for (final r in site.recues)
          if (r.url.path.contains('/news'))
            (r.url.path.split('/api/').last, jsonDecode(r.body)['token']),
      ];
      final n = s.nouveautes;
      await n.synchroniser();
      expect(n.active, isFalse);
      expect(dites(), isEmpty);
      // Sans réseau : le choix est gardé, le site l'apprendra plus tard.
      site.coupe = true;
      expect(await n.basculer(), isTrue);
      await n.synchroniser();
      site.coupe = false;
      site.recues.clear();
      await n.synchroniser();
      await n.synchroniser();
      expect(dites(), [('news', 'ADRESSE-1')]);
      // Nouvelle adresse.
      push.donnee = 'ADRESSE-2';
      push.change!();
      await n.synchroniser();
      expect(dites().last, ('news', 'ADRESSE-2'));
      // L'app rouverte se souvient du choix, et l'arrêt attend aussi le réseau.
      final autre = Service(client, FausseCloche(), push).nouveautes;
      await autre.synchroniser();
      expect(autre.active, isTrue);
      expect(dites(), hasLength(2));
      site.coupe = true;
      await autre.basculer();
      await autre.synchroniser();
      expect(autre.active, isFalse);
      site.coupe = false;
      site.recues.clear();
      await autre.synchroniser();
      await autre.synchroniser();
      expect(dites(), [('news/off', 'ADRESSE-2')]);
    },
  );

  testWidgets(
    'nouveautés : le réglage est derrière le bouton de « Mes billets »',
    (t) async {
      ecran(t);
      for (final accord in [false, true]) {
        SharedPreferences.setMockInitialValues({});
        final s = Service(
          MockClient(Site().repond),
          FausseCloche(accord: accord),
          FauxPush(),
        );
        await t.pumpWidget(App(key: UniqueKey(), service: s));
        await passe(t);
        await t.tap(find.text('Mes billets').last);
        await passe(t);
        expect(s.nouveautes.active, isFalse);
        // Rien n'encombre la page : tout est derrière le bouton.
        expect(find.text('Recevoir les nouveautés'), findsNothing);
        await t.tap(find.bySemanticsLabel('Réglages'));
        await passe(t);
        expect(find.text('Données personnelles'), findsOneWidget);
        await t.tap(find.text('Recevoir les nouveautés'));
        await passe(t);
        expect(s.nouveautes.active, accord);
        expect(
          find.textContaining('réglages du téléphone'),
          accord ? findsNothing : findsOneWidget,
        );
        await t.pump(const Duration(seconds: 4));
      }
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('messages : toucher un message ouvre son billet', (t) async {
    ecran(t);
    final site = Site()..statut = 'paid';
    final cloche = FausseCloche();
    final s = Service(MockClient(site.repond), cloche, FauxPush());
    await s.portefeuille.garder(
      Evenement.lire(jsonDecode(jsonEncode(site.evenement))),
      Commande.lire(jsonDecode(jsonEncode(site._vue()))),
    );
    await t.pumpWidget(App(service: s));
    await passe(t);
    cloche.billet.value = repere('AUTRE');
    await passe(t);
    expect(find.byType(PageBillet), findsNothing);
    cloche.billet.value = repere('JETON');
    await passe(t);
    expect(find.byType(PageBillet), findsOneWidget);
    expect(cloche.billet.value, isNull);
    // Un billet simplement rouvert ne redemande rien.
    await t.pump(const Duration(seconds: 5));
    expect(cloche.demandes, 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('messages : la permission est demandée quand le billet sort', (
    t,
  ) async {
    ecran(t);
    final site = Site()..statut = 'paid';
    final cloche = FausseCloche();
    final s = Service(MockClient(site.repond), cloche, FauxPush());
    await t.pumpWidget(
      MaterialApp(
        home: PageBillet(
          evenement: Evenement.lire(jsonDecode(jsonEncode(site.evenement))),
          commande: Commande.lire(jsonDecode(jsonEncode(site._vue()))),
          portefeuille: s.portefeuille,
          imprime: true,
        ),
      ),
    );
    await t.pump(const Duration(seconds: 2));
    expect(cloche.demandes, 0);
    await t.pump(const Duration(seconds: 3));
    expect(cloche.demandes, 1);
    await t.pumpWidget(const SizedBox());
  });

  test('retour du prestataire et apps de paiement', () {
    Uri u(String s) => Uri.parse(s);
    expect(
      referenceDeRetour(u('$site/retour-app/J/8TREF?reference=R1'), 'J'),
      'R1',
    );
    expect(
      referenceDeRetour(u('$site/commande/J/8TREF?reference=R1&x=2'), 'J'),
      'R1',
    );
    expect(referenceDeRetour(u('$site/commande/J/8TREF'), 'J'), '');
    expect(
      referenceDeRetour(u('$site/commande/AUTRE/R?reference=1'), 'J'),
      null,
    );
    expect(
      referenceDeRetour(u('https://faux.com/commande/J/R?reference=1'), 'J'),
      null,
    );
    expect(adresseApp(u('https://pay.wave.com/c/1')), null);
    expect(adresseApp(u('wave://capture/x')), u('wave://capture/x'));
    expect(
      adresseApp(u('intent://capture/x#Intent;scheme=wave;package=com.w;end')),
      u('wave://capture/x'),
    );
  });

  test('le détail de la commande : quantité, catégorie, places', () {
    Map<String, Object> s(String id, String c, int p) => {
      'id': id,
      'category': c,
      'priceXof': p,
    };
    final l = Commande.lire({
      ...Site()._vue(),
      'seats': [
        s('I5-10', 'Cat. 1', 12000),
        s('I5-9', 'Cat. 1', 12000),
        s('J2-3', 'Cat. 1', 12000),
        s('Fosse/8', 'Or', 25000),
        s('Libre A/2', 'Libre', 0),
        s('Libre A/3', 'Libre', 0),
      ],
    }).lots;
    expect(
      [for (final x in l) (x.nombre, x.categorie, x.total)],
      [(1, 'Or', 25000), (3, 'Cat. 1', 36000), (2, 'Libre', 0)],
    );
    expect(l[0].ou, 'Fosse, debout');
    expect(l[1].ou, 'Bloc I, rang 5, sièges 9 et 10\nBloc J, rang 2, siège 3');
    expect(l[2].ou, 'Placement libre');
  });

  test('le nom de l’opérateur se masque sur demande', () {
    Moyen m([Map<String, dynamic> plus = const {}]) => Moyen.lire({
      'code': 'wave',
      'name': 'Wave',
      'provider': 'X',
      'test': false,
      ...plus,
    });
    expect(m().libelle, isTrue);
    expect(m({'showLabel': false}).libelle, isFalse);
  });

  testWidgets('moyens de paiement : logo et nom, ou logos seuls', (t) async {
    final site = Site()
      ..moyens = ['orange', 'wave', 'mtn', 'moov', 'card']
      ..logo = 'a1.webp';
    await paiementSeul(t, site, (_) async => null);
    await passe(t);
    // Un nom changé par le super admin s'affiche tel quel, et la liste reste courte.
    expect(find.text('Wave CI'), findsWidgets);
    expect(
      t.getRect(find.text('Carte bancaire')).bottom -
          t.getRect(find.text('Wave CI').first).top,
      lessThan(200),
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is NetworkImage &&
            (w.image as NetworkImage).url.endsWith(
              '/api/payments/logos/a1.webp',
            ),
      ),
      findsOneWidget,
    );
    await t.pumpWidget(const SizedBox());

    await paiementSeul(t, site..noms = false, (_) async => null);
    await passe(t);
    expect(find.text('Carte bancaire'), findsNothing);
    // Le nom reste lu à voix haute, et le logo se touche.
    final wave = find.bySemanticsLabel('Wave CI');
    expect(wave, findsOneWidget);
    await t.tap(wave);
    await passe(t);
    expect(t.widgetList(find.text('Wave CI')), isNotEmpty);
    expect(t.takeException(), isNull);
  });

  test('les noms de places du billet', () {
    (String, String) ou(String id) =>
        Siege.lire({'id': id, 'category': 'Or'}).ou;
    expect(ou('AB12-7'), ('Bloc AB', 'rang 12 · siège 7'));
    expect(ou('Fosse/12'), ('Fosse', 'Debout'));
    expect(ou('Libre A/3'), ('Catégorie', 'Placement libre'));
  });

  test('la porte à prendre suit ce que dit le site', () {
    final c = Commande.lire({
      ...Site()._vue(),
      'seats': [
        {'id': 'A1-1', 'category': 'Or', 'entrance': 'Entrée Nord'},
      ],
    });
    expect(c.sieges.first.porte, 'Entrée Nord');
    Commande apres(Map<String, Object?> t) => c.avecEtat({
      'tickets': [t],
    });
    expect(apres({}).sieges.first.porte, 'Entrée Nord');
    expect(apres({'entrance': 'Entrée Sud'}).sieges.first.porte, 'Entrée Sud');
    expect(apres({'entrance': null}).sieges.first.porte, isNull);
  });
}
