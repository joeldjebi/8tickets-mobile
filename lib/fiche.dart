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
  final _cleSalle = GlobalKey();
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
        b = _defile.hasClients && _defile.offset > h * .5;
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

  Future<bool> _partager() async {
    if (await partager(_e) && mounted) dire(context, tr('Lien copié.'));
    return true;
  }

  void _allumer(int i) {
    setState(() => _cat = _cat == i ? -1 : i);
    _regard
      ?..categorie = _cat
      ..asseoir(null);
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
                child: Appui(
                  label: tr('Retour à l’agenda'),
                  creux: .9,
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 46,
                    height: 46,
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
                    child: Dessin(Icone.retour, couleur: C.vin, trait: 2.4),
                  ),
                ),
              ),
              Positioned(
                right: 14,
                top: marges.top + 4,
                child: Coeur(_e, favoris: widget.service.favoris, taille: 46),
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
            padding: EdgeInsets.fromLTRB(72, haut, 72, 0),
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
              Text(
                _e.annulation == null
                    ? _e.description
                    : '${tr('Cet événement est annulé.')} ${_e.annulation}',
                style: texte(
                  17,
                  gras: _e.annulation != null,
                  couleur: C.vin.withValues(alpha: .87),
                  hauteur: 1.45,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr('Organisé par {0}', [_e.organisateur]),
                style: texte(13.5, couleur: C.doux),
              ),
              if (_e.annulation == null) ...[
                const SizedBox(height: 16),
                Gestes([
                  Geste(
                    Icone.partage,
                    'WhatsApp',
                    onTap: () => surWhatsApp(_e),
                  ),
                  Geste(Icone.fleche, tr('Envoyer le lien'), onTap: _partager),
                  Geste(
                    Icone.agenda,
                    tr('Ajouter à mon agenda'),
                    onTap: () => dansAgenda(_e),
                  ),
                ]),
              ],
              if (Attente.utile(_e)) Attente(_e, service: widget.service),
              _section(tr('La salle'), '${_e.lieu}, ${_e.commune}'),
              Gestes([
                Geste(
                  Icone.repere,
                  tr('Itinéraire'),
                  onTap: () => itineraire(_e),
                ),
              ]),
              const SizedBox(height: 14),
              _salle(t),
              _section(
                tr('Les places'),
                _e.placesLibres
                    ? tr(
                        'Places non numérotées : vous vous installez librement dans votre catégorie.',
                      )
                    : tr('Touchez un prix pour voir où vous serez.'),
              ),
              for (final (i, c) in _e.categories.indexed) _prix(i, c),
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
        gauche: Row(
          children: [
            Container(
              constraints: const BoxConstraints(minWidth: 62),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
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
                  Text(tr('Début à {0}', [heure(_e.debut)]), style: titre(18)),
                  const SizedBox(height: 4),
                  Text(
                    tr('Portes à {0}', [heure(_e.portes)]),
                    style: texte(13.5, couleur: C.doux),
                  ),
                ],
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

  Widget _section(String nom, String fin) => Padding(
    padding: const EdgeInsets.only(top: 30, bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(nom, style: titre(26))),
        const SizedBox(height: 5),
        Text(fin, style: texte(14, couleur: C.doux)),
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

  Widget _prix(int i, Categorie c) {
    final choisie = i == _cat;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Appui(
        choisi: choisie,
        creux: .98,
        onTap: () => _allumer(i),
        child: AnimatedContainer(
          duration: Duration(milliseconds: calme(context) ? 0 : 350),
          curve: douceur,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          decoration: BoxDecoration(
            color: choisie ? C.choix : C.poudre,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Color(c.couleur),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: choisie
                        ? C.surChoix.withValues(alpha: .4)
                        : C.voile(0x33),
                    width: 1.5,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.nom,
                      style: texte(
                        16,
                        gras: true,
                        couleur: choisie ? C.surChoix : C.vin,
                      ),
                    ),
                    if (c.tranches)
                      Text(
                        tr('Payable en plusieurs fois'),
                        style: texte(
                          13,
                          couleur: choisie ? C.surChoix : C.doux,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                c.prix == 0 ? tr('Gratuit') : francs(c.prix),
                style: titre(20, couleur: choisie ? C.surChoix : C.vin),
              ),
            ],
          ),
        ),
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
