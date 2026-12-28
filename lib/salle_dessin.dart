import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'salle.dart';
import 'theme.dart';

/// Tout ce qu'il faut pour dessiner une image de la salle.
class Vue {
  const Vue({
    required this.salle,
    required this.couleurs,
    required this.lueur,
    required this.projection,
    required this.t,
    this.calme = false,
    this.reel = 0,
    this.affiche,
    this.depuis,
    this.choisies = const [],
    this.flou,
    this.noms,
  });
  final Salle salle;

  /// Couleur de chaque catégorie (0xRRGGBB).
  final List<int> couleurs;
  final int lueur;
  final Projection projection;

  /// Secondes écoulées.
  final double t;
  final bool calme;

  /// 0 : couleurs du plan ; 1 : vraies couleurs, vues depuis une place.
  final double reel;
  final ui.Image? affiche;

  /// Place d'où l'on regarde.
  final Place? depuis;
  final List<Place> choisies;
  final bool Function(Place)? flou;

  /// Noms des blocs à écrire, et s'ils ont des places dans la catégorie choisie.
  final bool Function(Bloc)? noms;
}

/// Rassemble des milliers de formes, dans l'ordre, en quelques envois à la carte
/// graphique : une salle de 5 000 places reste fluide.
class _Maille {
  static const _pts = 60000, _ids = 150000;
  static final _xy = Float32List(_pts * 2),
      _couleurs = Int32List(_pts),
      _tri = Uint16List(_ids);
  // Cercles prêts à l'emploi, selon leur nombre de côtés.
  static final _cercles = {
    for (final n in const [6, 8, 12, 20, 32])
      n: [
        for (var i = 0; i < n; i++) (cos(i * 2 * pi / n), sin(i * 2 * pi / n)),
      ],
  };

  late Canvas toile;
  double alpha = 1;
  int _n = 0, _m = 0;

  void commencer(Canvas c) {
    toile = c;
    alpha = 1;
    _n = _m = 0;
  }

  void vider([BlendMode mode = BlendMode.srcOver]) {
    if (_m > 0) {
      final v = ui.Vertices.raw(
        VertexMode.triangles,
        Float32List.sublistView(_xy, 0, _n * 2),
        colors: Int32List.sublistView(_couleurs, 0, _n),
        indices: Uint16List.sublistView(_tri, 0, _m),
      );
      toile.drawVertices(v, BlendMode.dst, Paint()..blendMode = mode);
      v.dispose();
    }
    _n = _m = 0;
  }

  int _coul(int c, [double a = 1]) =>
      ((alpha * a * 255).round().clamp(0, 255) << 24) | (c & 0xFFFFFF);

  void _point(double x, double y, int c) {
    _xy[_n * 2] = x;
    _xy[_n * 2 + 1] = y;
    _couleurs[_n++] = c;
  }

  /// Relie les `n` derniers points autour du premier.
  void _eventail(int n) {
    final d = _n - n;
    for (var i = 2; i < n; i++) {
      _tri[_m++] = d;
      _tri[_m++] = d + i - 1;
      _tri[_m++] = d + i;
    }
  }

  void _place(int n) {
    if (_n + n > _pts || _m + n * 3 > _ids) vider();
  }

  /// Forme sans creux ; `xy` alterne abscisses et ordonnées.
  void forme(int c, List<double> xy) {
    final n = xy.length ~/ 2, v = _coul(c);
    _place(n);
    for (var i = 0; i < n; i++) {
      _point(xy[i * 2], xy[i * 2 + 1], v);
    }
    _eventail(n);
  }

  void face(int c, List<Pt> pts, [double a = 1]) {
    final v = _coul(c, a);
    _place(pts.length);
    for (final p in pts) {
      _point(p.x, p.y, v);
    }
    _eventail(pts.length);
  }

  /// Bande entre deux bords de même longueur.
  void bande(int c, List<Pt> p, List<Pt> q) {
    for (var i = 0; i + 1 < p.length; i++) {
      face(c, [p[i], p[i + 1], q[i + 1], q[i]]);
    }
  }

  void rond(int c, double x, double y, double rx, [double? ry]) {
    final n = rx < 2.2
        ? 6
        : rx < 5
        ? 8
        : rx < 12
        ? 12
        : rx < 40
        ? 20
        : 32;
    final v = _coul(c), h = ry ?? rx;
    _place(n);
    for (final (co, si) in _cercles[n]!) {
      _point(x + co * rx, y + si * h, v);
    }
    _eventail(n);
  }

  void demiRond(int c, double x, double y, double rx, double ry) {
    final v = _coul(c);
    _place(9);
    for (var i = 0; i < 9; i++) {
      _point(x - cos(i * pi / 8) * rx, y - sin(i * pi / 8) * ry, v);
    }
    _eventail(9);
  }

  void rect(int c, double x, double y, double l, double h) =>
      forme(c, [x, y, x + l, y, x + l, y + h, x, y + h]);

  /// Rectangle aux coins arrondis : `r` en haut, `s` en bas.
  void carre(
    int c,
    double x,
    double y,
    double l,
    double h,
    double r,
    double s,
  ) {
    final q = r * .29, w = s * .29;
    forme(c, [
      x, y + r, x + q, y + q, x + r, y, //
      x + l - r, y, x + l - q, y + q, x + l, y + r, //
      x + l, y + h - s, x + l - w, y + h - w, x + l - s, y + h, //
      x + s, y + h, x + w, y + h - w, x, y + h - s,
    ]);
  }

  void trait(
    int c,
    List<Pt> pts,
    double l, {
    double a = 1,
    bool ferme = false,
  }) {
    final v = _coul(c, a), n = pts.length;
    for (var i = 0; i < (ferme ? n : n - 1); i++) {
      final p = pts[i], q = pts[(i + 1) % n], dx = q.x - p.x, dy = q.y - p.y;
      final d = sqrt(dx * dx + dy * dy);
      if (d < .01) continue;
      final ox = -dy / d * l / 2, oy = dx / d * l / 2;
      _place(4);
      _point(p.x + ox, p.y + oy, v);
      _point(q.x + ox, q.y + oy, v);
      _point(q.x - ox, q.y - oy, v);
      _point(p.x - ox, p.y - oy, v);
      _eventail(4);
    }
  }

  void anneau(int c, double x, double y, double r, double l) {
    final v = _coul(c), cercle = _cercles[32]!;
    _place(200);
    final d = _n;
    for (final (co, si) in cercle) {
      _point(x + co * (r - l / 2), y + si * (r - l / 2), v);
      _point(x + co * (r + l / 2), y + si * (r + l / 2), v);
    }
    for (var i = 0; i < 32; i++) {
      final p = d + i * 2, q = d + (i + 1) % 32 * 2;
      for (final k in [p, p + 1, q, q, p + 1, q + 1]) {
        _tri[_m++] = k;
      }
    }
  }

