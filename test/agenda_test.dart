import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_tickets/agenda.dart';
import 'package:mobile_tickets/evenement.dart';
import 'package:mobile_tickets/favoris.dart';
import 'package:mobile_tickets/fiche.dart';
import 'package:mobile_tickets/filtres.dart';
import 'package:mobile_tickets/main.dart';
import 'package:mobile_tickets/places.dart';
import 'package:mobile_tickets/recherche.dart';
import 'package:mobile_tickets/service.dart';
import 'package:mobile_tickets/sortie.dart';
import 'package:mobile_tickets/teintes.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> sortie(
  String nom,
  int dans, {
  bool? ouverte,
  bool libre = false,
  List<int> prix = const [15000, 8000],
  String genre = 'Concert',
  Map<String, Object?> plus = const {},
}) {
  final j = Ruban.aujourdhui.add(Duration(days: dans));
  return {
    'slug': nom.toLowerCase().replaceAll(' ', '-'),
    'title': nom,
    'category': genre,
    'description':
        'Une très belle soirée au bord de la lagune, à ne pas manquer.',
    'venueName': 'Parc des Expositions d’Abidjan, grande salle',
    'commune': 'Port-Bouët',
    'organization': '8Tickets',
    'startsAt': j.add(const Duration(hours: 23, minutes: 59)).toIso8601String(),
    'doorsAt': j.add(const Duration(hours: 18)).toIso8601String(),
    'coverFile': 'demo-lagune-jazz.svg',
    'coverWidth': 900,
    'coverHeight': 1200,
    'plan': {
      if (libre) 'placement': 'libre',
      'rings': [
        for (final (i, _) in prix.indexed)
          {
            'blocks': [
              {'id': 'Libre ${'ABCDEFGH'[i]}', 'capacity': 300},
            ],
          },
      ],
    },
    'zones': {
      for (final (i, _) in prix.indexed) 'Libre ${'ABCDEFGH'[i]}': [i],
    },
    'salesOpen': ?ouverte,
    'ticketTypes': [
      for (final (i, p) in prix.indexed)
        {'name': 'Catégorie $i', 'priceXof': p, 'color': '#E31837'},
    ],
    ...plus,
  };
}

