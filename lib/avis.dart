import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'briques.dart';
import 'commande.dart';
import 'evenement.dart';
import 'langue.dart';
import 'push.dart';
import 'service.dart';
import 'sortie.dart';
import 'talon.dart';
import 'theme.dart';

/// Comme sur le site : ouvert quatre heures après le début, pendant soixante jours.
bool avisPossible(Evenement e, Commande c) {
  final depuis = DateTime.now().difference(e.debut);
  return c.payee &&
      c.restantes > 0 &&
      depuis >= const Duration(hours: 4) &&
      depuis < const Duration(days: 60);
}

/// Les notes données depuis ce téléphone, pour les montrer sans réseau.
class LesAvis extends ChangeNotifier {
  LesAvis(this._service);
  final Service _service;
  static const _cle = 'avis';
  final _notes = <String, int>{};
  Future<void>? _lecture;

  int? note(Commande c) => _notes[repere(c.jeton)];

  Future<void> charger() => _lecture ??= () async {
    final garde = await SharedPreferences.getInstance();
    try {
      final j = jsonDecode(garde.getString(_cle) ?? '{}') as Map;
      for (final MapEntry(:key, :value) in j.entries) {
        _notes.putIfAbsent(key as String, () => value as int);
      }
    } catch (_) {
      // Illisible : les notes reviendront du site.
    }
    if (_notes.isNotEmpty) notifyListeners();
  }();

  Future<Map<String, dynamic>> lire(Commande c) async =>
      _retenir(c, await _service.avis(c.jeton));
  Future<Map<String, dynamic>> donner(Commande c, int note, String mot) async =>
      _retenir(c, await _service.avis(c.jeton, note, mot));

  Future<Map<String, dynamic>> _retenir(
    Commande c,
    Map<String, dynamic> j,
  ) async {
    await charger();
    final n = (j['review'] as Map?)?['rating'] as int?;
    if (n != null && note(c) != n) {
      _notes[repere(c.jeton)] = n;
      notifyListeners();
      await (await SharedPreferences.getInstance()).setString(
        _cle,
        jsonEncode(_notes),
      );
    }
    return j;
  }
}

/// Sous un billet passé : « Donner mon avis », ou la note déjà donnée.
class DonnerAvis extends StatelessWidget {
  const DonnerAvis(this.avis, this.evenement, this.commande, {super.key});
  final LesAvis avis;
  final Evenement evenement;
  final Commande commande;

  @override
  Widget build(BuildContext context) {
    unawaited(avis.charger());
    return ListenableBuilder(
      listenable: avis,
      builder: (context, _) {
        final n = avis.note(commande);
        return Appui(
          onTap: () => unawaited(
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              backgroundColor: C.carte,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              builder: (_) => _FeuilleAvis(avis, evenement, commande),
            ),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Dessin(Icone.etoile, taille: 20, plein: n != null),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    n == null
                        ? tr('Donner mon avis')
                        : tr('Votre note : {0} sur 5', [n]),
                    style: texte(15, gras: true, couleur: C.accent),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FeuilleAvis extends StatefulWidget {
  const _FeuilleAvis(this.avis, this.evenement, this.commande);
  final LesAvis avis;
  final Evenement evenement;
  final Commande commande;

  @override
  State<_FeuilleAvis> createState() => _FeuilleAvisState();
}

class _FeuilleAvisState extends State<_FeuilleAvis> {
  final _mot = TextEditingController();
  int _note = 0;
  bool _charge = true, _occupe = false, _deja = false;

  /// Ce qui empêche de donner un avis, dit par le site.
  String _ferme = '', _erreur = '';

  @override
  void initState() {
    super.initState();
    unawaited(_lire());
  }

  @override
  void dispose() {
    _mot.dispose();
    super.dispose();
  }

  Future<void> _lire() async {
    try {
      final j = await widget.avis.lire(widget.commande);
      if (!mounted) return;
      final a = j['review'] as Map?;
      setState(() {
        _charge = false;
        _deja = a != null;
        _note = a?['rating'] as int? ?? 0;
        _mot.text = a?['comment'] as String? ?? '';
        _ferme = switch (j['state']) {
          'open' => '',
          'soon' => tr('Vous pourrez donner votre avis après l’événement.'),
          'closed' => tr('Il est trop tard pour donner ou changer cet avis.'),
          _ => tr('Seules les personnes venues peuvent donner leur avis.'),
        };
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _charge = false;
        _ferme = _panne(e);
      });
    }
  }

  static String _panne(Object e) => e is Refus
      ? e.message
      : tr('Pas de connexion. Réessayez dans un instant.');

  Future<void> _envoyer() async {
    if (_occupe) return;
    if (_note == 0) {
      setState(() => _erreur = tr('Choisissez une note de 1 à 5 étoiles.'));
      return;
    }
    setState(() {
      _occupe = true;
      _erreur = '';
    });
    try {
      await widget.avis.donner(widget.commande, _note, _mot.text.trim());
      if (!mounted) return;
      dire(context, tr('Merci ! Votre avis est enregistré.'));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _occupe = false;
        _erreur = _panne(e);
      });
    }
  }

  static String _dit(int n) => switch (n) {
    1 => tr('Décevant'),
    2 => tr('Moyen'),
    3 => tr('Bien'),
    4 => tr('Très bien'),
    5 => tr('Inoubliable'),
    _ => '',
  };

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      24,
      20,
      MediaQuery.viewInsetsOf(context).bottom +
          MediaQuery.paddingOf(context).bottom +
          20,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Comment était {0} ?', [widget.evenement.nom]),
          textAlign: TextAlign.center,
          style: titre(24),
        ),
        const SizedBox(height: 18),
        if (_charge)
          Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Navette())
        else if (_ferme.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              _ferme,
              textAlign: TextAlign.center,
              style: texte(15, couleur: C.doux),
            ),
          )
        else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var n = 1; n <= 5; n++)
                Appui(
                  label: n == 1
                      ? tr('1 étoile, {0}', [_dit(n)])
                      : tr('{0} étoiles, {1}', [n, _dit(n)]),
                  choisi: n == _note,
                  creux: .85,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _note = n;
                      _erreur = '';
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: Dessin(
                      Icone.etoile,
                      taille: 40,
                      plein: n <= _note,
                      couleur: n <= _note ? C.accent : C.voile(0x55),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _dit(_note),
            textAlign: TextAlign.center,
            style: titre(18, couleur: C.accent),
          ),
          const SizedBox(height: 16),
          Text(tr('Un mot de plus (facultatif)'), style: texte(14, gras: true)),
          const SizedBox(height: 7),
          TextField(
            controller: _mot,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            style: texte(16),
            cursorColor: C.accent,
            decoration: InputDecoration(
              counterText: '',
              filled: true,
              fillColor: C.poudre,
              contentPadding: const EdgeInsets.all(16),
              enabledBorder: _bord(Colors.transparent),
              focusedBorder: _bord(C.vin),
            ),
          ),
          if (_erreur.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _erreur,
                  style: texte(13.5, gras: true, couleur: C.accent),
                ),
              ),
            ),
          const SizedBox(height: 16),
          Bouton(
            _deja ? tr('Changer mon avis') : tr('Envoyer mon avis'),
            onTap: _occupe ? null : () => unawaited(_envoyer()),
          ),
          const SizedBox(height: 10),
          Text(
            tr('L’organisateur lit votre avis sans voir votre nom.'),
            textAlign: TextAlign.center,
            style: texte(12.5, couleur: C.doux),
          ),
        ],
      ],
    ),
  );

  static OutlineInputBorder _bord(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: c, width: 2),
  );
}
