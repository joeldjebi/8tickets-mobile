import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_tickets/assurance.dart';
import 'package:mobile_tickets/billet.dart';
import 'package:mobile_tickets/cle.dart';
import 'package:mobile_tickets/commande.dart';
import 'package:mobile_tickets/evenement.dart';
import 'package:mobile_tickets/main.dart';
import 'package:mobile_tickets/paiement.dart';
import 'package:mobile_tickets/service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agenda_test.dart' show sortie;
import 'paiement_test.dart' show FausseCloche, nomDe;

/// Le site, côté assurance.
class Site {
  Site({this.places = 1});
  final int places;
  final recues = <http.Request>[];
  bool renforce = true, choisie = false;

  /// État de chaque place : vide, elle n'est pas assurée.
  late final etats = List<String?>.filled(places, 'insured');
  String? motif, refus, rendu;
  static const cle = 'CLE-A';
  static String ref(int i) => '00112233445566a$i';
  static const cas = [
    {
      'code': 'maladie',
      'label': 'Maladie ou blessure',
      'proof': 'Certificat médical',
    },
    {'code': 'accident', 'label': 'Accident', 'proof': 'Constat ou certificat'},
    {'code': 'cas-ab12', 'label': 'Convocation officielle', 'proof': 'Lettre'},
  ];

  late final evenement = sortie('Lagune Jazz', 20, libre: true, prix: [10000]);
  String get _fin => DateTime.parse(
    evenement['startsAt']! as String,
  ).subtract(const Duration(hours: 24)).toIso8601String();

  Map<String, Object?>? _assurance(int i) => etats[i] == null
      ? null
      : {
          'state': etats[i],
          'ref': ref(i),
          'insurer': 'Assurance partenaire',
          'amountXof': 10000,
          'premiumXof': 800,
          'cases': cas,
          'lastAt': _fin,
          'canAsk': etats[i] == 'insured',
          'at': etats[i] == 'insured' ? null : '2026-12-30T10:20:00Z',
          'dueAt': etats[i] == 'sent' ? '2027-01-01T10:20:00Z' : null,
          'reason': motif,
          'refundedAt': etats[i] == 'accepted' ? rendu : null,
        };
  Map<String, Object?>? _revente(int i) => etats[i] == 'insured'
      ? {
          'ref': ref(i),
          'state': 'possible',
          'priceXof': 10000,
          'feeXof': 200,
          'backXof': 9800,
          'totalXof': 11000,
          'closesAt': _fin,
        }
      : null;
  Object? _parti(int i) =>
      etats[i] == 'accepted' ? {'to': '', 'canTakeBack': false} : null;

  Map<String, Object?> ecran() => {
    'secured': renforce,
    'now': DateTime.now().toUtc().toIso8601String(),
    'device': renforce ? nomDe(cle) : null,
    'tickets': [
      for (var i = 0; i < places; i++)
        {
          'usedAt': null,
          'ref': ref(i),
          'sent': _parti(i),
          'resale': ?_revente(i),
          'insurance': ?_assurance(i),
        },
    ],
  };
  Map<String, Object?> commande() => {
    'token': 'CLIENT',
    'event': 'lagune-jazz',
    'status': 'paid',
    'expiresIn': 0,
    'feeXof': 0,
    'totalXof': 10800 * places,
    'secured': renforce,
    'device': renforce ? nomDe(cle) : null,
    'seats': [
      for (var i = 0; i < places; i++)
        {
          'id': 'Libre A/${i + 1}',
          'category': 'Carré or',
          'priceXof': 10000,
          'sent': _parti(i),
          if (renforce)
            'ref': ref(i)
          else ...{
            'code': '8TABCDEFGHJKLMNPQRSTUVWX$i',
            'qr': 'M0 0h1v1h-1ZM24 0h1v1h-1ZM0 24h1v1h-1Z',
          },
          'resale': ?_revente(i),
          'insurance': ?_assurance(i),
        },
    ],
  };
  Map<String, Object?> achat() => {
    'token': 'ACHAT',
    'event': 'lagune-jazz',
    'status': 'pending',
    'expiresIn': 600,
    'feeXof': 0,
    'totalXof': choisie ? 10800 : 10000,
    'emailRequired': choisie,
    'insurance': {
      'on': choisie,
      'insurer': 'Assurance partenaire',
      'premiumXof': 800,
      'coverXof': 10000,
      'seats': 1,
      'cases': cas,
      'lastAt': _fin,
    },
    'seats': [
      {'id': 'C1-12', 'category': 'Carré or', 'priceXof': 10000},
    ],
  };

