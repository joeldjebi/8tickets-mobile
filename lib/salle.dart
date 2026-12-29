import 'dart:math';

import 'package:flutter/foundation.dart' show mergeSort;

import 'langue.dart';

/// La salle en 3D, portée du moteur du site (`apps/web/src/site/hall.js`) : mêmes
/// positions, mêmes numéros. Scène à l'origine, public vers +z. Toute retouche se
/// fait des deux côtés ; `test/salle_test.dart` compare les deux moteurs.
const rad = pi / 180;
const ecartRang = 20.0, _siege = 17.0, _debout = [13.0, 12.0];

typedef V3 = (double, double, double);

double _max(Iterable<num> l) =>
    l.fold(double.negativeInfinity, (m, n) => max(m, n.toDouble()));
double _d(Object? n) => (n as num).toDouble();

class BlocPlan {
  BlocPlan.lire(Map<String, dynamic> j)
    : id = j['id'] as String,
      rangs = (j['rows'] as List?)?.map((n) => (n as num).toInt()).toList(),
      capacite = (j['capacity'] as num?)?.toInt() ?? 0,
      pos = j['pos'] as Map<String, dynamic>?,
      sans = {...?(j['sans'] as List?)?.cast<String>()},
      suite = j['suite'] == true,
      inverse = j['inverse'] == true,
      dec = (j['dec'] as List?)?.map(_d).toList();
  const BlocPlan.zone(this.id, this.capacite)
    : rangs = null,
      suite = false,
      inverse = false,
      dec = null,
      pos = null,
      sans = const {};
  final String id;

  /// Sièges de chaque rang ; absent pour une zone debout.
  final List<int>? rangs;
  final int capacite;
  final Map<String, dynamic>? pos;

  /// Sièges retirés du plan, « rang-siège ».
  final Set<String> sans;

  /// Les numéros continuent d'un rang à l'autre ; le 1 est de l'autre côté.
  final bool suite, inverse;

  /// Décalage de chaque rang, en sièges.
  final List<double>? dec;
}

/// Entrée ou sortie de la salle.
class Porte {
  Porte.lire(Map<String, dynamic> j)
    : type = j['type'] as String,
      nom = j['nom'] as String? ?? '',
      x = _d(j['x']),
      z = _d(j['z']),
      _o = (j['o'] as num?)?.toDouble();
  final String type, nom;
  final double x, z;
  final double? _o;
  double get o => _o != null ? _o * rad : atan2(x, z);

  /// Hauteur des rangs voisins ; au sol autour d'un terrain.
  double y = 0;

  /// « Entrée Business et First » ; court si elle n'a pas de nom.
  String get titre {
    if (type == 'mixte' && nom.isEmpty) return tr('Porte');
    final t = switch (type) {
      'entree' => tr('Entrée'),
      'sortie' => tr('Sortie'),
      _ => tr('Entrée et sortie'),
    };
    return nom.isEmpty ? t : trSite('$t $nom');
  }
}

class Gradin {
  Gradin.lire(Map<String, dynamic> j)
    : depart = (j['start'] as num?)?.toDouble() ?? 0,
      span = (j['span'] as num?)?.toDouble(),
      cote = j['cote'] as String?,
      droit = j['rangs'] == 'droits',
      blocs = [
        for (final b in j['blocks'] as List)
          BlocPlan.lire(b as Map<String, dynamic>),
      ];
  Gradin.zone(BlocPlan b)
    : depart = 0,
      span = null,
      cote = null,
      droit = false,
      blocs = [b];
  final double depart;
  final double? span;
  final String? cote;
  final bool droit;
  final List<BlocPlan> blocs;
}

class Plan {
  Plan.lire(Map<String, dynamic> j)
    : scene = j['scene'] as String?,
      droits = j['rangs'] == 'droits',
      span = (j['span'] as num?)?.toDouble(),
      gradins = [
        for (final g in j['rings'] as List)
          Gradin.lire(g as Map<String, dynamic>),
      ],
      portes = [
        for (final p in (j['portes'] as List?) ?? const [])
          Porte.lire(p as Map<String, dynamic>),
      ];
  Plan.zones(List<BlocPlan> zones)
    : scene = null,
      droits = false,
      span = null,
      gradins = [for (final z in zones) Gradin.zone(z)],
      portes = const [];
  final String? scene;
  final bool droits;
  final double? span;
  final List<Gradin> gradins;
  final List<Porte> portes;

  List<BlocPlan> get blocs => [for (final g in gradins) ...g.blocs];

  /// Plan posé à la main : chaque bloc porte sa position.
  bool get libre =>
      gradins.isNotEmpty &&
      gradins.first.blocs.isNotEmpty &&
      gradins.first.blocs.first.pos != null;
}

