import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_tickets/agenda.dart';
import 'package:mobile_tickets/billet.dart';
import 'package:mobile_tickets/cle.dart';
import 'package:mobile_tickets/commande.dart';
import 'package:mobile_tickets/evenement.dart';
import 'package:mobile_tickets/fiche.dart';
import 'package:mobile_tickets/main.dart';
import 'package:mobile_tickets/paiement.dart';
import 'package:mobile_tickets/places.dart';
import 'package:mobile_tickets/service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agenda_test.dart' show sortie;
import 'paiement_test.dart' show FausseCloche, nomDe;

/// Le site, côté revente : une commande payée de deux places, et une place à prendre.
class Site {
  final recues = <http.Request>[];
  bool renforce = true, ouverte = true, complet = false;
  int offres = 1;
  String etat = 'possible';
  String? motif, refus, rendu;
  int places = 2;
  bool toutes = false;
  static final refs = [for (var i = 1; i < 7; i++) '00112233445566a$i'];
  static const cle = 'CLE-A';

  late final evenement = sortie(
    'Lagune Jazz',
    20,
    libre: true,
    prix: [10000],
    plus: {if (complet) 'stock': 'none'},
  );
  DateTime get _fin => DateTime.parse(
    evenement['startsAt']! as String,
  ).subtract(const Duration(hours: 3));

  Map<String, Object?>? _revente(int i) => !ouverte || (i > 0 && !toutes)
      ? null
      : {
          'ref': refs[i],
          'state': etat,
          'priceXof': 10000,
          'feeXof': 200,
          'backXof': 9800,
          'totalXof': 11000,
          'closesAt': _fin.toIso8601String(),
          'at': etat == 'possible' ? null : '2026-12-30T10:20:00Z',
          'reason': motif,
          'refundedAt': rendu,
          'manual': true,
        };
  Map<String, Object?> ecran() => {
    'secured': renforce,
    'now': DateTime.now().toUtc().toIso8601String(),
    'device': renforce ? nomDe(cle) : null,
    'tickets': [
      for (var i = 0; i < places; i++)
        {
          'usedAt': null,
          'ref': refs[i],
          'sent': etat == 'sold' && i == 0
              ? {'to': '', 'canTakeBack': false}
              : null,
          'resale': ?_revente(i),
        },
    ],
  };
  Map<String, Object?> commande() => {
    'token': 'VENDEUR',
    'event': 'lagune-jazz',
    'status': 'paid',
    'expiresIn': 0,
    'feeXof': 0,
    'totalXof': 20000,
    'secured': renforce,
    'device': renforce ? nomDe(cle) : null,
    'seats': [
      for (var i = 0; i < places; i++)
        {
          'id': 'Libre A/${i + 1}',
          'category': 'Carré or',
          'priceXof': 10000,
          if (renforce)
            'ref': refs[i]
          else ...{
            'code': '8TABCDEFGHJKLMNPQRSTUVWX$i',
            'qr': 'M0 0h1v1h-1ZM24 0h1v1h-1ZM0 24h1v1h-1Z',
          },
          'resale': ?_revente(i),
        },
    ],
  };
  Map<String, Object?> achat(int expire) => {
    'token': 'ACHETEUR',
    'event': 'lagune-jazz',
    'status': 'pending',
    'expiresIn': expire,
    'resale': true,
    'feeXof': 1000,
    'totalXof': 11000,
    'emailRequired': true,
    'seats': [
      {'id': 'C1-2', 'category': 'Carré or', 'priceXof': 10000},
    ],
  };

