import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'briques.dart';
import 'evenement.dart';
import 'places.dart';
import 'scene.dart';
import 'revente.dart';
import 'service.dart';
import 'sortie.dart';
import 'talon.dart';
import 'teintes.dart';
import 'theme.dart';
import 'vendre.dart';
import 'vue_salle.dart';
import 'langue.dart';

/// La page d'un événement : l'affiche sur scène, la date en billet, puis la vraie salle.
class PageFiche extends StatefulWidget {
  const PageFiche(this.evenement, {super.key, required this.service});
  final Evenement evenement;
  final Service service;

  @override
  State<PageFiche> createState() => _PageFicheState();
}

class _PageFicheState extends State<PageFiche> {
  final _defile = ScrollController();
  final _cleSalle = GlobalKey(),
      _clePrix = GlobalKey(),
      _cleBillet = GlobalKey();
  Regard? _regard;
  Timer? _arrivee;
  bool _surBlanc = false, _salleVue = false;
  int _cat = -1;

  Evenement get _e => widget.evenement;

  @override
  void initState() {
    super.initState();
    _defile.addListener(_suivre);
    // La salle se construit une fois la page arrivée, pour ne pas la freiner.
    _arrivee = Timer(const Duration(milliseconds: 450), () {
      setState(() => _regard = Regard(_e.salle()));
      SchedulerBinding.instance.addPostFrameCallback((_) => _suivre());
    });
  }

  @override
  void dispose() {
    _arrivee?.cancel();
    _defile.dispose();
    _regard?.dispose();
    super.dispose();
  }

  /// Bandeau blanc une fois l'affiche passée ; la salle ne s'anime qu'à l'écran.
  void _suivre() {
    if (!mounted) return;
    final h = MediaQuery.sizeOf(context).height,
        billet = _cleBillet.currentContext?.findRenderObject() as RenderBox?,
            // Le bandeau arrive avant que le billet passe sous les boutons.
            b =
            billet != null &&
            billet.attached &&
            billet.localToGlobal(Offset.zero).dy <
                MediaQuery.paddingOf(context).top + 58;
    final boite = _cleSalle.currentContext?.findRenderObject() as RenderBox?;
    var vue = false;
    if (boite != null && boite.attached) {
      final y = boite.localToGlobal(Offset.zero).dy;
      vue = y < h && y + boite.size.height > 0;
    }
    if (b != _surBlanc || vue != _salleVue) {
      setState(() {
        _surBlanc = b;
        _salleVue = vue;
      });
    }
  }

  void _places() => Navigator.of(context).push(
    CupertinoPageRoute<void>(
      builder: (_) => PagePlaces(
        _e,
        service: widget.service,
        categorie: _cat < 0 ? null : _cat,
      ),
    ),
  );

  Future<void> _partager() async {
    if (await partager(_e) && mounted) dire(context, tr('Lien copié.'));
  }

  void _allumer(int i) {
    setState(() => _cat = _cat == i ? -1 : i);
    _regard
      ?..categorie = _cat
      ..asseoir(null);
    if (_cat >= 0) _montrerSalle();
  }

  /// Les prix et la salle entière ensemble à l'écran, sinon rien ne semble se passer.
  void _montrerSalle() {
    final salle = _cleSalle.currentContext?.findRenderObject() as RenderBox?,
        prix = _clePrix.currentContext?.findRenderObject() as RenderBox?;
    if (salle == null || prix == null) return;
    final ecran = MediaQuery.sizeOf(context).height,
        marges = MediaQuery.paddingOf(context);
    final cache =
            salle.localToGlobal(Offset.zero).dy +
            salle.size.height -
            (ecran - marges.bottom - 100),
            // Le titre des prix reste sous le bandeau.
            place =
            prix.localToGlobal(Offset.zero).dy - marges.top - 72,
        pas = min(cache, place);
    if (pas <= 0) return;
    final but = min(_defile.offset + pas, _defile.position.maxScrollExtent);
    if (calme(context)) return _defile.jumpTo(but);
    unawaited(
      _defile.animateTo(
        but,
        duration: const Duration(milliseconds: 500),
        curve: douceur,
      ),
    );
  }

