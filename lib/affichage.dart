import 'dart:async';

import 'package:flutter/material.dart';

import 'briques.dart';
import 'langue.dart';
import 'nouveautes.dart';
import 'reglages.dart';
import 'service.dart';
import 'theme.dart';
import 'verrou.dart';

String _mode(Mode m) => switch (m) {
  Mode.auto => tr('Automatique'),
  Mode.clair => tr('Clair'),
  Mode.sombre => tr('Sombre'),
};

/// Chaque langue s'écrit dans sa langue : on la retrouve même si l'app parle l'autre.
String _parler(Parler p) => switch (p) {
  Parler.auto => tr('Automatique'),
  Parler.fr => 'Français',
  Parler.en => 'English',
};

/// Le bouton rond en face du titre « Mes billets ». Il ouvre tous les réglages de l'app.
class BoutonReglages extends StatelessWidget {
  const BoutonReglages(this.service, {super.key});
  final Service service;

  @override
  Widget build(BuildContext context) => Appui(
    label: tr('Réglages'),
    creux: .9,
    onTap: () => unawaited(
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: C.carte,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (_) => _Feuille(service),
      ),
    ),
    child: Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: C.poudre, shape: BoxShape.circle),
      child: const Dessin(Icone.reglages),
    ),
  );
}

class _Feuille extends StatelessWidget {
  const _Feuille(this.service);
  final Service service;

  @override
  Widget build(BuildContext context) {
    final r = LesReglages.de(context)!;
    return ColoredBox(
      color: Colors.transparent,
      child: DecoratedBox(
        // La feuille garde la couleur de son ouverture : on la repeint nous-mêmes.
        decoration: BoxDecoration(
          color: C.carte,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr('Réglages'), style: titre(26)),
                const SizedBox(height: 10),
                ChoixNouveautes(service.nouveautes),
                ChoixVerrou(service.verrou),
                const SizedBox(height: 14),
                Text(tr('Apparence'), style: texte(14, gras: true)),
                const SizedBox(height: 8),
                _Trois([
                  for (final m in Mode.values)
                    (_mode(m), m == r.mode, () => unawaited(r.choisirMode(m))),
                ]),
                const SizedBox(height: 20),
                Text(tr('Langue'), style: texte(14, gras: true)),
                const SizedBox(height: 8),
                _Trois([
                  for (final p in Parler.values)
                    (
                      _parler(p),
                      p == r.parler,
                      () => unawaited(r.choisirLangue(p)),
                    ),
                ]),
                const SizedBox(height: 14),
                Text(
                  tr(
                    'Automatique suit votre téléphone. Les textes des organisateurs restent dans leur langue.',
                  ),
                  style: texte(13, couleur: C.doux),
                ),
                const SizedBox(height: 8),
                const Center(child: LiensLegaux()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Trois choix côte à côte, comme la barre du bas.
class _Trois extends StatelessWidget {
  const _Trois(this.choix);
  final List<(String, bool, VoidCallback)> choix;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: C.poudre,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      children: [
        for (final (nom, ici, toucher) in choix)
          Expanded(
            child: Appui(
              choisi: ici,
              onTap: toucher,
              child: AnimatedContainer(
                duration: Duration(milliseconds: calme(context) ? 0 : 250),
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: ici ? C.rouge : C.rouge.withAlpha(0),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    nom,
                    style: texte(
                      14.5,
                      gras: true,
                      couleur: ici ? Colors.white : C.vin,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
