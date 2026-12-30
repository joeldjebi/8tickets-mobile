import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'briques.dart';
import 'commande.dart';
import 'evenement.dart';
import 'paiement.dart';
import 'revente.dart';
import 'salle.dart';
import 'service.dart';
import 'talon.dart';
import 'theme.dart';
import 'vue_salle.dart';
import 'langue.dart';

/// Huit places au plus par commande, comme sur le site.
const _maximum = 8;
String get _plein => tr('Huit places maximum par commande');

String _pluriel(int n) => n > 1 ? tr('{0} places', [n]) : tr('{0} place', [n]);

/// Première étape de la commande : la salle en relief et le choix des places.
class PagePlaces extends StatefulWidget {
  const PagePlaces(
    this.evenement, {
    super.key,
    required this.service,
    this.categorie,
  });

  /// Catégorie déjà choisie sur la fiche.
  final int? categorie;
  final Evenement evenement;
  final Service service;

  @override
  State<PagePlaces> createState() => _PagePlacesState();
}

class _PagePlacesState extends State<PagePlaces> with WidgetsBindingObserver {
  late final Evenement _e = widget.evenement;
  late final Salle _salle = _e.salle();
  late final _regard = Regard(_salle);
  final _choisies = <Place>[];
  final _page = GlobalKey(), _vue = GlobalKey(), _cible = GlobalKey();
  final _vols = <(int, Offset, Offset)>[];
  late final Timer _releve;
  int _cat = -1, _frais = 0, _secousse = 0, _n = 0;

  /// Change à chaque geste : arrête un « Choisir pour moi » en cours.
  int _geste = 0;
  bool _aJour = false, _occupe = false;
  String? _avis;
  Timer? _finAvis;

  /// Mes places déjà gardées, si j'étais allé jusqu'au paiement.
  Commande? get _mienne {
    final c = widget.service.portefeuille.enCours[_e.slug];
    // Une place en revente n'est pas libre dans la salle : elle ne compte pas ici.
    return c != null && c.tenue && !c.revente ? c : null;
  }