class _Rang {
  _Rang(this.r, this.n, {this.e = 13, this.dx = 0});
  final double r, e, dx;
  final int n;
  double? y, d;
}

class _Trace {
  _Trace(
    this.id,
    this.debout,
    this.k,
    this.a,
    this.r0,
    this.rangs, {
    this.droit = false,
    this.o,
    this.x = 0,
    this.l = 0,
    this.w = 0,
    this.cx = 0,
    this.cz = 0,
    this.h = 0,
    this.e = _siege,
  }) : r1 = rangs.last.r;
  final String id;
  final bool debout, droit;
  final int k;
  final double a, r0, r1, x, l, w, cx, cz, h;

  /// Écart entre deux sièges.
  final double e;
  final double? o;
  final List<_Rang> rangs;
}

/// Mur et gradins en arc autour d'un terrain, en degrés.
class Arc {
  const Arc(
    this.centre,
    this.span,
    this.r0,
    this.r1,
    this.y,
    this.base, {
    this.vide = false,
    this.libre = false,
  });
  final double centre, span, r0, r1, y, base;
  final bool vide, libre;
}

/// Concert : milieu de la scène au bout du terrain, échelle de son décor.
const boutZ = -562.0, boutK = .75, boutAvant = -490.0;

class Arene {
  const Arene(this.x, this.z, this.arcs, this.toit, this.y, this.bout);
  final double x, z, toit, y;
  final List<Arc> arcs;
  final bool bout;
}

class _Dispo {
  _Dispo(this.blocs, this.fond, {this.largeur, this.arene, this.libre = false});
  final List<_Trace> blocs;
  final double fond;
  final double? largeur;
  final Arene? arene;
  final bool libre;
}

_Dispo _disposer(Plan p) {
  if (p.libre) return _poses(p);
  if (p.scene == 'arene' || p.scene == 'concert') return _autour(p);
  if (p.droits) return _droits(p);
  final eventail = p.span ?? 120.5;
  var fin = 140.0;
  final blocs = <_Trace>[];
  for (final (k, g) in p.gradins.indexed) {
    final pas = eventail / g.blocs.length, w = (pas - .6) * rad;
    var debut = g.depart != 0 ? max(g.depart, fin + 60) : fin + 76;
    for (final b in g.blocs) {
      for (final (j, n) in (b.rangs ?? const <int>[]).indexed) {
        debut = max(debut, ((n - 1) * _siege + 20) / w - j * ecartRang);
      }
    }
    var dernier = debut;
    for (final (i, b) in g.blocs.indexed) {
      final a =
          ((p.span != null ? -eventail / 2 + .3 : -60) +
              i * pas +
              (pas - .6) / 2) *
          rad;
      final t = _Trace(
        b.id,
        b.rangs == null,
        k,
        a,
        debut,
        _assis(b, debut) ?? _deboutEn(b, debut, (r) => w * r),
        w: w,
      );
      dernier = max(dernier, t.r1);
      blocs.add(t);
    }
    fin = dernier;
  }
  return _Dispo(blocs, fin);
}

List<_Rang>? _assis(BlocPlan b, double debut) => b.rangs == null
    ? null
    : [
        for (final (j, n) in b.rangs!.indexed)
          _Rang(
            debut + j * ((b.pos?['p'] as num?)?.toDouble() ?? ecartRang),
            n,
            dx: b.dec != null && j < b.dec!.length ? b.dec![j] : 0,
          ),
      ];

/// Une zone debout, remplie rang après rang. Au sol d'un terrain, on se serre moins.
List<_Rang> _deboutEn(
  BlocPlan b,
  double debut,
  double Function(double r) large, {
  double k = 1,
  double marge = 0,
}) {
  final rangs = <_Rang>[], e = _debout[0] * k;
  var reste = b.capacite;
  for (var r = debut; reste > 0; r += _debout[1] * k) {
    final n = min(reste, max(1, (large(r) / e + marge).floor()));
    rangs.add(_Rang(r, n, e: e));
    reste -= n;
  }
  return rangs;
}

const _allee = 52.0;

_Dispo _droits(Plan p) {
  double large(BlocPlan b) => _max(b.rangs!) * _siege;
  final assis = p.gradins.where((g) => g.blocs.every((b) => b.rangs != null));
  final largeur = max(
    assis.isEmpty
        ? 900.0
        : _max(
            assis.map(
              (g) => g.blocs.fold(-_allee, (n, b) => n + large(b) + _allee),
            ),
          ),
    300.0,
  );
  var fin = 120.0;
  final blocs = <_Trace>[];
  for (final (k, g) in p.gradins.indexed) {
    final debut = fin + 66,
        debout = (largeur - _allee * (g.blocs.length - 1)) / g.blocs.length,
        ls = [for (final b in g.blocs) b.rangs != null ? large(b) : debout];
    var x = -(ls.fold(-_allee, (n, l) => n + l + _allee) / 2), dernier = debut;
    for (final (i, b) in g.blocs.indexed) {
      final l = ls[i],
          rangs = _assis(b, debut) ?? _deboutEn(b, debut, (_) => l),
          r1 = rangs.last.r,
          c = x + l / 2;
      dernier = max(dernier, r1);
      blocs.add(
        _Trace(
          b.id,
          b.rangs == null,
          k,
          atan2(c, (debut + r1) / 2),
          debut,
          rangs,
          droit: true,
          x: c,
          l: l,
        ),
      );
      x += l + _allee;
    }
    fin = dernier;
  }
  return _Dispo(blocs, fin, largeur: largeur);
}

