import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'briques.dart';
import 'ecran.dart';
import 'service.dart';
import 'theme.dart';
import 'langue.dart';
import 'verrou.dart' show question;

/// Invite à accepter les notifications à l'arrivée dans l'app, puis tous les trois jours
/// tant que le téléphone les refuse. Une fois acceptées, demande si l'on veut aussi être
/// prévenu des nouveaux événements.
class Invitation {
  Invitation(this._service, {DateTime Function()? heure})
    : _heure = heure ?? DateTime.now;
  final Service _service;
  final DateTime Function() _heure;

  static const attente = Duration(hours: 72);
  static const _cle = 'invitation-notifications';

  /// L'acheteur est parti dans les réglages du téléphone : on regarde à son retour.
  bool _reglages = false;

  Future<bool> _due() async {
    final g = await SharedPreferences.getInstance();
    final d = g.getInt(_cle);
    if (d == null) return true;
    final ecart = _heure().difference(DateTime.fromMillisecondsSinceEpoch(d));
    // Une date à venir : l'heure du téléphone a été changée.
    return ecart.isNegative || ecart >= attente;
  }

  /// `libre` : l'accueil est devant, rien d'autre n'est ouvert. Vrai si une feuille a été montrée.
  Future<bool> proposer(BuildContext context, bool Function() libre) async {
    var vue = false;
    try {
      final cloche = _service.cloche;
      final permis = await cloche.permise();
      if (_reglages) {
        _reglages = false;
        if (permis != true || !context.mounted) return false;
      }
      if (permis == true) {
        return context.mounted && await _demanderNouveautes(context, libre);
      }
      if (permis != false || !await _due()) return false;
      // Le temps de voir l'agenda.
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!context.mounted || !libre()) return false;
      final dejaVue = await cloche.dejaDemandee();
      final g = await SharedPreferences.getInstance();
      await g.setInt(_cle, _heure().millisecondsSinceEpoch);
      if (!context.mounted) return false;
      vue = true;
      final oui = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        // La première fois, Apple veut que la question du téléphone suive toujours.
        isDismissible: dejaVue,
        enableDrag: dejaVue,
        backgroundColor: C.carte,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (_) => PopScope(
          canPop: dejaVue,
          child: _Feuille(reglages: dejaVue),
        ),
      );
      if (oui != true) return true;
      if (dejaVue) {
        // Le téléphone ne repose pas sa question : il faut passer par ses réglages.
        _reglages = await ouvrirReglages();
      } else if (await cloche.demander() && context.mounted) {
        await _demanderNouveautes(context, libre);
      }
    } catch (_) {
      // Une invitation manquée ne doit jamais gêner l'app.
    }
    return vue;
  }

  /// Une seule fois, avec un oui ou un non : Apple demande un accord clair.
  Future<bool> _demanderNouveautes(
    BuildContext context,
    bool Function() libre,
  ) async {
    final n = _service.nouveautes;
    await n.pret;
    if (!await n.jamaisRepondu) return false;
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!context.mounted || !libre()) return false;
    final oui = await question(
      context,
      icone: Icone.cloche,
      nom: tr('Être prévenu des nouveaux événements ?'),
      detail: tr(
        'Un message quand une nouvelle sortie arrive sur 8Tickets. Vous pouvez le couper dans les réglages de « Mes billets ».',
      ),
      oui: tr('Oui, me prévenir'),
    );
    if (oui == true) {
      if (!n.active) await n.basculer();
    } else {
      await n.refuser();
    }
    return true;
  }
}

class _Feuille extends StatelessWidget {
  const _Feuille({required this.reglages});
  final bool reglages;

  @override
  Widget build(BuildContext context) {
    Widget ligne(Icone icone, String nom, String detail) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Dessin(icone, taille: 24, couleur: C.accent),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nom, style: texte(15, gras: true)),
                Text(detail, style: texte(13.5, couleur: C.doux)),
              ],
            ),
          ),
        ],
      ),
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        26,
        20,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Activez les notifications'), style: titre(26)),
          const SizedBox(height: 20),
          ligne(
            Icone.billet,
            tr('Vos billets'),
            tr('Billet prêt, QR code arrivé, date ou lieu changés.'),
          ),
          ligne(
            Icone.cloche,
            tr('Vos sorties préférées'),
            tr('Un rappel avant celles que vous avez mises en favori.'),
          ),
          const SizedBox(height: 6),
          Bouton(
            reglages ? tr('Ouvrir les réglages') : tr('Continuer'),
            onTap: () => Navigator.of(context).pop(true),
          ),
          if (reglages) ...[
            const SizedBox(height: 10),
            Bouton(
              tr('Plus tard'),
              clair: true,
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ],
      ),
    );
  }
}