  Future<http.Response> repond(http.Request r) async {
    recues.add(r);
    http.Response dit(Object? j, [int code = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(j)), code);
    final p = r.url.path;
    if (p.endsWith('/api/events')) return dit([evenement]);
    if (p.endsWith('/seats')) {
      return dit({
        'taken': <String>[],
        'left': {'Libre A': complet ? 0 : 300},
      });
    }
    if (p.endsWith('/options')) {
      return dit({
        'feeXof': 0,
        'methods': [
          {'code': 'orange', 'name': 'Orange Money', 'provider': 'FineoPay'},
        ],
      });
    }
    if (p.endsWith('/resales')) {
      return dit([
        for (var i = 0; i < offres; i++)
          {
            if (p.endsWith('/api/resales')) 'event': 'lagune-jazz',
            'id': 'REVENTE$i',
            'seat': 'C1-${i + 2}',
            'place': 'Bloc C, rang 1, siège ${i + 2}',
            'category': 'Carré or',
            'entrance': null,
            'priceXof': 10000 + 1000 * i,
            'feeXof': 1000,
            'totalXof': 11000 + 1000 * i,
          },
      ]);
    }
    if (refus != null && r.method == 'POST') {
      return dit({'message': refus}, 409);
    }
    if (p.endsWith('/order')) return dit(achat(600), 201);
    if (p.endsWith('/resale')) {
      etat = 'requested';
      return dit(commande());
    }
    if (p.endsWith('/withdraw')) {
      etat = 'possible';
      return dit(commande());
    }
    if (p.endsWith('/tickets/screen')) return dit(ecran());
    if (p.endsWith('/orders/VENDEUR')) return dit(commande());
    return dit({'ok': true});
  }

