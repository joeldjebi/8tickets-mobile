import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_tickets/evenement.dart';
import 'package:mobile_tickets/places.dart';
import 'package:mobile_tickets/service.dart';
import 'package:mobile_tickets/vue_salle.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _salles =
    jsonDecode(File('test/temoins/salles.json').readAsStringSync()) as Map;

Evenement evenement(
  Map<String, dynamic> plan,
  Map<String, dynamic> zones, [
  int categories = 3,
  bool tranches = false,
]) => Evenement.lire({
  'slug': 'essai',
  'title': 'Une longue soirée au bord de la lagune',
  'category': 'Concert',
  'description': '',
  'venueName': 'Salle',
  'commune': 'Cocody',
  'organization': '8Tickets',
  'startsAt': '2030-01-05T20:00:00.000Z',
  'doorsAt': '2030-01-05T19:00:00.000Z',
  'coverFile': 'demo-lagune-jazz.svg',
  'coverWidth': 900,
  'coverHeight': 1200,
  'plan': plan,
  'zones': zones,
  'salesOpen': true,
  'ticketTypes': [
    for (var i = 0; i < categories; i++)
      {
        'name': 'Cat. $i',
        'priceXof': 3000 - 1000 * i,
        'color': '#E31837',
        'instalments': tranches && i == 0,
      },
  ],
});

Evenement salle(String nom) => evenement(
  _salles[nom]['plan'] as Map<String, dynamic>,
  _salles[nom]['zones'] as Map<String, dynamic>,
);