  Future<http.Response> repond(http.Request r) async {
    recues.add(r);
    http.Response dit(Object? j, [int code = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(j)), code);
    final p = r.url.path;
    if (p.endsWith('/api/events')) return dit([evenement]);
    if (p.endsWith('/options')) {
      return dit({
        'feeXof': 0,
        'methods': [
          {'code': 'orange', 'name': 'Orange Money', 'provider': 'FineoPay'},
        ],
      });
    }
    if (refus != null && r.method == 'POST') {
      return dit({'message': refus}, 409);
    }
    if (p.endsWith('/insurance')) {
      choisie = (jsonDecode(r.body) as Map)['on'] == true;
      return dit(achat());
    }
    if (p.endsWith('/claims')) {
      final i = RegExp('00112233445566a([0-9])').firstMatch(_texte(r))![1]!;
      etats[int.parse(i)] = 'sent';
      return dit(commande());
    }
    if (p.endsWith('/claims/cancel')) {
      etats[etats.indexOf('sent')] = 'insured';
      return dit(commande());
    }
    if (p.endsWith('/tickets/screen')) return dit(ecran());
    if (p.endsWith('/orders/CLIENT')) return dit(commande());
    if (p.endsWith('/orders/ACHAT')) return dit(achat());
    return dit({'ok': true});
  }

  static String _texte(http.Request r) => latin1.decode(r.bodyBytes);
  Iterable<http.Request> vers(String fin) =>
      recues.where((r) => r.url.path.endsWith(fin));