  /// Du haut (transparent) vers le bas (opaque).
  void colonne(double x, double haut, double bas, double l, double a) {
    final fin = _coul(0xFFFFFF, 0), v = _coul(0xFFFFFF, a);
    _place(4);
    _point(x - l / 2, haut, fin);
    _point(x + l / 2, haut, fin);
    _point(x + l / 2, bas, v);
    _point(x - l / 2, bas, v);
    _eventail(4);
  }

  void faisceau(int c, Pt p, Pt q, Pt r, double a) {
    _place(3);
    _point(p.x, p.y, _coul(c, a));
    _point(q.x, q.y, _coul(c, 0));
    _point(r.x, r.y, _coul(c, 0));
    _eventail(3);
  }
}

final _m = _Maille();

// ---------- Couleurs ----------
int _fondu(int a, int b, double q) {
  int voie(int d) {
    final x = (a >> d) & 255, y = (b >> d) & 255;
    return (x + (y - x) * q).round() << d;
  }

  return voie(16) | voie(8) | voie(0);
}

const _enVente = 0x5A3038; // gradins et places qui ne sont pas en vente
const _tissu = [0x3A0E17, 0x45141F, 0x320A12, 0x501C27, 0x3F1A21];

class _Teinte {
  _Teinte(int tissu, this.bois)
    : dos = tissu,
      haut = _fondu(tissu, 0xFFFFFF, .22),
      assise = _fondu(tissu, 0x140205, .3),
      couture = _fondu(tissu, 0x140205, .16),
      cote = _fondu(bois, 0x281006, .35);
  final int dos, haut, assise, couture, bois, cote;
}

final _teintes = <int, _Teinte>{};

/// Couleurs d'un siège : celle de sa catégorie sur le plan, la vraie depuis une place.
_Teinte _teinte(bool fauteuil, int c, bool vendu, double reel) {
  final q = (reel * 20).round();
  return _teintes[(c << 8) |
      (q << 2) |
      (vendu ? 2 : 0) |
      (fauteuil ? 1 : 0)] ??= _Teinte(
    _fondu(c, fauteuil ? 0xCF4630 : 0xC42B2D, q / 20),
    _fondu(vendu ? 0x5C3A2C : 0xDDA868, 0xDDA868, q / 20),
  );
}

const _tenues = [
      0x2F4858, 0x8A5A2B, 0xD9C7A8, 0x5B2A4E, 0x2F6B4F, //
      0xC08A2A, 0x7D2B36, 0x3D4A7A, 0xA34A28,
    ],
    _peaux = [0x3A2116, 0x4C2B1C, 0x5F3926, 0x744A31],
    _foulards = [0xD98B2B, 0xC4364A, 0x3E7C8C, 0xE3C16F],
    _noir = 0x150306;
final _ombres = <int, int>{};

/// Sur le plan, le public reste sombre pour que les places libres ressortent.
int _ombre(int c, double reel) {
  final q = (reel * 10).round();
  return _ombres[(c << 4) | q] ??= _fondu(c, 0x34101A, .55 - .04 * q);
}

// ---------- Décors ----------
typedef _P = Pt Function(double x, double y, double z);

void _face(List<Pt> pts, int c, [double a = 1, double pres = 8]) {
  // Une facette derrière la caméra n'est pas dessinée.
  for (final p in pts) {
    if (p.p < pres) return;
  }
  _m.face(c, pts, a);
}

void _ligne(List<Pt> pts, int c, double l, [double a = 1, double pres = 8]) {
  for (final p in pts) {
    if (p.p < pres) return;
  }
  _m.trait(c, pts, l, a: a);
}

final _droite = Float64List.fromList(const [
  1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, //
]);

/// Dessine l'affiche sur une surface quelconque : `ou(u, v)` donne chaque point.
void _image(ui.Image img, Pt Function(double u, double v) ou) {
  const n = 26, m = 8;
  final xy = Float32List((n + 1) * (m + 1) * 2),
      uv = Float32List(xy.length),
      tri = Uint16List(n * m * 6);
  var k = 0, t = 0;
  for (var j = 0; j <= m; j++) {
    for (var i = 0; i <= n; i++) {
      final p = ou(i / n, j / m);
      if (p.p < 5) return;
      xy[k] = p.x;
      uv[k++] = i / n * img.width;
      xy[k] = p.y;
      uv[k++] = j / m * img.height;
      if (i == n || j == m) continue;
      final a = j * (n + 1) + i;
      for (final q in [a, a + 1, a + n + 1, a + n + 1, a + 1, a + n + 2]) {
        tri[t++] = q;
      }
    }
  }
  _m.vider();
  final v = ui.Vertices.raw(
    VertexMode.triangles,
    xy,
    textureCoordinates: uv,
    indices: tri,
  );
  _m.toile.drawVertices(
    v,
    BlendMode.srcOver,
    Paint()
      ..shader = ui.ImageShader(
        img,
        TileMode.clamp,
        TileMode.clamp,
        _droite,
        filterQuality: FilterQuality.medium,
      ),
  );
  v.dispose();
}

/// Anoumabo : la lagune et la ville derrière la scène, puis la grande voile.
void _lagune(_P v, double t) {
  for (var i = -14; i < 14; i++) {
    final x = i * 260.0;
    _face(
      [
        v(x, 0, -340),
        v(x + 262, 0, -340),
        v(x + 262, 0, -1500),
        v(x, 0, -1500),
      ],
      0x3A0A16,
      1,
      20,
    );
    final h = 40.0 + (i * i * 37 + i * 53 + 1100) % 110;
    _face(
      [
        v(x + 20, 0, -1500),
        v(x + 200, 0, -1500),
        v(x + 200, h, -1500),
        v(x + 20, h, -1500),
      ],
      0x5A1420,
      .8,
      20,
    );
    for (var k = 0; k < 3; k++) {
      final z = -430.0 - k * 300 - (i * 71 + 1120) % 160,
          d = sin(t * .6 + i * 2.1 + k) * 26;
      _ligne(
        [v(x + 40 + d, 0, z), v(x + 150 + d, 0, z)],
        0xFF93A3,
        1.6,
        .22 + .14 * sin(t + i + k * 2),
        20,
      );
    }
  }
  const n = 16;
  Pt bas(double s) => v(s * 250, 6, -330 + s * s * 50);
  Pt haut(double s) =>
      v(s * 390, 440 - 250 * pow(s.abs(), .62).toDouble(), -250 + s * s * 130);
  for (var i = 0; i < n; i++) {
    final s = i / n * 2 - 1, e = (i + 1) / n * 2 - 1;
    _face(
      [bas(s), bas(e), haut(e), haut(s)],
      i.isOdd ? 0xE9D3CF : 0xF6E6E2,
      .34 + .2 * (1 - s.abs()),
      20,
    );
  }
  _ligne(
    [for (var i = 0; i <= n * 2; i++) haut(i / n - 1)],
    0xFFFFFF,
    1.5,
    .9,
    20,
  );
}

