import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'salle.dart';
import 'salle_dessin.dart';
import 'theme.dart';

/// Où l'on regarde : toute la salle, un bloc, ou depuis une place.
class Regard extends ChangeNotifier {
  Regard(this.salle);
  final Salle salle;
  Bloc? bloc;
  Place? depuis;
  List<Place> choisies = const [];

  /// Catégorie mise en avant ; -1 : toutes.
  int categorie = -1;
  double _tour = 0, _zoom = 1, _reel = 0, _t = 0, _pas = 0;
  Camera? _cam;
  Projection? _p;

  void rafraichir() => notifyListeners();

  void approcher(Bloc? b) {
    bloc = b;
    depuis = null;
    _tour = 0;
    _zoom = 1;
    notifyListeners();
  }

  void asseoir(Place? s) {
    depuis = s;
    _tour = 0;
    notifyListeners();
  }

  void tourner(double dx) {
    final t = _tour + dx * .006;
    _tour = salle.tourComplet && bloc == null && depuis == null
        ? t
        : t.clamp(-1.1, 1.1);
    notifyListeners();
  }

  void zoomer(double k) {
    _zoom = (_zoom * k).clamp(.8, 2.2);
    notifyListeners();
  }

  void _avancer(double secondes) {
    _t += secondes;
    _pas += secondes;
    notifyListeners();
  }

  (Bloc?, Size, double)? _cadre;

  /// Un bloc approché remplit la largeur, pour que ses sièges restent assez
  /// grands pour le doigt ; une grande salle tient en entier dans le cadre.
  double _cadrage(Bloc? b, Size s) {
    final vu = _cadre;
    if (vu != null && vu.$1 == b && vu.$2 == s) return vu.$3;
    final p = Projection(
      b != null
          ? Camera.bloc(b, s.width, s.height)
          : Camera.vue(s.width, s.height, salle, 0, 1),
      0,
      0,
    );
    var x = 1.0, y = 1.0;
    for (final (qx, qy, qz) in [
      for (final q in b?.places ?? salle.places) (q.x, q.y, q.z),
      if (b == null)
        for (final q in salle.portes) (q.x, q.y, q.z),
    ]) {
      final v = p.voir(qx, qy, qz);
      if (v.p < 14) continue;
      x = max(x, v.x.abs() + 6 * v.k);
      y = max(y, v.y.abs() + 6 * v.k);
    }
    final k = min(
      s.width * .48 / x,
      s.height * (b == null ? .43 : .5) / y,
    ).clamp(b == null ? .6 : 1.1, b == null ? 1.1 : 2.6);
    _cadre = (b, s, k);
    return k;
  }

  /// Rapproche la caméra de l'endroit voulu, au même rythme sur tous les écrans.
  Projection _viser(Size s, bool calme) {
    final l = s.width, h = s.height, b = bloc, q = depuis;
    var but = q != null
        ? Camera.place(q, l, h)
        : b != null
        ? Camera.bloc(b, l, h)
        : Camera.vue(l, h, salle, _tour, _zoom);
    if ((q != null || b != null) && _tour != 0) {
      but = but.pivote(_tour * .35, autour: q == null ? b : null);
    }
    if (q == null) {
      but = but.ouvre(_cadrage(b, s) * (b != null ? _zoom : 1));
    }
    final vrai = q != null ? 1.0 : 0.0,
        k = calme ? 1.0 : 1 - pow(1 - .075, min(_pas, .1) * 60).toDouble();
    _pas = 0;
    _cam = (_cam ?? (calme ? but : Camera.face(l, h, salle))).vers(but, k);
    _reel += (vrai - _reel) * k;
    if ((vrai - _reel).abs() < .004) _reel = vrai;
    for (final s in salle.places) {
      if (s.eclat != 0) {
        s.eclat = calme || s.eclat < .02 ? 0 : s.eclat * (1 - k);
      }
    }
    return _p = Projection(
      _cam!,
      l / 2,
      h * (b != null && q == null ? .5 : .54),
    );
  }

  /// Point de l'écran où se trouve une place.
  Offset? ou(Place s) {
    final p = _p?.voir(s.x, s.y, s.z);
    return p == null ? null : Offset(p.x, p.y);
  }