/// Direction de chaque côté du terrain, en degrés (0 = vers la caméra).
const _cotes = {'face': 0.0, 'droite': 90.0, 'fond': 180.0, 'gauche': -90.0};
const _terrain = (475.0, 255.0);
double _norme(double a, double b) => sqrt(a * a + b * b);

_Dispo _autour(Plan p) {
  final concert = p.scene == 'concert';
  final (tx, tz) = concert ? (_terrain.$2, _terrain.$1) : _terrain;
  final blocs = <_Trace>[], arcs = <Arc>[];
  final bout = <String, double>{}, sol = <String, double>{};
  bool auSol(Gradin g) => concert && g.cote == 'sol';
  String cote(Gradin g) =>
      g.cote == 'sol' && !concert ? 'face' : (g.cote ?? 'face');
  bool lateral(Gradin g) => cote(g) == 'gauche' || cote(g) == 'droite';
  double large(Gradin g, BlocPlan b) => b.rangs != null
      ? _max(b.rangs!) * _siege
      : (auSol(g) || lateral(g) ? 600 : 1000) / g.blocs.length;
  double total(Gradin g) =>
      g.blocs.fold(-_allee, (n, b) => n + large(g, b) + _allee);
  bool droit(Gradin g) => g.droit || auSol(g);

  final rangees = [for (final (k, g) in p.gradins.indexed) (g, k)];
  // Le sol d'abord : les tribunes s'écartent pour lui laisser la place.
  final droites = [
    ...rangees.where((r) => auSol(r.$1)),
    ...rangees.where((r) => droit(r.$1) && !auSol(r.$1)),
  ];
  final flanc = droites
      .map((r) => r.$1)
      .where((g) => lateral(g) != concert)
      .fold(0.0, (m, g) => max(m, total(g) / 2));
  double debutDe(Gradin g) {
    if (auSol(g)) return boutAvant + 70;
    if (concert) {
      if (lateral(g)) return max(tx + 100, flanc + 70);
      if (cote(g) == 'fond') return 800;
      return max(tz + 60, (bout['sol'] ?? 0) + 60);
    }
    return lateral(g) ? tx + 60 : max(tz + 100, flanc + 70);
  }

  var coin = _norme(tx, tz), haut = 0.0;
  for (final (g, k) in droites) {
    final c = cote(g),
        debut = bout.containsKey(c) ? bout[c]! + 60 : debutDe(g),
        dessous = sol[c] ?? 0,
        base = auSol(g) ? 4.0 : (dessous != 0 ? dessous + 26 : 10.0),
        pas = auSol(g) ? 0.0 : 10.0,
        o = (_cotes[c] ?? 0) * rad;
    var x = -total(g) / 2;
    // Concert : les tribunes de côté partent du fond et s'arrêtent à la scène.
    if (concert && lateral(g)) {
      x = c == 'droite' ? -(tz + 200) : tz + 200 - total(g);
    }
    for (final b in g.blocs) {
      final l = large(g, b),
          rangs =
              _assis(b, debut) ??
              _deboutEn(b, debut, (_) => l, k: auSol(g) ? 1.4 : 1);
      for (final (j, r) in rangs.indexed) {
        r.y = b.rangs != null || (sol[c] ?? 0) != 0 ? base + j * pas : 4;
      }
      final t = _Trace(
        b.id,
        b.rangs == null,
        k,
        o,
        debut,
        rangs,
        droit: true,
        o: o,
        x: x + l / 2,
        l: l,
      );
      blocs.add(t);
      bout[c] = max(bout[c] ?? double.negativeInfinity, t.r1);
      sol[c] = max(sol[c] ?? 0, rangs.last.y!);
      haut = max(haut, sol[c]!);
      coin = max(coin, _norme(max(-x, x + l), t.r1));
      x += l + _allee;
    }
  }
  var fond = coin;
  for (final (g, k) in rangees.where((r) => !droit(r.$1))) {
    final span = g.span ?? 120,
        centre = _cotes[cote(g)]!,
        pas = span / g.blocs.length,
        w = (pas - .6) * rad,
        // Gradins déjà posés dans la même direction, même en partie.
        dessous = [
          for (final q in arcs)
            if (((q.centre - centre + 540) % 360 - 180).abs() <
                (q.span + span) / 2)
              q,
        ];
    var debut = max(coin + 70, _max(dessous.map((q) => q.r1 + 60)));
    for (final b in g.blocs) {
      for (final (j, n) in (b.rangs ?? const <int>[]).indexed) {
        debut = max(debut, ((n - 1) * _siege + 20) / w - j * ecartRang);
      }
    }
    final base = max(haut + 40, _max(dessous.map((q) => q.y + 26)));
    var r1 = debut, y = base;
    for (final (i, b) in g.blocs.indexed) {
      final rangs = _assis(b, debut) ?? _deboutEn(b, debut, (r) => w * r);
      for (final (j, r) in rangs.indexed) {
        r.y = base + j * 12;
      }
      final t = _Trace(
        b.id,
        b.rangs == null,
        k,
        (centre - span / 2 + (i + .5) * pas) * rad,
        debut,
        rangs,
        w: w,
      );
      blocs.add(t);
      r1 = max(r1, t.r1);
      y = max(y, rangs.last.y!);
    }
    arcs.add(Arc(centre, span, debut, r1, y, base));
    fond = max(fond, r1);
  }
  // Derrière la scène, le mur et les bancs vides de la salle restent visibles.
  final modele = arcs.where((q) => q.centre == 0).firstOrNull;
  if (concert && modele != null && !arcs.any((q) => q.centre == 180)) {
    final m = modele;
    arcs.add(Arc(180, m.span, m.r0, m.r1, m.y, m.base, vide: true));
  }
  return _Dispo(
    blocs,
    fond,
    arene: Arene(
      tx,
      tz,
      arcs,
      fond + 70,
      max(haut, _max(arcs.map((q) => q.y))) + 150,
      concert,
    ),
  );
}