/// Les piliers plus proches que la scène se dessinent après elle.
void _piliers(_P v, bool devant) {
  final scene = v(0, 0, -30).p;
  for (final (x, z, h) in const [
    (-262.0, -210.0, 265.0),
    (262.0, -210.0, 265.0),
    (-228.0, -8.0, 210.0),
    (228.0, -8.0, 210.0),
  ]) {
    final p = v(x, 0, z), q = v(x, h, z);
    if ((p.p < scene) != devant || p.p < 20 || q.p < 20) continue;
    final l = max(1.5, 13 * p.k);
    _m.trait(0xD9BDBB, [p, q], l, a: .8);
    _m.demiRond(_fondu(0x1C0408, 0xD9BDBB, .8), q.x, q.y, l / 2, l / 2);
  }
}

/// Parc des expositions : voûte de poutrelles semée d'ampoules, puis la scène.
void _halle(_P v, Vue o) {
  // Vue d'en haut, seules les travées derrière la scène sont dessinées.
  for (var k = o.projection.cam.e.$2 < 480 ? 9 : 2; k >= 0; k--) {
    final z = -330.0 + k * 135;
    final haut = <Pt>[], bas = <Pt>[];
    for (var i = 0; i < 29; i++) {
      final q = (i / 28 * 2 - 1) * 90 * rad,
          x = sin(q) * 1080,
          y = 60 + pow(max(0.0, cos(q)), .8).toDouble() * 560;
      haut.add(v(x, y, z));
      bas.add(v(x, y - 26, z));
    }
    for (var i = 0; i < 28; i++) {
      final p = haut[i], q = haut[i + 1], r = bas[i], s = bas[i + 1];
      if (min(min(p.p, q.p), min(r.p, s.p)) < 40) continue;
      _m.trait(0x7A2A36, [r, p, q], 1.2, a: .5);
      _m.trait(0x7A2A36, i.isOdd ? [r, q] : [p, s], 1.2, a: .5);
      _m.trait(0x7A2A36, [r, s], 1.2, a: .5);
      if (i % 3 != k % 3 || i < 3 || i > 25) continue;
      final l = (7 * r.k).clamp(1.0, 7.0);
      _m.alpha = .16;
      _m.rond(0xFFFFFF, r.x, r.y, l * 2.4);
      _m.alpha = .7 + .3 * sin(o.t * 1.3 + i * 2 + k);
      _m.rond(0xFFFFFF, r.x, r.y, l);
      _m.alpha = 1;
    }
  }
  _plateau(v, o);
}

/// Scène large : rideaux et mur d'écran, l'affiche au centre.
void _plateau(_P v, Vue o) {
  const l = 480.0, av = 96.0, ar = -190.0;
  _face([v(-l, 0, av), v(l, 0, av), v(l, 22, av), v(-l, 22, av)], 0x2E0A12);
  _face([v(-l, 22, av), v(l, 22, av), v(l, 22, ar), v(-l, 22, ar)], 0x5A1420);
  _ligne([v(-l, 22, av), v(l, 22, av)], 0xFFFFFF, 2);
  _face([v(-l, 22, ar), v(l, 22, ar), v(l, 300, ar), v(-l, 300, ar)], 0x3A0A16);
  for (final s in const [-1, 1]) {
    for (var i = 0; i < 9; i++) {
      final x = s * (318.0 + i * 18), w = x + s * 18;
      const z = ar + 6;
      _face([
        v(x, 22, z),
        v(w, 22, z),
        v(w, 292, z),
        v(x, 292, z),
      ], i.isOdd ? 0xA31B31 : 0x7E1426);
    }
  }
  const m = 300.0, y = 44.0, h = 226.0, z = ar + 10;
  _face([
    v(-m - 6, y - 6, z),
    v(m + 6, y - 6, z),
    v(m + 6, y + h + 6, z),
    v(-m - 6, y + h + 6, z),
  ], 0x0D0103);
  final img = o.affiche;
  if (img == null || v(-m, y, z).p < 8 || v(m, y, z).p < 8) return;
  final e = min(m * 2, h * img.width / img.height),
      eh = e * img.height / img.width;
  // Le mur est bien plus large qu'une affiche : des panneaux de lumière l'entourent.
  for (final c in const [-1, 1]) {
    for (var i = 0; i < 6; i++) {
      final w = (m - e / 2) / 6, x = c * (e / 2 + i * w), x2 = x + c * w;
      _face(
        [v(x, y, z), v(x2, y, z), v(x2, y + h, z), v(x, y + h, z)],
        0xE31837,
        .1 + .32 * (1 - i / 6) * (.75 + .25 * sin(o.t * 1.4 - i)),
      );
    }
  }
  _image(img, (a, b) => v((a - .5) * e, y + (h + eh) / 2 - b * eh, z));
}