  /// Un champ de la demande envoyée avec le fichier.
  String? champ(String nom) => RegExp(
    'name="$nom"[^\r]*\r\n(?:[^\r]+\r\n)*\r\n([^\r]*)\r\n',
  ).firstMatch(utf8.decode(vers('/claims').last.bodyBytes))?[1];
}

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  final signes = <String>[], sources = <SourcePiece>[];
  Piece? piece;
  final vraie = prendrePiece;
  tearDownAll(() => prendrePiece = vraie);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    signes.clear();
    sources.clear();
    piece = Piece('certificat.jpg', Uint8List.fromList(utf8.encode('IMAGE')));
    prendrePiece = (d) async {
      sources.add(d);
      return piece;
    };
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
  }) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = lettres;
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final s = Service(MockClient(site.repond), FausseCloche());
    await s.portefeuille.garder(
      Evenement.lire(jsonDecode(jsonEncode(site.evenement))),
      Commande.lire(jsonDecode(jsonEncode(site.commande()))),
    );
    s.portefeuille.onglet.value = 1;
    await t.pumpWidget(App(service: s));
    await passe(t);
    return s;
  }

  Future<void> toucher(WidgetTester t, String mot) async {
    final f = find.text(mot).last;
    await t.ensureVisible(f);
    await passe(t, 1);
    await t.tap(f);
    await passe(t);
  }

  /// Descend dans la page de demande, où tout n'est pas encore dessiné.
  Future<void> descendre(WidgetTester t, String mot) async {
    await t.scrollUntilVisible(
      find.text(mot),
      200,
      scrollable: find
          .descendant(
            of: find.byType(PageDemande),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await toucher(t, mot);
  }

  Future<void> remplir(WidgetTester t) async {
    await toucher(t, 'Je suis malade ou blessé');
    await toucher(t, 'Ajouter');
    await toucher(t, 'Prendre une photo');
    await t.enterText(find.byType(TextField).first, 'Awa Koné');
    await passe(t, 1);
  }

  testWidgets('au paiement : éteinte au départ, puis le total suit', (t) async {
    final site = Site();
    final s = await lancer(t, site);
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => PagePaiement(
          Evenement.lire(jsonDecode(jsonEncode(site.evenement))),
          commande: Commande.lire(jsonDecode(jsonEncode(site.achat()))),
          places: const ['C1·12'],
          service: s,
        ),
      ),
    );
    await passe(t);
    CupertinoSwitch bouton() => t.widget(find.byType(CupertinoSwitch).last);
    await t.ensureVisible(find.text('Assurer mon billet'));
    await passe(t, 1);
    expect(bouton().value, isFalse);
    expect(site.vers('/insurance'), isEmpty);
    expect(find.text('Assurance'), findsNothing);
    expect(
      find.text(
        'Maladie ou blessure, accident, convocation officielle, avec un justificatif. Proposé par Assurance partenaire.',
      ),
      findsOneWidget,
    );
    await photo(t, 'a1');
    await toucher(t, 'Voir ce qui est couvert');
    expect(find.text('Certificat médical'), findsOneWidget);
    expect(
      find.text('Les 800\u00a0F d’assurance ne sont pas rendus.'),
      findsOneWidget,
    );
    await photo(t, 'a2');
    await toucher(t, 'J’ai compris');
    await toucher(t, 'Assurer mon billet');
    expect(jsonDecode(site.vers('/insurance').single.body), {'on': true});
    expect(bouton().value, isTrue);
    expect(find.text('Assurance'), findsOneWidget);
    expect(find.text('10\u00a0800\u00a0F'), findsWidgets);
    // Assuré, il faut une adresse.
    expect(find.text('Votre e-mail'), findsOneWidget);
    await photo(t, 'a3');
    site.refus = 'Un paiement est déjà lancé : le prix ne peut plus changer.';
    await toucher(t, 'Assurer mon billet');
    expect(find.text(site.refus!), findsOneWidget);
    expect(bouton().value, isTrue);
    site.refus = null;
    await toucher(t, 'Assurer mon billet');
    expect(bouton().value, isFalse);
    expect(find.text('Assurance'), findsNothing);
  });

  testWidgets('demander, suivre, annuler', (t) async {
    final site = Site();
    await lancer(t, site);
    expect(find.text('Assuré'), findsOneWidget);
    expect(find.text('Dans 20 jours'), findsOneWidget);
    expect(find.text('Revendre'), findsOneWidget);
    expect(find.text('Envoyer'), findsOneWidget);
    await photo(t, 'b1');
    await toucher(t, 'Demander le remboursement');
    expect(find.text('Convocation officielle'), findsOneWidget);
    // Rien ne part tant qu'il manque quelque chose.
    await descendre(t, 'Envoyer ma demande');
    expect(find.text('Dites ce qui se passe.'), findsOneWidget);
    expect(site.vers('/claims'), isEmpty);
    await t.drag(find.byType(ListView).last, const Offset(0, 900));
    await passe(t);
    await remplir(t);
    expect(sources, [SourcePiece.appareil]);
    expect(find.text('certificat.jpg'), findsOneWidget);
    expect(find.text('Changer'), findsOneWidget);
    await photo(t, 'b2');
    await descendre(t, 'Envoyer ma demande');
    expect(site.champ('ref'), Site.ref(0));
    expect(site.champ('code'), 'maladie');
    expect(site.champ('name'), 'Awa Koné');
    expect(site.champ('note'), isNull);
    expect(site.champ('proof'), 'IMAGE');
    expect(site.vers('/claims').single.headers['Origin'], isNotEmpty);
    // Le téléphone qui porte le billet signe la demande.
    expect(
      signes,
      contains('8tickets/assurance/${Site.ref(0)}/${site.champ('at')}'),
    );
    expect(site.champ('signature'), hasLength(86));
    // De retour : le suivi remplace le bouton.
    expect(find.byType(PageDemande), findsNothing);
    expect(find.text('1 demande en cours'), findsOneWidget);
    expect(find.text('Demande envoyée'), findsNWidgets(2));
    expect(find.text('si c’est accepté'), findsOneWidget);
    expect(find.text('Voir mon billet'), findsNothing);
    expect(find.text('Un empêchement ?'), findsNothing);
    expect(find.textContaining('Avant le '), findsOneWidget);
    await photo(t, 'b3');
    await toucher(t, 'Annuler ma demande');
    expect(jsonDecode(site.vers('/claims/cancel').single.body), {
      'ref': Site.ref(0),
    });
    expect(find.text('Un empêchement ?'), findsOneWidget);
    expect(find.text('Voir mon billet'), findsOneWidget);
  });

  testWidgets('fichier trop lourd, puis refus du site', (t) async {
    final site = Site()..motif = 'Certificat illisible.';
    await lancer(t, site);
    expect(find.textContaining('Certificat illisible.'), findsOneWidget);
    await toucher(t, 'Demander le remboursement');
    piece = Piece('gros.pdf', Uint8List(Piece.limite + 1));
    await toucher(t, 'Ajouter');
    await toucher(t, 'Choisir un PDF');
    expect(sources, [SourcePiece.fichier]);
    expect(find.text('gros.pdf'), findsNothing);
    piece = Piece('certificat.jpg', Uint8List(8));
    await remplir(t);
    site.refus = 'Votre demande est déjà envoyée.';
    await descendre(t, 'Envoyer ma demande');
    expect(find.text(site.refus!), findsOneWidget);
    await descendre(t, 'Garder mon billet');
    expect(find.text('Un empêchement ?'), findsOneWidget);
  });

  testWidgets('acceptée : le billet s’arrête, l’argent se suit', (t) async {
    final site = Site()..etats[0] = 'sent';
    final s = await lancer(t, site);
    site.etats[0] = 'accepted';
    await s.portefeuille.reprendre();
    await passe(t);
    expect(find.text('Billet remboursé'), findsOneWidget);
    expect(find.text('à rembourser'), findsOneWidget);
    await toucher(t, 'Lagune Jazz');
    expect(find.byType(PageAcceptee), findsOneWidget);
    expect(
      find.text('Vous récupérez 10\u00a0000\u00a0F sur le numéro qui a payé.'),
      findsOneWidget,
    );
    await photo(t, 'c1');
    await toucher(t, 'Voir l’agenda');
    expect(s.portefeuille.onglet.value, 0);
    s.portefeuille.onglet.value = 1;
    site.rendu = '2027-01-02T10:00:00Z';
    await s.portefeuille.reprendre();
    await passe(t);
    expect(find.text('remboursé'), findsOneWidget);
    expect(s.portefeuille.billets.single.commande.suivie, isFalse);
  });

  testWidgets('deux billets : choisir lequel, suivre depuis le billet', (
    t,
  ) async {
    final site = Site(places: 2);
    await lancer(t, site);
    expect(find.textContaining('Vos billets sont assurés.'), findsOneWidget);
    await toucher(t, 'Demander le remboursement');
    expect(find.text('Quel billet rembourser ?'), findsOneWidget);
    await toucher(t, 'Carré or, placement libre');
    await remplir(t);
    await descendre(t, 'Envoyer ma demande');
    // L'autre billet reste prêt : on peut toujours l'ouvrir.
    expect(find.text('2 places prêtes, même sans connexion'), findsOneWidget);
    expect(find.text('Un empêchement ?'), findsOneWidget);
    await toucher(t, 'Voir mes billets');
    expect(find.byType(PageBillet), findsOneWidget);
    final file = find.byType(PageView).last;
    if (find.text('Demande envoyée : suivre').evaluate().isEmpty) {
      await t.drag(file, const Offset(-300, 0));
      await passe(t);
    }
    await toucher(t, 'Demande envoyée : suivre');
    expect(find.text('Réponse de l’assurance'), findsWidgets);
    await toucher(t, 'Annuler ma demande');
    expect(site.vers('/claims/cancel'), hasLength(1));
    // Une place acceptée : son écran le dit, l'autre marche encore.
    site.etats[1] = 'accepted';
    await t.pump(const Duration(seconds: 7));
    await passe(t);
    expect(find.text('Demande acceptée'), findsOneWidget);
  });

  testWidgets('billet standard : sans signature ; non assuré : rien', (
    t,
  ) async {
    final site = Site()..renforce = false;
    await lancer(t, site);
    await toucher(t, 'Demander le remboursement');
    await remplir(t);
    await descendre(t, 'Envoyer ma demande');
    expect(site.champ('signature'), isNull);
    expect(signes.where((s) => s.contains('assurance')), isEmpty);
    site.etats[0] = null;
    await toucher(t, 'Lagune Jazz');
    await t.pump(const Duration(seconds: 7));
    await passe(t);
    expect(find.text('Demander le remboursement'), findsNothing);
    expect(find.text('Demande envoyée : suivre'), findsNothing);
  });

  for (final (nom, taille, lettres) in const [
    ('petit écran', Size(320, 568), 1.0),
    ('grands caractères', Size(390, 844), 1.6),
  ]) {
    testWidgets('$nom : rien ne déborde', (t) async {
      final site = Site()..motif = 'Un motif assez long pour deux lignes.';
      final s = await lancer(t, site, taille: taille, lettres: lettres);
      await toucher(t, 'Demander le remboursement');
      await remplir(t);
      await descendre(t, 'Envoyer ma demande');
      expect(find.text('1 demande en cours'), findsOneWidget);
      site.etats[0] = 'accepted';
      await s.portefeuille.reprendre();
      await passe(t);
      await toucher(t, 'Lagune Jazz');
      expect(find.byType(PageAcceptee), findsOneWidget);
      final nav = t.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => PagePaiement(
            Evenement.lire(jsonDecode(jsonEncode(site.evenement))),
            commande: Commande.lire(jsonDecode(jsonEncode(site.achat()))),
            places: const ['C1·12'],
            service: s,
          ),
        ),
      );
      await passe(t);
      await toucher(t, 'Assurer mon billet');
      expect(find.text('Assurance'), findsOneWidget);
    });
  }
}