/// Chaque bloc là où le super admin l'a posé.
_Dispo _poses(Plan p) {
  final concert = p.scene == 'concert', autour = concert || p.scene == 'arene';
  final (tx, tz) = concert ? (_terrain.$2, _terrain.$1) : _terrain;
  final blocs = <_Trace>[];
  var fond = autour ? _norme(tx, tz) : 1.0, large = 300.0, ciel = 0.0;
  for (final (k, g) in p.gradins.indexed) {
    final sol = concert && g.cote == 'sol';
    for (final b in g.blocs) {
      final j = b.pos!,
          x = _d(j['x']),
          z = _d(j['z']),
          a = _d(j['o']) * rad,
          r = (j['r'] as num?)?.toDouble() ?? 0,
          largeur = (j['l'] as num?)?.toDouble() ?? 300,
          h = (j['h'] as num?)?.toDouble() ?? 10,
          e = (j['e'] as num?)?.toDouble() ?? _siege,
          arc = r != 0,
          si = sin(a),
          co = cos(a),
          debut = j['r'] != null ? r : x * si + z * co,
          cx = arc ? x - r * si : 0.0,
          cz = arc ? z - r * co : 0.0,
          rangs =
              _assis(b, debut) ??
              _deboutEn(
                b,
                debut,
                (v) => arc ? (largeur / r) * v : largeur,
                k: sol ? 1.4 : 1,
                marge: 1e-3,
              );
      double loin(_Rang q) => _norme(cx + si * q.r, cz + co * q.r);
      for (final (i, q) in rangs.indexed) {
        if (autour) {
          q.y = sol
              ? 4
              : h +
                    (b.rangs != null || arc || h > 10
                        ? i * (arc ? 12 : 10)
                        : 0);
        } else if (arc) {
          // Distance du milieu du rang à la scène : elle donne sa hauteur.
          q.d = loin(q);
        }
        ciel = max(ciel, q.y ?? 0);
      }
      final l = b.rangs != null
          ? _max(rangs.map((q) => q.n + 2 * q.dx.abs())) * e
          : largeur;
      if (arc) {
        blocs.add(
          _Trace(
            b.id,
            b.rangs == null,
            k,
            a,
            debut,
            rangs,
            o: a,
            cx: cx,
            cz: cz,
            h: h,
            e: e,
            w: b.rangs != null
                ? _max(
                    rangs.map(
                      (q) => ((q.n - 1 + 2 * q.dx.abs()) * e + 20) / q.r,
                    ),
                  )
                : largeur / r,
          ),
        );
        fond = max(fond, _max(rangs.map((q) => q.d ?? loin(q))));
      } else {
        final c = x * co - z * si;
        blocs.add(
          _Trace(
            b.id,
            b.rangs == null,
            k,
            a,
            debut,
            rangs,
            droit: true,
            o: a,
            x: c,
            l: l,
            h: h,
            e: e,
          ),
        );
        large = max(large, 2 * (c.abs() + l / 2));
        final r1 = rangs.last.r;
        fond = max(fond, autour ? _norme(c.abs() + l / 2, r1) : r1);
      }
    }
  }
  if (!autour) {
    return _Dispo(blocs, fond, libre: true, largeur: p.droits ? large : null);
  }
  // Murs sous les gradins en arc restés autour du terrain.
  final arcs = <Arc>[];
  for (var k = 0; k < p.gradins.length; k++) {
    final tour = [
      for (final b in blocs)
        if (b.k == k && !b.droit && _norme(b.cx, b.cz) < 1.5) b,
    ]..sort((p, q) => p.a.compareTo(q.a));
    bool lien(_Trace? p, _Trace? q) =>
        p != null &&
        q != null &&
        (p.r0 - q.r0).abs() < 2 &&
        q.a - p.a < (p.w + q.w) / 2 + .06;
    for (final (i, b) in tour.indexed) {
      final p = i > 0 ? tour[i - 1] : null,
          q = i + 1 < tour.length ? tour[i + 1] : null,
          de = lien(p, b) ? (p!.a + b.a) / 2 : b.a - b.w / 2,
          a2 = lien(b, q) ? (b.a + q!.a) / 2 : b.a + b.w / 2;
      arcs.add(
        Arc(
          (de + a2) / 2 / rad,
          (a2 - de) / rad,
          b.r0,
          b.r1,
          b.rangs.last.y!,
          b.h,
          libre: true,
        ),
      );
    }
  }
  final devant = arcs.where((q) => q.centre.abs() < 90).toList();
  if (concert && devant.isNotEmpty && !arcs.any((q) => q.centre.abs() > 120)) {
    final q = devant.reduce((p, c) => c.r0 < p.r0 ? c : p),
        memes = devant.where((c) => c.r0 == q.r0),
        fin = _max(memes.map((c) => c.centre + c.span / 2)),
        debut = -_max(memes.map((c) => c.span / 2 - c.centre));
    arcs.add(
      Arc(180, min(170, fin - debut), q.r0, q.r1, q.y, q.base, vide: true),
    );
  }
  return _Dispo(
    blocs,
    fond,
    libre: true,
    arene: Arene(tx, tz, arcs, fond + 70, ciel + 150, concert),
  );
}

