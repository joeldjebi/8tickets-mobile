import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'briques.dart';
import 'evenement.dart';
import 'fiche.dart';
import 'scene.dart';
import 'service.dart';
import 'theme.dart';

/// Le calendrier mène la danse : le ruban suit la liste, et la liste suit le ruban.
class PageAgenda extends StatefulWidget {
  const PageAgenda({super.key, required this.service});
  final Service service;

  @override
  State<PageAgenda> createState() => _PageAgendaState();
}

class _PageAgendaState extends State<PageAgenda> with WidgetsBindingObserver {
  final _liste = ScrollController(), _ruban = ScrollController();
  List<GlobalKey> _cles = [];
  Agenda? _agenda;
  bool _panne = false;
  int _choisi = 0;
  DateTime? _lu;

  /// Vrai pendant que l'app fait défiler elle-même la liste.
  bool _seule = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _charger();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _liste.dispose();
    _ruban.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    final lu = _lu;
    // De retour après un moment : les ventes ont pu changer.
    if (etat == AppLifecycleState.resumed &&
        (lu == null ||
            DateTime.now().difference(lu) > const Duration(minutes: 2))) {
      _charger();
    }
  }

  Future<void> _charger() async {
    if (_panne) setState(() => _panne = false);
    try {
      final a = await widget.service.agenda();
      if (!mounted) return;
      final avant = _evenement?.slug, premiere = _agenda == null;
      setState(() {
        _agenda = a;
        _lu = DateTime.now();
        _cles = [for (final _ in a.evenements) GlobalKey()];
        _choisi = max(0, a.evenements.indexWhere((e) => e.slug == avant));
      });
      if (premiere) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        _centrer();
      }
    } catch (_) {
      if (mounted && _agenda == null) setState(() => _panne = true);
    }
  }

  List<Evenement> get _evenements => _agenda?.evenements ?? const [];
  Evenement? get _evenement =>
      _choisi < _evenements.length ? _evenements[_choisi] : null;

  void _choisir(int i) {
    if (i == _choisi) return;
    setState(() => _choisi = i);
    HapticFeedback.selectionClick();
    _centrer();
  }

  void _centrer() {
    final e = _evenement;
    if (!mounted || e == null || !_ruban.hasClients) return;
    final p = _ruban.position;
    final x = Ruban.position(e.jour) - p.viewportDimension / 2;
    _aller(_ruban, x.clamp(0, p.maxScrollExtent).toDouble());
  }

  Future<void> _aller(ScrollController c, double x) async {
    if (calme(context)) return c.jumpTo(x);
    await c.animateTo(
      x,
      duration: const Duration(milliseconds: 550),
      curve: douceur,
    );
  }

  /// Haut d'une sortie, mesuré depuis le haut de la partie visible.
  double? _haut(int i) {
    final boite = _cles[i].currentContext?.findRenderObject() as RenderBox?;
    final vue = _liste.position.context.storageContext.findRenderObject();
    return boite?.localToGlobal(Offset.zero, ancestor: vue).dy;
  }

  bool _suivre(ScrollNotification n) {
    if (n.depth != 0 || n is! ScrollUpdateNotification || _seule) return false;
    var i = 0;
    for (var k = 0; k < _cles.length; k++) {
      if ((_haut(k) ?? double.infinity) < 140) i = k;
    }
    if (n.metrics.pixels >= n.metrics.maxScrollExtent && n.metrics.pixels > 0) {
      i = _cles.length - 1;
    }
    _choisir(i);
    return false;
  }

  Future<void> _toucher(DateTime jour) async {
    var i = _evenements.indexWhere((e) => !e.jour.isBefore(jour));
    if (i < 0) i = _evenements.length - 1;
    if (_evenements[i].jour != jour) {
      final avant = _evenements[i].jour.isBefore(jour);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: C.vin,
            shape: const StadiumBorder(),
            duration: const Duration(milliseconds: 2200),
            content: Text(
              avant
                  ? 'Rien ce jour-là. Voici la dernière sortie.'
                  : 'Rien ce jour-là. Voici la prochaine sortie.',
              textAlign: TextAlign.center,
              style: texte(14, couleur: Colors.white, gras: true),
            ),
          ),
        );
    }
    final y = _haut(i);
    _choisir(i);
    if (y == null) return;
    _seule = true;
    final p = _liste.position;
    await _aller(
      _liste,
      (p.pixels + y - 8).clamp(0, p.maxScrollExtent).toDouble(),
    );
    _seule = false;
  }

  Future<void> _debut() async {
    if (_evenements.isEmpty) return;
    _seule = true;
    _choisir(0);
    unawaited(_aller(_ruban, 0));
    await _aller(_liste, 0);
    _seule = false;
  }

  void _ouvrir(Evenement e) => Navigator.of(context).push(
    CupertinoPageRoute<void>(
      builder: (_) => PageFiche(e, service: widget.service),
    ),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Image.asset(
                'assets/marque/logo.png',
                height: 34,
                semanticLabel: '8Tickets',
              ),
              Appui(
                label: 'Revenir au début',
                creux: .9,
                onTap: _debut,
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: C.poudre,
                    shape: BoxShape.circle,
                  ),
                  child: const Dessin(Icone.agenda),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Montee(
            child: Text(
              'Que faire ces\nprochains jours ?',
              style: titre(29, hauteur: .98),
            ),
          ),
        ),
        Ruban(
          controller: _ruban,
          evenements: _evenements,
          choisi: _evenement?.jour,
          toucher: _evenements.isEmpty ? null : _toucher,
        ),
        Expanded(child: _contenu()),
      ],
    ),
  );

  Widget _contenu() {
    if (_panne) {
      return _Message(
        titre: 'Pas de connexion',
        texte: 'Vérifiez votre réseau, puis réessayez.',
        bouton: Bouton('Réessayer', onTap: _charger),
      );
    }
    final a = _agenda;
    if (a == null) return const _Attente();
    final bas = MediaQuery.paddingOf(context).bottom + 24;
    return RefreshIndicator(
      color: C.rouge,
      backgroundColor: Colors.white,
      onRefresh: _charger,
      child: a.evenements.isEmpty
          ? ListView(
              children: const [
                SizedBox(height: 60),
                _Message(
                  titre: 'Rien de prévu pour l’instant',
                  texte: 'Les prochaines sorties arriveront ici.',
                ),
              ],
            )
          : NotificationListener<ScrollNotification>(
              onNotification: _suivre,
              // Toutes les sorties sont mesurées : le calendrier peut viser n'importe laquelle.
              child: SingleChildScrollView(
                controller: _liste,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(20, 6, 20, bas),
                child: Column(
                  children: [
                    if (a.horsLigne)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 18),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: C.poudre,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'Sans connexion : voici la liste de votre dernière visite.',
                          style: texte(13.5),
                        ),
                      ),
                    for (final (i, e) in a.evenements.indexed)
                      Padding(
                        key: _cles[i],
                        padding: const EdgeInsets.only(bottom: 22),
                        child: Montee(
                          rang: i,
                          child: Sortie(e, rang: i, ouvrir: () => _ouvrir(e)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Le ruban des jours, d'aujourd'hui à la dernière sortie.
class Ruban extends StatelessWidget {
  const Ruban({
    super.key,
    required this.controller,
    required this.evenements,
    required this.choisi,
    required this.toucher,
  });
  final ScrollController controller;
  final List<Evenement> evenements;
  final DateTime? choisi;
  final ValueChanged<DateTime>? toucher;

  static const _jour = 46.0, _mois = 22.0, _ecart = 6.0, _bord = 20.0;
  static DateTime get aujourdhui {
    final n = DateTime.now().toUtc();
    return DateTime.utc(n.year, n.month, n.day);
  }

  static bool _nouveauMois(DateTime d, int k) => k == 0 || d.day == 1;

  /// Milieu d'un jour dans le ruban.
  static double position(DateTime jour) {
    final debut = aujourdhui, n = jour.difference(debut).inDays;
    var x = _bord;
    for (var k = 0; k <= n; k++) {
      if (_nouveauMois(debut.add(Duration(days: k)), k)) x += _mois + _ecart;
      if (k < n) x += _jour + _ecart;
    }
    return x + _jour / 2;
  }

  @override
  Widget build(BuildContext context) {
    final debut = aujourdhui, sorties = {for (final e in evenements) e.jour: e};
    final n = evenements.isEmpty
        ? 30
        : max(30, evenements.last.jour.difference(debut).inDays + 8);
    return SizedBox(
      height: 90,
      child: ListView.builder(
        controller: controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: _bord, vertical: 9),
        clipBehavior: Clip.none,
        itemCount: n,
        itemBuilder: (context, k) {
          final d = debut.add(Duration(days: k));
          final jour = Padding(
            padding: const EdgeInsets.only(right: _ecart),
            child: _Jour(
              d,
              aujourdhui: k == 0,
              choisi: d == choisi,
              sortie: sorties[d],
              toucher: toucher == null ? null : () => toucher!(d),
            ),
          );
          if (!_nouveauMois(d, k)) return jour;
          return Row(
            children: [
              Container(
                width: _mois,
                margin: const EdgeInsets.only(right: _ecart),
                alignment: Alignment.center,
                child: RotatedBox(
                  quarterTurns: 3,
                  child: FittedBox(
                    child: Text(
                      moisEntier(d).toUpperCase(),
                      textScaler: TextScaler.noScaling,
                      style: titre(
                        13,
                        couleur: C.rouge,
                        hauteur: 1,
                      ).copyWith(letterSpacing: 1),
                    ),
                  ),
                ),
              ),
              jour,
            ],
          );
        },
      ),
    );
  }
}

class _Jour extends StatelessWidget {
  const _Jour(
    this.jour, {
    required this.aujourdhui,
    required this.choisi,
    required this.sortie,
    required this.toucher,
  });
  final DateTime jour;
  final bool aujourdhui, choisi;
  final Evenement? sortie;
  final VoidCallback? toucher;

  @override
  Widget build(BuildContext context) {
    final duree = Duration(milliseconds: calme(context) ? 0 : 400);
    final couleur = choisi
        ? Colors.white
        : aujourdhui
        ? C.rouge
        : sortie != null
        ? C.vin
        : const Color(0xA62A060C);
    Widget dessin(Color point) => AnimatedContainer(
      duration: duree,
      curve: Curves.easeOut,
      width: Ruban._jour,
      decoration: BoxDecoration(
        color: choisi
            ? C.rouge
            : sortie != null
            ? C.poudre
            : const Color(0x00FCE8EB),
        borderRadius: BorderRadius.circular(16),
        border: aujourdhui && !choisi
            ? Border.all(color: C.rouge, width: 1.5)
            : null,
        boxShadow: [
          BoxShadow(
            color: choisi ? const Color(0x44E31837) : const Color(0x00E31837),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            aujourdhui ? 'AUJ.' : jourLettre(jour).toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: texte(11, couleur: couleur, gras: true),
          ),
          Text(
            '${jour.day}',
            textScaler: TextScaler.noScaling,
            style: titre(19, couleur: couleur, hauteur: 1.15),
          ),
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: sortie == null
                  ? Colors.transparent
                  : choisi
                  ? Colors.white
                  : point,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
    return Appui(
      label: [
        if (aujourdhui) 'Aujourd’hui',
        dateLongue(jour),
        ?sortie?.nom,
      ].join(', '),
      choisi: choisi,
      creux: .92,
      onTap: toucher,
      child: AnimatedSlide(
        offset: Offset(0, choisi ? -.03 : 0),
        duration: duree,
        curve: ressort,
        child: AnimatedScale(
          scale: choisi ? 1.08 : 1,
          duration: duree,
          curve: ressort,
          child: sortie == null
              ? dessin(Colors.transparent)
              : AvecTeintes(
                  sortie!,
                  key: ValueKey(sortie!.slug),
                  builder: (_, t) => dessin(t.accent),
                ),
        ),
      ),
    );
  }
}

/// Une sortie : la date à gauche, qui reste visible, et la carte à droite.
class Sortie extends StatelessWidget {
  const Sortie(
    this.evenement, {
    super.key,
    required this.rang,
    required this.ouvrir,
  });
  final Evenement evenement;
  final int rang;
  final VoidCallback ouvrir;

  @override
  Widget build(BuildContext context) {
    final e = evenement;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 52,
            child: Flow(
              delegate: _DateCollee(Scrollable.of(context).position, context),
              children: [BlocDate(e.jour)],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Appui(
              label:
                  '${e.nom}, ${dateLongue(e.jour)} à ${heure(e.debut)}, ${e.lieu}',
              onTap: ouvrir,
              child: AvecTeintes(
                e,
                key: ValueKey(e.slug),
                builder: (_, t) =>
                    _carte(e, t.fond, MediaQuery.sizeOf(context).width),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _carte(Evenement e, Color fond, double largeur) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      boxShadow: const [
        BoxShadow(color: Color(0x1A2A060C), spreadRadius: 1),
        BoxShadow(
          color: Color(0x142A060C),
          blurRadius: 26,
          offset: Offset(0, 12),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          padding: const EdgeInsets.all(14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: const Alignment(-.4, -1),
              end: const Alignment(.6, 2),
              colors: [fond, C.nuit],
            ),
          ),
          child: VolAffiche(
            e,
            child: Affiche(
              e,
              // Écran, moins les marges, la date et le cadre de l'affiche.
              largeur: largeur - 40 - 64 - 28,
              hauteur: 190,
              depart: (rang * .23) % 1,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${e.genre} · ${heure(e.debut)}',
                style: texte(12, couleur: C.doux, gras: true),
              ),
              const SizedBox(height: 3),
              Text(e.nom, style: titre(20)),
              const SizedBox(height: 4),
              Text(
                '${e.lieu}, ${e.commune}',
                style: texte(13.5, couleur: C.doux, hauteur: 1.3),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(child: PrixDes(e)),
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: C.rouge,
                      shape: BoxShape.circle,
                    ),
                    child: const Dessin(
                      Icone.fleche,
                      taille: 20,
                      couleur: Colors.white,
                      trait: 2.4,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// « dès 8 000 F », « Gratuit » ou « Vente fermée ».
class PrixDes extends StatelessWidget {
  const PrixDes(this.evenement, {super.key});
  final Evenement evenement;

  @override
  Widget build(BuildContext context) {
    final e = evenement;
    if (e.prixMin == 0) return Text('Gratuit', style: titre(16));
    return Text.rich(
      TextSpan(
        text: 'dès ',
        style: texte(13, couleur: C.doux),
        children: [
          TextSpan(text: francs(e.prixMin), style: titre(16)),
          if (!e.venteOuverte)
            TextSpan(
              text: '\nVente fermée',
              style: texte(12.5, couleur: C.doux, gras: true),
            ),
        ],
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
            couleur: c ?? C.rouge,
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

/// Garde la date en haut de l'écran tant que sa carte est visible.
class _DateCollee extends FlowDelegate {
  _DateCollee(this.position, this.contexte) : super(repaint: position);
  final ScrollPosition position;
  final BuildContext contexte;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints c) =>
      BoxConstraints.tightFor(width: c.maxWidth);

  @override
  void paintChildren(FlowPaintingContext context) {
    final boite = contexte.findRenderObject() as RenderBox?;
    final vue = position.context.storageContext.findRenderObject();
    if (boite == null || !boite.attached || vue == null) return;
    final y = boite.localToGlobal(Offset.zero, ancestor: vue).dy;
    final reste = max(
      0.0,
      context.size.height - context.getChildSize(0)!.height,
    );
    context.paintChild(
      0,
      transform: Matrix4.translationValues(
        0,
        (6 - y).clamp(6.0, max(6.0, reste)),
        0,
      ),
    );
  }

  @override
  bool shouldRepaint(_DateCollee avant) =>
      position != avant.position || contexte != avant.contexte;
}

class _Attente extends StatelessWidget {
  const _Attente();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Chargement des sorties',
    child: Boucle(
      secondes: 1,
      dessine: (k, enfant) => Opacity(opacity: .45 + .55 * k, child: enfant),
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
        children: [
          for (var i = 0; i < 2; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _bloc(52, 64, 14),
                  const SizedBox(width: 12),
                  Expanded(child: _bloc(double.infinity, 330, 24)),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  Widget _bloc(double l, double h, double r) => Container(
    width: l,
    height: h,
    decoration: BoxDecoration(
      color: C.poudre,
      borderRadius: BorderRadius.circular(r),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.titre, required this.texte, this.bouton});
  final String titre, texte;
  final Widget? bouton;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(30, 0, 30, 60),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(titre, textAlign: TextAlign.center, style: _titre),
          const SizedBox(height: 8),
          Text(texte, textAlign: TextAlign.center, style: _texte),
          if (bouton != null) ...[const SizedBox(height: 22), bouton!],
        ],
      ),
    ),
  );
}

final _titre = titre(22), _texte = texte(15, couleur: C.doux);
