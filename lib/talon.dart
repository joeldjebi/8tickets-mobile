import 'dart:math';

import 'package:flutter/material.dart';

import 'briques.dart';
import 'evenement.dart';
import 'service.dart';
import 'theme.dart';
import 'langue.dart';

/// Places, Paiement, Billet : où l'on en est.
class Etapes extends StatelessWidget {
  const Etapes(
    this.etape, {
    super.key,
    required this.onRetour,
    this.icone = Icone.retour,
  });
  final Icone icone;
  final int etape;
  final VoidCallback onRetour;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
    child: Row(
      children: [
        Appui(
          label: icone == Icone.croix ? tr('Fermer') : tr('Retour'),
          creux: .9,
          onTap: onRetour,
          child: Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: C.carte,
              shape: BoxShape.circle,
              border: Border.all(color: C.voile(0x22), width: 1.5),
            ),
            child: Dessin(icone, couleur: C.vin, trait: 2.4),
          ),
        ),
        const SizedBox(width: 10),
        for (final (i, nom) in [
          tr('Places'),
          tr('Paiement'),
          tr('Billet'),
        ].indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              selected: i == etape,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 4,
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: C.voile(0x18),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: i <= etape ? 1 : 0),
                      duration: Duration(
                        milliseconds: calme(context) ? 0 : 700,
                      ),
                      curve: douceur,
                      builder: (_, k, _) => FractionallySizedBox(
                        widthFactor: k,
                        child: const ColoredBox(
                          color: C.rouge,
                          child: SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    nom,
                    maxLines: 1,
                    style: texte(
                      11.5,
                      gras: true,
                      couleur: i == etape
                          ? C.vin
                          : i < etape
                          ? C.accent
                          : C.voile(0x99),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Un montant qui défile jusqu'à sa nouvelle valeur.
class Montant extends StatelessWidget {
  const Montant(this.valeur, {super.key, required this.style});
  final int valeur;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: valeur.toDouble()),
    duration: Duration(milliseconds: calme(context) ? 0 : 520),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        francs(v.round()),
        semanticsLabel: francs(valeur),
        maxLines: 1,
        style: style,
      ),
    ),
  );
}

/// Le billet qui se fabrique : il se remplit à mesure des choix.
class Talon extends StatefulWidget {
  const Talon(
    this.evenement, {
    super.key,
    required this.places,
    required this.total,
    this.secousse = 0,
    this.cible,
    this.pose = false,
    this.attente = false,
    this.dechire = kAlwaysDismissedAnimation,
  });
  final Evenement evenement;

  /// Étiquettes des places choisies.
  final List<String> places;
  final int total;

  /// Change quand une place vient de se poser : le billet la « reçoit ».
  final int secousse;

  /// Là où arrivent les places.
  final Key? cible;

  /// Déjà sur la page précédente : il ne retombe pas une deuxième fois.
  final bool pose;

  /// Un paiement est en route.
  final bool attente;

  /// De 0 à 1 : la souche se détache et le billet s'envole.
  final Animation<double> dechire;

  @override
  State<Talon> createState() => _TalonState();
}

