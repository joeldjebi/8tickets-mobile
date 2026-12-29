import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_tickets/favoris.dart';
import 'package:mobile_tickets/main.dart';
import 'package:mobile_tickets/service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cloche extends Cloche {
  bool? permis = false;
  bool accord = true, vue = false;
  int demandes = 0;
  @override
  Future<bool?> permise() async => permis;
  @override
  Future<bool> dejaDemandee() async => vue;
  @override
  Future<bool> demander() async {
    demandes++;
    vue = true;
    permis = accord;
    return accord;
  }

  @override
  Future<void> poser(List<Rappel> liste) async {}
}

const _titre = 'Activez les notifications';
const _question = 'Être prévenu des nouveaux événements ?';
const _cle = 'invitation-notifications';

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Un vrai téléphone répond toujours.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('8tickets/liens'),
          (_) async => null,
        );
  });

  Future<Service> ouvrir(WidgetTester t, _Cloche c) async {
    final s = Service(MockClient((_) async => http.Response('[]', 200)), c);
    await t.pumpWidget(App(service: s));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 600));
    }
    return s;
  }

  Future<void> suite(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
  }

  /// La dernière invitation remonte à `d`.
  Future<void> ilYA(Duration d) async => (await SharedPreferences.getInstance())
      .setInt(_cle, DateTime.now().subtract(d).millisecondsSinceEpoch);

  testWidgets(
    'à la première ouverture, accepter puis dire oui aux nouveautés',
    (t) async {
      final c = _Cloche();
      final s = await ouvrir(t, c);
      expect(find.text(_titre), findsOneWidget);
      expect(find.text('Plus tard'), findsNothing);
      await t.tap(find.text('Continuer'));
      await suite(t);
      expect(find.text(_titre), findsNothing);
      expect(c.demandes, 1);
      // Accepter les notifications n'allume rien : il faut un oui à part.
      expect(s.nouveautes.active, isFalse);
      expect(find.text(_question), findsOneWidget);
      await t.tap(find.text('Oui, me prévenir'));
      await suite(t);
      expect(s.nouveautes.active, isTrue);
    },
  );

  testWidgets('« Non merci » aux nouveautés : plus jamais demandé', (t) async {
    final c = _Cloche()..permis = true;
    final s = await ouvrir(t, c);
    await t.tap(find.text('Non merci'));
    await suite(t);
    expect(s.nouveautes.active, isFalse);
    await t.pumpWidget(const SizedBox());
    await ouvrir(t, c);
    expect(find.text(_question), findsNothing);
  });

  testWidgets('refusée : rien avant 72 h, puis les réglages du téléphone', (
    t,
  ) async {
    final appels = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('8tickets/ecran'),
      (a) async {
        appels.add(a.method);
        return true;
      },
    );
    final c = _Cloche()..accord = false;
    final s = await ouvrir(t, c);
    await t.tap(find.text('Continuer'));
    await suite(t);
    expect(s.nouveautes.active, isFalse);

    await t.pumpWidget(const SizedBox());
    await ilYA(const Duration(hours: 71));
    await ouvrir(t, c);
    expect(find.text(_titre), findsNothing);

    await t.pumpWidget(const SizedBox());
    await ilYA(const Duration(hours: 73));
    final s2 = await ouvrir(t, c);
    expect(find.text('Plus tard'), findsOneWidget);
    await t.tap(find.text('Ouvrir les réglages'));
    await suite(t);
    expect(appels, contains('reglages'));
    expect(c.demandes, 1);

    // Il revient des réglages, notifications acceptées.
    c
      ..permis = true
      ..accord = true;
    for (final e in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(e);
    }
    await suite(t);
    await t.tap(find.text('Oui, me prévenir'));
    await suite(t);
    expect(s2.nouveautes.active, isTrue);
  });

  testWidgets('déjà acceptées : aucune invitation', (t) async {
    await ouvrir(t, _Cloche()..permis = true);
    expect(find.text(_titre), findsNothing);
  });

  testWidgets('« Plus tard » attend 72 h de plus', (t) async {
    final c = _Cloche()..vue = true;
    await ouvrir(t, c);
    await t.tap(find.text('Plus tard'));
    await suite(t);
    await t.pumpWidget(const SizedBox());
    await ouvrir(t, c);
    expect(find.text(_titre), findsNothing);
    expect(c.demandes, 0);
  });
}
