import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'commande.dart';
import 'evenement.dart';
import 'service.dart';

class Achat {
  const Achat(this.evenement, this.commande, this.date);
  final Evenement evenement;
  final Commande commande;
  final DateTime date;
}

/// Les commandes de ce téléphone. Une commande y entre avant le paiement : si l'app
/// se ferme en route, le billet se retrouve au lancement suivant.
class Portefeuille extends ChangeNotifier {
  Portefeuille(this._service);
  final Service _service;
  static const _cle = essai ? 'commandes-essai' : 'commandes';

  final _achats = <String, Achat>{};
  Future<void>? _lecture;

  /// Places gardées en ce moment, par événement.
  final enCours = <String, Commande>{};

  /// Derniers numéro et e-mail saisis, le temps que l'app reste ouverte.
  String telephone = '', email = '';

  /// Onglet ouvert à l'accueil.
  final onglet = ValueNotifier(0);

  /// Du plus proche au plus lointain, puis ceux qui sont passés.
  List<Achat> get billets {
    final hier = DateTime.now().subtract(const Duration(hours: 12));
    bool passe(Achat a) => a.evenement.debut.isBefore(hier);
    return _achats.values
        .where((a) => a.commande.payee || a.commande.aRembourser)
        .toList()
      ..sort((a, b) {
        if (passe(a) != passe(b)) return passe(a) ? 1 : -1;
        final d = a.evenement.debut.compareTo(b.evenement.debut);
        return passe(a) ? -d : d;
      });
  }

  Future<void> charger() => _lecture ??= _charger();
  Future<void> _charger() async {
    final garde = await SharedPreferences.getInstance();
    for (final t in garde.getStringList(_cle) ?? const <String>[]) {
      try {
        final j = jsonDecode(t) as Map<String, dynamic>;
        final a = Achat(
          Evenement.lire(j['evenement'] as Map<String, dynamic>),
          Commande.lire(j['commande'] as Map<String, dynamic>),
          DateTime.parse(j['date'] as String),
        );
        // Une commande enregistrée pendant la lecture est plus récente.
        _achats.putIfAbsent(a.commande.jeton, () => a);
      } catch (_) {
        // Une fiche illisible ne doit pas cacher les autres billets.
      }
    }
    notifyListeners();
  }

  Future<void> garder(Evenement e, Commande c) async {
    await charger();
    _achats[c.jeton] = Achat(e, c, _achats[c.jeton]?.date ?? DateTime.now());
    await _ecrire();
  }

  /// Ramène sur ce téléphone les billets que le code reçu par e-mail donne le droit de voir.
  Future<List<Achat>> retrouver(String demande, String code) async {
    final jetons = await _service.ouvrirRecherche(demande, code);
    final l = <Achat>[];
    Object? panne;
    // Le code ne sert qu'une fois : un billet qui échoue ne doit pas perdre les autres.
    for (final (jeton, slug) in jetons) {
      for (var essai = 0; essai < 3; essai++) {
        try {
          final e = await _service.evenement(slug);
          final c = await _service.commande(jeton);
          await garder(e, c);
          l.add(_achats[jeton]!);
          break;
        } catch (x) {
          panne = x;
        }
      }
    }
    if (l.isEmpty && panne != null) throw panne;
    return l;
  }

  Future<void> _ecrire() async {
    notifyListeners();
    final garde = await SharedPreferences.getInstance();
    await garde.setStringList(_cle, [
      for (final a in _achats.values)
        jsonEncode({
          'evenement': a.evenement.resume,
          'commande': a.commande.json,
          'date': a.date.toIso8601String(),
        }),
    ]);
  }

  /// Heure ou affiche changée par l'organisateur : les billets gardés suivent.
  Future<void> rafraichir(List<Evenement> agenda) async {
    await charger();
    var change = false;
    for (final a in _achats.values.toList()) {
      final e = agenda.where((e) => e.slug == a.evenement.slug).firstOrNull;
      if (e == null || jsonEncode(e.resume) == jsonEncode(a.evenement.resume)) {
        continue;
      }
      _achats[a.commande.jeton] = Achat(e, a.commande, a.date);
      change = true;
    }
    if (change) await _ecrire();
  }

  /// Demande au site si l'agent a scanné ces billets. Rien si rien n'a changé.
  Future<Commande?> relireEntrees(Evenement e, Commande c) async {
    final heures = await _service.entrees(c.jeton);
    if (heures.length != c.sieges.length) return null;
    final neuve = c.avecEntrees(heures);
    var pareil = true;
    for (final (i, s) in neuve.sieges.indexed) {
      pareil &= s.entree == c.sieges[i].entree;
    }
    if (pareil) return null;
    await garder(e, neuve);
    return neuve;
  }

  bool _reprise = false;

  /// Demande au site ce que sont devenus les paiements restés sans réponse.
  Future<void> reprendre() async {
    if (_reprise) return;
    _reprise = true;
    try {
      await charger();
      var change = false;
      for (final a in _achats.values.toList()) {
        final jeton = a.commande.jeton;
        if (a.commande.payee || a.commande.aRembourser) continue;
        try {
          final c = await _service.commande(jeton);
          // Une confirmation peut arriver bien après la fin de la réservation.
          final vieux = DateTime.now().difference(a.date).inDays >= 3;
          if (_achats[jeton]?.commande.payee ?? true) continue;
          if (c.payee || c.aRembourser) {
            _achats[jeton] = Achat(a.evenement, c, a.date);
            change = true;
          } else if (vieux) {
            _achats.remove(jeton);
            change = true;
          }
        } on Refus catch (r) {
          if (r.code != 404) continue;
          _achats.remove(jeton);
          change = true;
        } on http.ClientException {
          return;
        } on TimeoutException {
          return;
        }
      }
      if (change) await _ecrire();
    } finally {
      _reprise = false;
    }
  }
}