/// Palais des sports : parquet, murs aux panneaux rouges et coupole de poutres.
void _arene(_P v, double t, Arene s, double oeil) {
  final x = s.x, z = s.z, ciel = s.y, toit = s.toit;
  Pt autour(double r, double y, double q) => v(sin(q) * r, y, cos(q) * r);
  // Un grand sol est découpé : seuls les morceaux derrière la caméra manquent.
  void dalle(double x0, double z0, double x1, double z1, int c, [int n = 6]) {
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final p = x0 + (x1 - x0) * i / n,
            q = x0 + (x1 - x0) * (i + 1) / n,
            r = z0 + (z1 - z0) * j / n,
            w = z0 + (z1 - z0) * (j + 1) / n;
        _face([v(p, 0, r), v(q, 0, r), v(q, 0, w), v(p, 0, w)], c);
      }
    }
  }

  // Seules les faces tournées vers la caméra : le mur le plus proche ne cache rien.
  void mur(
    double r,
    double d,
    double y0,
    double y1,
    int c,
    double a,
    double l,
  ) {
    final p = d * rad, q = (d + l) * rad;
    if (autour(r * .98, y0, p).p > autour(r, y0, p).p) return;
    _face(
      [autour(r, y0, p), autour(r, y0, q), autour(r, y1, q), autour(r, y1, p)],
      c,
      a,
    );
  }

  if (oeil < 480) {
    // La coupole ne se voit que d'en bas : d'en haut, elle cacherait les places.
    const n = 36;
    final pts = [
      for (var i = 0; i <= n; i++)
        [
          for (var k = 0; k <= 6; k++)
            autour(
              toit * (1 - k / 6),
              ciel + 330 * sin(k / 6 * 1.35),
              i * 360 / n * rad,
            ),
        ],
    ];
    for (var i = 0; i < n; i++) {
      for (var k = 0; k < 6; k++) {
        _face(
          [pts[i][k], pts[i + 1][k], pts[i + 1][k + 1], pts[i][k + 1]],
          (i + k).isOdd ? 0x4A1822 : 0x54202A,
          .9,
        );
      }
      mur(toit, i * 10, ciel - 105, ciel, 0x6B2A35, .55, 10);
      mur(toit, i * 10 + 1.5, ciel - 90, ciel - 14, 0xFFE3DF, .5, 7);
    }
    for (var i = 0; i < n; i++) {
      for (var k = 0; k < 6; k++) {
        final p = pts[i][k];
        _ligne([p, pts[i][k + 1]], 0xB4707A, (14 * p.k).clamp(1.0, 9.0), .75);
        if (k > 0) _ligne([p, pts[i + 1][k]], 0x7C3843, 1.2, .8);
      }
    }
    // Fanions suspendus.
    for (var i = 0; i < 72; i++) {
      final q = (i * 5 + sin(t * .9 + i) * .3) * rad,
          r = toit - 60,
          a = sin(q),
          c = cos(q),
          h = ciel - 34;
      _face(
        [
          v(a * r - c * 20, h, c * r + a * 20),
          v(a * r + c * 20, h, c * r - a * 20),
          v(a * r, h - 44, c * r),
        ],
        const [0xE31837, 0xFFFFFF, 0xFF93A3, 0xFFC24B][i % 4],
        .85,
      );
    }
  }
  final sol = s.arcs.isEmpty ? toit : s.arcs.map((q) => q.r0).reduce(min) - 40;
  _face([
    for (var i = 0; i <= 48; i++) autour(sol, -1, i * 7.5 * rad),
  ], 0x26070D);
  for (final q in s.arcs) {
    final cache = s.arcs.any(
      (o) =>
          o != q &&
          (q.libre
              ? (o.centre - q.centre).abs() < o.span / 2
              : o.centre == q.centre) &&
          o.r0 < q.r0,
    );
    if (cache) continue;
    final n = max(q.libre ? 1 : 4, (q.span / 8).round()), l = q.span / n;
    for (var i = 0; i < n; i++) {
      final d = q.centre - q.span / 2 + i * l;
      mur(q.r0 - 30, d, 0, q.base - 6, 0x7A3A43, .8, l);
      mur(q.r0 - 31, d + l * .1, 12, q.base - 34, 0xE31837, .8, l * .8);
      if (!q.vide) continue;
      for (var r = q.r0; r <= q.r1; r += ecartRang) {
        _ligne(
          [
            for (final w in const [.04, .35, .65, .96])
              autour(
                r,
                q.base + (r - q.r0) / ecartRang * 12,
                (d + l * w) * rad,
              ),
          ],
          _enVente,
          2,
          .6,
        );
      }
    }
  }
  if (s.bout) {
    // Le terrain est couvert pour le concert.
    return dalle(-x - 60, boutAvant, x + 60, z + 40, 0x3A0D16);
  }
  dalle(-x - 40, -z - 55, x + 40, z + 55, 0x4A111C);
  dalle(-x, -z, x, z, 0x8E4B42);
  for (final c in const [-1, 1]) {
    dalle(c * x, -83, c * (x - 197), 83, 0xE31837, 3);
  }
  void blanc(List<Pt> pts) => _ligne(pts, 0xFFFFFF, 1.6, .8);
  final bord = [(-x, -z), (x, -z), (x, z), (-x, z), (-x, -z)];
  for (var i = 0; i < 4; i++) {
    for (var k = 0; k < 6; k++) {
      final (ax, az) = bord[i];
      final (bx, bz) = bord[i + 1];
      blanc([
        for (final w in [k / 6, (k + 1) / 6])
          v(ax + (bx - ax) * w, 1, az + (bz - az) * w),
      ]);
    }
  }
  blanc([v(0, 1, -z), v(0, 1, z)]);
  blanc([for (var i = 0; i <= 48; i++) autour(61, 1, i * 7.5 * rad)]);
  for (final c in const [-1, 1]) {
    blanc([
      for (var i = 0; i < 25; i++)
        v(
          c * (x - 53 - cos((-90 + i * 7.5) * rad) * 228),
          1,
          sin((-90 + i * 7.5) * rad) * 228,
        ),
    ]);
  }
}

/// L'affiche sur quatre écrans suspendus au-dessus du terrain.
void _cube(_P v, Vue o) {
  final img = o.affiche, oeil = o.projection.cam.e.$2;
  if (img == null) return;
  // Vus d'en haut, les écrans descendent et rétrécissent pour ne cacher aucune place.
  final q = ((oeil - 480) / 500).clamp(0.0, 1.0),
      l = 165 - 55 * q,
      y0 = 150 - 70 * q,
      y1 = 350 - 145 * q,
      f = img.width / img.height,
      w = min(l * 2 - 14, (y1 - y0 - 14) * f),
      h = w / f;
  final faces = [
    for (final (s, c) in const [(0, 1), (1, 0), (0, -1), (-1, 0)])
      (s, c, v(s * l, y0, c * l).p),
  ]..sort((p, q) => q.$3.compareTo(p.$3));
  for (final (s, c, _) in faces) {
    Pt p(double u, double y) => v(s * l + c * u, y, c * l - s * u);
    final pts = [p(-l, y0), p(l, y0), p(l, y1), p(-l, y1)];
    if (pts.any((q) => q.p < 20)) continue;
    // Vue de dos : ses côtés sont inversés à l'écran.
    if ((pts[1].x - pts[0].x) * (pts[3].y - pts[0].y) -
            (pts[1].y - pts[0].y) * (pts[3].x - pts[0].x) >=
        0) {
      continue;
    }
    _m.face(0x0D0103, pts);
    for (final d in const [-1, 1]) {
      _m.face(0xE31837, [
        p(d * w / 2, y0 + 7),
        p(d * (l - 7), y0 + 7),
        p(d * (l - 7), y1 - 7),
        p(d * w / 2, y1 - 7),
      ], .35);
    }
    _image(img, (a, b) => p((a - .5) * w, (y0 + y1 + h) / 2 - b * h));
    _m.trait(0xFFFFFF, pts, 1.6, ferme: true);
  }
  final dessus = [v(-l, y1, -l), v(l, y1, -l), v(l, y1, l), v(-l, y1, l)];
  if (oeil > y1 && dessus.every((p) => p.p > 20)) {
    _m.face(0x3A0A16, dessus);
    _m.trait(0xFFFFFF, dessus, 1.6, ferme: true);
  }
}

/// Ce qui se dresse au milieu des places : la scène du concert, ou les écrans.
void _milieu(_P v, Vue o) {
  if (!o.salle.arene!.bout) return _cube(v, o);
  Pt q(double x, double y, double z) =>
      v(x * boutK, y * boutK, z * boutK + boutZ);
  _plateau(q, o);
  _faisceaux(q, o);
}