  bool get _libre => _e.placesLibres;
  int get _total {
    final n = _choisies.fold(0, (n, s) => n + _e.categories[s.cat].prix);
    return n == 0 ? 0 : n + _frais;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    for (final s in _salle.places) {
      s.prise = false;
    }
    _compter();
    if (!_libre) {
      _cat = widget.categorie ?? (_e.categories.length > 1 ? 1 : 0);
      _regard.categorie = _cat;
    }
    _regard.choisies = _choisies;
    // La page doit être en place pour savoir si elle est au premier plan.
    WidgetsBinding.instance.addPostFrameCallback((_) => _relever());
    widget.service.frais().then((f) {
      if (mounted) setState(() => _frais = f);
    }, onError: (_) {});
    _releve = Timer.periodic(const Duration(seconds: 15), (_) {
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) {
        unawaited(_relever());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (etat == AppLifecycleState.resumed) unawaited(_relever());
  }

  @override
  void dispose() {
    _releve.cancel();
    _finAvis?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _regard.dispose();
    super.dispose();
  }

  void _compter() {
    if (_libre) return;
    for (final b in _salle.blocs) {
      b.libres = b.places.where((s) => !s.prise && !s.horsVente).length;
    }
  }

  /// Demande au site les places prises depuis la dernière fois.
  Future<void> _relever() async {
    // Pendant une réservation ou un paiement, mes propres places passeraient pour prises.
    if (_occupe || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final Prises p;
    try {
      p = await widget.service.prises(_e.slug);
    } catch (_) {
      if (mounted && !_aJour) {
        _aJour = true;
        _annoncer(tr('Pas de connexion : des places ont pu être prises.'));
      }
      return;
    }
    if (!mounted || _occupe) return;
    final miennes = {for (final s in _mienne?.sieges ?? <Siege>[]) s.id};
    final avant = _choisies.length, premiere = !_aJour;
    _aJour = true;
    if (_libre) {
      for (final b in _salle.blocs) {
        b.libres =
            (p.reste?[b.id] ?? b.capacite!) +
            miennes.where((id) => _zone(id) == b.id).length;
        // Le dessin est réduit : ses vides suivent la part réelle de places.
        final vides = max(
          min(_maximum, b.libres),
          (b.places.length * b.libres / b.capacite!).round(),
        );
        final ordre = [...b.places]
          ..sort((s, q) {
            final a = _choisies.contains(s) ? 0 : 1,
                c = _choisies.contains(q) ? 0 : 1;
            return a != c ? a - c : s.ph.compareTo(q.ph);
          });
        for (final (i, s) in ordre.indexed) {
          s.prise = i >= vides;
        }
      }
    } else {
      for (final s in _salle.places) {
        s.prise = p.places.contains(s.id) && !miennes.contains(s.id);
      }
      _compter();
    }
    setState(() => _choisies.removeWhere((s) => s.prise));
    // Une catégorie complète ne reste pas choisie d'office.
    if (premiere && !_libre && _choisies.isEmpty && _restantes(_cat) == 0) {
      final c = [
        for (var i = 0; i < _e.categories.length; i++)
          if (_restantes(i) > 0) i,
      ].firstOrNull;
      if (c != null) _categorie(c);
    }
    if (_choisies.length < avant) {
      if (_regard.depuis?.prise ?? false) _regard.asseoir(null);
      HapticFeedback.heavyImpact();
      _annoncer(
        avant - _choisies.length > 1
            ? tr('Des places que vous aviez choisies viennent d’être prises.')
            : tr(
                'Une de vos places vient d’être prise. Choisissez-en une autre.',
              ),
      );
    }
    _regard.rafraichir();
  }

  int _restantes(int cat, [Bloc? b]) => (b?.places ?? _salle.places)
      .where((s) => s.cat == cat && !s.prise)
      .length;

  /// Un message bref, dans la bulle au-dessus de la salle.
  void _annoncer(String message) {
    _finAvis?.cancel();
    setState(() => _avis = message);
    _finAvis = Timer(const Duration(milliseconds: 2800), () {
      if (mounted) setState(() => _avis = null);
    });
  }

  void _refuser(String message) {
    HapticFeedback.heavyImpact();
    _annoncer(message);
  }

  void _categorie(int c) {
    if (c == _cat) return;
    _geste++;
    setState(() {
      _cat = c;
      _choisies.clear();
      _regard.categorie = c;
      if (_regard.depuis != null) _regard.asseoir(null);
    });
    _regard.rafraichir();
  }

  /// « + » : une place de plus, à côté des miennes si possible.
  void _encore() {
    _geste++;
    if (_choisies.length >= _maximum) return _refuser(_plein);
    final s = _suivante();
    if (s == null) {
      return _refuser(tr('Plus de place libre dans cette catégorie'));
    }
    setState(() {
      if (_choisies.isEmpty && !s.debout) _regard.approcher(s.bloc);
      _ajouter(s);
    });
  }

  Place? _suivante() {
    if (_choisies.isEmpty) {
      // De préférence avec un siège libre à côté, pour la suite.
      return (_salle.meilleures(_cat, 2) ?? _salle.meilleures(_cat, 1))?.first;
    }
    double loin(Place s) => _choisies.fold(double.infinity, (m, c) {
      final voisine =
          s.bloc == c.bloc && s.rang == c.rang && (s.num - c.num).abs() == 1;
      if (voisine) return -1;
      final x = s.x - c.x, y = s.y - c.y, z = s.z - c.z;
      return min(m, x * x + y * y + z * z);
    });
    Place? choix;
    var score = double.infinity;
    for (final s in _salle.places) {
      if (s.cat != _cat || s.prise || s.horsVente || _choisies.contains(s)) {
        continue;
      }
      final d = loin(s);
      if (d < score) {
        score = d;
        choix = s;
      }
    }
    return choix;
  }

  /// « − » : la dernière place choisie s'en va.
  void _retirer() {
    _geste++;
    HapticFeedback.lightImpact();
    setState(() {
      final s = _choisies.removeLast();
      if (_regard.depuis == s) _regard.asseoir(null);
    });
    _regard.rafraichir();
  }

  void _ajouter(Place s) {
    _choisies.add(s);
    s.eclat = 1;
    HapticFeedback.mediumImpact();
    _lancer(s);
    _regard.rafraichir();
  }

  void _toucher(Object quoi) {
    _geste++;
    if (quoi is Bloc) {
      if (_libre) return _plus(_salle.blocs.indexOf(quoi));
      if (!quoi.debout) {
        HapticFeedback.lightImpact();
        setState(() => _regard.approcher(quoi));
        return;
      }
      // Debout, pas de siège à choisir : chaque appui ajoute une place.
      final s = quoi.places
          .where((s) => !s.prise && !s.horsVente && !_choisies.contains(s))
          .firstOrNull;
      if (s == null) {
        return _refuser(tr('{0} : plus de place libre', [quoi.id]));
      }
      return _choisir(s);
    }
    _choisir(quoi as Place);
  }

  void _choisir(Place s) {
    if (s.horsVente) return _refuser(tr('Cette place n’est pas en vente'));
    if (s.prise) return _refuser(tr('Cette place est déjà prise'));
    if (s.cat != _cat) {
      _categorie(s.cat);
      _annoncer(tr('Catégorie changée : {0}', [_e.categories[s.cat].nom]));
    }
    if (_choisies.contains(s)) {
      HapticFeedback.lightImpact();
      setState(() => _choisies.remove(s));
      return _regard.rafraichir();
    }
    if (_choisies.length >= _maximum) return _refuser(_plein);
    setState(() => _ajouter(s));
  }

  Future<void> _pourMoi() async {
    final geste = ++_geste,
        choix = _salle.meilleures(_cat, max(1, _choisies.length)),
        vite = calme(context);
    if (choix == null) {
      return _refuser(
        tr('Pas assez de places côte à côte ici. Essayez une autre catégorie.'),
      );
    }
    final b = choix.first.bloc;
    setState(() {
      _choisies.clear();
      _regard.approcher(b.debout ? null : b);
    });
    if (!vite) await Future<void>.delayed(const Duration(milliseconds: 700));
    for (final s in choix) {
      if (!mounted || geste != _geste) return;
      if (s.prise) continue; // prise pendant l'approche
      setState(() => _ajouter(s));
      if (!vite) await Future<void>.delayed(const Duration(milliseconds: 260));
    }
  }

  // Places non numérotées : une quantité par catégorie.
  int _dans(int i) => _choisies.where((s) => s.bloc == _salle.blocs[i]).length;
  void _plus(int i) {
    final b = _salle.blocs[i], n = _dans(i);
    if (_choisies.length >= _maximum) {
      return _refuser(_plein);
    }
    final s = b.places
        .where((s) => !s.prise && !_choisies.contains(s))
        .firstOrNull;
    if (s == null || n >= b.libres) {
      return _refuser(tr('{0} : complet', [b.nom]));
    }
    setState(() => _ajouter(s));
  }

  void _moins(int i) => setState(() {
    _choisies.remove(_choisies.lastWhere((s) => s.bloc == _salle.blocs[i]));
    _regard.rafraichir();
  });

  /// Un carré rouge part du siège et rejoint le billet.
  void _lancer(Place s) {
    if (calme(context)) return;
    final page = _page.currentContext?.findRenderObject() as RenderBox?,
        vue = _vue.currentContext?.findRenderObject() as RenderBox?,
        cible = _cible.currentContext?.findRenderObject() as RenderBox?,
        ou = _regard.ou(s);
    if (page == null || vue == null || cible == null || ou == null) return;
    final cadre = Offset.zero & vue.size;
    final de = vue.localToGlobal(
          Offset(
            ou.dx.clamp(cadre.left, cadre.right),
            ou.dy.clamp(cadre.top, cadre.bottom),
          ),
          ancestor: page,
        ),
        vers = cible.localToGlobal(const Offset(14, 10), ancestor: page);
    _vols.add((_n++, de, vers));
  }

  static String _zone(String id) => id.split('/').first;

  /// Sans numéro, deux commandes se valent si elles ont autant de places par zone.
  static String _cle(Iterable<String> ids) =>
      (ids.map(_zone).toList()..sort()).join(' ');

  /// Garde les places sur le site, puis passe au paiement.
  Future<void> _continuer() async {
    if (_occupe) return;
    _geste++;
    final enCours = widget.service.portefeuille.enCours,
        ids = [for (final s in _choisies) s.id];
    var c = _mienne;
    if (c == null ||
        c.reste < const Duration(seconds: 20) ||
        _cle(c.sieges.map((s) => s.id)) != _cle(ids)) {
      setState(() => _occupe = true);
      String? refus;
      try {
        c = await widget.service.reserver(
          _e.slug,
          ids,
          remplace: enCours[_e.slug]?.jeton,
        );
        // Un code déjà accepté suit le nouveau choix, s'il y vaut encore.
        if (enCours[_e.slug]?.promo case final code?) {
          final jeton = c.jeton;
          c =
              await widget.service
                  .promo(jeton, code)
                  .then<Commande?>((p) => p, onError: (_) => null) ??
              c;
        }
        enCours[_e.slug] = c;
      } on Refus catch (r) {
        refus = r.message;
      } catch (_) {
        refus = tr('Pas de connexion. Réessayez dans un instant.');
      }
      if (!mounted) return;
      setState(() => _occupe = false);
      if (refus != null) {
        await _relever();
        if (mounted) _refuser(refus);
        return;
      }
      if (!_libre) {
        // Debout, le site a pu donner un autre numéro de la même zone.
        final miennes = {for (final s in c!.sieges) s.id};
        setState(
          () => _choisies
            ..clear()
            ..addAll(_salle.places.where((s) => miennes.contains(s.id))),
        );
      }
    }
    final fini = await Navigator.of(context).push<bool>(
      PageRouteBuilder(
        transitionDuration: Duration(milliseconds: calme(context) ? 0 : 350),
        reverseTransitionDuration: Duration(
          milliseconds: calme(context) ? 0 : 250,
        ),
        pageBuilder: (_, _, _) => PagePaiement(
          _e,
          commande: c!,
          places: _etiquettes,
          service: widget.service,
        ),
        transitionsBuilder: (_, a, _, page) =>
            FadeTransition(opacity: a, child: page),
      ),
    );
    if (!mounted) return;
    if (fini ?? false) {
      _annoncer(tr('Le temps est écoulé : vos places ne sont plus gardées.'));
    }
    await _relever();
  }

  List<String> get _etiquettes => _libre
      ? [
          for (final (i, c) in _e.categories.indexed)
            if (_dans(i) > 0) '${_dans(i)} × ${c.nom}',
        ]
      : [
          for (final s in _choisies)
            s.debout
                ? '${s.bloc.id} ${s.num}'
                : s.bloc.id.contains(' ')
                ? '${s.bloc.id} ${s.rang}·${s.num}'
                : '${s.bloc.id}${s.rang}·${s.num}',
        ];

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: C.barres,
    child: Scaffold(
      bottomNavigationBar: _pied(),
      body: SafeArea(
        bottom: false,
        child: AbsorbPointer(
          absorbing: _occupe,
          child: Stack(
            key: _page,
            clipBehavior: Clip.none,
            children: [
              CustomScrollView(
                physics: const ClampingScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Etapes(
                      0,
                      onRetour: () => Navigator.of(context).pop(),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      child: Talon(
                        _e,
                        places: _etiquettes,
                        total: _total,
                        secousse: _secousse,
                        cible: _cible,
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Montee(
                        rang: 1,
                        child: _libre ? _zones() : _nombre(),
                      ),
                    ),
                  ),
                  if (!_libre) SliverToBoxAdapter(child: _categories()),
                  SliverToBoxAdapter(
                    child: Reventes(_e, service: widget.service, ligne: true),
                  ),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Montee(
                      rang: 2,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 240),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: _cadre(),
                      ),
                    ),
                  ),
                ],
              ),
              for (final (n, de, vers) in _vols)
                TweenAnimationBuilder<double>(
                  key: ValueKey(n),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 650),
                  curve: const Cubic(.5, 0, .2, 1),
                  onEnd: () => setState(() {
                    _vols.removeWhere((v) => v.$1 == n);
                    _secousse++;
                  }),
                  builder: (_, k, enfant) {
                    final p = Offset.lerp(de, vers, k)!;
                    return Positioned(
                      left: p.dx - 11,
                      top: p.dy - 11,
                      child: Transform.scale(scale: 1 - .4 * k, child: enfant),
                    );
                  },
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: C.rouge,
                        borderRadius: BorderRadius.all(Radius.circular(7)),
                        boxShadow: [
                          BoxShadow(color: Color(0x33E31837), spreadRadius: 4),
                        ],
                      ),
                      child: SizedBox(width: 22, height: 22),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _nombre() => Row(
    children: [
      Expanded(child: Text(tr('Combien de places ?'), style: titre(17))),
      const SizedBox(width: 10),
      _Compteur(
        _choisies.length,
        nom: tr('place'),
        onMoins: _choisies.isEmpty ? null : _retirer,
        onPlus: _choisies.length < _maximum ? _encore : null,
      ),
    ],
  );

  Widget _categories() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: CartesPrix(
      _e.categories,
      choisie: _cat,
      complet: (i) => _restantes(i) == 0,
      marge: 16,
      choisir: _categorie,
    ),
  );

  /// Places non numérotées : une ligne et un compteur par catégorie.
  Widget _zones() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(tr('Combien de places ?'), style: titre(17)),
      const SizedBox(height: 3),
      Text(
        tr(
          'Pas de numéro : vous vous installez librement dans votre catégorie.',
        ),
        style: texte(13, couleur: C.doux),
      ),
      const SizedBox(height: 6),
      for (final (i, c) in _e.categories.indexed)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: i == _e.categories.length - 1
                  ? BorderSide.none
                  : BorderSide(color: C.trait),
            ),
          ),
          child: Row(
            children: [
              _pastille(c, false),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.nom, style: texte(15, gras: true, hauteur: 1.25)),
                    Text(
                      c.prix == 0 ? tr('Gratuit') : francs(c.prix),
                      style: titre(15, hauteur: 1.25),
                    ),
                    if (c.tranches && _salle.blocs[i].libres > 0)
                      Text(
                        tr('Payable en plusieurs fois'),
                        style: texte(12, couleur: C.doux),
                      ),
                    if (_salle.blocs[i].libres < 50)
                      Text(
                        _salle.blocs[i].libres == 0
                            ? tr('Complet')
                            : tr('Plus que {0}', [
                                _pluriel(_salle.blocs[i].libres),
                              ]),
                        style: texte(12, couleur: C.accent, gras: true),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _Compteur(
                _dans(i),
                nom: tr('place {0}', [c.nom]),
                onMoins: _dans(i) > 0 ? () => _moins(i) : null,
                onPlus:
                    _choisies.length < _maximum &&
                        _dans(i) < _salle.blocs[i].libres
                    ? () => _plus(i)
                    : null,
              ),
            ],
          ),
        ),
    ],
  );

  Widget _cadre() => AvecTeintes(
    _e,
    builder: (context, t) => Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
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
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              label: _libre
                  ? tr('Vue de la salle, indicative')
                  : tr(
                      'Plan de la salle en relief. Le bouton Choisir pour moi place automatiquement.',
                    ),
              image: true,
              child: VueSalle(
                key: _vue,
                regard: _regard,
                couleurs: [for (final c in _e.categories) c.couleur & 0xFFFFFF],
                lueur: t.accent,
                affiche: imageAffiche(_e),
                onTouche: _toucher,
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: 12,
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  liveRegion: true,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _avis == null ? const Color(0xAA000000) : C.rouge,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      _avis ?? _conseil(),
                      style: texte(
                        12.5,
                        couleur: Colors.white,
                        gras: true,
                        hauteur: 1.3,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: _actions(),
            ),
          ),
        ],
      ),
    ),
  );

  String _conseil() {
    final s = _regard.depuis, b = _regard.bloc;
    if (s != null) {
      if (_libre) return tr('Vue indicative depuis {0}', [s.bloc.nom]);
      return s.debout
          ? tr('Vue depuis {0}, debout', [s.bloc.id])
          : tr('Bloc {0}, rang {1}, siège {2}', [s.bloc.id, s.rang, s.num]);
    }
    if (_libre) return tr('Vue indicative. Glissez pour tourner.');
    if (b != null) {
      final n = _restantes(_cat, b), c = _e.categories[_cat].nom;
      return n == 0
          ? tr('Bloc {0} · rien de libre en {1}', [b.id, c])
          : n > 1
          ? tr('Bloc {0} · {1} libres en {2}', [b.id, n, c])
          : tr('Bloc {0} · 1 libre en {1}', [b.id, c]);
    }
    return _choisies.isEmpty
        ? tr('Touchez un bloc, puis vos sièges')
        : _choisies.length > 1
        ? tr('Vos places sont choisies')
        : tr('Votre place est choisie');
  }

  List<Widget> _actions() {
    if (_regard.depuis != null) {
      return [
        _Puce(
          tr('Quitter cette vue'),
          Icone.croix,
          onTap: () => setState(() => _regard.asseoir(null)),
        ),
      ];
    }
    final b = _regard.bloc,
        mienne =
            _choisies.where((s) => s.bloc == b).firstOrNull ??
            _choisies.firstOrNull;
    return [
      if (b != null)
        _Puce(
          tr('Salle'),
          Icone.retour,
          onTap: () {
            _geste++;
            setState(() => _regard.approcher(null));
          },
        )
      else if (!_libre)
        Flexible(
          child: _Puce(
            tr('Choisir pour moi'),
            Icone.baguette,
            rouge: true,
            onTap: _pourMoi,
          ),
        )
      else
        const SizedBox(),
      if (mienne != null) ...[
        const SizedBox(width: 8),
        _Puce(
          tr('Ma vue'),
          Icone.oeil,
          onTap: () {
            _geste++;
            setState(() => _regard.asseoir(mienne));
          },
        ),
      ],
    ];
  }

  Widget _pied() {
    final n = _choisies.length;
    final frais = _total > 0 && _frais > 0
        ? tr(' + {0} de frais', [francs(_frais)])
        : '';
    return Container(
      decoration: BoxDecoration(
        color: C.fond,
        border: Border(top: BorderSide(color: C.trait)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Montant(_total, style: titre(22, hauteur: 1.1)),
                    Text(
                      '${_pluriel(n)}$frais',
                      style: texte(12.5, couleur: C.doux, hauteur: 1.2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: 160,
                  maxWidth: MediaQuery.sizeOf(context).width * .56,
                ),
                child: n == 0
                    ? Bouton(tr('Choisissez une place'), onTap: null)
                    : Bouton(
                        _occupe ? tr('Un instant…') : tr('Continuer'),
                        icone: _occupe ? null : Icone.fleche,
                        onTap: _occupe ? null : _continuer,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Puce extends StatelessWidget {
  const _Puce(this.mot, this.icone, {required this.onTap, this.rouge = false});
  final String mot;
  final Icone icone;
  final VoidCallback onTap;
  final bool rouge;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(mot),
    tween: Tween(begin: .6, end: 1),
    duration: Duration(milliseconds: calme(context) ? 0 : 400),
    curve: ressort,
    builder: (_, k, enfant) => Transform.scale(scale: k, child: enfant),
    child: Appui(
      onTap: onTap,
      creux: .94,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          color: rouge ? C.rouge : C.carte,
          borderRadius: BorderRadius.circular(99),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Dessin(
              icone,
              taille: 18,
              trait: 2.2,
              couleur: rouge ? Colors.white : C.accent,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                mot,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: texte(
                  14,
                  gras: true,
                  couleur: rouge ? Colors.white : C.vin,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Moins, le nombre, plus.
class _Compteur extends StatelessWidget {
  const _Compteur(
    this.n, {
    required this.nom,
    required this.onMoins,
    required this.onPlus,
  });
  final int n;
  final String nom;
  final VoidCallback? onMoins, onPlus;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: C.poudre,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _rond(Icone.moins, tr('Retirer une {0}', [nom]), onMoins),
        SizedBox(
          width: 38,
          child: Semantics(
            liveRegion: true,
            child: TweenAnimationBuilder<double>(
              key: ValueKey(n),
              tween: Tween(begin: 1.4, end: 1),
              duration: Duration(milliseconds: calme(context) ? 0 : 350),
              curve: ressort,
              builder: (_, k, enfant) =>
                  Transform.scale(scale: k, child: enfant),
              child: Text('$n', textAlign: TextAlign.center, style: titre(20)),
            ),
          ),
        ),
        _rond(Icone.plus, tr('Ajouter une {0}', [nom]), onPlus),
      ],
    ),
  );

  Widget _rond(Icone i, String label, VoidCallback? onTap) => Appui(
    label: label,
    creux: .88,
    onTap: onTap,
    child: Opacity(
      opacity: onTap == null ? .35 : 1,
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: C.carte,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Color(0x1A2A060C),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Dessin(i, taille: 20, couleur: C.vin, trait: 2.6),
      ),
    ),
  );
}

/// Les prix, côte à côte. La fiche et le choix des places montrent les mêmes.
class CartesPrix extends StatelessWidget {
  const CartesPrix(
    this.categories, {
    super.key,
    required this.choisie,
    required this.choisir,
    this.complet,
    this.marge = 0,
    this.taille = 16,
  });
  final List<Categorie> categories;
  final int choisie;
  final ValueChanged<int> choisir;
  final bool Function(int)? complet;
  final double marge, taille;

  @override
  Widget build(BuildContext context) {
    final cartes = [
      for (final (i, c) in categories.indexed) _carte(context, i, c),
    ];
    // Trois catégories tiennent côte à côte ; au-delà, on les fait défiler.
    return cartes.length <= 3
        ? Padding(
            padding: EdgeInsets.symmetric(horizontal: marge),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, c) in cartes.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: c),
                  ],
                ],
              ),
            ),
          )
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: EdgeInsets.symmetric(horizontal: marge),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  for (final c in cartes) SizedBox(width: 122, child: c),
                ],
              ),
            ),
          );
  }

  Widget _carte(BuildContext context, int i, Categorie c) {
    final choisie = i == this.choisie, complet = this.complet?.call(i) ?? false;
    return Appui(
      choisi: choisie,
      onTap: complet ? null : () => choisir(i),
      child: AnimatedContainer(
        duration: Duration(milliseconds: calme(context) ? 0 : 350),
        curve: douceur,
        transform: Matrix4.translationValues(0, choisie ? -2 : 0, 0),
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.fromLTRB(10, 8, 9, 8),
        decoration: BoxDecoration(
          color: choisie ? C.choix : C.carte,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: choisie ? C.choix : C.voile(0x26),
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          // Les prix restent alignés quand une seule carte a une ligne de plus.
          mainAxisAlignment: categories.any((c) => c.tranches)
              ? MainAxisAlignment.start
              : MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    c.nom,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: texte(
                      11.5,
                      gras: true,
                      couleur: choisie
                          ? C.surChoix.withValues(alpha: .8)
                          : C.doux,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                _pastille(c, choisie),
              ],
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                complet
                    ? tr('Complet')
                    : c.prix == 0
                    ? tr('Gratuit')
                    : francs(c.prix),
                style: titre(
                  taille,
                  couleur: choisie
                      ? C.surChoix
                      : complet
                      ? C.doux
                      : C.vin,
                ),
              ),
            ),
            if (c.tranches && !complet)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tr('En plusieurs fois'),
                  style: texte(11.5, couleur: choisie ? C.surChoix : C.doux),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Widget _pastille(Categorie c, bool sombre) => Container(
  width: 12,
  height: 12,
  decoration: BoxDecoration(
    color: Color(c.couleur),
    borderRadius: BorderRadius.circular(5),
    border: Border.all(
      color: sombre ? C.surChoix.withValues(alpha: .33) : C.voile(0x40),
      width: 1.5,
    ),
  ),
);
