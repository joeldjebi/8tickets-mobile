import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'briques.dart';
import 'evenement.dart';
import 'service.dart';
import 'teintes.dart';
import 'theme.dart';
import 'langue.dart';

/// Vol de l'affiche entre l'agenda et la scène.
class VolAffiche extends StatelessWidget {
  const VolAffiche(this.evenement, {super.key, required this.child});
  final Evenement evenement;
  final Widget child;

  @override
  Widget build(BuildContext context) => HeroMode(
    enabled: !calme(context),
    child: Hero(
      tag: 'affiche-${evenement.slug}',
      transitionOnUserGestures: true,
      flightShuttleBuilder: (_, _, _, _, _) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image(
          image: ResizeImage(imageAffiche(evenement), width: 700),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const ColoredBox(color: C.encre),
        ),
      ),
      child: child,
    ),
  );
}

/// L'affiche seule, sur tout l'écran. Deux doigts l'agrandissent, un appui la ferme.
class AfficheEnGrand extends StatelessWidget {
  const AfficheEnGrand(this.evenement, {super.key});
  final Evenement evenement;

  @override
  Widget build(BuildContext context) {
    void fermer() => Navigator.of(context).pop();
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: const Color(0xFF120204),
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                excludeFromSemantics: true,
                onTap: fermer,
                child: InteractiveViewer(
                  maxScale: 4,
                  child: SafeArea(
                    minimum: const EdgeInsets.all(16),
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: evenement.format,
                        child: VolAffiche(
                          evenement,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image(
                              image: imageAffiche(evenement),
                              fit: BoxFit.cover,
                              semanticLabel: tr('Affiche de {0}', [
                                evenement.nom,
                              ]),
                              errorBuilder: (_, _, _) => Center(
                                child: Text(
                                  evenement.nom,
                                  textAlign: TextAlign.center,
                                  style: titre(28, couleur: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 14,
              top: MediaQuery.paddingOf(context).top + 4,
              child: Appui(
                label: tr('Fermer'),
                creux: .9,
                onTap: fermer,
                child: Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: C.carte,
                    shape: BoxShape.circle,
                  ),
                  child: Dessin(Icone.croix, couleur: C.vin, trait: 2.4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// L'affiche sous les projecteurs : elle se balance, penche sous le doigt,
/// se reflète au sol et s'éloigne quand la page défile.
class Scene extends StatefulWidget {
  const Scene(
    this.evenement, {
    super.key,
    required this.teintes,
    required this.defile,
  });
  final Evenement evenement;
  final Teintes teintes;
  final ScrollController defile;

  @override
  State<Scene> createState() => _SceneState();
}

class _SceneState extends State<Scene> with TickerProviderStateMixin {
  late final _temps = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 24),
      ),
      _entree = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1500),
      ),
      _lache = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 900),
      );

  /// Inclinaison donnée par le doigt, de -1 à 1.
  double _penche = 0, _depart = 0;

  @override
  void initState() {
    super.initState();
    _lache.addListener(
      () => setState(
        () =>
            _penche = _depart * (1 - Curves.elasticOut.transform(_lache.value)),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calme(context)) {
      _temps
        ..stop()
        ..value = .1;
      _entree.value = 1;
    } else {
      if (!_temps.isAnimating) _temps.repeat();
      if (_entree.isDismissed) _entree.forward();
    }
  }

  @override
  void dispose() {
    _temps.dispose();
    _entree.dispose();
    _lache.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.evenement,
        t = widget.teintes,
        ecran = MediaQuery.sizeOf(context),
        haut = MediaQuery.paddingOf(context).top,
        h = min(
          (ecran.height * .24).clamp(180.0, 300.0),
          ecran.width * .66 / e.format,
        ),
        l = h * e.format,
            // Une affiche large commence sous les boutons du haut.
            dessus =
            haut + (l > ecran.width - 236 ? 62 : 26);
    return GestureDetector(
      onHorizontalDragStart: (_) => _lache.stop(),
      onHorizontalDragUpdate: (d) => setState(
        () => _penche = (_penche + d.delta.dx / 130).clamp(-1.0, 1.0),
      ),
      onHorizontalDragEnd: (_) {
        _depart = _penche;
        _lache.forward(from: calme(context) ? 1 : 0);
      },
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [t.fond, Color.lerp(t.fond, C.nuit, .6)!, C.nuit],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _Projecteurs(_temps, _entree, t.accent, dessus + h),
                ),
              ),
            ),
            Column(
              children: [
                SizedBox(height: dessus, width: double.infinity),
                SizedBox(
                  height: h + 46,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_temps, widget.defile]),
                    builder: (_, affiche) {
                      final y = widget.defile.hasClients
                              ? max(0.0, widget.defile.offset)
                              : 0.0,
                          s = calme(context)
                              ? 0.0
                              : sin(_temps.value * 2 * pi * 4);
                      return Transform.translate(
                        offset: Offset(0, y * .32),
                        child: Transform(
                          alignment: Alignment(0, 1 - 92 / (h + 46)),
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, .0013)
                            ..rotateY(_penche * .62 + s * .07)
                            ..rotateX(min(y / 900, .35))
                            ..scaleByDouble(
                              1 - min(y / 1800, .25),
                              1 - min(y / 1800, .25),
                              1,
                              1,
                            ),
                          // L'affiche s'éteint avant de croiser le titre.
                          child: Opacity(
                            opacity: (1.15 - y / (h * .75)).clamp(0, 1),
                            child: affiche,
                          ),
                        ),
                      );
                    },
                    child: _affiche(e, l, h),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 26),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x26FFFFFF),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          tr(e.genre),
                          style: texte(13, couleur: Colors.white, gras: true),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _titre(e.nom),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _affiche(Evenement e, double l, double h) {
    Widget image({String? label}) => Image(
      image: ResizeImage(
        imageAffiche(e),
        width: (l * MediaQuery.devicePixelRatioOf(context)).round(),
      ),
      width: l,
      height: h,
      fit: BoxFit.cover,
      semanticLabel: label,
      excludeFromSemantics: label == null,
      errorBuilder: (_, _, _) => Container(
        color: const Color(0x33000000),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(12),
        child: Text(
          label == null ? '' : e.nom,
          textAlign: TextAlign.center,
          style: titre(22, couleur: Colors.white),
        ),
      ),
    );
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        // Le reflet, sur le sol brillant.
        Positioned(
          top: h + 4,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x66000000), Color(0x00000000)],
            ).createShader(r),
            child: ClipRect(
              child: SizedBox(
                width: l,
                height: 42,
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  maxHeight: h,
                  child: Transform.flip(flipY: true, child: image()),
                ),
              ),
            ),
          ),
        ),
        Semantics(
          container: true,
          child: Appui(
            label: tr('Voir l’affiche de {0} en grand', [e.nom]),
            creux: .97,
            onTap: () => _enGrand(context),
            child: VolAffiche(
              e,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x88000000),
                      blurRadius: 34,
                      offset: Offset(0, 18),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: image(label: tr('Affiche de {0}', [e.nom])),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: h - 40,
          left: l - 40,
          child: IgnorePointer(
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0x99000000),
                shape: BoxShape.circle,
              ),
              child: const Dessin(
                Icone.loupe,
                taille: 16,
                trait: 2.4,
                couleur: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _enGrand(BuildContext context) => Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: Duration(milliseconds: calme(context) ? 0 : 350),
      reverseTransitionDuration: Duration(
        milliseconds: calme(context) ? 0 : 300,
      ),
      pageBuilder: (_, _, _) => AfficheEnGrand(widget.evenement),
      transitionsBuilder: (_, a, _, page) =>
          FadeTransition(opacity: a, child: page),
    ),
  );

  /// Les mots montent un à un, comme un nom qu'on annonce.
  Widget _titre(String nom) {
    final mots = nom.split(' '),
        taille = nom.length <= 14
            ? 48.0
            : nom.length <= 28
            ? 38.0
            : 29.0;
    return Semantics(
      header: true,
      label: nom,
      excludeSemantics: true,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: taille * .24,
        children: [
          for (final (i, mot) in mots.indexed)
            ClipRect(
              child: AnimatedBuilder(
                animation: _entree,
                builder: (_, m) {
                  final k = douceur.transform(
                    ((_entree.value - .2 - .3 * i / mots.length) / .5).clamp(
                      0,
                      1,
                    ),
                  );
                  return FractionalTranslation(
                    translation: Offset(0, 1.05 * (1 - k)),
                    child: m,
                  );
                },
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    mot,
                    style: titre(taille, couleur: Colors.white, hauteur: 1.08),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Les projecteurs seuls, derrière une affiche posée ailleurs que sur la fiche.
class Lumieres extends StatefulWidget {
  const Lumieres({super.key, required this.accent, required this.sol});
  final Color accent;

  /// Hauteur du sol éclairé, depuis le haut.
  final double sol;

  @override
  State<Lumieres> createState() => _LumieresState();
}

class _LumieresState extends State<Lumieres> with TickerProviderStateMixin {
  late final _temps = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 24),
      ),
      _entree = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1500),
      );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calme(context)) {
      _temps
        ..stop()
        ..value = .1;
      _entree.value = 1;
    } else {
      if (!_temps.isAnimating) _temps.repeat();
      if (_entree.isDismissed) _entree.forward();
    }
  }

  @override
  void dispose() {
    _temps.dispose();
    _entree.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _Projecteurs(_temps, _entree, widget.accent, widget.sol),
    ),
  );
}

