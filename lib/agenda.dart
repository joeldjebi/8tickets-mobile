import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'briques.dart';
import 'evenement.dart';
import 'favoris.dart';
import 'fiche.dart';
import 'filtres.dart';
import 'recherche.dart';
import 'revente.dart';
import 'reventes.dart';
import 'service.dart';
import 'sortie.dart';
import 'theme.dart';
import 'langue.dart';

/// Le calendrier mène la danse : le ruban suit la liste, et la liste suit le ruban.
class PageAgenda extends StatefulWidget {
  const PageAgenda({super.key, required this.service});
  final Service service;

  @override
  State<PageAgenda> createState() => PageAgendaState();
}

class PageAgendaState extends State<PageAgenda> with WidgetsBindingObserver {
  final _liste = ScrollController(), _ruban = ScrollController();
  final _cles = <String, GlobalKey>{};
  Agenda? _agenda;
  bool _panne = false;
  String? _filtre;
  int _choisi = 0;
  DateTime? _lu;

  /// Les sorties dans l'ordre de l'écran : la une, puis les autres par date.
  List<Evenement> _ordre = const [];
  List<Filtre> _filtres = const [];

  /// Les billets à prendre, du moins cher au plus cher.
  List<(Evenement, Offre)> _offres = const [];
  bool get _enRevente => _filtre == reventeNom;

  /// Tiré à chaque lecture de l'agenda, pour que les sorties à la une passent à tour de rôle.
  double _hasard = 0;
  Evenement? _une;

  /// Vrai pendant que l'app fait défiler elle-même la liste.
  bool _seule = false, _mesure = false;

