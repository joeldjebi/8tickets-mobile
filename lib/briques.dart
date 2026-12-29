import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import 'evenement.dart';
import 'service.dart';
import 'teintes.dart';
import 'theme.dart';
import 'langue.dart';

/// Icônes au trait de la maquette, dans un carré de 24.
enum Icone {
  agenda(
    '<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/>',
  ),
  billet(
    '<path d="M4 6h16v4a2 2 0 0 0 0 4v4H4v-4a2 2 0 0 0 0-4Z"/><path d="M9 6v12" stroke-dasharray="2 2"/>',
  ),
  retour('<path d="M15 5l-7 7 7 7"/>'),
  fleche('<path d="M5 12h14M13 6l6 6-6 6"/>'),
  horloge('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
  repere(
    '<path d="M12 21s7-6 7-12a7 7 0 0 0-14 0c0 6 7 12 7 12Z"/><circle cx="12" cy="9" r="2.5"/>',
  ),
  porte('<path d="M5 21V4h10v17M3 21h18M12 12h.01"/>'),
  moins('<path d="M5 12h14"/>'),
  plus('<path d="M12 5v14M5 12h14"/>'),
  croix('<path d="M6 6l12 12M18 6L6 18"/>'),
  oeil(
    '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>',
  ),
  baguette(
    '<path d="M4 20L15 9M13 4v3M20 11h-3M18 4l-2 2M9 3v2M8 4h2M19 16v2M18 17h2"/>',
  ),
  chevron('<path d="M9 5l7 7-7 7"/>'),
  effacer('<path d="M21 5H9l-6 7 6 7h12z"/><path d="M13 9l4 6M17 9l-4 6"/>'),
  carte(
    '<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M3 10h18"/>',
  ),
  cadenas(
    '<rect x="5" y="11" width="14" height="10" rx="3"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  ),
  soleil(
    '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M5 19l1.5-1.5M17.5 6.5L19 5"/>',
  ),
  reglages(
    '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-2.8 1.18V21a2 2 0 0 1-4 0v-.09a1.65 1.65 0 0 0-2.9-1.17l-.06.06a2 2 0 0 1-2.83-2.83l.06-.06A1.65 1.65 0 0 0 3.09 14H3a2 2 0 0 1 0-4h.09a1.65 1.65 0 0 0 1.17-2.8l-.06-.06a2 2 0 0 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 2.91-1.28V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 2.8 1.17l.06-.06a2 2 0 0 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0 1.28 2.91H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1Z"/>',
  ),
  loupe('<circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/>'),
  coeur(
    '<path d="M12 20.5S3.5 15.6 3.5 9.4A4.7 4.7 0 0 1 12 6.7a4.7 4.7 0 0 1 8.5 2.7c0 6.2-8.5 11.1-8.5 11.1Z"/>',
  ),
  cloche(
    '<path d="M6 10a6 6 0 0 1 12 0c0 5 2 6.5 2 6.5H4S6 15 6 10Z"/><path d="M10 20a2.2 2.2 0 0 0 4 0"/>',
  ),
  etoile(
    '<path d="M12 3l2.8 5.8 6.3.9-4.6 4.4 1.1 6.3-5.6-3-5.6 3 1.1-6.3L2.9 9.7l6.3-.9Z"/>',
  ),
  coche('<path d="M5 12.5l4.5 4.5L19 7.5"/>'),
  partage(
    '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="M8.6 10.6l6.8-4M8.6 13.4l6.8 4"/>',
  ),
  horsLigne(
    '<path d="M2 8.5a15 15 0 0 1 20 0M5 12a10 10 0 0 1 14 0M8.5 15.5a5 5 0 0 1 7 0"/><path d="M3 3l18 18"/>',
  );

  const Icone(this.trace);
  final String trace;
}

class Dessin extends StatelessWidget {
  const Dessin(
    this.icone, {
    super.key,
    this.taille = 22,
    this.couleur,
    this.trait = 1.9,
    this.plein = false,
  });
  final Icone icone;
  final bool plein;
  final double taille, trait;

  /// Rouge sans précision.
  final Color? couleur;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="${plein ? '#000' : 'none'}" stroke="#000" stroke-width="$trait" stroke-linecap="round" stroke-linejoin="round">${icone.trace}</svg>',
    width: taille,
    height: taille,
    colorFilter: ColorFilter.mode(couleur ?? C.accent, BlendMode.srcIn),
  );
}

/// Tout ce qui se touche : s'enfonce sous le doigt, puis revient avec du ressort.
class Appui extends StatefulWidget {
  const Appui({
    super.key,
    required this.child,
    required this.onTap,
    this.label,
    this.creux = .97,
    this.choisi,
  });
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final double creux;
  final bool? choisi;

