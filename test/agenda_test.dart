import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_tickets/agenda.dart';
import 'package:mobile_tickets/evenement.dart';
import 'package:mobile_tickets/fiche.dart';
import 'package:mobile_tickets/main.dart';
import 'package:mobile_tickets/places.dart';
import 'package:mobile_tickets/service.dart';
import 'package:mobile_tickets/teintes.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> sortie(
  String nom,
  int dans, {
  bool? ouverte,
  bool libre = false,
  List<int> prix = const [15000, 8000],
}) {
  final j = Ruban.aujourdhui.add(Duration(days: dans));
  return {
    'slug': nom.toLowerCase().replaceAll(' ', '-'),
    'title': nom,
    'category': 'Concert',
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
  };
}

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> ouvrir(
    WidgetTester t,
    Future<http.Response> Function() reponse, {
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
    await t.pumpWidget(App(service: Service(MockClient((_) => reponse()))));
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
    await t.drag(find.byType(SingleChildScrollView), const Offset(0, -420));
    await t.pumpAndSettle();
    expect(choisi(t), dans(9));
    // Un jour vide mène à la sortie suivante.
    t.widget<Ruban>(find.byType(Ruban)).toucher!(dans(12));
    await t.pumpAndSettle();
    expect(choisi(t), dans(40));
    expect(find.textContaining('prochaine sortie'), findsOneWidget);
    // Le jour choisi est au milieu du ruban, là où le calcul l'attend.
    final jour = find.bySemanticsLabel(RegExp('Troisième')).first;
    expect(t.getCenter(jour).dx, closeTo(195, 60));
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