/// Note ce que le téléphone devrait afficher, sans téléphone.
class ClocheFausse extends Cloche {
  ClocheFausse({this.accord = true});
  final bool accord;
  List<Rappel> poses = const [];
  @override
  Future<bool> demander() async => accord;
  @override
  Future<void> poser(List<Rappel> liste) async => poses = liste;
}

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> ouvrir(
    WidgetTester t,
    Future<http.Response> Function() reponse, {
    Size taille = const Size(390, 844),
    double lettres = 1,
    Cloche? cloche,
  }) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = lettres;
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(
      App(
        service: Service(
          MockClient((_) => reponse()),
          cloche ?? ClocheFausse(),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
  }

  http.Response liste(List<Object?> l) =>
      http.Response.bytes(utf8.encode(jsonEncode(l)), 200);
  DateTime? choisi(WidgetTester t) =>
      t.widget<Ruban>(find.byType(Ruban)).choisi;
  DateTime dans(int n) => Ruban.aujourdhui.add(Duration(days: n));

  testWidgets('le ruban et la liste se suivent', (t) async {
    await ouvrir(
      t,
      () async => liste([
        sortie('Troisième', 40),
        sortie('Première', 3),
        sortie('Seconde', 9),
        sortie('Déjà passée', -2),
      ]),
    );
    expect(find.text('Déjà passée'), findsNothing);
    expect(choisi(t), dans(3));
    await t.drag(find.byType(CustomScrollView), const Offset(0, -320));
    await t.pumpAndSettle();
    expect(choisi(t), dans(9));
    // Un jour vide mène à la sortie suivante.
    t.widget<Ruban>(find.byType(Ruban)).toucher!(dans(12));
    await t.pumpAndSettle();
    expect(choisi(t), dans(40));
    expect(find.textContaining('prochaine sortie'), findsOneWidget);
    // Le calcul du ruban vise bien le jour dessiné.
    final jour = find.bySemanticsLabel(RegExp('Troisième')).first;
    final ruban = t.widget<Ruban>(find.byType(Ruban));
    expect(
      t.getCenter(jour).dx + ruban.controller.offset,
      closeTo(Ruban.position(ruban.evenements, dans(40)), 4),
    );
    expect(t.getCenter(jour).dx, lessThan(390));
  });

  test('une seule sortie à la une, au hasard parmi celles choisies', () {
    Evenement e(String nom, int j, [bool une = false]) =>
        Evenement.lire(sortie(nom, j, plus: {'featured': une}));
    final tout = [e('A', 1), e('B', 2, true), e('C', 3, true), e('D', 4, true)];
    expect(aLaUne(tout, 0)!.nom, 'B');
    expect(aLaUne(tout, .5)!.nom, 'C');
    expect(aLaUne(tout, .999)!.nom, 'D');
    expect(aLaUne([tout[0], tout[1]], .999)!.nom, 'B');
  });

  testWidgets('la une, les filtres et les étiquettes', (t) async {
    await ouvrir(
      t,
      () async => liste([
        sortie('Jazz', 3, ouverte: true),
        sortie('Rires', 5, genre: 'Humour', prix: [0, 0]),
        sortie('Aussi', 5, plus: {'stock': 'few'}),
        sortie('Vedette', 20, plus: {'featured': true, 'stock': 'none'}),
        sortie(
          'Bientôt',
          30,
          ouverte: false,
          plus: {'salesOpenAt': dans(10).toIso8601String()},
        ),
      ]),
    );
    expect(t.widget<CarteUne>(find.byType(CarteUne)).evenement.nom, 'Vedette');
    expect(find.text('Vedette'), findsOneWidget);
    expect(find.text('Complet'), findsOneWidget);
    expect(find.text('Bientôt complet'), findsOneWidget);
    expect(find.textContaining('Vente le '), findsOneWidget);
    // Deux sorties le même jour : le ruban annonce les deux.
    expect(find.bySemanticsLabel(RegExp('Rires, Aussi')), findsOneWidget);

    await t.ensureVisible(find.text('Gratuit').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Gratuit').first);
    await t.pumpAndSettle();
    expect(find.byType(CarteUne), findsNothing);
    expect(find.byType(CarteSortie), findsOneWidget);
    expect(choisi(t), dans(5));
    await t.ensureVisible(find.text('Tout'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tout'));
    await t.pumpAndSettle();
    expect(find.byType(CarteUne), findsOneWidget);

    // Le ruban reste en haut, plus fin ; le menu ramène au début.
    await t.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(Ruban)).height, Ruban.fin);
    expect(t.getTopLeft(find.byType(Ruban)).dy, 0);
    await t.tap(find.text('Agenda'));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(Ruban)).height, Ruban.plein);
  });

  testWidgets('la recherche ignore les accents', (t) async {
    await ouvrir(
      t,
      () async => liste([
        sortie('Théâtre du fleuve', 3),
        sortie('Autre soir', 9, genre: 'Humour'),
      ]),
    );
    await t.tap(find.bySemanticsLabel('Rechercher'));
    await t.pumpAndSettle();
    expect(find.byType(CarteSortie), findsNWidgets(2));
    await t.enterText(find.byType(TextField), 'theatre bouet');
    await t.pumpAndSettle();
    expect(find.byType(CarteSortie), findsOneWidget);
    await t.enterText(find.byType(TextField), 'zzz');
    await t.pumpAndSettle();
    expect(find.text('Aucune sortie trouvée'), findsOneWidget);
    expect(simple("L'Œuvre d’été"), 'l oeuvre d ete');
  });

  testWidgets('le cœur garde une sortie et pose les rappels', (t) async {
    final cloche = ClocheFausse();
    final l = [
      sortie('Jazz', 3, ouverte: true),
      sortie(
        'Plus tard',
        30,
        ouverte: false,
        plus: {'salesOpenAt': dans(10).toIso8601String()},
      ),
    ];
    await ouvrir(t, () async => liste(l), cloche: cloche);
    expect(find.text('Mes favoris'), findsNothing);
    await t.ensureVisible(find.text('Plus tard'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Garder Plus tard'));
    await t.pumpAndSettle();
    expect(find.textContaining('ouverture de la vente'), findsOneWidget);
    expect(cloche.poses.map((r) => r.quand), [
      dans(10),
      dans(29).add(const Duration(hours: heureVeille)),
    ]);
    // Le cœur survit à la fermeture de l'app.
    final s = Service(MockClient((_) async => liste(l)), ClocheFausse());
    final e = (await s.agenda()).evenements.last;
    await t.pump();
    expect(s.favoris.contient(e), isTrue);
    // Un rappel touché ouvre sa sortie.
    cloche.touche.value = 'plus-tard';
    await t.pumpAndSettle();
    expect(find.byType(PageFiche), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Retirer Plus tard des favoris'));
    await t.pumpAndSettle();
    expect(cloche.poses, isEmpty);
  });

  test('week-end, mois et ouverture programmée', () {
    Evenement e(int dans, [Map<String, Object?> plus = const {}]) =>
        Evenement.lire(
          (jsonDecode(jsonEncode(sortie('E$dans', dans, plus: plus))) as Map)
              .cast<String, dynamic>(),
        );
    final auj = Ruban.aujourdhui;
    final versSamedi = (DateTime.saturday - auj.weekday) % 7;
    final l = [e(versSamedi), e(versSamedi + 12)];
    final noms = [for (final f in filtres(l, (_) => false, auj)) f.nom];
    expect(noms, contains('Ce week-end'));
    expect(noms, isNot(contains('Concert')));
    expect(filtres(l, (_) => true, auj).first.nom, favorisNom);
    final passee = e(3, {
      'salesOpen': false,
      'salesOpenAt': DateTime.now()
          .subtract(const Duration(minutes: 1))
          .toUtc()
          .toIso8601String(),
    });
    expect(passee.venteOuverte, isTrue);
    expect(passee.etiquette, isNull);
    expect(
      e(3, {'publishedAt': DateTime.now().toIso8601String()}).etiquette,
      'Nouveau',
    );
  });

  testWidgets('la fiche, vente ouverte puis fermée', (t) async {
    await ouvrir(
      t,
      () async => liste([
        sortie('Ouverte', 3, ouverte: true, libre: true),
        sortie('Fermée', 9, ouverte: false, prix: [0, 0]),
      ]),
    );
    await t.tap(find.text('Ouverte'));
    await t.pumpAndSettle();
    expect(find.byType(PageFiche), findsOneWidget);
    expect(find.text('Prendre mes places'), findsOneWidget);
    expect(find.textContaining('Places non numérotées'), findsOneWidget);
    await t.tap(find.text('Prendre mes places'));
    await t.pumpAndSettle();
    expect(find.byType(PagePlaces), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Retour'));
    await t.pumpAndSettle();
    expect(find.byType(PagePlaces), findsNothing);
    await t.tap(find.bySemanticsLabel('Retour à l’agenda'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Fermée'));
    await t.pumpAndSettle();
    await t.tap(find.text('Fermée'));
    await t.pumpAndSettle();
    expect(find.text('Vente fermée'), findsWidgets);
    expect(find.text('Prendre mes places'), findsNothing);
  });

  testWidgets('sans réseau : message, puis liste de la dernière visite', (
    t,
  ) async {
    var marche = false;
    Future<http.Response> reponse() async => marche
        ? liste([sortie('Retrouvée', 3)])
        : throw http.ClientException('panne');
    await ouvrir(t, reponse);
    expect(find.text('Pas de connexion'), findsOneWidget);
    marche = true;
    await t.tap(find.text('Réessayer'));
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('Retrouvée'), findsOneWidget);
    marche = false;
    final a = await Service(MockClient((_) => reponse())).agenda();
    expect(a.horsLigne, isTrue);
    expect(a.evenements.single.nom, 'Retrouvée');
  });

  testWidgets('petit écran et grands caractères : rien ne déborde', (t) async {
    await ouvrir(
      t,
      () async => liste([
        sortie('Un très long nom de spectacle qui prend des lignes', 3),
        sortie('Autre', 9, ouverte: false),
      ]),
      taille: const Size(320, 568),
      lettres: 2,
    );
    await t.ensureVisible(find.textContaining('Un très long'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Un très long'));
    await t.pumpAndSettle();
    expect(find.byType(PageFiche), findsOneWidget);
  });

  testWidgets('aucun événement', (t) async {
    await ouvrir(t, () async => liste([]));
    expect(find.text('Rien de prévu pour l’instant'), findsOneWidget);
    await t.tap(find.text('Mes billets'));
    await t.pumpAndSettle();
    expect(find.text('Pas encore de billet'), findsOneWidget);
  });

  test('écriture des prix, des heures et des teintes', () {
    expect(francs(15000), '15\u00a0000\u00a0F');
    expect(heure(DateTime.utc(2027, 1, 1, 18, 5)), '18\u00a0h\u00a005');
    expect(
      calculer([
        for (var i = 0; i < 9; i++) ...[128, 128, 128, 255],
      ]).fond,
      Teintes.defaut.fond,
    );
    final bleu = calculer([
      for (var i = 0; i < 9; i++) ...[20, 40, 90, 255],
      255,
      120,
      40,
      255,
    ]);
    expect(HSVColor.fromColor(bleu.fond).hue, closeTo(223, 15));
    expect(HSVColor.fromColor(bleu.accent).hue, closeTo(22, 15));
  });
}
