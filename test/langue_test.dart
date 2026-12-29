import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_tickets/anglais.dart';
import 'package:mobile_tickets/evenement.dart';
import 'package:mobile_tickets/langue.dart';

final _morceau = RegExp(r"'((?:[^'\\\n]|\\.)*)'");
final _tr = RegExp(r"\btr\(\s*((?:'(?:[^'\\\n]|\\.)*'\s*)+)");
String _propre(String s) => s.replaceAll(r'\n', '\n').replaceAll(r"\'", "'");

/// Textes français voulus : nom de langue, détail technique, lettres accentuées.
const _laisses = {
  'Français',
  r'réponse illisible (${r.statusCode})',
  'àâäáãçéèêëîïíôöóõùûüúñ’',
};

void main() {
  tearDown(() => langue = 'fr');

  final fichiers = [
    for (final f in Directory('lib').listSync().whereType<File>())
      if (f.path.endsWith('.dart') &&
          !f.path.endsWith('/anglais.dart') &&
          !f.path.endsWith('/essai.dart'))
        f,
  ];

  test('Tous les textes de l’app ont leur anglais', () {
    final manque = <String>[];
    for (final f in fichiers) {
      for (final m in _tr.allMatches(f.readAsStringSync())) {
        final cle = _propre(_morceau.allMatches(m[1]!).map((x) => x[1]).join());
        if (!anglais.containsKey(cle)) manque.add('${f.path} : $cle');
      }
    }
    expect(manque, isEmpty, reason: 'À ajouter dans lib/anglais.dart');
  });

  test('Aucun texte français n’échappe à tr()', () {
    final oublis = <String>[];
    for (final f in fichiers) {
      final code = f
          .readAsLinesSync()
          .map((l) => l.trimLeft().startsWith('//') ? '' : l)
          .join('\n');
      final vus = {
        for (final m in _tr.allMatches(code))
          for (final x in _morceau.allMatches(m[1]!)) x[1],
      };
      for (final m in _morceau.allMatches(code)) {
        final t = m[1]!;
        if (RegExp('[éèêàâçôîûùÉÈÀ’]').hasMatch(t) &&
            !vus.contains(t) &&
            !anglais.containsKey(_propre(t)) &&
            !_laisses.contains(t)) {
          oublis.add('${f.path} : $t');
        }
      }
    }
    expect(oublis, isEmpty, reason: 'À entourer de tr(…)');
  });

  test('Les trous sont les mêmes dans les deux langues', () {
    Set<String?> trous(String s) => {
      for (final m in RegExp(r'\{\d\}').allMatches(s)) m[0],
    };
    for (final MapEntry(:key, :value) in anglais.entries) {
      expect(trous(value), trous(key), reason: key);
    }
  });

  test('Messages, portes et dates suivent la langue', () {
    langue = 'en';
    expect(tr('Mes billets'), 'My tickets');
    expect(trSite('Commande introuvable.'), 'Order not found.');
    expect(
      trSite(
        'Wave ne répond pas. Réessayez, ou choisissez un autre moyen de paiement.',
      ),
      'Wave is not responding. Try again, or choose another payment method.',
    );
    expect(
      trSite('Entrée Nord, sortie Parking'),
      'North entrance, Parking exit',
    );
    expect(tr('Un texte tout neuf'), 'Un texte tout neuf');
    expect(trSite('Un message tout neuf.'), 'Un message tout neuf.');
    expect(heure(DateTime.utc(2027, 1, 2, 20)), '20:00');
  });
}