/// Bouts de chaque rang vus de haut, avec la même marge que sur le site.
List<(double, double)> _contour(_Trace b) {
  const marge = 8.0;
  final o = b.droit ? (b.o ?? 0) : b.a, si = sin(o), co = cos(o);
  (double, double) bout(double n, double dx, double r, int sens) {
    final u = (sens * n / 2 + dx) * b.e;
    if (b.droit) {
      return (si * r + co * (b.x + u), co * r - si * (b.x + u));
    }
    return (b.cx + sin(o + u / r) * r, b.cz + cos(o + u / r) * r);
  }

  Iterable<(double, double)> courbe(_Rang q, double r) => [
    for (var i = 0; i < 7; i++) bout(q.n * ((i + 1) / 4 - 1), q.dx, r, 1),
  ];
  if (b.debout) return const [];
  return [
    ...courbe(b.rangs.first, max(1, b.r0 - marge)),
    ...courbe(b.rangs.last, b.r1 + marge),
    for (final q in b.rangs)
      for (final s in const [-1, 1])
        for (final m in const [-marge, marge])
          bout(q.n.toDouble(), q.dx, q.r + m, s),
  ];
}

class Place {
  Place({
    required this.bloc,
    required this.id,
    required this.rang,
    required this.num,
    required this.x,
    required this.y,
    required this.z,
    required this.r,
    required this.a,
    required this.o,
    required this.cat,
    required this.prise,
    required this.ph,
    required this.teinte,
  });
  final Bloc bloc;
  final String id;

  /// 0 dans une zone debout.
  final int rang, num;
  final double x, y, z, r, a;

  /// Direction du dossier : le siège regarde la scène ou le terrain.
  final double o;

  /// -1 : pas en vente.
  final int cat;
  bool prise;

  /// Donne à chaque personne son allure et son rythme.
  final double ph;
  final int teinte;

  bool get horsVente => cat < 0;
  bool get debout => bloc.debout;

  // Pour le dessin : distance le long du regard, éclat, instant où l'on s'installe.
  double d = 0, eclat = 0;
  int ordre = 0;
  double? depuis;
}

class Bloc {
  Bloc(this.id, this.debout);

  /// Nom à écrire sur le plan : « C » pour « C Business ».
  String get court => debout ? (nom ?? id) : id.split(' ').first;
  final String id;
  final bool debout;
  final places = <Place>[];
  late final double r, a, prof;
  late final bool droit;
  late final V3 c;

  /// Direction vers l'extérieur, quand le public est tout autour.
  (double, double)? n;