  @override
  State<Appui> createState() => _AppuiState();
}

class _AppuiState extends State<Appui> {
  bool _bas = false;
  void _poser(bool bas) {
    if (widget.onTap != null) setState(() => _bas = bas);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.onTap != null,
    selected: widget.choisi,
    label: widget.label,
    excludeSemantics: widget.label != null,
    onTap: widget.label != null ? widget.onTap : null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _poser(true),
      onTapUp: (_) => _poser(false),
      onTapCancel: () => _poser(false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _bas ? widget.creux : 1,
        duration: Duration(milliseconds: calme(context) ? 0 : 400),
        curve: ressort,
        child: widget.child,
      ),
    ),
  );
}

/// À passer à `true` quand le site affichera ses conditions de vente (`RELU` dans societe.ts).
const conditionsEnLigne = false;

/// Pages du site que les stores demandent de pouvoir ouvrir depuis l'app.
class LiensLegaux extends StatelessWidget {
  const LiensLegaux({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    children: [
      for (final (mot, page) in [
        if (conditionsEnLigne)
          (tr('Conditions de vente'), 'conditions-de-vente'),
        (tr('Données personnelles'), 'confidentialite'),
      ])
        Appui(
          onTap: () => unawaited(
            launchUrl(
              Uri.parse('$site/$page'),
              mode: LaunchMode.inAppBrowserView,
            ).catchError((_) => false),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Text(
              mot,
              style: texte(13, couleur: C.doux).copyWith(
                decoration: TextDecoration.underline,
                decorationColor: C.doux,
              ),
            ),
          ),
        ),
    ],
  );
}

class Bouton extends StatelessWidget {
  const Bouton(
    this.texte, {
    super.key,
    required this.onTap,
    this.icone,
    this.clair = false,
  });

  /// Bouton secondaire : contour seul.
  final bool clair;
  final String texte;
  final VoidCallback? onTap;
  final Icone? icone;

  @override
  Widget build(BuildContext context) {
    final couleur = onTap == null
        ? C.voile(0x99)
        : clair
        ? C.vin
        : Colors.white;
    return Appui(
      creux: .96,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: clair
              ? C.carte
              : onTap == null
              ? C.eteint
              : C.rouge,
          borderRadius: BorderRadius.circular(18),
          border: clair ? Border.all(color: C.voile(0x22), width: 1.5) : null,
          boxShadow: onTap == null || clair
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x40E31837),
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                texte,
                textAlign: TextAlign.center,
                style: titre(17, couleur: couleur, hauteur: 1.1),
              ),
            ),
            if (icone != null) ...[
              const SizedBox(width: 10),
              Dessin(icone!, taille: 20, couleur: couleur, trait: 2.4),
            ],
          ],
        ),
      ),
    );
  }
}

/// Arrivée en douceur, de bas en haut.
class Montee extends StatelessWidget {
  const Montee({super.key, required this.child, this.rang = 0});
  final Widget child;
  final int rang;

  @override
  Widget build(BuildContext context) {
    if (calme(context)) return child;
    final int attente = 100 * min(rang, 4), total = 600 + attente;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(attente / total, 1, curve: douceur),
      builder: (_, k, enfant) => Opacity(
        opacity: k.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - k)),
          child: enfant,
        ),
      ),
      child: child,
    );
  }
}

/// Rejoue une animation en aller-retour, et la rend immobile en mode calme.
class Boucle extends StatefulWidget {
  const Boucle({
    super.key,
    required this.secondes,
    required this.dessine,
    this.depart = 0,
    this.child,
  });
  final int secondes;
  final double depart;
  final Widget? child;
  final Widget Function(double k, Widget? child) dessine;

  @override
  State<Boucle> createState() => _BoucleState();
}

class _BoucleState extends State<Boucle> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.secondes),
    value: widget.depart,
  );
  late final _k = CurvedAnimation(parent: _a, curve: Curves.easeInOut);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calme(context)) {
      _a.value = .5;
    } else if (!_a.isAnimating) {
      _a.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _k.dispose();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _k,
    builder: (_, enfant) => widget.dessine(_k.value, enfant),
    child: widget.child,
  );
}

/// L'affiche entière, jamais recadrée, qui flotte doucement.
class Affiche extends StatelessWidget {
  const Affiche(
    this.evenement, {
    super.key,
    required this.largeur,
    required this.hauteur,
    this.arrondi = 10,
    this.depart = 0,
  });
  final Evenement evenement;

  /// Place disponible ; l'affiche garde ses proportions.
  final double largeur, hauteur, arrondi, depart;