  Favoris get _favoris => widget.service.favoris;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _favoris.addListener(_trier);
    _favoris.touche.addListener(_rappelTouche);
    _charger();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _favoris.removeListener(_trier);
    _favoris.touche.removeListener(_rappelTouche);
    _liste.dispose();
    _ruban.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lu = _lu;
    // De retour après un moment : les ventes ont pu changer.
    if (state == AppLifecycleState.resumed &&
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
      final premiere = _agenda == null;
      _agenda = a;
      _hasard = Random().nextDouble();
      _lu = DateTime.now();
      _trier();
      _rappelTouche();
      unawaited(_lireReventes());
      if (premiere) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        _centrer();
      }
    } catch (_) {
      if (mounted && _agenda == null) setState(() => _panne = true);
    }
  }

  Future<void> _lireReventes() async {
    try {
      final l = await widget.service.toutesReventes();
      final parSlug = {
        for (final e in _agenda?.evenements ?? const <Evenement>[]) e.slug: e,
      };
      _offres = [
        for (final o in l)
          if (parSlug[o.evenement] case final e?) (e, o),
      ];
    } on Refus catch (_) {
      // Un site plus ancien n'a pas cette liste.
      _offres = const [];
    } catch (_) {
      // Sans réseau, on garde ce qu'on a lu : le site redira si une place est partie.
      return;
    }
    _trier();
  }

  /// Combien de billets en revente pour cette sortie complète, et dès quel prix.
  (int, int)? _reventesDe(Evenement e) {
    if (e.stock != Stock.none) return null;
    final l = _offres.where((o) => o.$1.slug == e.slug);
    return l.isEmpty ? null : (l.length, l.first.$2.total);
  }

  /// Refait la liste après un chargement, un filtre ou un cœur.
  void _trier() {
    if (!mounted) return;
    final tout = _agenda?.evenements ?? const <Evenement>[],
        avant = _evenement?.slug;
    setState(() {
      _filtres = filtres(
        tout,
        _favoris.contient,
        DateTime.now(),
        // Ouverte, la liste reste là même quand le dernier billet vient de partir.
        reventes: _offres.isEmpty && !_enRevente ? null : _offres.length,
      );
      final f = _filtres.where((f) => f.nom == _filtre).firstOrNull;
      if (f == null) _filtre = null;
      _une = f == null ? aLaUne(tout, _hasard) : null;
      _ordre = [
        ?_une,
        if (!_enRevente)
          for (final e in tout)
            if (e != _une && (f == null || f.garde(e))) e,
      ];
      // En haut de la liste, on y reste, même si une autre sortie passe à la une.
      if (_choisi != 0) {
        _choisi = max(0, _ordre.indexWhere((e) => e.slug == avant));
      }
    });
  }

  void _filtrer(String? nom) {
    if (nom == _filtre) return;
    _filtre = nom;
    _choisi = 0;
    _ordre = const [];
    _trier();
    if (_enRevente) {
      if (_liste.hasClients) _liste.jumpTo(0);
      unawaited(_lireReventes());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _centrer());
  }

  /// Un rappel vient d'être touché : sa sortie s'ouvre dès qu'elle est connue.
  void _rappelTouche() {
    final slug = _favoris.touche.value, a = _agenda;
    if (slug == null || a == null || !mounted) return;
    final e = a.evenements.where((e) => e.slug == slug).firstOrNull;
    // Une sortie toute neuve n'est pas dans une liste déjà ancienne : on la relit d'abord.
    final lu = _lu;
    if (e == null &&
        lu != null &&
        DateTime.now().difference(lu) > const Duration(seconds: 10)) {
      unawaited(_charger());
      return;
    }
    _favoris.touche.value = null;
    if (e != null) _ouvrir(e);
  }

  Evenement? get _evenement => _choisi < _ordre.length ? _ordre[_choisi] : null;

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
    final x = Ruban.position(_ordre, e.jour) - p.viewportDimension / 2;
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
    final boite =
        _cles[_ordre[i].slug]?.currentContext?.findRenderObject() as RenderBox?;
    final vue = _liste.position.context.storageContext.findRenderObject();
    return boite?.localToGlobal(Offset.zero, ancestor: vue).dy;
  }

  bool _suivre(ScrollNotification n) {
    if (n.depth == 0 && n is ScrollUpdateNotification && !_seule && !_mesure) {
      // Une fois la page dessinée : avant, les hauteurs datent d'une image.
      _mesure = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _mesure = false;
        if (mounted && !_seule) _lire();
      });
    }
    return false;
  }

  /// La sortie lue est sous le ruban ; près de la fin, la ligne descend
  /// jusqu'en bas pour que les dernières aient aussi leur tour.
  void _lire() {
    if (_ordre.isEmpty || !_liste.hasClients) return;
    final m = _liste.position, vue = m.viewportDimension;
    final fin = m.maxScrollExtent < vue
        ? m.pixels / max(1, m.maxScrollExtent)
        : 1 - m.extentAfter / vue;
    const depart = Ruban.fin + 90;
    final ligne = depart + (vue - depart) * fin.clamp(0, 1);
    var i = 0;
    for (var k = 0; k < _ordre.length; k++) {
      if ((_haut(k) ?? double.infinity) < ligne) i = k;
    }
    _choisir(i);
  }

  /// Mène à la sortie de ce jour, ou à la suivante.
  Future<void> _toucher(DateTime jour) async {
    final vise = _ordre
        .where((e) => !e.jour.isBefore(jour))
        .fold<Evenement?>(
          null,
          (a, e) => a == null || e.jour.isBefore(a.jour) ? e : a,
        );
    if (vise == null) return;
    if (vise.jour != jour) {
      dire(context, tr('Rien ce jour-là. Voici la prochaine sortie.'));
    }
    final i = _ordre.indexOf(vise), y = _haut(i);
    _choisir(i);
    if (y == null) return;
    _seule = true;
    final p = _liste.position;
    await _aller(
      _liste,
      (p.pixels + y - Ruban.fin - 12).clamp(0, p.maxScrollExtent).toDouble(),
    );
    _seule = false;
  }

  /// Remonte tout en haut.
  Future<void> debut() async {
    if (!_liste.hasClients) return;
    _seule = true;
    if (_ordre.isNotEmpty) _choisir(0);
    await _aller(_liste, 0);
    _seule = false;
  }

  void _ouvrir(Evenement e) => Navigator.of(context).push(
    CupertinoPageRoute<void>(
      builder: (_) => PageFiche(e, service: widget.service),
    ),
  );

  void _chercher() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) =>
          PageRecherche(_agenda!.evenements, service: widget.service),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final a = _agenda, plein = a != null && a.evenements.isNotEmpty;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: C.accent,
        backgroundColor: C.carte,
        onRefresh: _charger,
        child: NotificationListener<ScrollNotification>(
          onNotification: _suivre,
          child: CustomScrollView(
            controller: _liste,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _tete(plein)),
              // Seul le ruban reste en haut, plus fin. Les reventes n'en ont pas besoin.
              if (!_enRevente)
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _RubanColle(
                    Ruban(
                      controller: _ruban,
                      evenements: _ordre,
                      choisi: _evenement?.jour,
                      toucher: _ordre.isEmpty ? null : _toucher,
                    ),
                  ),
                ),
              if (_filtres.isNotEmpty)
                SliverToBoxAdapter(
                  key: const ValueKey('pastilles'),
                  child: _pastilles(),
                ),
              if (_panne)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _Message(
                    titre: tr('Pas de connexion'),
                    texte: tr('Vérifiez votre réseau, puis réessayez.'),
                    bouton: Bouton(tr('Réessayer'), onTap: _charger),
                  ),
                )
              else if (a == null)
                const SliverToBoxAdapter(child: _Attente())
              else if (!plein)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _Message(
                    titre: tr('Rien de prévu pour l’instant'),
                    texte: tr('Les prochaines sorties arriveront ici.'),
                  ),
                )
              else if (_enRevente)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    10,
                    20,
                    MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: ListeReventes(
                      _offres,
                      evenements: a.evenements,
                      service: widget.service,
                      relire: _lireReventes,
                      ouvrir: _ouvrir,
                    ),
                  ),
                )
              else
                // Toutes les sorties sont mesurées : le calendrier peut viser n'importe laquelle.
                SliverToBoxAdapter(child: _sorties(a)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tete(bool plein) => Column(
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
              // Rouge sur blanc, ou tout blanc sur fond sombre.
              color: C.sombre ? Colors.white : null,
              semanticLabel: '8Tickets',
            ),
            if (plein)
              Appui(
                label: tr('Rechercher'),
                creux: .9,
                onTap: _chercher,
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: C.poudre,
                    shape: BoxShape.circle,
                  ),
                  child: const Dessin(Icone.loupe, trait: 2.2),
                ),
              )
            else
              const SizedBox(height: 44),
          ],
        ),
      ),
      if (_enRevente)
        const SizedBox(height: 10)
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Montee(
            child: Text(
              tr('Que faire ces\nprochains jours ?'),
              style: titre(29, hauteur: .98),
            ),
          ),
        ),
    ],
  );

  Widget _pastilles() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        for (final f in [null, ..._filtres])
          _Pastille(
            f?.nom ?? tr('Tout'),
            coeur: f?.coeur ?? false,
            nombre: f?.nombre,
            choisie: f?.nom == _filtre,
            onTap: () => _filtrer(f?.nom),
          ),
      ],
    ),
  );

  Widget _sorties(Agenda a) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      12,
      20,
      MediaQuery.paddingOf(context).bottom + 24,
    ),
    child: Column(
      children: [
        if (a.horsLigne)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 18),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: C.poudre,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              tr('Sans connexion : voici la liste de votre dernière visite.'),
              style: texte(13.5),
            ),
          ),
        for (final (i, e) in _ordre.indexed)
          Padding(
            key: _cles.putIfAbsent(e.slug, GlobalKey.new),
            padding: EdgeInsets.only(bottom: e == _une ? 24 : 16),
            child: Montee(
              rang: i,
              child: e == _une
                  ? CarteUne(
                      e,
                      favoris: _favoris,
                      reventes: _reventesDe(e),
                      ouvrir: () => _ouvrir(e),
                    )
                  : _datee(e, i),
            ),
          ),
      ],
    ),
  );

  /// Une sortie : la date à gauche, qui reste visible, et la carte à droite.
  Widget _datee(Evenement e, int i) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 52,
          child: Builder(
            builder: (context) => Flow(
              delegate: _DateCollee(Scrollable.of(context).position, context),
              children: [BlocDate(e.jour)],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: CarteSortie(
            e,
            rang: i,
            reventes: _reventesDe(e),
            favoris: _favoris,
            ouvrir: () => _ouvrir(e),
          ),
        ),
      ],
    ),
  );
}

