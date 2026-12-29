import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_tickets/main.dart';
import 'package:mobile_tickets/service.dart';
import 'package:mobile_tickets/verrou.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  var reponse = 'ok';
  var possible = true;
  var demandes = 0;

  setUpAll(() => initializeDateFormatting('fr'));
  setUp(() {
    reponse = 'ok';
    possible = true;
    demandes = 0;
    SharedPreferences.setMockInitialValues({});
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel('8tickets/verrou'), (
      a,
    ) async {
      if (a.method == 'possible') return possible;
      demandes++;
      return reponse;
    });
  });

  void version(String? v) => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('8tickets/liens'),
        (a) async => a.method == 'version' ? v : null,
      );

  Future<void> suite(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
  }

  Widget page(Verrou v, {bool libre = false}) => MaterialApp(
    home: Protege(v, libre: libre, child: const Text('MON BILLET')),
  );

  group('Protection des billets', () {
    testWidgets('éteinte au départ : rien n’est demandé', (t) async {
      await t.pumpWidget(page(Verrou()));
      await suite(t);
      expect(find.text('MON BILLET'), findsOneWidget);
      expect(demandes, 0);
    });

    testWidgets('refusé, le billet reste caché ; le bouton redemande', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({'verrou': true});
      reponse = 'non';
      await t.pumpWidget(page(Verrou()));
      await suite(t);
      expect(demandes, 1);
      expect(find.text('MON BILLET', skipOffstage: false), findsNothing);
      reponse = 'ok';
      await t.tap(find.text('Ouvrir mes billets'));
      await suite(t);
      expect(find.text('MON BILLET'), findsOneWidget);
    });

    testWidgets('téléphone sans code : personne n’est bloqué', (t) async {
      SharedPreferences.setMockInitialValues({'verrou': true});
      reponse = 'sans';
      await t.pumpWidget(page(Verrou()));
      await suite(t);
      expect(find.text('MON BILLET'), findsOneWidget);
    });

    testWidgets('se referme après deux minutes hors de l’app', (t) async {
      SharedPreferences.setMockInitialValues({'verrou': true});
      var h = DateTime(2027);
      final v = Verrou(heure: () => h);
      await t.pumpWidget(page(v));
      await suite(t);
      v.partir();
      h = h.add(const Duration(seconds: 90));
      v.revenir();
      await suite(t);
      expect(demandes, 1);
      reponse = 'non';
      v.partir();
      h = h.add(const Duration(minutes: 3));
      v.revenir();
      await suite(t);
      expect(find.text('MON BILLET'), findsNothing);
      expect(demandes, 2);
    });

    testWidgets('un billet tout juste payé se montre sans rien demander', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({'verrou': true});
      var h = DateTime(2027);
      final v = Verrou(heure: () => h);
      reponse = 'non';
      await t.pumpWidget(page(v, libre: true));
      await suite(t);
      expect(find.text('MON BILLET'), findsOneWidget);
      expect(demandes, 0);
      v.partir();
      h = h.add(const Duration(minutes: 3));
      v.revenir();
      await suite(t);
      expect(find.text('MON BILLET'), findsNothing);
    });

    test('allumer et éteindre demandent l’accord du téléphone', () async {
      final v = Verrou();
      reponse = 'non';
      expect(await v.basculer(), isFalse);
      expect(v.actif, isFalse);
      reponse = 'ok';
      expect(await v.basculer(), isTrue);
      final relu = Verrou();
      await relu.pret;
      expect(relu.actif, isTrue);
      reponse = 'non';
      expect(await v.basculer(), isFalse);
      expect(v.actif, isTrue);
      // Donner un billet : demandé même quand la page est ouverte.
      expect(v.ouvert, isTrue);
      expect(await v.confirmer(), isFalse);
    });

    testWidgets('le réglage explique quand le téléphone n’a pas de code', (
      t,
    ) async {
      possible = false;
      final v = Verrou();
      await t.pumpWidget(MaterialApp(home: Scaffold(body: ChoixVerrou(v))));
      await suite(t);
      await t.tap(find.text('Protéger mes billets'));
      await t.pump();
      expect(
        find.text('Ajoutez d’abord un code dans les réglages du téléphone.'),
        findsOneWidget,
      );
      expect(v.actif, isFalse);
      await suite(t);
    });
  });

  group('Nouvelle version', () {
    var niveau = 'minor';
    Object? maj;
    setUp(() {
      version('1.0.0');
      niveau = 'minor';
      maj = null;
    });

    Future<Service> ouvrir(WidgetTester t) async {
      maj = {
        'version': '1.1.0',
        'level': niveau,
        'notes': 'Le paiement est plus rapide.',
        'notesEn': null,
        'everyHours': niveau == 'major' ? 0 : 48,
        'url': 'https://apps.apple.com/app/id1',
      };
      final s = Service(
        MockClient(
          (r) async => r.url.path.endsWith('/app/update')
              ? http.Response(
                  jsonEncode({'update': maj}),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                )
              : http.Response('[]', 200),
        ),
      );
      await t.pumpWidget(App(service: s));
      await suite(t);
      return s;
    }

    testWidgets('mineure : proposée, puis silence pendant 48 h', (t) async {
      await ouvrir(t);
      expect(find.text('Le paiement est plus rapide.'), findsOneWidget);
      await t.tap(find.text('Plus tard'));
      await suite(t);
      await t.pumpWidget(const SizedBox());
      await ouvrir(t);
      expect(find.text('Nouvelle version'), findsNothing);
      await (await SharedPreferences.getInstance()).setInt(
        'version-proposee-le',
        DateTime.now()
            .subtract(const Duration(hours: 49))
            .millisecondsSinceEpoch,
      );
      await t.pumpWidget(const SizedBox());
      await ouvrir(t);
      expect(find.text('Nouvelle version'), findsOneWidget);
    });

    testWidgets('majeure : agenda remplacé, « Mes billets » reste ouvert', (
      t,
    ) async {
      niveau = 'major';
      final s = await ouvrir(t);
      expect(find.text('Mettez l’app à jour'), findsOneWidget);
      expect(find.text('Plus tard'), findsNothing);
      s.portefeuille.onglet.value = 1;
      await suite(t);
      expect(find.text('Mettez l’app à jour'), findsNothing);
      expect(find.text('Retrouver mes billets'), findsOneWidget);
    });

    testWidgets('sans version connue, l’app ne demande rien', (t) async {
      version(null);
      await ouvrir(t);
      expect(find.text('Nouvelle version'), findsNothing);
    });
  });
}