/// Palais des congrès : murs ocre et coupole percés d'éclats de lumière, rideau doré.
void _dome(_P v, Vue o) {
  const dz = 95.0, lx = 1120.0, lz = 1037.0, n = 40;
  final (cx, oeil, cz) = o.projection.cam.e;
  final dedans = oeil < 480;
  // Toujours les mêmes éclats : ils ne dépendent que de leur place.
  double h(int i, int k, int m) =>
      (i * 73 + k * 151 + m * 97 + i * k * 31) % 101 / 101;
  // k : 0 au pied du mur, 1 en haut du mur, puis la coupole jusqu'au centre.
  Pt pt(double i, double k) {
    final q = i / n * 2 * pi, w = max(0.0, k - 1) / 6 * pi / 2, r = cos(w);
    // Derrière la scène, la salle s'arrête au mur du rideau.
    return v(
      sin(q) * lx * r,
      k < 1 ? k * 190 : 190 + 330 * sin(w),
      max(-150, dz + cos(q) * lz * r),
    );
  }

  for (var k = dedans ? 6 : 0; k >= 0; k--) {
    for (var i = 0; i < n; i++) {
      final q = (i + .5) / n * 2 * pi, w = k > 0 ? (k - .5) / 6 * pi / 2 : 0.0;
      if (!dedans && cos(q) > .1) continue;
      // Un pan entre la caméra et la salle cacherait tout : on ne garde que ceux vus de l'intérieur.
      if (sin(q) * cos(w) * cx / lx +
              sin(w) * (oeil - 190) / 330 +
              cos(q) * cos(w) * (cz - dz) / lz >
          .97) {
        continue;
      }
      Pt e(double a, double b) => pt(i + a, k + b);
      _face([
        e(0, 0),
        e(1, 0),
        e(1, 1),
        e(0, 1),
      ], (i + k).isOdd ? 0x7A2A16 : 0x863019);
      final s = h(i, k, 1);
      if (s < .16) continue;
      _face(
        [
          e(.06 + .2 * h(i, k, 2), .5),
          e(.5, .1 + .25 * h(i, k, 3)),
          e(.94 - .2 * h(i, k, 4), .35 + .3 * s),
          e(.45, .9 - .25 * h(i, k, 5)),
        ],
        s > .6 ? 0xFFE3A6 : 0xFFC97A,
        .5 + .12 * sin(o.t * .8 + i * 1.7 + k) + .3 * s,
      );
    }
  }
  const l = 360.0, ar = -90.0;
  List<Pt> devant(double y) => [
    for (var i = 0; i < 13; i++)
      v((i / 6 - 1) * l, y, 110 - 41 * (i / 6 - 1) * (i / 6 - 1)),
  ];
  final bas = devant(0), haut = devant(22);
  if ([...bas, ...haut].every((p) => p.p > 8)) _m.bande(0x2A0D08, bas, haut);
  _face([...haut, v(l, 22, ar), v(-l, 22, ar)], 0x6B3A1E);
  _ligne(haut, 0xFFFFFF, 2);
  // Rideau : des plis dorés qui frémissent.
  for (var i = 0; i < 36; i++) {
    final x = -l + i * 20, f = sin(o.t * .9 + i * .7) * 2;
    _face([
      v(x, 22, ar),
      v(x + 20, 22, ar),
      v(x + 20 + f, 285, ar),
      v(x + f, 285, ar),
    ], const [0xB9852F, 0xE2B455, 0x8F6220, 0xD09F43][i % 4]);
  }
  _face([
    v(-l - 26, 285, ar),
    v(l + 26, 285, ar),
    v(l + 26, 318, ar),
    v(-l - 26, 318, ar),
  ], 0x4A190D);
  for (final s in const [-1, 1]) {
    _face([
      v(s * l, 0, ar),
      v(s * (l + 26), 0, ar),
      v(s * (l + 26), 300, ar),
      v(s * l, 300, ar),
    ], 0x4A190D);
  }
  final img = o.affiche;
  if (img == null) return;
  const z = ar + 8;
  final f = img.width / img.height, w = min(400.0, 235 * f), hi = w / f;
  _face([
    v(-w / 2 - 7, 38, z),
    v(w / 2 + 7, 38, z),
    v(w / 2 + 7, 52 + hi, z),
    v(-w / 2 - 7, 52 + hi, z),
  ], 0x0D0103);
  _image(img, (a, b) => v((a - .5) * w, 45 + (1 - b) * hi, z));
}

/// Les portes : une embrasure éclairée et son nom, qui reste dans l'image.
void _portes(Vue o, Size taille) {
  final v = o.projection.voir, cam = o.projection.cam.e, dessus = cam.$2 > 480;
  // Les noms des blocs, à ne pas couvrir.
  final noms = [
    if (dessus)
      for (final b in o.salle.blocs) repere(o.projection, b),
  ];
  final noter = <(TextPainter, Offset)>[];
  for (final p in o.salle.portes) {
    // D'en haut, la porte se tourne vers la caméra : vue par la tranche, elle disparaîtrait.
    final a = dessus ? atan2(cam.$1 - p.x, cam.$3 - p.z) : p.o,
        si = sin(a),
        co = cos(a);
    Pt pt(double u, double h) => v(p.x + co * u, p.y + h, p.z - si * u);
    List<Pt> cadre(double l, double h) => [
      pt(-l, 0),
      pt(-l, h),
      pt(l, h),
      pt(l, 0),
    ];
    final dehors = cadre(30, 70), bas = pt(0, 0), tete = pt(0, 74);
    if ([...dehors, tete].any((q) => q.p < 30)) continue;
    _m.face(p.type == 'sortie' ? 0xFF93A3 : 0xE31837, dehors);
    _m.face(0xFFF4DF, cadre(23, 62));
    // Hors de l'image, la porte ne laisse pas son nom sur le bord.
    if (tete.x < -20 || tete.x > taille.width + 20) continue;
    final t = _textes[('porte ${p.titre}', 0xFFFFFF)] ??= TextPainter(
          text: TextSpan(
            text: p.titre,
            style: texte(10.5, couleur: const Color(0xFFFFFFFF), gras: true),
          ),
          textDirection: TextDirection.ltr,
        )..layout(),
        l = t.width / 2 + 9,
        m = min(taille.width - l - 4, max(l + 4, tete.x)),
        places = [if (dessus) bas.y + 14, tete.y - 11],
        libre = places
            .where(
              (y) => !noms.any(
                (q) => (q.x - m).abs() < l + 13 && (q.y - y).abs() < 23,
              ),
            )
            .firstOrNull;
    // Une porte sans nom se passe d'étiquette plutôt que de cacher une lettre.
    if (libre == null && p.nom.isEmpty) continue;
    noter.add((t, Offset(m, libre ?? places.last)));
  }
  _m.vider();
  for (final (t, c) in noter) {
    _m.toile.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: t.width + 18, height: 19),
        const Radius.circular(9.5),
      ),
      Paint()..color = const Color.fromRGBO(28, 4, 8, .86),
    );
    t.paint(_m.toile, c - Offset(t.width / 2, t.height / 2));
  }
}