class _Pastille extends StatelessWidget {
  const _Pastille(
    this.nom, {
    required this.choisie,
    required this.coeur,
    required this.onTap,
    this.nombre,
  });
  final String nom;
  final bool choisie, coeur;

  /// Billets en revente.
  final int? nombre;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final encre = choisie ? C.surChoix : C.vin;
    return Appui(
      choisi: choisie,
      creux: .93,
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        child: AnimatedContainer(
          duration: Duration(milliseconds: calme(context) ? 0 : 300),
          padding: const EdgeInsets.symmetric(horizontal: 15),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: choisie ? C.choix : C.poudre,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (coeur) ...[
                Dessin(
                  Icone.coeur,
                  taille: 16,
                  couleur: choisie ? C.surChoix : C.accent,
                  plein: true,
                ),
                const SizedBox(width: 7),
              ],
              if (nombre != null) ...[
                Dessin(Icone.revente, taille: 16, couleur: encre, trait: 2.2),
                const SizedBox(width: 7),
              ],
              Text(nom, style: texte(14, couleur: encre, gras: true)),
              if (nombre case final n? when n > 0) ...[
                const SizedBox(width: 7),
                Container(
                  constraints: const BoxConstraints(minWidth: 19),
                  height: 19,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: C.rouge,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$n',
                    textScaler: TextScaler.noScaling,
                    style: texte(
                      11,
                      couleur: Colors.white,
                      gras: true,
                      hauteur: 1,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Le ruban collé en haut de la liste, qui s'affine quand on descend.
class _RubanColle extends SliverPersistentHeaderDelegate {
  const _RubanColle(this.ruban);
  final Ruban ruban;

  @override
  double get maxExtent => Ruban.plein;
  @override
  double get minExtent => Ruban.fin;

  @override
  Widget build(BuildContext context, double passe, bool dessus) =>
      AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: C.fond,
          boxShadow: [
            BoxShadow(
              color: dessus ? const Color(0x1F2A060C) : const Color(0x002A060C),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ruban,
      );

  @override
  bool shouldRebuild(_RubanColle avant) => true;
}

/// Un jour à afficher, ou une suite de jours vides réduite à des traits.
class _Morceau {
  _Morceau(this.jour, this.sorties, {this.vides = 0, required this.mois});
  final DateTime jour;
  final List<Evenement> sorties;
  int vides;

  /// Premier du mois à l'écran : le nom du mois le précède.
  final bool mois;

  double get largeur =>
      (mois ? Ruban._mois + Ruban._ecart : 0) +
      (vides > 0 ? vides * Ruban._trait : Ruban._jour) +
      Ruban._ecart;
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

  /// Hauteur, puis hauteur une fois collé en haut.
  static const plein = 64.0, fin = 50.0;
  static const _jour = 40.0, _mois = 16.0, _ecart = 6.0, _bord = 20.0;
  static const _trait = 8.0;
  static DateTime get aujourdhui => jourDe(DateTime.now());

  static List<_Morceau> _morceaux(List<Evenement> evenements) {
    final debut = aujourdhui, sorties = <DateTime, List<Evenement>>{};
    for (final e in evenements) {
      (sorties[e.jour] ??= []).add(e);
    }
    final fin = sorties.keys.fold(
      debut.add(Duration(days: sorties.isEmpty ? 14 : 0)),
      (a, b) => b.isAfter(a) ? b : a,
    );
    final l = <_Morceau>[];
    for (var d = debut; !d.isAfter(fin); d = d.add(const Duration(days: 1))) {
      final mois = d == debut || d.day == 1, s = sorties[d];
      if (s != null || d == debut) {
        l.add(_Morceau(d, s ?? const [], mois: mois));
      } else if (mois || l.last.vides == 0) {
        l.add(_Morceau(d, const [], vides: 1, mois: mois));
      } else {
        l.last.vides++;
      }
    }
    return l;
  }

  /// Milieu d'un jour dans le ruban.
  static double position(List<Evenement> evenements, DateTime jour) {
    var x = _bord;
    for (final m in _morceaux(evenements)) {
      if (m.jour == jour) {
        return x + m.largeur - (_ecart + _jour) / 2;
      }
      x += m.largeur;
    }
    return x;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => ListView(
      controller: controller,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: _bord),
      clipBehavior: Clip.none,
      children: [
        for (final m in _morceaux(evenements))
          Row(
            key: ValueKey(m.jour),
            children: [
              if (m.mois)
                Container(
                  width: _mois,
                  margin: const EdgeInsets.only(right: _ecart),
                  alignment: Alignment.center,
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: FittedBox(
                      child: Text(
                        mois(m.jour).toUpperCase(),
                        textScaler: TextScaler.noScaling,
                        style: titre(
                          11.5,
                          couleur: C.accent,
                          hauteur: 1,
                        ).copyWith(letterSpacing: .8),
                      ),
                    ),
                  ),
                ),
              if (m.vides > 0)
                Appui(
                  label: m.vides > 1
                      ? tr('Rien pendant {0} jours, sortie suivante', [m.vides])
                      : tr('Rien pendant 1 jour, sortie suivante'),
                  onTap: toucher == null ? null : () => toucher!(m.jour),
                  child: CustomPaint(
                    size: Size(m.vides * _trait + _ecart, double.infinity),
                    painter: _Traits(m.jour, m.vides),
                  ),
                )
              else
                _Jour(
                  m.jour,
                  aujourdhui: m.jour == aujourdhui,
                  choisi: m.jour == choisi,
                  sorties: m.sorties,
                  // De 6 à 3 pendant que le ruban s'affine.
                  marge:
                      3 + 3 * ((c.maxHeight - fin) / (plein - fin)).clamp(0, 1),
                  toucher: toucher == null ? null : () => toucher!(m.jour),
                ),
            ],
          ),
      ],
    ),
  );
}

/// Les jours vides, un trait chacun ; plus haut et rosé le week-end.
class _Traits extends CustomPainter {
  const _Traits(this.debut, this.nombre);
  final DateTime debut;
  final int nombre;

  @override
  void paint(Canvas toile, Size s) {
    for (var i = 0; i < nombre; i++) {
      final fete = debut.add(Duration(days: i)).weekday >= DateTime.saturday,
          x = Ruban._ecart / 2 + (i + .5) * Ruban._trait,
          h = fete ? 9.0 : 5.0;
      toile.drawLine(
        Offset(x, s.height / 2 - h),
        Offset(x, s.height / 2 + h),
        Paint()
          ..color = fete ? C.rose : C.voile(0x33)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_Traits a) => a.debut != debut || a.nombre != nombre;
}

class _Jour extends StatelessWidget {
  const _Jour(
    this.jour, {
    required this.aujourdhui,
    required this.choisi,
    required this.sorties,
    required this.marge,
    required this.toucher,
  });
  final DateTime jour;

  /// Au-dessus et en dessous : le doigt a toute la hauteur du ruban.
  final double marge;
  final bool aujourdhui, choisi;
  final List<Evenement> sorties;
  final VoidCallback? toucher;

  @override
  Widget build(BuildContext context) {
    final duree = Duration(milliseconds: calme(context) ? 0 : 400);
    final couleur = choisi
        ? Colors.white
        : aujourdhui
        ? C.accent
        : C.vin;
    return Appui(
      label: [
        if (aujourdhui) tr('Aujourd’hui'),
        dateLongue(jour),
        for (final e in sorties) e.nom,
      ].join(', '),
      choisi: choisi,
      creux: .92,
      onTap: toucher,
      child: Container(
        // Transparente, mais elle répond au doigt.
        color: Colors.transparent,
        padding: EdgeInsets.symmetric(
          horizontal: Ruban._ecart / 2,
          vertical: marge,
        ),
        child: AnimatedScale(
          scale: choisi ? 1.06 : 1,
          duration: duree,
          curve: ressort,
          child: AnimatedContainer(
            duration: duree,
            curve: Curves.easeOut,
            width: Ruban._jour,
            decoration: BoxDecoration(
              color: choisi
                  ? C.rouge
                  : sorties.isNotEmpty
                  ? C.poudre
                  : const Color(0x00FCE8EB),
              borderRadius: BorderRadius.circular(14),
              border: aujourdhui && !choisi
                  ? Border.all(color: C.accent, width: 1.5)
                  : null,
              boxShadow: [
                BoxShadow(
                  color: choisi
                      ? const Color(0x44E31837)
                      : const Color(0x00E31837),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  aujourdhui ? tr('AUJ.') : jourLettre(jour).toUpperCase(),
                  maxLines: 1,
                  softWrap: false,
                  textScaler: TextScaler.noScaling,
                  style: texte(10, couleur: couleur, gras: true, hauteur: 1.2),
                ),
                Text(
                  '${jour.day}',
                  textScaler: TextScaler.noScaling,
                  style: titre(16.5, couleur: couleur, hauteur: 1.1),
                ),
                // Un seul point : il y a quelque chose ce jour-là.
                if (sorties.isNotEmpty)
                  Container(
                    width: 5,
                    height: 5,
                    margin: const EdgeInsets.only(top: 2),
                    decoration: BoxDecoration(
                      color: choisi ? Colors.white : C.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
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
        (Ruban.fin + 10 - y).clamp(6.0, max(6.0, reste)),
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
    label: tr('Chargement des sorties'),
    child: Boucle(
      secondes: 1,
      dessine: (k, enfant) => Opacity(opacity: .45 + .55 * k, child: enfant),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 60, 20, 0),
        child: Column(
          children: [
            _bloc(double.infinity, 380, 28),
            const SizedBox(height: 24),
            for (var i = 0; i < 2; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 22),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _bloc(52, 64, 14),
                    const SizedBox(width: 12),
                    Expanded(child: _bloc(double.infinity, 150, 22)),
                  ],
                ),
              ),
          ],
        ),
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

TextStyle get _titre => titre(22);
TextStyle get _texte => texte(15, couleur: C.doux);