  /// Ce que le doigt touche : une [Place] du bloc approché, ou un [Bloc].
  Object? toucher(Offset o) {
    final p = _p, b = bloc;
    if (p == null || depuis != null) return null;
    double loin(Pt q) =>
        q.p < 14 ? double.infinity : (Offset(q.x, q.y) - o).distance;
    if (b == null) {
      Bloc? choix;
      var m = 24.0;
      for (final c in salle.blocs) {
        final q = repere(p, c),
            large = c.debout ? c.court.length * 3.5 : 0,
            d = loin(Pt(q.x + (o.dx - q.x).clamp(-large, large), q.y, 1, q.p));
        if (d < m) {
          m = d;
          choix = c;
        }
      }
      if (choix != null) return choix;
    }
    Place? choix;
    var m = b == null ? 30.0 : 26.0;
    for (final s in b?.places ?? salle.places) {
      final d = loin(p.voir(s.x, s.y, s.z));
      if (d < m) {
        m = d;
        choix = s;
      }
    }
    if (choix != null) return b == null ? choix.bloc : choix;
    if (b == null) return null;
    // À côté du bloc approché : on passe au bloc touché.
    for (final s in salle.places) {
      if (s.bloc != b && loin(p.voir(s.x, s.y, s.z)) < 20) return s.bloc;
    }
    return null;
  }
}

class VueSalle extends StatefulWidget {
  const VueSalle({
    super.key,
    required this.regard,
    required this.couleurs,
    required this.lueur,
    required this.affiche,
    required this.onTouche,
  });
  final Regard regard;
  final List<int> couleurs;
  final Color lueur;
  final ImageProvider affiche;
  final void Function(Object) onTouche;

  @override
  State<VueSalle> createState() => _VueSalleState();
}

class _VueSalleState extends State<VueSalle>
    with SingleTickerProviderStateMixin {
  late final Ticker _horloge = createTicker((t) {
    widget.regard._avancer((t - _avant).inMicroseconds / 1e6);
    _avant = t;
  });
  Duration _avant = Duration.zero;
  ui.Image? _image;
  late final ImageStream _flux;
  late final ImageStreamListener _ecoute;
  double _echelle = 1;

  @override
  void initState() {
    super.initState();
    _flux = ResizeImage(
      widget.affiche,
      width: 900,
      allowUpscaling: false,
    ).resolve(ImageConfiguration.empty);
    // Sans affiche, l'écran de la scène reste éteint.
    _ecoute = ImageStreamListener((i, _) {
      _image?.dispose();
      setState(() => _image = i.image.clone());
      i.dispose();
    }, onError: (_, _) {});
    _flux.addListener(_ecoute);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Moins de mouvements : l'image ne change que lorsqu'on agit.
    if (calme(context)) {
      _horloge.stop();
    } else if (!_horloge.isActive) {
      _avant = Duration.zero;
      _horloge.start();
    }
  }

  @override
  void dispose() {
    _horloge.dispose();
    _flux.removeListener(_ecoute);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapUp: (d) {
      final t = widget.regard.toucher(d.localPosition);
      if (t != null) widget.onTouche(t);
    },
    onScaleStart: (_) => _echelle = 1,
    onScaleUpdate: (d) {
      if (d.pointerCount > 1) {
        widget.regard.zoomer(d.scale / _echelle);
        _echelle = d.scale;
      } else {
        widget.regard.tourner(d.focalPointDelta.dx);
      }
    },
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _Peintre(
          widget.regard,
          widget.couleurs,
          widget.lueur.toARGB32() & 0xFFFFFF,
          _image,
          calme(context),
        ),
        isComplex: true,
        willChange: true,
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _Peintre extends CustomPainter {
  _Peintre(this.r, this.couleurs, this.lueur, this.affiche, this.calme)
    : super(repaint: r);
  final Regard r;
  final List<int> couleurs;
  final int lueur;
  final ui.Image? affiche;
  final bool calme;

  @override
  void paint(Canvas toile, Size s) {
    if (s.isEmpty) return;
    final p = r._viser(s, calme), b = r.bloc, c = r.categorie;
    toile.clipRect(Offset.zero & s);
    dessinerSalle(
      toile,
      s,
      Vue(
        salle: r.salle,
        couleurs: couleurs,
        lueur: lueur,
        projection: p,
        t: calme ? 1 : r._t,
        calme: calme,
        reel: r._reel,
        affiche: affiche,
        depuis: r.depuis,
        choisies: r.choisies,
        // Depuis une place, on voit la salle telle qu'elle est.
        flou: r.depuis != null || (b == null && c < 0)
            ? null
            : (q) =>
                  (c >= 0 && q.cat != c) ||
                  (b != null && !identical(q.bloc, b)),
        noms: b != null || r.depuis != null
            ? null
            : (z) => c < 0 || z.places.any((q) => q.cat == c && !q.prise),
      ),
    );
  }

  @override
  bool shouldRepaint(_Peintre a) =>
      a.affiche != affiche || a.calme != calme || a.lueur != lueur;
}