void _scene(_P v, Vue o) {
  final s = o.salle, scene = s.scene;
  if (s.arene != null) {
    return _arene(v, o.t, s.arene!, o.projection.cam.e.$2);
  }
  if (scene == 'halle') {
    _halle(v, o);
    return _faisceaux(v, o);
  }
  if (scene == 'dome') {
    _dome(v, o);
    return _faisceaux(v, o);
  }
  final img = o.affiche;
  // Taille de l'affiche sur l'écran de scène.
  final f = img == null ? 1.0 : img.width / img.height,
      l = min(400.0, 235 * f),
      h = l / f;
  const y = 52.0;
  if (scene == 'lagune') {
    _lagune(v, o.t);
    _piliers(v, false);
  }
  if (scene != null) {
    List<Pt> rond(double r, double y) => [
      for (var i = 0; i < 48; i++)
        v(sin(i / 24 * pi) * r, y, cos(i / 24 * pi) * r - 30),
    ];
    final pied = rond(172, 0), bord = rond(172, 20);
    if (pied.every((p) => p.p > 5)) {
      _m.face(0x2E0A12, rond(196, 0));
      _m.bande(0x120204, [...pied, pied.first], [...bord, bord.first]);
      _m.face(0x5A1420, bord);
      _m.trait(0xFFFFFF, bord, 2, ferme: true);
    }
    if (img != null) {
      // Écran courbe au fond de la scène : les blocs de côté le voient aussi.
      Pt pt(double a, double b, [double m = 0]) {
        final q = (a - .5) * (l + m * 2) / 168;
        return v(
          sin(q) * 168,
          y - m + (1 - b) * (h + m * 2),
          -30 - cos(q) * 168,
        );
      }

      final haut = [for (var i = 0; i <= 16; i++) pt(i / 16, 0, 7)],
          bas = [for (var i = 0; i <= 16; i++) pt(i / 16, 1, 7)];
      if ([...haut, ...bas].every((p) => p.p > 5)) {
        _m.bande(0x0D0103, haut, bas);
        _image(img, pt);
      }
    }
    if (scene == 'lagune') _piliers(v, true);
    return _faisceaux(v, o);
  }
  List<Pt> arc(double r, double y) => [
    for (var i = 0; i < 25; i++)
      v(
        sin((-80 + i * 160 / 24) * rad) * r,
        y,
        cos((-80 + i * 160 / 24) * rad) * r - 30,
      ),
  ];
  final bas = arc(172, 0), haut = arc(172, 20);
  if (bas.every((p) => p.p > 5)) {
    _m.bande(0x120204, bas, haut);
    _m.face(0x5A1420, [
      v(0, 20, -20),
      ...haut,
      v(190, 20, -80),
      v(-190, 20, -80),
      haut.first,
    ]);
    _m.trait(0xFFFFFF, haut, 2);
  }
  if (img != null) {
    _face([
      v(-l / 2 - 7, y - 7, -70),
      v(l / 2 + 7, y - 7, -70),
      v(l / 2 + 7, y + h + 7, -70),
      v(-l / 2 - 7, y + h + 7, -70),
    ], 0x0D0103);
    _image(img, (a, b) => v((a - .5) * l, y + (1 - b) * h, -70));
  }
  _faisceaux(v, o);
}

void _faisceaux(_P v, Vue o) {
  _m.vider();
  for (var i = 0; i < 6; i++) {
    final x = -260.0 + i * 104,
        s = sin(o.t * .7 + i * 1.9),
        tx = x * .5 + s * 230,
        tz = 190 + cos(o.t * .5 + i * 2.3) * 190,
        p = v(x, 345, -50),
        q = v(tx - 46, 20, tz),
        r = v(tx + 46, 20, tz);
    if (p.p < 20 || q.p < 20 || r.p < 20) continue;
    _m.faisceau(i.isEven ? o.lueur : 0xFFFFFF, p, q, r, .3);
  }
  _m.vider(BlendMode.plus);
}

// ---------- Places ----------

/// Une personne à sa place. `q` : de 0, elle arrive debout, à 1, elle est assise.
/// `deDos` : la caméra est derrière elle.
void _personne(
  Place s,
  double x,
  double y,
  double k, {
  double reel = 0,
  double q = 1,
  bool choisi = false,
  bool deDos = true,
  bool debout = false,
}) {
  final n = (s.ph * 1000).floor(),
          // Elle descend, dépasse un peu, puis se cale.
          e =
          1 + 2.4 * pow(q - 1, 3) + 1.4 * pow(q - 1, 2),
      alpha = _m.alpha;
  int teint(int c) => choisi ? c : _ombre(c, reel);
  final tenue = choisi ? 0xE31837 : teint(_tenues[n % 9]),
      style = choisi ? 0 : n % 6,
      ep = y - 9.5 * k - (1 - e) * 12 * k,
      tete = ep - 5.2 * k,
      bas = y + (debout ? 9 : 5) * k;
  void rond(int c, double dx, double cy, double rx, [double? ry]) =>
      _m.rond(c, x + dx * k, cy, rx * k, (ry ?? rx) * k);
  if (q < .2) _m.alpha = alpha * q * 5;
  // Buste et épaules.
  _m.forme(tenue, [
    x - 5.6 * k, bas, x - 6.3 * k, ep + 4.5 * k, //
    x - 5.8 * k, ep + 2.1 * k, x - 4.4 * k, ep + .6 * k, x - 2 * k, ep, //
    x + 2 * k, ep, x + 4.4 * k, ep + .6 * k, x + 5.8 * k, ep + 2.1 * k, //
    x + 6.3 * k, ep + 4.5 * k, x + 5.6 * k, bas,
  ]);
  if (k < 1.8) {
    // Petite taille : le visage reste visible sous les cheveux.
    rond(choisi ? 0x8A5A40 : 0x6E4030, 0, tete + .5 * k, 3.7);
    rond(style == 2 ? teint(_foulards[n % 4]) : _noir, 0, tete - k, 3.6, 3);
    _m.alpha = alpha;
    return;
  }
  final peau = teint(_peaux[n % 4]);
  // Cou, oreilles et tête.
  _m.rect(peau, x - 1.5 * k, tete + 2 * k, 3 * k, 3.8 * k);
  rond(peau, -3.4, tete + .5 * k, .8, 1.1);
  rond(peau, 3.4, tete + .5 * k, .8, 1.1);
  if (style == 1) rond(_noir, 0, tete - .8 * k, 5, 4.7); // afro
  rond(peau, 0, tete, 3.4, 4);
  if (style == 2) {
    // Foulard noué.
    final c = teint(_foulards[n % 4]);
    rond(c, 0, tete - (deDos ? .6 : 2.2) * k, 3.8, deDos ? 3.9 : 2.7);
    rond(c, 1.2, tete - 4.3 * k, 1.9, 1.5);
  } else if (deDos) {
    rond(
      _noir,
      0,
      tete - .5 * k,
      style == 1 ? 4.9 : 3.6,
      style == 1 ? 4.6 : 3.8,
    );
    if (style == 3) {
      // Longues tresses.
      _m.carre(_noir, x - 3.5 * k, tete, 7 * k, 8 * k, 1.6 * k, 1.6 * k);
    }
    if (style == 4) rond(_noir, 0, tete - 4.6 * k, 1.9, 1.7); // chignon
  } else {
    _m.demiRond(_noir, x, tete - .9 * k, 3.6 * k, 3.4 * k);
  }
  // Pli de la tenue dans le dos ; bras posés sur les genoux de face.
  for (final d in const [-1, 1]) {
    _m.trait(
      0,
      [
        Pt(x + d * 4.2 * k, ep + 4.5 * k, 0, 0),
        Pt(x + d * (deDos ? 4 : 2.6) * k, bas - 1.5 * k, 0, 0),
      ],
      max(.6, .4 * k),
      a: .22,
    );
  }
  _m.alpha = alpha;
}