final _libre = evenement(
  {
    'placement': 'libre',
    'rings': [
      {
        'blocks': [
          {'id': 'Libre A', 'capacity': 5000},
        ],
      },
      {
        'blocks': [
          {'id': 'Libre B', 'capacity': 800},
        ],
      },
    ],
  },
  {
    'Libre A': [0],
    'Libre B': [1],
  },
  2,
);

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late Map<String, Object?> prises;
  setUp(() => prises = {'taken': <String>[]});

  Future<void> ouvrir(
    WidgetTester t,
    Evenement e, {
    Size taille = const Size(390, 844),
    double lettres = 1,
  }) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final service = Service(
      MockClient(
        (r) async => http.Response(
          jsonEncode(
            r.url.path.endsWith('/seats')
                ? prises
                : {'feeXof': 500, 'methods': <Object>[]},
          ),
          200,
        ),
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        builder: (_, page) => MediaQuery.withClampedTextScaling(
          minScaleFactor: lettres,
          maxScaleFactor: lettres,
          child: page!,
        ),
        home: PagePlaces(e, service: service),
      ),
    );
    await t.pumpAndSettle();
  }

  Regard regard(WidgetTester t) =>
      t.widget<VueSalle>(find.byType(VueSalle)).regard;
  List<String> choix(WidgetTester t) => [
    for (final s in regard(t).choisies) s.id,
  ];

  /// Touche une place dans la vue 3D, là où elle est dessinée.
  Future<void> toucher(WidgetTester t, String id) async {
    final r = regard(t), s = r.salle.places.firstWhere((s) => s.id == id);
    await t.tapAt(t.getTopLeft(find.byType(VueSalle)) + r.ou(s)!);
    await t.pumpAndSettle();
  }

  testWidgets('choisir pour moi, ma vue, puis une place perdue', (t) async {
    prises = {
      'taken': ['B1-1'],
    };
    await ouvrir(t, salle('anoumabo'));
    await t.tap(find.bySemanticsLabel('Ajouter une place'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Ajouter une place'));
    await t.pumpAndSettle();
    await t.tap(find.text('Salle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Choisir pour moi'));
    await t.pumpAndSettle();
    final deux = regard(t).choisies.toList();
    expect(deux.length, 2);
    expect(deux.every((s) => s.cat == 1), isTrue);
    expect(deux[1].num, deux[0].num + 1);
    expect(deux[1].rang, deux[0].rang);
    expect(find.text('2 places + 500\u00a0F de frais'), findsOneWidget);
    expect(find.text('4\u00a0500\u00a0F'), findsNWidgets(2));
    await t.tap(find.text('Ma vue'));
    await t.pumpAndSettle();
    expect(regard(t).depuis, deux.first);
    // Quelqu'un prend la place pendant ce temps.
    prises = {
      'taken': ['B1-1', deux.first.id],
    };
    await t.pump(const Duration(seconds: 16));
    await t.pumpAndSettle();
    expect(choix(t), [deux.last.id]);
    expect(regard(t).depuis, isNull);
    expect(find.textContaining('vient d’être prise'), findsOneWidget);
    expect(find.text('Continuer'), findsOneWidget);
  });

  testWidgets('le compteur part de zéro et suit les places choisies', (
    t,
  ) async {
    await ouvrir(t, salle('anoumabo'));
    // À l'arrivée, rien n'est choisi et le compteur le dit.
    expect(find.text('0'), findsOneWidget);
    expect(find.text('0 place'), findsOneWidget);
    expect(find.text('Choisissez une place'), findsOneWidget);
    final plus = find.bySemanticsLabel('Ajouter une place'),
        moins = find.bySemanticsLabel('Retirer une place');
    await t.tap(plus);
    await t.pumpAndSettle();
    expect(choix(t), hasLength(1));
    expect(find.text('Continuer'), findsOneWidget);
    await t.tap(plus);
    await t.pumpAndSettle();
    final cote = regard(t).choisies.toList();
    expect(cote[1].rang, cote[0].rang);
    expect((cote[1].num - cote[0].num).abs(), 1);
    await t.tap(moins);
    await t.tap(moins);
    await t.pumpAndSettle();
    expect(choix(t), isEmpty);
    expect(find.text('Choisissez une place'), findsOneWidget);
    for (var i = 0; i < 9; i++) {
      await t.tap(plus);
      await t.pumpAndSettle();
    }
    expect(choix(t).toSet(), hasLength(8));
    for (var i = 0; i < 6; i++) {
      await t.tap(moins);
      await t.pumpAndSettle();
    }
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Continuer'), findsOneWidget);
  });

  testWidgets('au doigt : bloc, sièges, prise, autre catégorie', (t) async {
    prises = {
      'taken': ['B1-3'],
    };
    await ouvrir(t, salle('parc-expositions'));
    final b = regard(t).salle.blocs.firstWhere((b) => b.id == 'B');
    // Glisser fait tourner la salle.
    final ici = regard(t).ou(b.places.first)!;
    await t.drag(find.byType(VueSalle), const Offset(120, 0));
    await t.pumpAndSettle();
    expect((regard(t).ou(b.places.first)! - ici).distance, greaterThan(20));
    regard(t).approcher(b);
    await t.pumpAndSettle();
    final [x, y, z, autre] = [
      ...b.places.where((s) => s.cat == 1 && !s.prise).take(3),
      b.places.firstWhere((s) => s.cat == 2 && !s.prise),
    ];
    await toucher(t, x.id);
    await toucher(t, y.id);
    expect(choix(t), [x.id, y.id]);
    // Une troisième s'ajoute, le compteur suit ; retoucher une place la retire.
    await toucher(t, z.id);
    expect(choix(t), [x.id, y.id, z.id]);
    expect(find.text('3'), findsOneWidget);
    await toucher(t, z.id);
    expect(choix(t), [x.id, y.id]);
    await toucher(t, 'B1-3');
    expect(choix(t), [x.id, y.id]);
    expect(find.text('Cette place est déjà prise'), findsOneWidget);
    await toucher(t, autre.id);
    expect(choix(t), [autre.id]);
    expect(find.text('Catégorie changée : Cat. 2'), findsOneWidget);
    await t.tap(find.text('Salle'));
    await t.pumpAndSettle();
    expect(regard(t).bloc, isNull);
    await t.tap(find.text('Cat. 0'));
    await t.pumpAndSettle();
    expect(choix(t), isEmpty);
  });

  testWidgets('la catégorie dit si elle se paie en plusieurs fois', (t) async {
    final numerotee = _salles['anoumabo'] as Map<String, dynamic>;
    for (final (plan, zones, mot) in [
      (numerotee['plan'], numerotee['zones'], 'En plusieurs fois'),
      (
        {
          'placement': 'libre',
          'rings': [
            {
              'blocks': [
                {'id': 'Libre A', 'capacity': 500},
              ],
            },
          ],
        },
        {
          'Libre A': [0],
        },
        'Payable en plusieurs fois',
      ),
    ]) {
      final n = mot.startsWith('Payable') ? 1 : 3;
      await ouvrir(t, evenement(plan, zones, n, true), lettres: 1.3);
      expect(find.text(mot), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('places non numérotées : des quantités', (t) async {
    prises = {
      'taken': <String>[],
      'left': {'Libre A': 1200, 'Libre B': 1},
    };
    await ouvrir(t, _libre);
    expect(find.text('Choisir pour moi'), findsNothing);
    expect(find.text('Plus que 1 place'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await t.tap(find.bySemanticsLabel('Ajouter une place Cat. 1'));
      await t.tap(find.bySemanticsLabel('Ajouter une place Cat. 0'));
      await t.pumpAndSettle();
    }
    expect(find.text('3 × Cat. 0'), findsOneWidget);
    expect(find.text('1 × Cat. 1'), findsOneWidget);
    expect(find.text('4 places + 500\u00a0F de frais'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Retirer une place Cat. 0'));
    await t.pumpAndSettle();
    expect(find.text('2 × Cat. 0'), findsOneWidget);
    expect(find.text('Continuer'), findsOneWidget);
    for (var i = 0; i < 9; i++) {
      await t.tap(find.bySemanticsLabel('Ajouter une place Cat. 0'));
      await t.pumpAndSettle();
    }
    expect(choix(t).length, 8);
  });

  for (final nom in _salles.keys.cast<String>()) {
    testWidgets('la salle se dessine sous tous les angles : $nom', (t) async {
      await ouvrir(t, salle(nom));
      final r = regard(t);
      for (final b in [null, r.salle.blocs.first, r.salle.blocs.last]) {
        r.approcher(b);
        await t.pump();
        r.tourner(200);
        await t.pump();
        r.zoomer(2);
        await t.pump();
      }
      for (final s in [r.salle.places.first, r.salle.places.last]) {
        r.asseoir(s);
        await t.pump();
        r.tourner(-150);
        await t.pump();
      }
    });
  }

  testWidgets('petit écran et grands caractères : rien ne déborde', (t) async {
    for (final e in [salle('anoumabo'), _libre]) {
      await ouvrir(t, e, taille: const Size(320, 568), lettres: 1.3);
      await t.pumpWidget(const SizedBox());
    }
  });
}
