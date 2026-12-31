import 'dart:async';

import 'package:flutter/material.dart';

import 'briques.dart';
import 'evenement.dart';
import 'favoris.dart';
import 'revente.dart';
import 'scene.dart';
import 'theme.dart';
import 'langue.dart';

/// Petit message en bas de l'écran.
void dire(BuildContext context, String mots) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.bandeau,
      shape: const StadiumBorder(),
      duration: const Duration(milliseconds: 2600),
      content: Text(
        mots,
        textAlign: TextAlign.center,
        style: texte(14, couleur: Colors.white, gras: true),
      ),
    ),
  );

/// Garde une sortie et promet son rappel.
class Coeur extends StatelessWidget {
  const Coeur(
    this.evenement, {
    super.key,
    required this.favoris,
    this.taille = 44,
  });
  final Evenement evenement;
  final Favoris favoris;
  final double taille;

  Future<void> _toucher(BuildContext context) async {
    final e = evenement, garde = !favoris.contient(e);
    final oui = await favoris.basculer(e);
    if (!garde || !context.mounted) return;
    dire(
      context,
      !oui
          ? tr('Gardé. Pour être prévenu, autorisez les notifications.')
          : !e.venteOuverte && e.ouverture != null
          ? tr('Gardé. Rappel à l’ouverture de la vente.')
          : veille(e).isAfter(DateTime.now())
          ? tr('Gardé. Rappel la veille à {0} h.', [heureVeille])
          : tr('Gardé dans vos favoris.'),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: favoris,
    builder: (context, _) {
      final oui = favoris.contient(evenement);
      return Appui(
        label: oui
            ? tr('Retirer {0} des favoris', [evenement.nom])
            : tr('Garder {0}', [evenement.nom]),
        choisi: oui,
        creux: .8,
        onTap: () => unawaited(_toucher(context)),
        child: Container(
          width: taille,
          height: taille,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: C.carte,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 14,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: TweenAnimationBuilder<double>(
            key: ValueKey(oui),
            tween: Tween(begin: calme(context) ? 1 : .5, end: 1),
            duration: const Duration(milliseconds: 450),
            curve: ressort,
            builder: (_, k, dessin) => Transform.scale(scale: k, child: dessin),
            child: Dessin(
              Icone.coeur,
              taille: taille * .5,
              couleur: oui ? C.accent : C.vin,
              plein: oui,
            ),
          ),
        ),
      );
    },
  );
}

/// « Bientôt complet », « Nouveau », « Vente fermée »…
class Etiquette extends StatelessWidget {
  const Etiquette(this.mots, {super.key, this.pleine = false});
  final String mots;

  /// Bande sur toute la largeur, sous une petite affiche.
  final bool pleine;

  @override
  Widget build(BuildContext context) {
    final (fond, encre) = mots == tr('Bientôt complet')
        ? (C.rouge, Colors.white)
        : mots == tr('Nouveau')
        ? (Colors.white, C.rouge)
        : (const Color(0xE61C0408), Colors.white);
    return Container(
      width: pleine ? double.infinity : null,
      height: 28,
      padding: EdgeInsets.symmetric(horizontal: pleine ? 7 : 12),
      alignment: pleine ? Alignment.center : null,
      decoration: BoxDecoration(
        color: fond,
        borderRadius: pleine ? null : BorderRadius.circular(99),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          mots,
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: texte(12, couleur: encre, gras: true, hauteur: 1.2),
        ),
      ),
    );
  }
}

/// La carte des listes : petite affiche à gauche, l'essentiel à droite.
class CarteSortie extends StatelessWidget {
  const CarteSortie(
    this.evenement, {
    super.key,
    required this.favoris,
    required this.ouvrir,
    this.reventes,
    this.rang = 0,
    this.vol = true,
    this.date = false,
  });
  final Evenement evenement;
  final Favoris favoris;
  final VoidCallback ouvrir;
  final int rang;

  /// Complète, mais des billets sont en revente : combien, et dès quel prix.
  final (int, int)? reventes;

  /// L'affiche s'envole vers la fiche.
  final bool vol;

  /// Écrit la date, quand elle n'est pas déjà à côté de la carte.
  final bool date;

  @override
  Widget build(BuildContext context) {
    final e = evenement, mots = e.etiquette;
    final affiche = Affiche(
      e,
      largeur: 80,
      hauteur: 112,
      arrondi: 7,
      depart: (rang * .23) % 1,
    );
    return Stack(
      children: [
        Appui(
          label: [
            e.nom,
            tr('{0} à {1}', [dateLongue(e.jour), heure(e.debut)]),
            e.lieu,
            ?mots,
            if (reventes case final r?) EnRevente.mots(r),
          ].join(', '),
          onTap: ouvrir,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: C.carte,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(color: C.voile(0x1A), spreadRadius: 1),
                BoxShadow(
                  color: Color(0x142A060C),
                  blurRadius: 26,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AvecTeintes(
                    e,
                    key: ValueKey(e.slug),
                    builder: (_, t) => AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      width: 104,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: const Alignment(-.4, -1),
                          end: const Alignment(.6, 2),
                          colors: [t.fond, C.nuit],
                        ),
                      ),
                      child: Column(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Center(
                                child: vol
                                    ? VolAffiche(e, child: affiche)
                                    : affiche,
                              ),
                            ),
                          ),
                          if (mots != null) Etiquette(mots, pleine: true),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${date ? dateCourte(e.jour) : tr(e.genre)} · ${heure(e.debut)}',
                            style: texte(12, couleur: C.doux, gras: true),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            e.nom,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: titre(18),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${e.lieu}, ${e.commune}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: texte(12.5, couleur: C.doux, hauteur: 1.3),
                          ),
                          const SizedBox(height: 6),
                          const Spacer(),
                          // La place du cœur, posé par-dessus la carte.
                          Container(
                            constraints: const BoxConstraints(minHeight: 40),
                            padding: const EdgeInsets.only(right: 46),
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: reventes == null
                                  ? PrixDes(e)
                                  : EnRevente(reventes!),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(right: 10, bottom: 10, child: Coeur(e, favoris: favoris)),
      ],
    );
  }
}