  /// Ce que regarde une place, si ce n'est pas la scène à l'origine.
  V3? vise;
  int libres = 0;

  /// Places non numérotées : nom de la catégorie et nombre réel de places.
  String? nom;
  int? capacite;
}

class Salle {
  Salle._(
    this.blocs,
    this.places,
    this.u,
    this.mx,
    this.portes,
    this.scene,
    this.arene,
    this._libre,
  );

  /// `zones` : catégorie de chaque rang, -1 si le rang n'est pas en vente.
  factory Salle(Plan plan, Map<String, List<int>> zones, {int graine = 0}) {
    final d = _disposer(plan), arene = d.arene, largeur = d.largeur;
    final fond = d.fond;
    var s = 911 + graine * 77;
    double hasard() => (s = (s * 16807) % 2147483647) / 2147483647;
    final fiche = {for (final b in plan.blocs) b.id: b};
    // Salle irrégulière : on vise le milieu de ce qu'il y a à voir, portes comprises.
    final dome = plan.scene == 'dome';
    final bouts = [
      (0.0, 0.0),
      if (dome && d.libre) ...[
        for (final g in d.blocs) ..._contour(g),
        for (final p in plan.portes) (p.x, p.z),
      ],
    ];
    final mx =
        (_max(bouts.map((p) => p.$1)) - _max(bouts.map((p) => -p.$1))) / 2;
    // Une grande salle est vue de plus loin, avec une pente plus douce.
    final u = largeur != null
        ? max(1.0, max(largeur / 960, fond / 760))
        : max(
            max(1.0, fond / (arene != null ? 590 : (dome ? 790 : 668))),
            _max(
              bouts.map(
                (p) => (1.9 * (p.$1 - mx).abs() + .78 * p.$2 + 90) / 1440,
              ),
            ),
          );
    final pente = fond > 668 ? (.3 * 468) / (fond - 200) : .3;
    final maquette =
        !d.libre &&
        plan.gradins.map((g) => g.depart.round()).join() == '216378548';
    // Rangs droits : parterre presque plat, puis de plus en plus haut vers le fond.
    double haut(double r, bool plat) {
      if (plat) return 4;
      if (largeur == null) return 8 + (r - 200) * pente;
      final q = max(0.0, r - 186) / fond;
      return 8 + .24 * fond * q * q;
    }

    final blocs = <Bloc>[], places = <Place>[];
    for (final g in d.blocs) {
      final vendu = const [.2, .35, .55, .86, .4][(hasard() * 5).floor()],
          plat = g.debout && g.k == 0,
          b = Bloc(g.id, g.debout),
          o = g.o ?? 0,
          so = sin(o),
          co = cos(o),
          cats = zones[g.id],
          f = fiche[g.id]!;
      var m = 0, avant = 0;
      for (final (j, q) in g.rangs.indexed) {
        final i = g.debout ? 0 : j,
            cat = cats != null && i < cats.length ? cats[i] : -1,
            r = q.r,
            y = q.y ?? haut(q.d ?? r, plat);
        for (var n = 0; n < q.n; n++) {
          if (f.sans.contains('${j + 1}-${n + 1}')) continue;
          final num = avant + n + 1,
              cote =
                  ((f.inverse ? q.n - 1 - n : n) - (q.n - 1) / 2 + q.dx) *
                  (g.debout ? q.e : g.e),
              l = g.x + cote,
              a = g.droit ? o + atan2(l, r) : g.a + cote / r,
              pris = hasard() < vendu,
              ph = hasard() * 6.28,
              teinte = (hasard() * 5).floor();
          if (g.debout) m++;
          final place = Place(
            bloc: b,
            id: g.debout ? '${g.id}/$m' : '${g.id}${j + 1}-$num',
            rang: g.debout ? 0 : j + 1,
            num: g.debout ? m : num,
            x: g.droit ? so * r + co * l : g.cx + sin(a) * r,
            y: y,
            z: g.droit ? co * r - so * l : g.cz + cos(a) * r,
            r: r,
            a: a,
            o: g.droit ? o : a,
            cat: cat,
            prise: pris,
            ph: ph,
            teinte: teinte,
          );
          b.places.add(place);
          places.add(place);
        }
        if (f.suite) avant += q.n;
      }
      final r = maquette ? const [265.0, 431.0, 616.0][g.k] : (g.r0 + g.r1) / 2;
      b
        ..r = r
        ..a = g.a
        ..prof = max(0, g.r1 - g.r0 - 120)
        ..droit = g.droit
        ..libres = b.places.where((s) => !s.prise && !s.horsVente).length;
      if (arene != null || d.libre) {
        final nx = sin(g.a), nz = cos(g.a), x = g.droit ? g.x : 0.0;
        double y(_Rang q) => q.y ?? haut(q.d ?? q.r, plat);
        b
          ..n = (nx, nz)
          ..vise = arene == null
              ? null
              : arene.bout
              ? (0, 125, boutZ)
              : (0, 165, 0)
          ..c = (
            g.cx + nx * r + nz * x,
            (y(g.rangs.first) + y(g.rangs.last)) / 2,
            g.cz + nz * r - nx * x,
          );
      } else {
        b.c = g.droit
            ? (g.x, haut(r, plat), r)
            : (sin(g.a) * r, haut(r, plat), cos(g.a) * r);
      }
      blocs.add(b);
    }
    mergeSort<Place>(
      places,
      compare: largeur != null
          ? (p, q) => p.z.compareTo(q.z)
          : (p, q) => p.r.compareTo(q.r),
    );
    for (final (i, p) in places.indexed) {
      p.ordre = i;
    }
    for (final p in plan.portes) {
      p.y = arene != null
          ? 0
          : max(
              0,
              haut(min(fond, largeur != null ? p.z : _norme(p.x, p.z)), false),
            );
    }
    return Salle._(
      blocs,
      places,
      u,
      mx,
      plan.portes,
      plan.scene,
      arene,
      d.libre,
    );
  }

