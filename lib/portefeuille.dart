import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'assurance.dart';
import 'avis.dart';
import 'cle.dart';
import 'commande.dart';
import 'evenement.dart';
import 'push.dart';
import 'service.dart';
import 'verrou.dart';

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

  /// Avis donnés depuis ce téléphone.
  late final avis = LesAvis(_service);
  Verrou get verrou => _service.verrou;
  static const _cle = essai ? 'commandes-essai' : 'commandes';
  static const _cleHorloge = 'horloge';
  static const _cleEmail = 'dernier-email', _cleNumero = 'dernier-numero';

  final _achats = <String, Achat>{};
  Future<void>? _lecture;

  /// Places gardées en ce moment, par événement.
  final enCours = <String, Commande>{};

  /// Derniers numéro et e-mail saisis, déjà écrits au paiement suivant.
  /// Ils restent dans ce téléphone.
  String telephone = '', email = '';

  /// Onglet ouvert à l'accueil.
  final onglet = ValueNotifier(0);

  /// Du plus proche au plus lointain, puis ceux qui sont passés.
  List<Achat> get billets {
    final hier = DateTime.now().subtract(const Duration(hours: 12));
    bool passe(Achat a) => a.evenement.debut.isBefore(hier);
    return _achats.values
        .where(
          (a) =>
              a.commande.payee ||
              a.commande.enPlan ||
              a.commande.arretee ||
              a.commande.aRembourser ||
              a.commande.annulee,
        )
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
    // Sans réseau à l'entrée, l'écart d'horloge de la dernière fois sert encore.
    if (Horloge.decalage == Duration.zero) {
      Horloge.decalage = Duration(milliseconds: garde.getInt(_cleHorloge) ?? 0);
    }
    if (email.isEmpty) email = garde.getString(_cleEmail) ?? '';
    if (telephone.isEmpty) telephone = garde.getString(_cleNumero) ?? '';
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

  /// Garde ce qui vient de servir. Vide efface ; `null` ne change rien.
  Future<void> retenir({String? email, String? numero}) async {
    final garde = await SharedPreferences.getInstance();
    if (email != null) {
      this.email = email;
      await garde.setString(_cleEmail, email);
    }
    if (numero != null) {
      telephone = numero;
      await garde.setString(_cleNumero, numero);
    }
  }

  Future<void> garder(Evenement e, Commande c) async {
    await charger();
    _achats[c.jeton] = Achat(e, c, _achats[c.jeton]?.date ?? DateTime.now());
    await _ecrire();
    unawaited(prevenir());
  }

  /// Ramène sur ce téléphone les billets que le code reçu par e-mail donne le droit de voir.
  Future<List<Achat>> retrouver(String demande, String code) async {
    // Retrouvés ici, les billets renforcés quittent l'ancien téléphone.
    final cle = await Cle.laCle();
    final jetons = await _service.ouvrirRecherche(
      demande,
      code,
      cle: cle?.publique,
    );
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
    await garde.setInt(_cleHorloge, Horloge.decalage.inMilliseconds);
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
    _enLigne = {for (final e in agenda) e.slug};
    if (_achats.values.any(_attendu)) unawaited(reprendre());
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
  Future<Commande?> relire(Evenement e, Commande c) async {
    try {
      return await _retenir(e, c, await _service.etat(c.jeton));
    } on Refus {
      // Plus de billet à montrer : l'événement est peut-être annulé.
      final neuve = await _service.commande(c.jeton);
      if (!neuve.annulee) rethrow;
      await garder(e, neuve);
      return neuve;
    }
  }

  /// Garde ce que le site vient de dire de ces billets.
  Future<Commande?> _retenir(
    Evenement e,
    Commande c,
    Map<String, dynamic> etat,
  ) async {
    if ((etat['tickets'] as List).length != c.sieges.length) return null;
    // Le super admin a changé le type de billets : la commande est à relire en entier.
    final base = (etat['secured'] ?? false) == c.renforce
        ? c
        : await _service.commande(c.jeton);
    final neuve = base.avecEtat(etat);
    if (jsonEncode(neuve.json) == jsonEncode(c.json)) return null;
    await garder(e, neuve);
    return neuve;
  }

  // ---------- Billets renforcés ----------
  Future<Commande?> installer(
    Evenement e,
    Commande c,
    Cle cle, {
    String? demande,
    String? code,
  }) async => _retenir(
    e,
    c,
    await _service.installer(c.jeton, cle, demande: demande, code: code),
  );
  Future<(String, String)> demanderCode(Commande c) =>
      _service.demanderCode(c.jeton);
  Future<Commande?> envoyer(
    Evenement e,
    Commande c,
    Cle cle,
    Siege s,
    String email,
  ) async =>
      _retenir(e, c, await _service.envoyer(c.jeton, cle, s.ref!, email));
  Future<Commande?> reprendreEnvoi(
    Evenement e,
    Commande c,
    Cle cle,
    Siege s,
  ) async => _retenir(e, c, await _service.reprendre(c.jeton, cle, s.ref!));

  /// Demande la revente, puis relit l'état des billets.
  Future<Commande?> revendre(Evenement e, Commande c, Siege s) async {
    final cle = c.renforce ? await Cle.laCle() : null;
    await _service.revendre(c.jeton, cle, s.revente!.ref);
    return _retenir(e, c, await _service.etat(c.jeton));
  }

  Future<Commande?> retirerRevente(Evenement e, Commande c, Siege s) async {
    await _service.retirerRevente(c.jeton, s.revente!.ref);
    return _retenir(e, c, await _service.etat(c.jeton));
  }

  /// Demande le remboursement d'un billet assuré, puis relit l'état des billets.
  Future<Commande?> demanderRemboursement(
    Evenement e,
    Commande c,
    Siege s, {
    required String cas,
    required Piece piece,
    required String nom,
    required String note,
  }) async {
    final cle = c.renforce ? await Cle.laCle() : null;
    await _service.demanderRemboursement(
      c.jeton,
      cle,
      s.assurance!.ref,
      cas: cas,
      piece: piece,
      nom: nom,
      note: note,
    );
    return _retenir(e, c, await _service.etat(c.jeton));
  }

  Future<Commande?> annulerDemande(Evenement e, Commande c, Siege s) async {
    await _service.annulerDemande(c.jeton, s.assurance!.ref);
    return _retenir(e, c, await _service.etat(c.jeton));
  }

  // ---------- Messages du site ----------
  static const _clePush = 'push';
  Future<void> _file = Future.value();

  /// Le site saura prévenir ce téléphone. Chaque commande n'est donnée qu'une fois,
  /// puis de nouveau si elle est payée, si la sortie change ou si l'adresse change.
  Future<void> prevenir() => _file = _file.then((_) => _prevenir());
  Future<void> _prevenir() async {
    final push = _service.push;
    if (push == null) return;
    await charger();
    final suivis = [
      for (final a in _achats.values)
        if (a.evenement.debut.isAfter(DateTime.now()) &&
            const {'paid', 'pending', 'plan'}.contains(a.commande.statut))
          a,
    ];
    if (suivis.isEmpty) return;
    final adresse = await push.ouvrir(change: _service.adresseChangee)
        ? await push.adresse()
        : null;
    if (adresse == null) return;
    final garde = await SharedPreferences.getInstance();
    final faits = {...?garde.getStringList(_clePush)};
    final encore = <String>{};
    for (final a in suivis) {
      final c = a.commande;
      final fait = repere(
        '${c.jeton} ${c.statut} $adresse ${a.evenement.debut} ${a.evenement.lieu}',
      );
      if (!faits.contains(fait)) {
        try {
          await _service.prevenir(c.jeton, adresse, Push.plateforme);
        } catch (_) {
          continue; // Repris à la prochaine ouverture.
        }
      }
      encore.add(fait);
    }
    await garde.setStringList(_clePush, encore.toList());
  }

  /// Demande au téléphone le droit d'afficher les messages.
  Future<void> demanderMessages() async {
    if (_service.push != null) await _service.cloche.demander();
  }

  bool _reprise = false;

  /// Événements à venir vus en ligne la dernière fois ; vide, l'agenda n'est pas encore lu.
  Set<String>? _enLigne;

  /// Un billet dont l'événement a disparu de l'agenda, ou un remboursement en route.
  bool _attendu(Achat a) {
    if (a.commande.aRembourser) return !a.commande.rendu;
    // Un versement, le stock ou la date limite ont pu bouger.
    if (a.commande.enPlan || a.commande.payee && a.commande.suivie) {
      return true;
    }
    return a.commande.payee &&
        a.evenement.debut.isAfter(DateTime.now()) &&
        !(_enLigne?.contains(a.evenement.slug) ?? true);
  }

  /// Ce que le site dit maintenant de cette commande ; vide, rien de neuf.
  Future<Commande?> _nouvelle(Achat a) async {
    if (a.commande.payee && a.commande.suivie) {
      try {
        final c = a.commande.avecEtat(await _service.etat(a.commande.jeton));
        return jsonEncode(c.json) == jsonEncode(a.commande.json) ? null : c;
      } catch (_) {
        // Plus de billet à montrer : la commande dit pourquoi, ci-dessous.
      }
    }
    try {
      final c = await _service.commande(a.commande.jeton);
      return c.annulation == a.commande.annulation &&
              c.rendu == a.commande.rendu &&
              c.statut == a.commande.statut &&
              jsonEncode(c.json['plan']) == jsonEncode(a.commande.json['plan'])
          ? null
          : c;
    } catch (_) {
      return null;
    }
  }

  /// Demande au site ce que sont devenus les paiements restés sans réponse.
  Future<void> reprendre() async {
    if (_reprise) return;
    _reprise = true;
    try {
      await charger();
      var change = false;
      for (final a in _achats.values.toList()) {
        final jeton = a.commande.jeton;
        if (_attendu(a)) {
          final c = await _nouvelle(a);
          if (c != null) {
            _achats[jeton] = Achat(a.evenement, c, a.date);
            change = true;
          }
          continue;
        }
        if (a.commande.payee ||
            a.commande.arretee ||
            a.commande.aRembourser ||
            a.commande.annulee) {
          continue;
        }
        try {
          final c = await _service.commande(jeton);
          // Une confirmation peut arriver bien après la fin de la réservation.
          final vieux = DateTime.now().difference(a.date).inDays >= 3;
          if (_achats[jeton]?.commande.payee ?? true) continue;
          if (c.payee || c.enPlan || c.aRembourser || c.annulee) {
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
      unawaited(prevenir());
    }
  }
}