class _TalonState extends State<Talon> with TickerProviderStateMixin {
  late final _arrivee = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1050),
      ),
      _coup = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 380),
      );
  late final _pose = CurvedAnimation(
    parent: _arrivee,
    curve: const Interval(.24, 1, curve: Cubic(.2, 1.4, .4, 1)),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calme(context) || widget.pose) {
      _arrivee.value = 1;
    } else if (_arrivee.isDismissed) {
      _arrivee.forward();
    }
  }

  @override
  void didUpdateWidget(Talon avant) {
    super.didUpdateWidget(avant);
    if (avant.secousse != widget.secousse && !calme(context)) {
      _coup.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pose.dispose();
    _arrivee.dispose();
    _coup.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.evenement, l = widget.places;
    // Quatre étiquettes au plus : le billet garde sa taille.
    final vues = l.length > 4 ? [...l.take(3), '+${l.length - 3}'] : l;
    return AnimatedBuilder(
      animation: Listenable.merge([_arrivee, _coup, widget.dechire]),
      builder: (_, billet) {
        final k = _pose.value,
            c = sin(_coup.value * pi),
            d = Curves.easeIn.transform(
              ((widget.dechire.value - .35) / .65).clamp(0, 1),
            );
        return Opacity(
          opacity: k.clamp(0, 1) * (1 - d),
          child: Transform.translate(
            offset: Offset(0, -30 * (1 - k) - 170 * d),
            child: Transform.rotate(
              angle: (-1.2 - 4.8 * (1 - k) + 1.8 * c - 4.8 * d) * pi / 180,
              child: Transform.scale(scale: 1 + .025 * c, child: billet),
            ),
          ),
        );
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          FormeBillet(
            dechire: widget.dechire,
            gauche: Row(
              children: [
                Vignette(e),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.nom,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: titre(17),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${dateCourte(e.jour)} · ${heure(e.debut)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: texte(12.5, couleur: C.doux),
                      ),
                      const SizedBox(height: 6),
                      KeyedSubtree(
                        key: widget.cible,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: 24,
                            minWidth: 20,
                          ),
                          child: l.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    tr('Aucune place choisie'),
                                    style: texte(12.5, couleur: C.doux),
                                  ),
                                )
                              : Wrap(
                                  spacing: 5,
                                  runSpacing: 5,
                                  children: [
                                    for (final p in vues)
                                      _Etiquette(p, key: ValueKey(p)),
                                  ],
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            droite: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  tr('Total'),
                  style: texte(11, couleur: C.doux, gras: true),
                ),
                Montant(
                  widget.total,
                  style: titre(19, couleur: C.accent, hauteur: 1.1),
                ),
              ],
            ),
          ),
          Positioned(
            left: 14,
            right: 106,
            bottom: 0,
            child: AnimatedOpacity(
              opacity: widget.attente ? 1 : 0,
              duration: const Duration(milliseconds: 300),
              child: widget.attente
                  ? const Navette(hauteur: 4)
                  : const SizedBox(height: 4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Un trait rouge qui va et vient : quelque chose est en route.
class Navette extends StatefulWidget {
  const Navette({super.key, this.hauteur = 8});
  final double hauteur;

  @override
  State<Navette> createState() => _NavetteState();
}

class _NavetteState extends State<Navette> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calme(context)) {
      _a.value = .5;
    } else if (!_a.isAnimating) {
      _a.repeat();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(widget.hauteur),
    child: ColoredBox(
      color: const Color(0x22E31837),
      child: SizedBox(
        height: widget.hauteur,
        width: double.infinity,
        child: AnimatedBuilder(
          animation: _a,
          builder: (_, trait) => FractionallySizedBox(
            alignment: Alignment(
              -2.4 + 4.8 * Curves.easeInOut.transform(_a.value),
              0,
            ),
            widthFactor: .4,
            child: trait,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: C.rouge,
              borderRadius: BorderRadius.circular(widget.hauteur),
            ),
          ),
        ),
      ),
    ),
  );
}

/// La forme du billet : deux encoches, un pointillé et une souche à droite.
class FormeBillet extends StatelessWidget {
  const FormeBillet({
    super.key,
    required this.gauche,
    required this.droite,
    this.dechire = kAlwaysDismissedAnimation,
  });
  final Widget gauche, droite;
  final Animation<double> dechire;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Container(
        constraints: const BoxConstraints(minHeight: 104),
        decoration: BoxDecoration(
          color: C.poudre,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0x30E31837)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F2A060C),
              blurRadius: 26,
              offset: Offset(0, 14),
            ),
          ],
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: gauche,
                ),
              ),
              AnimatedBuilder(
                animation: dechire,
                builder: (_, souche) {
                  final d = douceur.transform(dechire.value);
                  return Opacity(
                    opacity: 1 - d,
                    child: Transform.translate(
                      offset: Offset(70 * d, 150 * d),
                      child: Transform.rotate(
                        angle: 24 * d * pi / 180,
                        alignment: Alignment.centerLeft,
                        child: souche,
                      ),
                    ),
                  );
                },
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const CustomPaint(
                      painter: _Pointille(),
                      child: SizedBox(width: 2.5),
                    ),
                    SizedBox(
                      width: 92,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: droite,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      for (final haut in const [true, false])
        Positioned(
          right: 82,
          top: haut ? -11 : null,
          bottom: haut ? null : -11,
          child: SizedBox(
            width: 22,
            height: 22,
            child: DecoratedBox(
              decoration: BoxDecoration(color: C.fond, shape: BoxShape.circle),
            ),
          ),
        ),
    ],
  );
}

/// L'affiche en petit, sur sa couleur.
class Vignette extends StatelessWidget {
  const Vignette(this.evenement, {super.key});
  final Evenement evenement;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AvecTeintes(
      evenement,
      builder: (_, t) => Container(
        width: 62,
        height: 62,
        padding: const EdgeInsets.all(4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: t.fond,
          borderRadius: BorderRadius.circular(14),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image(
            image: ResizeImage(imageAffiche(evenement), width: 300),
            fit: BoxFit.contain,
            // Sans réseau, l'affiche d'un organisateur peut manquer.
            errorBuilder: (_, _, _) =>
                const Dessin(Icone.billet, taille: 30, couleur: Colors.white),
          ),
        ),
      ),
    ),
  );
}

class _Etiquette extends StatelessWidget {
  const _Etiquette(this.mot, {super.key});
  final String mot;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: .4, end: 1),
    duration: Duration(milliseconds: calme(context) ? 0 : 450),
    curve: ressort,
    builder: (_, k, enfant) => Transform.scale(scale: k, child: enfant),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: C.carte,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x33E31837)),
      ),
      child: Text(
        mot,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: texte(12, gras: true, hauteur: 1.3),
      ),
    ),
  );
}

class _Pointille extends CustomPainter {
  const _Pointille();

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0x44E31837);
    for (var y = 12.0; y < s.height - 12; y += 10) {
      canvas.drawRect(Rect.fromLTWH(0, y, s.width, 6), p);
    }
  }

  @override
  bool shouldRepaint(_Pointille avant) => false;
}