  /// Places non numérotées : une zone par catégorie, dessinée en réduction.
  factory Salle.zones(
    Plan plan,
    Map<String, List<int>> zones,
    List<String> noms,
  ) {
    const dessin = 1500;
    final vraies = plan.blocs,
        k = min(1.0, dessin / vraies.fold(0, (n, b) => n + b.capacite));
    final s = Salle(
      Plan.zones([
        for (final b in vraies)
          BlocPlan.zone(
            b.id,
            min(b.capacite, max(24, (b.capacite * k).round())),
          ),
      ]),
      zones,
    );
    for (final (i, b) in s.blocs.indexed) {
      b
        ..nom = noms[i]
        ..capacite = vraies[i].capacite
        ..libres = vraies[i].capacite;
    }
    return s;
  }

  final List<Bloc> blocs;
  final List<Place> places;

  /// Agrandissement de la salle : la caméra recule d'autant.
  final double u;

  /// Milieu de la salle, quand elle est plus longue d'un côté.
  final double mx;
  final List<Porte> portes;
  final String? scene;
  final Arene? arene;
  final bool _libre;
  bool get fauteuils => scene == 'halle';

  /// Le public est tout autour : on peut faire le tour complet.
  bool get tourComplet => arene != null && !arene!.bout;

  double? _vuDe;
  (double, double)? _regard;

  /// Range les places de la plus lointaine à la plus proche de la caméra.
  void ranger(Camera c) {
    if (fauteuils && !_libre) {
      // Dans un rang aussi : un fauteuil cache son voisin.
      final x = c.e.$1;
      if (_vuDe != null && (_vuDe! - x).abs() < 2) return;
      _vuDe = x;
      places.sort((p, q) {
        final z = p.z.compareTo(q.z);
        if (z != 0) return z;
        final v = (q.x - x).abs().compareTo((p.x - x).abs());
        return v != 0 ? v : p.ordre - q.ordre;
      });
      return;
    }
    if (arene == null && !_libre) return;
    final dx = c.t.$1 - c.e.$1, dz = c.t.$3 - c.e.$3, vu = _regard;
    if (vu != null && (vu.$1 - dx).abs() + (vu.$2 - dz).abs() < .5) return;
    _regard = (dx, dz);
    for (final s in places) {
      s.d = s.x * dx + s.z * dz;
    }
    places.sort((p, q) {
      final v = q.d.compareTo(p.d);
      return v != 0 ? v : p.ordre - q.ordre;
    });
  }

  /// Les meilleures places côte à côte dans une catégorie, comme sur le site.
  List<Place>? meilleures(int cat, int n) {
    double note(Place s) {
      if (tourComplet) return _norme(s.x, s.z);
      if (arene == null) {
        return (_libre ? _norme(s.x, s.z) : s.r) + s.x.abs() * 1.2;
      }
      // Scène à un bout : ni trop loin, ni trop de côté.
      final d = s.z - boutZ, cote = atan2(s.x.abs(), d);
      return _norme(s.x, d) * (1 + 1.5 * cote * cote);
    }

    List<Place>? choix;
    var score = double.infinity;
    for (final b in blocs) {
      suite:
      for (var i = 0; i + n <= b.places.length; i++) {
        final s = b.places[i];
        for (var k = 0; k < n; k++) {
          final q = b.places[i + k];
          if (q.prise ||
              q.cat != cat ||
              q.rang != s.rang ||
              q.num != s.num + k) {
            continue suite;
          }
        }
        // Une place assise d'abord ; debout seulement s'il n'y a rien d'autre.
        final v = note(s) + (b.debout ? 1e6 : 0);
        if (v < score) {
          score = v;
          choix = b.places.sublist(i, i + n);
        }
      }
    }
    return choix;
  }
}