  Iterable<http.Request> vers(String fin) =>
      recues.where((r) => r.url.path.endsWith(fin));
}

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  final signes = <String>[];
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    signes.clear();
    Cle.oublier();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('8tickets/cle'), (
          a,
        ) async {
          if (a.method == 'publique') return Site.cle;
          signes.add(a.arguments as String);
          return Uint8List(64);
        });
  });

  Future<void> passe(WidgetTester t, [int fois = 5]) async {
    for (var i = 0; i < fois; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> photo(WidgetTester t, String nom) async {}

  Future<Service> lancer(
    WidgetTester t,
    Site site, {
    Size taille = const Size(390, 844),
    double lettres = 1,
    bool billets = true,
  }) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = lettres;
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final s = Service(MockClient(site.repond), FausseCloche());
    if (billets) {
      await s.portefeuille.garder(
        Evenement.lire(jsonDecode(jsonEncode(site.evenement))),
        Commande.lire(jsonDecode(jsonEncode(site.commande()))),
      );
      s.portefeuille.onglet.value = 1;
    }
    await t.pumpWidget(App(service: s));
    await passe(t);
    return s;
  }

  Future<void> toucher(WidgetTester t, String mot) async {
    final f = find.text(mot).last;
    await Scrollable.ensureVisible(t.element(f), alignment: .4);
    await passe(t, 1);
    await t.tap(f);
    await passe(t);
  }

  testWidgets('revendre depuis « Mes billets », suivre, puis retirer', (
    t,
  ) async {
    final site = Site();
    await lancer(t, site);
    await photo(t, 'a1');
    expect(find.text('Un empêchement ?'), findsOneWidget);
    await toucher(t, 'Revendre');
    // Ce qu'il récupère est dit avant, et rien n'est encore parti.
    expect(find.text('9\u00a0800\u00a0F'), findsOneWidget);
    expect(find.textContaining('11\u00a0000\u00a0F'), findsOneWidget);
    expect(site.vers('/resale'), isEmpty);
    await photo(t, 'a2');
    await toucher(t, 'Demander la revente');
    // Le téléphone qui porte le billet signe la demande.
    final corps = jsonDecode(site.vers('/resale').single.body) as Map;
    expect(corps['ref'], Site.refs[0]);
    expect(signes, contains('8tickets/revente/${Site.refs[0]}/${corps['at']}'));
    expect(find.text('Demande envoyée'), findsOneWidget);
    expect(find.text('Un empêchement ?'), findsNothing);
    // Le billet reste prêt.
    expect(find.text('2 places prêtes, même sans connexion'), findsOneWidget);
    await photo(t, 'a3');
    // La vente a son onglet ; on touche le billet pour la suivre ou l'arrêter.
    await toucher(t, 'En revente');
    expect(find.text('pour vous'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await toucher(t, 'Demande envoyée');
    expect(find.text('Revente demandée'), findsOneWidget);
    await toucher(t, 'Retirer de la vente');
    expect(find.text('En revente'), findsNothing);
    expect(site.vers('/withdraw'), hasLength(1));
    expect(find.text('Un empêchement ?'), findsOneWidget);
  });

  testWidgets('demande refusée : le motif, puis un refus du site', (t) async {
    final site = Site()..motif = 'Trop de demandes.';
    await lancer(t, site);
    await toucher(t, 'Revendre');
    expect(find.textContaining('Trop de demandes.'), findsOneWidget);
    site.refus = 'La revente n’est pas ouverte pour cet événement.';
    await toucher(t, 'Demander la revente');
    expect(find.text(site.refus!), findsOneWidget);
    await toucher(t, 'Garder mon billet');
    expect(find.text('Un empêchement ?'), findsOneWidget);
  });

  testWidgets('revente fermée : rien ne se voit', (t) async {
    final site = Site()
      ..ouverte = false
      ..offres = 0;
    await lancer(t, site);
    expect(find.text('Un empêchement ?'), findsNothing);
    await toucher(t, 'Voir mes billets');
    expect(find.byType(PageBillet), findsOneWidget);
    expect(find.text('Revendre'), findsNothing);
    expect(find.text('Envoyer ce billet à un ami'), findsOneWidget);
  });

  testWidgets('billet acheté : l’ancien s’arrête, l’argent se suit', (t) async {
    final site = Site()..etat = 'listed';
    final s = await lancer(t, site);
    expect(find.text('1 sur 2 en vente'), findsOneWidget);
    await toucher(t, 'Voir mes billets');
    expect(find.textContaining('En vente : vous récupérez'), findsOneWidget);
    await photo(t, 'a4');
    site.etat = 'sold';
    await t.pump(const Duration(seconds: 7));
    await passe(t);
    expect(find.text('Billet revendu'), findsOneWidget);
    expect(find.textContaining('Nous vous remboursons'), findsOneWidget);
    expect(find.text('Revendre'), findsNothing);
    await photo(t, 'a5');
    await t.tap(find.bySemanticsLabel('Fermer le billet'));
    await passe(t);
    // La place qui reste est à venir, l'autre se suit jusqu'à l'argent.
    expect(find.text('1 place prête, même sans connexion'), findsOneWidget);
    expect(find.text('Revendus'), findsNothing);
    await toucher(t, 'En revente');
    expect(find.text('Vendu'), findsOneWidget);
    expect(find.text('à rembourser'), findsOneWidget);
    await photo(t, 'a6');
    // L'argent est parti : la liste le sait sans rouvrir le billet.
    site.rendu = '2027-01-02T10:00:00Z';
    await s.portefeuille.reprendre();
    await passe(t);
    expect(find.text('En revente'), findsNothing);
    await toucher(t, 'Revendus');
    expect(find.text('Billet revendu'), findsOneWidget);
    expect(find.text('remboursé'), findsOneWidget);
    expect(s.portefeuille.billets.single.commande.reventeSuivie, isFalse);
  });

  testWidgets('billet standard : revendre sans signature', (t) async {
    final site = Site()..renforce = false;
    await lancer(t, site);
    expect(find.text('Envoyer'), findsNothing);
    await toucher(t, 'Voir mes billets');
    await toucher(t, 'Revendre');
    await toucher(t, 'Demander la revente');
    expect(jsonDecode(site.vers('/resale').single.body), {'ref': Site.refs[0]});
    expect(signes.where((s) => s.contains('revente')), isEmpty);
    expect(find.textContaining('Revente demandée'), findsOneWidget);
  });

  testWidgets('acheter une place en revente quand c’est complet', (t) async {
    final site = Site()
      ..complet = true
      ..offres = 5;
    final s = await lancer(t, site, billets: false);
    final e = Evenement.lire(jsonDecode(jsonEncode(site.evenement)));
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => PageFiche(e, service: s)));
    await passe(t);
    expect(find.text('5 billets en revente'), findsOneWidget);
    expect(find.text('Prendre cette place'), findsNWidgets(3));
    await Scrollable.ensureVisible(
      t.element(find.text('5 billets en revente')),
      alignment: .3,
    );
    await passe(t);
    await photo(t, 'b1');
    await toucher(t, 'Voir les 5 billets');
    expect(find.text('Prendre cette place'), findsNWidgets(5));
    site.refus = 'Ce billet vient d’être pris.';
    await toucher(t, 'Prendre cette place');
    expect(find.text('Ce billet vient d’être pris.'), findsOneWidget);
    site.refus = null;
    await toucher(t, 'Prendre cette place');
    expect(find.byType(PagePaiement), findsOneWidget);
    expect(find.text('Frais de revente'), findsOneWidget);
    expect(find.text('Frais de commande'), findsNothing);
    expect(find.text('Bloc C, rang 1, siège 2'), findsOneWidget);
    await photo(t, 'b2');
    // Revenu en arrière : la place l'attend, et une autre la remplacerait.
    nav.pop();
    await passe(t);
    expect(find.text('Cette place est gardée pour vous.'), findsOneWidget);
    await toucher(t, 'Prendre cette place');
    expect(jsonDecode(site.vers('/order').last.body), {'replaces': 'ACHETEUR'});
    nav.pop();
    await passe(t);
    // Depuis la salle, une ligne ouvre la même liste.
    nav.push(
      MaterialPageRoute<void>(builder: (_) => PagePlaces(e, service: s)),
    );
    await passe(t);
    expect(find.textContaining('5 billets en revente, dès'), findsOneWidget);
    await photo(t, 'b3');
  });

  testWidgets('l’agenda : pastille, recherche, tri, puis achat', (t) async {
    final site = Site()
      ..complet = true
      ..offres = 3;
    await lancer(t, site, billets: false);
    expect(find.textContaining('3 billets en revente\ndès'), findsOneWidget);
    await toucher(t, 'En revente');
    // Le calendrier laisse la place à la liste.
    expect(find.byType(Ruban), findsNothing);
    expect(find.text('Prendre cette place'), findsNWidgets(3));
    double haut(String s) => t.getTopLeft(find.text(s)).dy;
    const bas = '11\u00a0000\u00a0F', cher = '13\u00a0000\u00a0F';
    expect(haut(bas), lessThan(haut(cher)));
    await toucher(t, 'Moins cher d’abord');
    await toucher(t, 'Plus cher d’abord');
    expect(haut(bas), greaterThan(haut(cher)));
    Future<void> cherche(String m, int n) async {
      await t.enterText(find.byType(TextField), m);
      await passe(t);
      expect(find.text('Prendre cette place'), findsNWidgets(n));
    }

    await cherche('jazz bloc c', 3);
    await cherche('bloc b', 0);
    expect(find.text('Aucun billet trouvé'), findsOneWidget);
    await cherche('siege 3', 1);
    await cherche('', 3);
    // Le dernier billet part sous nos yeux : on le dit, sans changer de page.
    site.refus = 'Ce billet vient d’être pris.';
    site.offres = 0;
    await toucher(t, 'Prendre cette place');
    expect(find.text('Ce billet vient d’être pris.'), findsOneWidget);
    expect(find.text('Plus aucun billet en revente'), findsOneWidget);
    site
      ..refus = null
      ..offres = 1;
    await t.pump(const Duration(seconds: 21));
    await passe(t);
    await toucher(t, 'Prendre cette place');
    expect(find.byType(PagePaiement), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await passe(t);
    expect(find.text('Cette place est gardée pour vous.'), findsOneWidget);
    site.offres = 0;
    await toucher(t, 'Tout');
    expect(find.byType(Ruban), findsOneWidget);
  });

  testWidgets('six billets en vente : la recherche apparaît', (t) async {
    final site = Site()
      ..offres = 0
      ..etat = 'buying'
      ..places = 6
      ..toutes = true;
    await lancer(t, site);
    expect(find.text('Un acheteur paie'), findsOneWidget);
    await toucher(t, 'En revente');
    expect(find.text('pour vous', skipOffstage: false), findsWidgets);
    await t.enterText(find.byType(TextField), 'opera');
    await passe(t);
    expect(find.text('Aucun billet trouvé'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'lagune');
    await passe(t);
    expect(find.text('pour vous'), findsWidgets);
  });

  for (final (nom, taille, lettres) in const [
    ('petit écran', Size(320, 568), 1.0),
    ('grands caractères', Size(390, 844), 1.6),
  ]) {
    testWidgets('$nom : rien ne déborde', (t) async {
      final site = Site()..motif = 'Un motif assez long pour deux lignes.';
      final s = await lancer(t, site, taille: taille, lettres: lettres);
      await toucher(t, 'Revendre');
      await toucher(t, 'Demander la revente');
      await toucher(t, 'En revente');
      expect(find.text('Demande envoyée'), findsOneWidget);
      final e = Evenement.lire(jsonDecode(jsonEncode(site.evenement)));
      final nav = t.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(
        MaterialPageRoute<void>(builder: (_) => PageFiche(e, service: s)),
      );
      await passe(t);
      await toucher(t, 'Prendre cette place');
      expect(find.byType(PagePaiement), findsOneWidget);
    });
  }
}