/// La même personne vue de loin : des épaules et une tête.
void _silhouette(Place s, double x, double y, double k, double reel) {
  final c = _ombre(_tenues[(s.ph * 1000).floor() % 9], reel);
  _m.rect(c, x - 4.8 * k, y - 3 * k, 9.6 * k, 8.5 * k);
  _m.rond(0x5E3529, x, y - 6 * k, 3 * k);
}

/// Avancée de l'installation sur une place choisie.
double _installe(Place s, Vue o) =>
    o.calme ? 1 : ((o.t - (s.depuis ??= o.t)) / 1.3).clamp(0, 1);

/// Un siège tourné vers la scène ; plus il est près, plus il est détaillé.
void _siege(Place s, Vue o, Pt p, double r, double leve, bool flou, bool on) {
  final pris = s.prise && !s.horsVente,
      k = p.k,
      coque = !o.salle.fauteuils,
      reel = o.reel;
  final vide = s.horsVente ? _enVente : o.couleurs[s.cat];
  if ((r < 3.4 || (pris && flou)) && !on) {
    // De loin : des formes simples, car il y a des milliers de places.
    if (pris) return _silhouette(s, p.x, p.y, k, reel);
    final c = reel < .03 ? vide : _teinte(!coque, vide, false, reel).dos;
    return _m.rond(c, p.x, p.y, r);
  }
  final c = _teinte(
    !coque,
    on
        ? 0xFFFFFF
        : pris
        ? _tissu[s.teinte]
        : vide,
    pris,
    on ? 0 : reel,
  );
  // Le public bouge à peine, chacun à son rythme.
  final saut = pris && !o.calme
      ? (.5 + .5 * sin(o.t * 1.6 + s.ph)) * .8 * k
      : 0.0;
  void assis([bool deDos = true]) {
    if (!pris && !on) return;
    _personne(
      s,
      p.x,
      p.y - saut - (on ? 2 * k : 0),
      k,
      reel: reel,
      deDos: deDos,
      choisi: on,
      q: on ? _installe(s, o) : 1,
    );
  }

  if (r < 3.4) {
    return _personne(
      s,
      p.x,
      p.y + 3 * k,
      k * 1.2,
      choisi: true,
      q: _installe(s, o),
    );
  }
  if (r < 11 || flou) {
    assis();
    if (coque) {
      _m.rect(c.assise, p.x - 7 * k, p.y + 2 * k, 14 * k, 4 * k);
    } else {
      _m.rect(c.bois, p.x - 7.6 * k, p.y - 2.5 * k, 15.2 * k, 8.5 * k);
    }
    return _m.carre(
      c.dos,
      p.x - 6.2 * k,
      p.y - 8 * k,
      12.4 * k,
      (coque ? 11.5 : 14) * k,
      3 * k,
      k,
    );
  }
  final y = s.y + leve, si = sin(s.o), co = cos(s.o), v = o.projection;
  // Repère du siège : x vers sa droite, z vers l'arrière.
  Pt pt(double x, double dy, double z) =>
      v.voir(s.x + x * co + z * si, y + dy, s.z - x * si + z * co);
  final ex = v.cam.e.$1 - s.x,
      ez = v.cam.e.$3 - s.z,
      deDos = ex * si + ez * co > 0,
      proche = ex * co - ez * si > 0 ? 1.0 : -1.0;
  // Dossier aux coins arrondis : demi-largeur, hauteur et recul, en bas puis en haut.
  void dossier(int c, (double, double, double) b, (double, double, double) h) {
    final (l0, y0, z0) = b;
    final (l1, y1, z1) = h;
    final lm = l0 + (l1 - l0) * .72,
        ym = y0 + (y1 - y0) * .72,
        zm = z0 + (z1 - z0) * .72;
    final f = pt(-lm, ym, zm),
        g = pt(-l1, y1, z1),
        d = pt(-l1 * .5, y1, z1),
        e = pt(l1 * .5, y1, z1),
        i = pt(l1, y1, z1),
        j = pt(lm, ym, zm);
    Pt courbe(Pt a, Pt m, Pt b) => Pt(
      a.x * .25 + m.x * .5 + b.x * .25,
      a.y * .25 + m.y * .5 + b.y * .25,
      0,
      0,
    );
    _m.face(c, [
      pt(-l0, y0, z0),
      f,
      courbe(f, g, d),
      d,
      e,
      courbe(e, i, j),
      j,
      pt(l0, y0, z0),
    ]);
  }

  void ligne(double l, List<Pt> pts) =>
      _m.trait(c.couture, pts, max(.8, l * k), ferme: true);
  if (coque) {
    void assise() {
      final q = proche;
      _m.face(c.assise, [
        pt(7.1 * q, -4, 3),
        pt(7.1 * q, -3.4, -8),
        pt(6.8 * q, -6.4, -8),
        pt(6.8 * q, -6.4, 3),
      ]);
      _m.face(c.haut, [
        pt(-7.1, -4, 3),
        pt(7.1, -4, 3),
        pt(7.1, -3.4, -8),
        pt(-7.1, -3.4, -8),
      ]);
      if (!deDos) {
        _m.face(c.assise, [
          pt(-7.1, -3.4, -8),
          pt(7.1, -3.4, -8),
          pt(6.8, -6.6, -8),
          pt(-6.8, -6.6, -8),
        ]);
      }
    }

    void dos() {
      // Le bord de la coque, puis sa face, un peu en retrait.
      final z = deDos ? 0.0 : -.7;
      dossier(c.haut, (7.2, -5, 2.3 - z), (5.9, 8.8, 4.3 - z));
      dossier(c.dos, (7, -5, 3 + z), (5.6, 8.4, 5 + z));
      ligne(.3, [
        pt(-2.4, 5, 4.5 + z),
        pt(2.4, 5, 4.5 + z),
        pt(2.4, 0, 3.8 + z),
        pt(-2.4, 0, 3.8 + z),
      ]);
    }

    if (deDos) {
      assise();
      assis();
      return dos();
    }
    dos();
    assise();
    assis(false);
    if (!pris && !on) return;
    // Jambes, du siège vers l'avant.
    for (final d in const [-3.0, 3.0]) {
      _m.face(0x1B0A10, [
        pt(d - 2.2, -2, -1),
        pt(d + 2.2, -2, -1),
        pt(d + 2, -2.4, -9),
        pt(d + 2, -9, -9),
        pt(d - 2, -9, -9),
        pt(d - 2, -2.4, -9),
      ]);
    }
    return;
  }
  // Côté de bois : flanc, dessus de l'accoudoir et tranche arrière.
  void cote(double d) {
    final a = 6.5 * d,
        b = 7.9 * d,
        arriere = pt(b, 3, 4),
        avant = pt(b, 2.4, -7),
        bas = pt(b, -8, 4);
    _m.face(c.cote, [arriere, avant, pt(b, -8, -6), bas]);
    _m.face(c.bois, [pt(a, 3, 4), arriere, avant, pt(a, 2.4, -7)]);
    _m.face(c.bois, [pt(a, 3, 4), arriere, bas, pt(a, -8, 4)]);
  }

  cote(-proche);
  _m.face(c.assise, [
    pt(-6.4, 0, 2),
    pt(6.4, 0, 2),
    pt(6.2, .6, -6.5),
    pt(-6.2, .6, -6.5),
  ]);
  assis();
  dossier(c.haut, (6.4, -6, .6), (6.2, 9.6, 2.6));
  dossier(c.dos, (6.4, -6, 3.2), (6.2, 9.4, 5));
  ligne(.35, [pt(-6.3, 4.8, 4.5), pt(6.3, 4.8, 4.5)]);
  cote(proche);
}

