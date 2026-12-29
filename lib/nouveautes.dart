import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'briques.dart';
import 'push.dart';
import 'service.dart';
import 'sortie.dart' show dire;
import 'theme.dart';
import 'langue.dart';

/// « Recevoir les nouveautés » : éteint au départ, rallumé ou éteint au même endroit.
/// Le site ne connaît ce téléphone que si son propriétaire l'a demandé.
class Nouveautes extends ChangeNotifier {
  Nouveautes(this._service) {
    _pret = _lire();
  }
  final Service _service;
  late final Future<void> _pret;

  /// Le choix gardé a été relu.
  Future<void> get pret => _pret;
  Future<void> _file = Future.value();
  bool active = false;

  static const _cle = 'nouveautes';

  /// Adresse que le site connaît ; elle reste tant qu'il n'a pas confirmé l'arrêt.
  static const _cleAdresse = 'nouveautes-adresse';

  Future<void> _lire() async {
    try {
      final g = await SharedPreferences.getInstance();
      active = g.getBool(_cle) ?? false;
      if (active) notifyListeners();
    } catch (_) {
      // Sans mémoire, le choix reste éteint.
    }
  }

  /// Rend faux si le téléphone refuse les notifications.
  Future<bool> basculer() async {
    await _pret;
    if (!active && !await _service.cloche.demander()) return false;
    active = !active;
    notifyListeners();
    final g = await SharedPreferences.getInstance();
    await g.setBool(_cle, active);
    unawaited(synchroniser());
    return true;
  }

  /// Dit au site ce qui a été choisi. Sans réseau, c'est repris à la prochaine ouverture.
  Future<void> synchroniser() => _file = _file.then((_) => _synchroniser());
  Future<void> _synchroniser() async {
    final push = _service.push;
    if (push == null) return;
    try {
      await _pret;
      final g = await SharedPreferences.getInstance();
      final connue = g.getString(_cleAdresse);
      if (active) {
        if (!await push.ouvrir(change: _service.adresseChangee)) return;
        final adresse = await push.adresse();
        if (adresse == null || adresse == connue) return;
        // Notée d'abord : si la réponse se perd, l'arrêt saura quoi retirer.
        await g.setString(_cleAdresse, '');
        await _service.suivreNouveautes(adresse, Push.plateforme);
        await g.setString(_cleAdresse, adresse);
      } else if (connue != null) {
        final adresse = connue.isEmpty ? await push.adresse() : connue;
        if (adresse == null) return;
        await _service.quitterNouveautes(adresse);
        await g.remove(_cleAdresse);
      }
    } catch (_) {
      // Repris à la prochaine ouverture.
    }
  }
}

/// Le réglage, discret, au bas de « Mes billets ».
class ChoixNouveautes extends StatelessWidget {
  const ChoixNouveautes(this.nouveautes, {super.key});
  final Nouveautes nouveautes;

  Future<void> _toucher(BuildContext context) async {
    final oui = await nouveautes.basculer();
    if (!oui && context.mounted) {
      dire(
        context,
        tr('Autorisez les notifications dans les réglages du téléphone.'),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: nouveautes,
    builder: (context, _) => MergeSemantics(
      child: Semantics(
        toggled: nouveautes.active,
        child: Appui(
          onTap: () => unawaited(_toucher(context)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                const Dessin(Icone.cloche, taille: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Recevoir les nouveautés'),
                        style: texte(14.5, gras: true),
                      ),
                      Text(
                        tr('Nouvelles sorties et offres.'),
                        style: texte(12.5, couleur: C.doux),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ExcludeSemantics(
                  child: IgnorePointer(
                    child: CupertinoSwitch(
                      value: nouveautes.active,
                      activeTrackColor: C.rouge,
                      onChanged: (_) {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