/// L'événement à la une : l'affiche en grand, sous les projecteurs.
class CarteUne extends StatelessWidget {
  const CarteUne(
    this.evenement, {
    super.key,
    required this.favoris,
    required this.ouvrir,
    this.reventes,
  });
  final Evenement evenement;
  final Favoris favoris;
  final VoidCallback ouvrir;
  final (int, int)? reventes;

  @override
  Widget build(BuildContext context) {
    final e = evenement, mots = e.etiquette;
    const haut = 26.0, affiche = 206.0;
    return Stack(
      children: [
        Appui(
          label: [
            tr('À la une'),
            e.nom,
            tr('{0} à {1}', [dateLongue(e.jour), heure(e.debut)]),
            e.lieu,
            ?mots,
            if (reventes case final r?) EnRevente.mots(r),
          ].join(', '),
          onTap: ouvrir,
          child: AvecTeintes(
            e,
            key: ValueKey(e.slug),
            builder: (context, t) => AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [t.fond, Color.lerp(t.fond, C.nuit, .6)!, C.nuit],
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x402A060C),
                    blurRadius: 30,
                    offset: Offset(0, 16),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Lumieres(accent: t.accent, sol: haut + affiche),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: haut),
                      Center(
                        child: VolAffiche(
                          e,
                          child: Affiche(
                            e,
                            largeur: 230,
                            hauteur: affiche,
                            depart: .4,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${dateCourte(e.jour)} · ${heure(e.debut)}',
                              style: texte(
                                13.5,
                                couleur: const Color(0xE6FFFFFF),
                                gras: true,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              e.nom,
                              style: titre(28, couleur: Colors.white),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '${e.lieu}, ${e.commune}',
                              style: texte(
                                13.5,
                                couleur: const Color(0xCCFFFFFF),
                                hauteur: 1.3,
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                runSpacing: 10,
                                children: [
                                  if (reventes == null)
                                    PrixDes(e, clair: true)
                                  else
                                    EnRevente(reventes!),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: C.rouge,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          tr('Découvrir'),
                                          style: titre(
                                            15.5,
                                            couleur: Colors.white,
                                            hauteur: 1.2,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Dessin(
                                          Icone.fleche,
                                          taille: 18,
                                          couleur: Colors.white,
                                          trait: 2.4,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    left: 14,
                    top: 14,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 28,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: const Color(0x33FFFFFF),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              tr('À la une'),
                              textScaler: TextScaler.noScaling,
                              style: texte(
                                12,
                                couleur: Colors.white,
                                gras: true,
                                hauteur: 1.2,
                              ),
                            ),
                          ),
                        ),
                        if (mots != null) ...[
                          const SizedBox(height: 6),
                          Etiquette(mots),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(right: 12, top: 12, child: Coeur(e, favoris: favoris)),
      ],
    );
  }
}

/// « 3 billets en revente, dès 11 000 F », sur une sortie complète.
class EnRevente extends StatelessWidget {
  const EnRevente(this.reventes, {super.key});
  final (int, int) reventes;

  static String mots((int, int) r) =>
      tr('{0} en revente, dès {1}', [nombreDeBillets(r.$1), francs(r.$2)]);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: C.poudre,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      // Sur deux lignes : le nombre, puis le prix.
      mots(reventes).replaceFirst(', ', '\n'),
      style: texte(12, gras: true, couleur: C.accent, hauteur: 1.3),
    ),
  );
}

/// « dès 8 000 F » ou « Gratuit ».
class PrixDes extends StatelessWidget {
  const PrixDes(this.evenement, {super.key, this.clair = false});
  final Evenement evenement;

  /// Sur fond sombre.
  final bool clair;

  @override
  Widget build(BuildContext context) {
    final encre = clair ? Colors.white : C.vin, n = evenement.prixMin;
    final gros = titre(clair ? 20 : 16, couleur: encre);
    if (n == 0) return Text(tr('Gratuit'), style: gros);
    return Text.rich(
      TextSpan(
        text: tr('dès '),
        style: texte(13, couleur: clair ? const Color(0xCCFFFFFF) : C.doux),
        children: [TextSpan(text: francs(n), style: gros)],
      ),
    );
  }
}

class BlocDate extends StatelessWidget {
  const BlocDate(this.jour, {super.key, this.inverse = false});
  final DateTime jour;
  final bool inverse;

  @override
  Widget build(BuildContext context) {
    final c = inverse ? const Color(0xDDFFFFFF) : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${jour.day}',
          style: titre(
            inverse ? 32 : 36,
            couleur: inverse ? Colors.white : C.vin,
            hauteur: 1,
          ),
        ),
        Text(
          mois(jour).toUpperCase(),
          maxLines: 1,
          style: texte(
            13,
            couleur: c ?? C.accent,
            gras: true,
            hauteur: 1.2,
            espace: .8,
          ),
        ),
        Text(jourCourt(jour), style: texte(12, couleur: c ?? C.doux)),
      ],
    );
  }
}
