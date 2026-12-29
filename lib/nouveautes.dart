import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'briques.dart';
import 'push.dart';
import 'service.dart';
import 'langue.dart';
import 'verrou.dart' show LigneReglage;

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

  /// La question n'a encore jamais eu de réponse.
  Future<bool> get jamaisRepondu async =>
      !(await SharedPreferences.getInstance()).containsKey(_cle);

  Future<void> refuser() async =>
      (await SharedPreferences.getInstance()).setBool(_cle, false);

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

/// L'interrupteur, dans les réglages.
class ChoixNouveautes extends StatefulWidget {
  const ChoixNouveautes(this.nouveautes, {super.key});
  final Nouveautes nouveautes;

  @override
  State<ChoixNouveautes> createState() => _ChoixNouveautesState();
}

class _ChoixNouveautesState extends State<ChoixNouveautes> {
  bool _refuse = false;

  Future<void> _toucher() async {
    final oui = await widget.nouveautes.basculer();
    if (mounted) setState(() => _refuse = !oui);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.nouveautes,
    builder: (context, _) => LigneReglage(
      icone: Icone.cloche,
      nom: tr('Recevoir les nouveautés'),
      detail: tr('Nouvelles sorties et offres.'),
      souci: _refuse
          ? tr('Autorisez les notifications dans les réglages du téléphone.')
          : null,
      actif: widget.nouveautes.active,
      onTap: () => unawaited(_toucher()),
    ),
  );
}