  Future<void> _geste(Future<bool> Function(Evenement) quoi) async {
    if (!await quoi(_e) && mounted) {
      dire(context, tr('Impossible à ouvrir ici.'));
    }
  }

  /// S'assoit à une bonne place, ou revient à la salle entière.
  void _asseoir() {
    final r = _regard;
    if (r == null) return;
    setState(() {
      r.asseoir(
        r.depuis != null
            ? null
            : r.salle.meilleures(max(_cat, 0), 1)?.first ??
                  r.salle.places.where((s) => !s.horsVente).firstOrNull,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final marges = MediaQuery.paddingOf(context);
    return AnnotatedRegion(
      value: _surBlanc ? C.barres : SystemUiOverlayStyle.light,
      child: Scaffold(
        body: AvecTeintes(
          _e,
          builder: (context, t) => Stack(
            children: [
              // Couleur de l'affiche derrière le rebond, en haut.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: MediaQuery.sizeOf(context).height / 2,
                child: ColoredBox(color: t.fond),
              ),
              SingleChildScrollView(
                controller: _defile,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                child: Column(
                  children: [
                    Scene(_e, teintes: t, defile: _defile),
                    _corps(t, marges.bottom),
                  ],
                ),
              ),
              _bandeau(marges.top),
              Positioned(
                left: 14,
                top: marges.top + 4,
                child: _rond(
                  Icone.retour,
                  tr('Retour à l’agenda'),
                  () => Navigator.of(context).pop(),
                ),
              ),
              Positioned(
                right: 14,
                top: marges.top + 4,
                child: Row(
                  spacing: 8,
                  children: [
                    if (_e.annulation == null)
                      _rond(Icone.partage, tr('Partager'), _partager),
                    Coeur(_e, favoris: widget.service.favoris, taille: 46),
                  ],
                ),
              ),
              // Le texte s'efface avant de passer sous la barre.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: max(marges.bottom - 8, 14) + 104,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [C.fond.withValues(alpha: 0), C.fond],
                        stops: [0, .55],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: max(marges.bottom - 8, 14),
                child: _achat(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rond(Icone icone, String label, VoidCallback onTap) => Appui(
    label: label,
    creux: .9,
    onTap: onTap,
    child: Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: C.carte,
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Dessin(icone, couleur: C.vin, trait: 2.4),
    ),
  );

  Widget _bandeau(double haut) => Positioned(
    left: 0,
    right: 0,
    top: 0,
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: AnimatedOpacity(
          opacity: _surBlanc ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Container(
            height: haut + 56,
            padding: EdgeInsets.fromLTRB(72, haut, 126, 0),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: C.fond,
              border: Border(bottom: BorderSide(color: C.trait)),
            ),
            child: Text(
              _e.nom,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: titre(18),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _corps(Teintes t, double marge) => ColoredBox(
    color: C.fond,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Le billet de la date est posé à cheval sur la scène.
        Stack(
          children: [
            Container(height: 52, color: C.nuit),
            Container(
              margin: const EdgeInsets.only(top: 24),
              height: 40,
              decoration: BoxDecoration(
                color: C.fond,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
            ),
            Padding(
              key: _cleBillet,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _date(),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 22, 20, marge + 112),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_e.annulation case final motif?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 26),
                  child: Text(
                    '${tr('Cet événement est annulé.')} $motif',
                    style: texte(17, gras: true, hauteur: 1.45),
                  ),
                ),
              if (Attente.utile(_e))
                Padding(
                  padding: const EdgeInsets.only(bottom: 26),
                  child: Attente(_e, service: widget.service),
                ),
              _section(
                _e.venteOuverte
                    ? tr('Choisissez votre place')
                    : tr('Les places'),
                key: _clePrix,
              ),
              CartesPrix(
                _e.categories,
                choisie: _cat,
                choisir: _allumer,
                taille: 19,
              ),
              const SizedBox(height: 10),
              Text(
                _e.placesLibres
                    ? tr(
                        'Places non numérotées : vous vous installez librement dans votre catégorie.',
                      )
                    : tr('Touchez un prix, ses places s’allument.'),
                style: texte(13.5, couleur: C.doux),
              ),
              if (_e.annulation == null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Reventes(_e, service: widget.service),
                ),
              const SizedBox(height: 10),
              _salle(t),
              const SizedBox(height: 30),
              _section(tr('À propos')),
              if (_e.description.isNotEmpty) ...[
                _Description(_e.description),
                const SizedBox(height: 10),
              ],
              Text(
                tr('Organisé par {0}', [_e.organisateur]),
                style: texte(13.5, couleur: C.doux),
              ),
              if (_e.annulation == null) ...[
                const SizedBox(height: 30),
                _section(tr('Bon à savoir')),
                _info(
                  Icone.porte,
                  tr('Portes à {0}', [heure(_e.portes)]),
                  tr('Venez en avance, l’entrée est plus rapide.'),
                ),
                if (_e.categories.any((c) => c.tranches))
                  _info(
                    Icone.carte,
                    tr('Payable en plusieurs fois'),
                    [
                      for (final c in _e.categories)
                        if (c.tranches) c.nom,
                    ].join(', '),
                  ),
                _info(
                  Icone.billet,
                  tr('Billet sur votre téléphone'),
                  tr('Il est dans « Mes billets », même sans réseau.'),
                  trait: false,
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );

  Widget _date() {
    final n = DateTime.now().toUtc(),
        j = _e.jour.difference(DateTime.utc(n.year, n.month, n.day)).inDays;
    return Pose(
      child: FormeBillet(
        gauche: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Appui(
              creux: .98,
              onTap: _e.annulation == null ? () => _geste(dansAgenda) : null,
              child: Row(
                children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 62),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: C.rouge,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: BlocDate(_e.jour, inverse: true),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Début à {0}', [heure(_e.debut)]),
                          style: titre(18),
                        ),
                        const SizedBox(height: 4),
                        if (_e.annulation == null)
                          Row(
                            children: [
                              Dessin(
                                Icone.agenda,
                                taille: 15,
                                trait: 2.2,
                                couleur: C.accent,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  tr('Ajouter à mon agenda'),
                                  style: texte(
                                    12.5,
                                    gras: true,
                                    couleur: C.accent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: C.voile(0x1F)),
            Appui(
              creux: .98,
              onTap: () => _geste(itineraire),
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Dessin(
                      Icone.repere,
                      taille: 20,
                      trait: 2.2,
                      couleur: C.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _e.lieu,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: texte(13, gras: true, hauteur: 1.25),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_e.commune} · ${tr('Itinéraire')}',
                            style: texte(12.5, couleur: C.doux),
                          ),
                        ],
                      ),
                    ),
                    Dessin(
                      Icone.chevron,
                      taille: 15,
                      trait: 2.6,
                      couleur: C.accent,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        droite: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (j > 0) ...[
              Text(tr('Dans'), style: texte(11, couleur: C.doux, gras: true)),
              Text('$j', style: titre(30, couleur: C.accent, hauteur: 1)),
              Text(
                j > 1 ? tr('jours') : tr('jour'),
                style: texte(11.5, gras: true, hauteur: 1.2),
              ),
            ] else
              FittedBox(
                child: Text(
                  'Ce\njour',
                  textAlign: TextAlign.center,
                  style: titre(22, couleur: C.accent),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _section(String nom, {Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(header: true, child: Text(nom, style: titre(24))),
  );

  Widget _info(Icone icone, String nom, String detail, {bool trait = true}) =>
      Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          border: trait ? Border(bottom: BorderSide(color: C.trait)) : null,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: C.poudre,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Dessin(icone, taille: 20, trait: 2.2, couleur: C.accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nom, style: texte(15, gras: true)),
                  const SizedBox(height: 2),
                  Text(detail, style: texte(13.5, couleur: C.doux)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _salle(Teintes t) {
    final r = _regard;
    return Container(
      key: _cleSalle,
      height: 290,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: RadialGradient(
          center: const Alignment(0, -.4),
          radius: .9,
          colors: [Color.lerp(C.nuit, t.accent, .3)!, const Color(0xFF120204)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x332A060C),
            blurRadius: 30,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: r == null
          ? null
          : Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _asseoir,
                    // De gauche à droite seulement : la page défile toujours.
                    onHorizontalDragUpdate: (d) => r.tourner(d.delta.dx),
                    child: IgnorePointer(
                      child: Semantics(
                        image: true,
                        label: tr('La salle en relief'),
                        child: TickerMode(
                          enabled: _salleVue,
                          child: VueSalle(
                            regard: r,
                            couleurs: [
                              for (final c in _e.categories)
                                c.couleur & 0xFFFFFF,
                            ],
                            lueur: t.accent,
                            affiche: imageAffiche(_e),
                            onTouche: (_) {},
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: Appui(
                    creux: .94,
                    onTap: _asseoir,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: C.carte,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Dessin(
                            r.depuis == null ? Icone.oeil : Icone.croix,
                            taille: 18,
                            trait: 2.2,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            r.depuis == null
                                ? tr('S’asseoir pour voir')
                                : tr('Quitter cette vue'),
                            style: texte(14, gras: true),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  /// Le prix et le bouton, dans une barre flottante comme le menu.
  Widget _achat() {
    final c = _cat < 0 ? null : _e.categories[_cat],
        prix = c?.prix ?? _e.prixMin;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 8, 8, 8),
      decoration: BoxDecoration(
        color: C.bandeau,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x592A060C),
            blurRadius: 30,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (prix > 0)
                  Text(
                    c?.nom ?? tr('dès'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: texte(
                      12.5,
                      couleur: const Color(0xCCFFFFFF),
                      hauteur: 1.2,
                    ),
                  ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    prix > 0 ? francs(prix) : tr('Gratuit'),
                    style: titre(20, couleur: Colors.white, hauteur: 1.1),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            flex: 5,
            child: _e.venteOuverte
                ? Bouton(
                    tr('Prendre mes places'),
                    icone: Icone.fleche,
                    onTap: _places,
                  )
                : Bouton(
                    _e.annulation != null
                        ? tr('Annulé')
                        : _e.ouverture == null
                        ? tr('Vente fermée')
                        : tr('Vente le {0} {1} à {2}', [
                            _e.ouverture!.day,
                            mois(_e.ouverture!),
                            heure(_e.ouverture!),
                          ]),
                    onTap: null,
                  ),
          ),
        ],
      ),
    );
  }
}

/// Trois lignes, puis « Lire la suite » s'il en reste.
class _Description extends StatefulWidget {
  const _Description(this.mots);
  final String mots;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  bool _tout = false;

  @override
  Widget build(BuildContext context) {
    final style = texte(
      16,
      couleur: C.vin.withValues(alpha: .87),
      hauteur: 1.45,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final mesure = TextPainter(
          text: TextSpan(
            text: widget.mots,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 3,
        )..layout(maxWidth: c.maxWidth);
        final longue = mesure.didExceedMaxLines;
        mesure.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.mots,
              maxLines: _tout ? null : 3,
              overflow: _tout ? null : TextOverflow.ellipsis,
              style: style,
            ),
            if (longue)
              Appui(
                onTap: () => setState(() => _tout = !_tout),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _tout ? tr('Réduire') : tr('Lire la suite'),
                    style: texte(15, gras: true, couleur: C.accent),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