  @override
  Widget build(BuildContext context) {
    final e = evenement, l = min(largeur, hauteur * e.format);
    return Boucle(
      secondes: 6,
      depart: depart,
      dessine: (k, enfant) => Transform.translate(
        offset: Offset(0, -2 + 5 * k),
        child: Transform.rotate(
          angle: (-.8 + 1.6 * k) * pi / 180,
          child: enfant,
        ),
      ),
      child: Container(
        width: l,
        height: l / e.format,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0x33000000),
          borderRadius: BorderRadius.circular(arrondi),
          boxShadow: const [
            BoxShadow(
              color: Color(0x77000000),
              blurRadius: 26,
              offset: Offset(0, 14),
            ),
          ],
        ),
        child: Image(
          image: ResizeImage(
            imageAffiche(e),
            width: (l * MediaQuery.devicePixelRatioOf(context)).round(),
          ),
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          semanticLabel: tr('Affiche de {0}', [e.nom]),
          frameBuilder: (context, image, n, direct) => direct || calme(context)
              ? image
              : AnimatedOpacity(
                  opacity: n == null ? 0 : 1,
                  duration: const Duration(milliseconds: 350),
                  child: image,
                ),
          errorBuilder: (_, _, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                e.nom,
                textAlign: TextAlign.center,
                style: titre(20, couleur: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Donne les couleurs de l'affiche dès qu'elles sont connues.
class AvecTeintes extends StatefulWidget {
  const AvecTeintes(this.evenement, {super.key, required this.builder});
  final Evenement evenement;
  final Widget Function(BuildContext, Teintes) builder;

  @override
  State<AvecTeintes> createState() => _AvecTeintesState();
}

class _AvecTeintesState extends State<AvecTeintes> {
  late Teintes _t = teintesConnues(widget.evenement) ?? Teintes.defaut;

  @override
  void initState() {
    super.initState();
    if (teintesConnues(widget.evenement) == null) {
      teintes(widget.evenement).then((t) {
        if (mounted) setState(() => _t = t);
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _t);
}

/// La petite croix au bout d'un champ déjà rempli.
class CroixChamp extends StatelessWidget {
  const CroixChamp(this.label, {super.key, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Appui(
    label: label,
    creux: .85,
    onTap: onTap,
    child: SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: C.voile(0x1A),
            shape: BoxShape.circle,
          ),
          child: Dessin(Icone.croix, taille: 14, trait: 2.6, couleur: C.vin),
        ),
      ),
    ),
  );
}

/// Champ de saisie de la maquette, avec son message d'erreur dessous.
class Champ extends StatelessWidget {
  const Champ({
    super.key,
    required this.controle,
    required this.indice,
    required this.label,
    this.focus,
    this.erreur = '',
    this.aide = '',
    this.effacer,
    this.clavier = TextInputType.emailAddress,
    this.remplissage = const [AutofillHints.email],
    this.change,
    this.valider,
  });
  final TextEditingController controle;
  final FocusNode? focus;

  /// Lu par les lecteurs d'écran ; l'indice est l'exemple dans le champ.
  final String label, indice;
  final String erreur, aide;

  /// Nom de la croix qui vide le champ, s'il en faut une.
  final String? effacer;
  final TextInputType clavier;
  final List<String> remplissage;
  final ValueChanged<String>? change;
  final VoidCallback? valider;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder bord(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: c, width: 2),
    );
    final faux = erreur.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: label,
          child: TextField(
            controller: controle,
            focusNode: focus,
            keyboardType: clavier,
            autofillHints: remplissage,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            maxLength: 200,
            onChanged: change,
            onSubmitted: (_) => valider?.call(),
            // Laisse voir le message et le bouton au-dessus du clavier.
            scrollPadding: const EdgeInsets.all(110),
            cursorColor: C.accent,
            style: texte(17, gras: true),
            decoration: InputDecoration(
              counterText: '',
              hintText: indice,
              hintStyle: texte(17, couleur: C.doux.withValues(alpha: .5)),
              filled: true,
              fillColor: C.poudre,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 18,
              ),
              suffixIcon: effacer == null
                  ? null
                  : ValueListenableBuilder(
                      valueListenable: controle,
                      builder: (_, v, _) => v.text.isEmpty
                          ? const SizedBox()
                          : CroixChamp(
                              effacer!,
                              onTap: () {
                                controle.clear();
                                change?.call('');
                                focus?.requestFocus();
                              },
                            ),
                    ),
              enabledBorder: bord(faux ? C.accent : Colors.transparent),
              focusedBorder: bord(faux ? C.accent : C.vin),
            ),
          ),
        ),
        if (faux || aide.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Semantics(
              liveRegion: faux,
              child: Text(
                faux ? erreur : aide,
                style: texte(13, gras: faux, couleur: faux ? C.accent : C.doux),
              ),
            ),
          ),
      ],
    );
  }
}
