import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'briques.dart';
import 'commande.dart';
import 'evenement.dart';
import 'langue.dart';
import 'service.dart';
import 'theme.dart';

// Paiement en plusieurs fois : le choix avant de payer, puis le suivi des versements.

String pourcent(num n) =>
    '${n == n.roundToDouble() ? n.round() : '$n'.replaceAll('.', langue == 'fr' ? ',' : '.')} %';

/// « samedi 6 février à 20 h 00 ».
String limite(DateTime d) {
  final jour = dateLongue(d);
  return tr('{0} à {1}', [
    langue == 'fr' ? jour.toLowerCase() : jour,
    heure(d),
  ]);
}

/// Une règle de remboursement en une phrase.
String _rendu(Rendu r, num frais) {
  if (r.part == 0) return tr('Rien n’est rendu.');
  if (r.part == 100) {
    return r.moinsFrais && frais > 0
        ? tr('Tout est rendu, moins {0} de frais de paiement.', [
            pourcent(frais),
          ])
        : tr('Tout est rendu.');
  }
  return r.moinsFrais && frais > 0
      ? tr('{0} rendus, moins {1} de frais de paiement.', [
          pourcent(r.part),
          pourcent(frais),
        ])
      : tr('{0} rendus.', [pourcent(r.part)]);
}

/// En une fois, ou en plusieurs fois.
class FaconDePayer extends StatelessWidget {
  const FaconDePayer(
    this.commande, {
    super.key,
    required this.plusieurs,
    required this.change,
  });
  final Commande commande;
  final bool plusieurs;
  final ValueChanged<bool> change;

  @override
  Widget build(BuildContext context) {
    Widget tuile(String nom, String detail, bool la) => Expanded(
      child: Appui(
        choisi: plusieurs == la,
        onTap: () => change(la),
        child: AnimatedContainer(
          duration: Duration(milliseconds: calme(context) ? 0 : 250),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: plusieurs == la ? C.choix : C.poudre,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nom,
                style: titre(
                  17,
                  hauteur: 1.2,
                  couleur: plusieurs == la ? C.surChoix : null,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                detail,
                style: texte(
                  13.5,
                  couleur: plusieurs == la ? C.surChoix : C.doux,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          tuile(tr('En une fois'), francs(commande.total), false),
          tuile(
            tr('En plusieurs fois'),
            tr('{0} maintenant', [francs(commande.offre!.premier)]),
            true,
          ),
        ],
      ),
    );
  }
}

/// Ce que le client accepte, avant de payer comme pendant le suivi.
class LesConditions extends StatelessWidget {
  const LesConditions(this.c, {super.key});
  final Conditions c;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (nom, sens) in [
        (tr('Date limite'), tr('Payez tout avant le {0}.', [limite(c.fin)])),
        (
          tr('Versements'),
          tr('{0} au plus, quand vous voulez, au moins {1} chacun.', [
            c.fois,
            francs(c.minimum),
          ]),
        ),
        (
          tr('Votre place'),
          c.gardee
              ? tr('Elle est gardée pour vous jusqu’à la date limite.')
              : tr(
                  'Elle n’est pas réservée. Les autres peuvent acheter pendant que vous payez. Nous vous prévenons quand les billets s’épuisent.',
                ),
        ),
        (tr('Si vous arrêtez'), _rendu(c.rendu('quit'), c.frais)),
        (tr('Date dépassée'), _rendu(c.rendu('late'), c.frais)),
        if (!c.gardee)
          (tr('Plus de billets'), _rendu(c.rendu('soldout'), c.frais)),
        (tr('Événement annulé'), _rendu(c.rendu('cancelled'), c.frais)),
        (
          tr('Événement reporté'),
          '${tr('Vous gardez vos versements, ou vous êtes remboursé.')} ${_rendu(c.rendu('postponed'), c.frais)}',
        ),
      ])
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: C.voile(0x1F))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(nom, style: texte(13, couleur: C.doux)),
              const SizedBox(height: 2),
              Text(sens, style: texte(14.5, hauteur: 1.35)),
            ],
          ),
        ),
    ],
  );
}