/// `e` : l'œil, `t` : ce qu'il regarde, `f` : l'ouverture.
class Camera {
  const Camera(this.e, this.t, this.f);
  final V3 e, t;
  final double f;

  Camera vers(Camera b, double k) =>
      Camera(_mix(e, b.e, k), _mix(t, b.t, k), f + (b.f - f) * k);
  static V3 _mix(V3 a, V3 b, double k) => (
    a.$1 + (b.$1 - a.$1) * k,
    a.$2 + (b.$2 - a.$2) * k,
    a.$3 + (b.$3 - a.$3) * k,
  );

  double ecart(Camera b) =>
      (e.$1 - b.e.$1).abs() +
      (e.$2 - b.e.$2).abs() +
      (e.$3 - b.e.$3).abs() +
      (t.$1 - b.t.$1).abs() +
      (t.$2 - b.t.$2).abs() +
      (t.$3 - b.t.$3).abs() +
      (f - b.f).abs();

  static Camera face(double l, double h, Salle s) => Camera(
    (s.mx, 520 * s.u, 1250 * s.u),
    (s.mx, 110, 60),
    min(h * 1.35, l * 1.15),
  );

  static Camera vue(double l, double h, Salle s, double tour, double zoom) {
    final u = s.u, d = 900 * u / zoom, autour = s.arene != null;
    return Camera(
      (
        s.mx + sin(tour) * d,
        1250 * u / zoom,
        (autour ? 0 : 330 * u) + cos(tour) * d,
      ),
      (s.mx, 30, autour ? 0 : 330 * u),
      min(h * 1.2, l * 1.14),
    );
  }

  static Camera bloc(Bloc b, double l, double h) {
    final f = min(h * 1.15, l * 1.15), n = b.n;
    final (x, y, z) = b.c;
    if (n != null) {
      final d = 235 + b.prof;
      return Camera(
        (x + n.$1 * d, y + 215 + b.prof, z + n.$2 * d),
        (x - n.$1 * 60, y - 6, z - n.$2 * 60),
        f,
      );
    }
    final r = b.r + 235 + b.prof;
    return b.droit
        ? Camera((x, y + 215 + b.prof, r), (x * .94, y - 6, z - 60), f)
        : Camera(
            (sin(b.a) * r, y + 215 + b.prof, cos(b.a) * r),
            (x * .8, y - 6, z * .8),
            f,
          );
  }

  static Camera place(Place s, double l, double h) => Camera(
    (s.x, s.y + 27, s.z),
    s.bloc.vise ?? (0, 118, -60),
    min(h * .95, l * 1.05),
  );

  /// Tourne la tête (depuis une place) ou tourne autour du bloc.
  Camera pivote(double a, {required Bloc? autour}) {
    final (qx, qy, qz) = autour == null ? t : e;
    final (rx, _, rz) = autour == null ? e : autour.c;
    final dx = qx - rx, dz = qz - rz;
    final q = (
      rx + dx * cos(a) + dz * sin(a),
      qy,
      rz - dx * sin(a) + dz * cos(a),
    );
    return autour == null ? Camera(e, q, f) : Camera(q, t, f);
  }

  Camera ouvre(double k) => Camera(e, t, f * k);
}

/// Un point à l'écran : position, échelle et profondeur.
class Pt {
  const Pt(this.x, this.y, this.k, this.p);
  final double x, y, k, p;
}

class Projection {
  Projection(this.cam, this.cx, this.cy) {
    final (ex, ey, ez) = cam.e;
    final (tx, ty, tz) = cam.t;
    var x = tx - ex, y = ty - ey, z = tz - ez;
    var n = sqrt(x * x + y * y + z * z);
    if (n == 0) n = 1;
    _fx = x / n;
    _fy = y / n;
    _fz = z / n;
    // Droite et haut de l'écran.
    x = -_fz;
    z = _fx;
    n = sqrt(x * x + z * z);
    if (n == 0) n = 1;
    _rx = x / n;
    _rz = z / n;
    _ux = -_rz * _fy;
    _uy = _rz * _fx - _rx * _fz;
    _uz = _rx * _fy;
  }
  final Camera cam;
  final double cx, cy;
  late final double _fx, _fy, _fz, _rx, _rz, _ux, _uy, _uz;

  Pt voir(double x, double y, double z) {
    final a = x - cam.e.$1,
        b = y - cam.e.$2,
        d = z - cam.e.$3,
        p = a * _fx + b * _fy + d * _fz,
        k = cam.f / max(.01, p);
    return Pt(
      cx + (a * _rx + d * _rz) * k,
      cy - (a * _ux + b * _uy + d * _uz) * k,
      k,
      p,
    );
  }
}