void _place(Place s, Vue o, Size t) {
  final leve = s.eclat * 9,
      p = o.projection.voir(s.x, s.y + leve, s.z),
      k = p.k;
  final bord = 9 * k;
  if (p.p < 14 ||
      p.x < -40 - bord ||
      p.y < -60 - bord ||
      p.x > t.width + 40 + bord ||
      p.y > t.height + 60 + bord) {
    return;
  }
  var r = (s.debout ? 4.2 : 5.6) * k;
  final flou = o.flou != null && o.flou!(s),
      pris = s.prise || s.horsVente,
      on = o.choisies.contains(s);
  if (!on) s.depuis = null;
  final assis =
      !s.debout && (!flou || pris) && (!s.horsVente || o.reel > .5 || s.prise);
  if (assis && pris) {
    _m.alpha = flou ? .35 : 1;
    return _siege(s, o, p, r, leve, flou, false);
  }
  if (s.horsVente) {
    _m.alpha = .45;
    return _m.rond(_enVente, p.x, p.y, max(.6, r * .7));
  }
  if (s.prise) {
    _m.alpha = flou ? .35 : 1;
    if (r < 3.4) return _silhouette(s, p.x, p.y, k * .85, o.reel);
    final saut = o.calme ? 0.0 : sin(o.t * 3.1 + s.ph).abs() * 2.4 * k;
    return _personne(s, p.x, p.y - saut, k * .85, reel: o.reel, debout: true);
  }
  // Depuis une place, une place debout encore libre n'est qu'un repère au sol.
  _m.alpha = flou
      ? .3
      : s.debout && !on
      ? 1 - .75 * o.reel
      : 1;
  if (on) {
    _m.alpha = 1;
    final q = o.projection.voir(s.x, s.y + 150, s.z);
    _m.colonne(p.x, q.y, p.y, r * 1.8, .8);
    r *= 1.25;
  }
  if (assis) {
    _siege(s, o, p, r, leve, flou, on);
  } else if (on) {
    _personne(s, p.x, p.y, k, choisi: true, debout: true, q: _installe(s, o));
  } else {
    _m.rond(o.couleurs[s.cat], p.x, p.y, r);
  }
  if (on || s.eclat > .4) {
    _m.alpha = 1;
    _m.anneau(
      0xFFFFFF,
      p.x,
      p.y - r * .4,
      r * 1.9 + (on && !o.calme ? sin(o.t * 4) * 2 : 0),
      2.5,
    );
  }
}

// ---------- Noms des blocs ----------
final _textes = <(String, int), TextPainter>{};
TextPainter _texte(String mot, int c) => _textes[(mot, c)] ??= TextPainter(
  text: TextSpan(
    text: mot,
    style: titre(12.5, couleur: Color(0xFF000000 | c), hauteur: 1),
  ),
  textDirection: TextDirection.ltr,
)..layout();

/// Point de l'écran où s'écrit le nom d'un bloc.
Pt repere(Projection p, Bloc b) => p.voir(b.c.$1, b.c.$2 + 30, b.c.$3);

void _noms(Vue o) {
  for (final b in o.salle.blocs) {
    final p = repere(o.projection, b);
    if (p.p < 14) continue;
    final ok = o.noms!(b),
        a = ok ? 1.0 : .35,
        t = _texte(b.court, b.libres < 12 ? 0xFF93A3 : 0xFFFFFF);
    final fond = Paint()..color = Color.fromRGBO(28, 4, 8, .86 * a);
    if (b.debout) {
      _m.toile.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(p.x, p.y),
            width: max(26, t.width + 18),
            height: 26,
          ),
          const Radius.circular(13),
        ),
        fond,
      );
    } else {
      _m.toile.drawCircle(Offset(p.x, p.y), 13, fond);
    }
    final ou = Offset(p.x - t.width / 2, p.y - t.height / 2);
    if (ok) {
      t.paint(_m.toile, ou);
    } else {
      _m.toile.saveLayer(
        Rect.fromCenter(
          center: Offset(p.x, p.y),
          width: t.width + 4,
          height: 20,
        ),
        Paint()..color = const Color(0x59000000),
      );
      t.paint(_m.toile, ou);
      _m.toile.restore();
    }
  }
}

void dessinerSalle(Canvas toile, Size taille, Vue o) {
  final p = o.projection, s = o.salle;
  _m.commencer(toile);
  _scene(p.voir, o);
  // Assis, les portes sont derrière le public ; d'en haut, elles restent lisibles.
  if (o.depuis != null) _portes(o, taille);
  s.ranger(p.cam);
  // Les places plus proches passent devant la scène ou les écrans suspendus.
  var milieu = s.arene != null;
  final seuil =
      (s.arene?.bout ?? false ? boutZ : 0) * (p.cam.t.$3 - p.cam.e.$3);
  for (final q in s.places) {
    if (milieu && q.d < seuil) {
      _m.alpha = 1;
      _milieu(p.voir, o);
      milieu = false;
    }
    if (q != o.depuis) _place(q, o, taille);
  }
  _m.alpha = 1;
  if (milieu) _milieu(p.voir, o);
  _m.vider();
  if (o.noms != null) {
    _portes(o, taille);
    _noms(o);
  }
}