/// « J'ai lu ces conditions » : obligatoire avant le premier versement.
class Accord extends StatelessWidget {
  const Accord({
    super.key,
    required this.oui,
    required this.faux,
    required this.change,
  });
  final bool oui, faux;
  final ValueChanged<bool> change;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: oui,
    child: Appui(
      onTap: () => change(!oui),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: oui ? C.rouge : C.carte,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: oui || faux ? C.accent : C.doux,
                  width: 2,
                ),
              ),
              child: oui
                  ? const Dessin(
                      Icone.coche,
                      taille: 16,
                      trait: 3,
                      couleur: Colors.white,
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                tr('J’ai lu ces conditions et je les accepte.'),
                style: texte(
                  14.5,
                  gras: true,
                  couleur: faux && !oui ? C.accent : null,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// La barre des versements.
class Jauge extends StatelessWidget {
  const Jauge(this.part, {super.key, this.hauteur = 12});
  final double part, hauteur;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Container(
        height: hauteur,
        color: C.poudre,
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder(
          tween: Tween(begin: calme(context) ? part : 0.0, end: part),
          duration: const Duration(milliseconds: 900),
          curve: douceur,
          builder: (_, p, _) => FractionallySizedBox(
            widthFactor: p.clamp(0, 1),
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: C.accent,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Où en est le client : ce qui reste, la date limite, et ce qu'il risque.
class Avancement extends StatelessWidget {
  const Avancement(this.commande, {super.key, required this.places});
  final Commande commande;
  final String places;

  @override
  Widget build(BuildContext context) {
    final p = commande.plan!, tenue = p.tenueJusqua;
    final (String fort, String suite, bool alerte) = tenue != null
        ? (
            tr('Vos places sont gardées quelques minutes.'),
            '$places. ${tr('Payez le reste maintenant.')}',
            false,
          )
        : p.conditions.gardee
        ? (tr('Votre place est gardée jusqu’à la date limite.'), '', false)
        : (
            tr('Votre place n’est pas réservée.'),
            [
              for (final (nom, n) in p.stock)
                n > 1
                    ? tr('Il reste {0} billets « {1} ».', [n, nom])
                    : tr('Il reste {0} billet « {1} ».', [n, nom]),
            ].join(' '),
            true,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Reste à payer'), style: texte(15, couleur: C.doux)),
        FittedBox(child: Text(francs(p.reste), style: titre(48, hauteur: 1.1))),
        Text(
          tr('avant le {0}', [limite(p.conditions.fin)]),
          style: texte(15, gras: true),
        ),
        const SizedBox(height: 16),
        Jauge(p.verse / (p.verse + p.reste)),
        const SizedBox(height: 8),
        Text(
          '${tr('Payé {0} sur {1}', [francs(p.verse), francs(commande.total)])} · ${p.encore > 1 ? tr('{0} versements possibles', [p.encore]) : tr('{0} versement possible', [p.encore])}',
          style: texte(13.5, couleur: C.doux),
        ),
        const SizedBox(height: 14),
        Semantics(
          liveRegion: true,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: alerte ? C.bandeau : C.poudre,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text.rich(
              TextSpan(
                text: fort,
                style: TextStyle(fontWeight: FontWeight.w600),
                children: [
                  if (suite.isNotEmpty)
                    TextSpan(
                      text: ' $suite',
                      style: const TextStyle(fontWeight: FontWeight.w400),
                    ),
                ],
              ),
              style: texte(14.5, couleur: alerte ? Colors.white : null),
            ),
          ),
        ),
      ],
    );
  }
}

/// Sous les moyens de paiement : l'historique, les conditions, arrêter ou garder.
class SuiteDuPlan extends StatefulWidget {
  const SuiteDuPlan(
    this.commande, {
    super.key,
    required this.service,
    required this.fait,
    required this.accueil,
  });
  final Commande commande;
  final Service service;
  final ValueChanged<Commande> fait;
  final VoidCallback accueil;

  @override
  State<SuiteDuPlan> createState() => _SuiteDuPlanState();
}

class _SuiteDuPlanState extends State<SuiteDuPlan> {
  bool _occupe = false, _sur = false, _conditions = false;
  String _erreur = '';

  Future<void> _geste(Future<Commande> Function(String) quoi) async {
    setState(() {
      _occupe = true;
      _erreur = '';
    });
    try {
      final c = await quoi(widget.commande.jeton);
      if (mounted) widget.fait(c);
    } on Refus catch (r) {
      _erreur = r.message;
    } catch (_) {
      _erreur = tr('Pas de connexion. Réessayez dans un instant.');
    }
    if (mounted) setState(() => _occupe = _sur = false);
  }

  /// Un arrêt ne se défait pas : un deuxième appui le confirme.
  void _arreter() {
    if (_sur) {
      unawaited(_geste(widget.service.arreter));
    } else {
      HapticFeedback.heavyImpact();
      setState(() => _sur = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.commande.plan!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.reporte) ...[
          Text(tr('L’événement est reporté.'), style: titre(22)),
          const SizedBox(height: 6),
          Text(
            tr(
              'Gardez vos versements pour la nouvelle date, ou soyez remboursé de {0}.',
              [francs(p.rendrait)],
            ),
            style: texte(15, couleur: C.doux),
          ),
          const SizedBox(height: 14),
          Bouton(
            tr('Je garde'),
            onTap: _occupe
                ? null
                : () => unawaited(_geste(widget.service.garderPlan)),
          ),
          const SizedBox(height: 10),
          Bouton(
            _sur ? tr('Appuyez encore pour confirmer') : tr('Me rembourser'),
            clair: true,
            onTap: _occupe ? null : _arreter,
          ),
          const SizedBox(height: 26),
        ],
        Text(tr('Mes versements'), style: titre(22)),
        const SizedBox(height: 6),
        for (final v in p.versements)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${dateCourte(v.date)}, ${v.moyen}',
                    style: texte(14.5, couleur: C.doux),
                  ),
                ),
                Text(francs(v.somme), style: titre(17)),
              ],
            ),
          ),
        const SizedBox(height: 14),
        Appui(
          onTap: () => setState(() => _conditions = !_conditions),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Expanded(child: Text(tr('Les conditions'), style: titre(18))),
                Text(
                  _conditions ? '−' : '+',
                  style: titre(24, couleur: C.accent),
                ),
              ],
            ),
          ),
        ),
        if (_conditions) LesConditions(p.conditions),
        const SizedBox(height: 14),
        Bouton(tr('Retour à l’accueil'), onTap: widget.accueil),
        // Arrêter reste possible, mais loin du doigt et sans attirer l'œil.
        if (!p.reporte) ...[
          const SizedBox(height: 26),
          Divider(height: 1, color: C.trait),
          const SizedBox(height: 18),
          Text(
            tr(
              'Si vous arrêtez, vous récupérez {0} sur les {1} versés, et votre commande est annulée.',
              [francs(p.rendrait), francs(p.verse)],
            ),
            textAlign: TextAlign.center,
            style: texte(14, couleur: C.doux),
          ),
          Appui(
            onTap: _occupe ? null : _arreter,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              child: Text(
                _sur
                    ? tr('Appuyez encore pour confirmer')
                    : tr('Arrêter mon paiement'),
                textAlign: TextAlign.center,
                style: texte(15, gras: true, couleur: _sur ? C.alerte : C.vin),
              ),
            ),
          ),
        ],
        if (_erreur.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _erreur,
                style: texte(14, gras: true, couleur: C.alerte),
              ),
            ),
          ),
      ],
    );
  }
}

/// Pourquoi le paiement s'est arrêté avant la fin.
String motifArret(Commande c) => switch (c.plan?.arret) {
  'soldout' => tr('Il n’y a plus assez de billets.'),
  'late' => tr('La date limite est passée.'),
  'postponed' => tr('L’événement a été reporté.'),
  _ => tr('Votre paiement est arrêté.'),
};