/// Trois faisceaux qui balayent, un sol éclairé et de la poussière de lumière.
class _Projecteurs extends CustomPainter {
  _Projecteurs(this.temps, this.entree, this.accent, this.sol)
    : super(repaint: Listenable.merge([temps, entree]));
  final Animation<double> temps, entree;
  final Color accent;
  final double sol;

  static final _grains = () {
    final h = Random(8);
    return [
      for (var i = 0; i < 28; i++)
        (h.nextDouble(), h.nextDouble(), h.nextDouble(), 1 + h.nextInt(3)),
    ];
  }();

  @override
  void paint(Canvas toile, Size s) {
    final t = temps.value * 2 * pi,
        allume = Curves.easeOut.transform(entree.value),
        vif = Color.lerp(accent, Colors.white, .35)!;
    toile.drawOval(
      Rect.fromCenter(
        center: Offset(s.width / 2, sol + 4),
        width: s.width * 1.1 * allume,
        height: 84,
      ),
      Paint()
        ..blendMode = BlendMode.plus
        ..shader =
            RadialGradient(
              colors: [
                accent.withValues(alpha: .5),
                accent.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCenter(
                center: Offset(s.width / 2, sol + 4),
                width: s.width * 1.1,
                height: 84,
              ),
            ),
    );
    for (final (x, tours, phase, force) in const [
      (.06, 3, 0.0, .34),
      (.94, 2, 2.1, .34),
      (.5, 4, 4.0, .2),
    ]) {
      final de = Offset(s.width * x, -30),
          vers = s.width * (.5 + .3 * sin(t * tours + phase)),
          large = s.width * .2 * allume;
      toile.drawPath(
        Path()
          ..moveTo(de.dx - 5, de.dy)
          ..lineTo(de.dx + 5, de.dy)
          ..lineTo(vers + large, sol + 14)
          ..lineTo(vers - large, sol + 14)
          ..close(),
        Paint()
          ..blendMode = BlendMode.plus
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              vif.withValues(alpha: force * allume),
              vif.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(0, 0, s.width, sol)),
      );
    }
    for (final (x, y, r, tours) in _grains) {
      // Un nombre entier de montées par boucle : aucun saut à la reprise.
      final k = (y + temps.value * tours) % 1;
      toile.drawCircle(
        Offset(
          s.width * x + 9 * sin(t * tours * 2 + x * 9),
          (sol + 20) * (1 - k),
        ),
        .7 + 1.5 * r,
        Paint()
          ..color = Colors.white.withValues(
            alpha: allume * .55 * sin(pi * k) * (.4 + .6 * r),
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_Projecteurs a) => a.accent != accent || a.sol != sol;
}

/// Un billet qu'on pose : il tombe, penche, puis se cale.
class Pose extends StatelessWidget {
  const Pose({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => calme(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 1300),
          curve: const Interval(.45, 1, curve: Cubic(.2, 1.4, .4, 1)),
          builder: (_, k, billet) => Opacity(
            opacity: k.clamp(0, 1),
            child: Transform.translate(
              offset: Offset(0, 36 * (1 - k)),
              child: Transform.rotate(
                angle: (-1.2 + 5 * (1 - k)) * pi / 180,
                child: billet,
              ),
            ),
          ),
          child: child,
        );
}
