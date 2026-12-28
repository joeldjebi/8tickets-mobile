import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'briques.dart';
import 'commande.dart';
import 'ecran.dart';
import 'evenement.dart';
import 'portefeuille.dart';
import 'talon.dart';
import 'theme.dart';

/// Déroulé de l'impression, en secondes.
const _duree = 7.4, _sortie = 1.95, _tampon = 2.1;

/// Les billets d'une commande, un par écran. `imprime` : ils viennent d'être payés
/// et sortent de la fente ; sinon, on les rouvre depuis « Mes billets ».
class PageBillet extends StatefulWidget {
  const PageBillet({
    super.key,
    required this.evenement,
    required this.commande,
    required this.portefeuille,
    this.imprime = false,
  });
  final Evenement evenement;
  final Commande commande;
  final Portefeuille portefeuille;
  final bool imprime;

  @override
  State<PageBillet> createState() => _PageBilletState();
}

class _PageBilletState extends State<PageBillet>
    with SingleTickerProviderStateMixin {
  late final _temps = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_duree * 1000).round()),
  );
  late final _qrs = [
    for (final s in widget.commande.sieges) Qr.lire(s.qr ?? ''),
  ];
  late Commande _c = widget.commande;
  late final Timer _releve;
  bool _tamponne = false, _feu = false, _demande = false;
  int _n = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_eclairer());
    unawaited(_relire());
    _releve = Timer.periodic(const Duration(seconds: 6), (_) => _relire());
  }

  /// Écran au maximum tant qu'il reste un billet à montrer.
  Future<void> _eclairer() async {
    final feu = !_c.toutEntre && await pleinFeu(true);
    if (mounted) setState(() => _feu = feu);
  }

  /// L'écran change dès que l'agent a scanné le billet.
  Future<void> _relire() async {
    final etat = WidgetsBinding.instance.lifecycleState;
    if (_demande ||
        _c.toutEntre ||
        (etat != null && etat != AppLifecycleState.resumed)) {
      return;
    }
    _demande = true;
    try {
      final c = await widget.portefeuille.relireEntrees(widget.evenement, _c);
      if (c == null || !mounted) return;
      HapticFeedback.heavyImpact();
      setState(() => _c = c);
      if (c.toutEntre) {
        unawaited(pleinFeu(false));
        setState(() => _feu = false);
      }
    } catch (_) {
      // Sans réseau, le billet s'affiche quand même.
    } finally {
      _demande = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_temps.isDismissed) return;
    if (!widget.imprime || calme(context)) {
      _temps.value = 1;
    } else {
      _temps.addListener(() {
        if (!_tamponne && _temps.value * _duree > _tampon + .2) {
          _tamponne = true;
          HapticFeedback.heavyImpact();
        }
      });
      _temps.forward();
    }
  }

  @override
  void dispose() {
    _releve.cancel();
    unawaited(pleinFeu(false));
    _temps.dispose();
    super.dispose();
  }

  void _fermer([int? onglet]) {
    if (onglet != null) widget.portefeuille.onglet.value = onglet;
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final imprime = widget.imprime,
        fond = imprime ? Colors.white : C.poudre,
        n = _qrs.length;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: fond,
        body: Stack(
          children: [
            SafeArea(
              minimum: const EdgeInsets.only(bottom: 14),
              child: Column(
                children: [
                  if (imprime)
                    Etapes(2, icone: Icone.croix, onRetour: _fermer)
                  else
                    _entete(),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          top: imprime ? 7 : 0,
                          child: ClipRect(
                            child: PageView.builder(
                              itemCount: n,
                              onPageChanged: (i) => setState(() => _n = i),
                              itemBuilder: (_, i) => _page(i, fond),
                            ),
                          ),
                        ),
                        if (imprime)
                          Positioned(
                            top: 0,
                            left: 24,
                            right: 24,
                            child: Container(
                              height: 14,
                              decoration: BoxDecoration(
                                color: C.vin,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x402A060C),
                                    blurRadius: 20,
                                    offset: Offset(0, 10),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (n > 1) ...[const SizedBox(height: 10), _points(n)],
                  const SizedBox(height: 10),
                  _pastilles(),
                  if (imprime)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 6,
                            child: Bouton(
                              'Mes billets',
                              onTap: () => _fermer(1),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 5,
                            child: Bouton(
                              'Agenda',
                              clair: true,
                              onTap: () => _fermer(0),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (imprime && !calme(context))
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _Confettis(_temps)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _entete() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
    child: Row(
      children: [
        Appui(
          label: 'Fermer le billet',
          creux: .9,
          onTap: _fermer,
          child: Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: const Dessin(Icone.croix, couleur: C.vin, trait: 2.4),
          ),
        ),
        Expanded(
          child: Text(
            _qrs.length > 1 ? 'Mes billets' : 'Mon billet',
            textAlign: TextAlign.center,
            style: titre(17),
          ),
        ),
        const SizedBox(width: 46),
      ],
    ),
  );

  Widget _page(int i, Color fond) => LayoutBuilder(
    builder: (_, c) => ClipRect(
      child: AnimatedBuilder(
        animation: _temps,
        builder: (_, billet) {
          final k = const Cubic(.3, .8, .3, 1).transform(
            ((_temps.value * _duree - .15) / (_sortie - .15)).clamp(0, 1),
          );
          return FractionalTranslation(
            translation: Offset(0, -1.02 * (1 - k)),
            child: billet,
          );
        },
        // Sur un petit écran, le billet rétrécit : le QR code reste toujours entier.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: widget.imprime ? Alignment.topCenter : Alignment.center,
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, widget.imprime ? 0 : 12, 24, 20),
            child: SizedBox(
              width: min(c.maxWidth - 48, 420),
              child: _billet(i, fond),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _billet(int i, Color fond) {
    final e = widget.evenement,
        s = _c.sieges[i],
        reste = e.jour.difference(_aujourdhui).inDays;
    final (bloc, place) = s.ou;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(
          top: widget.imprime ? Radius.zero : const Radius.circular(26),
          bottom: const Radius.circular(26),
        ),
        border: Border.all(color: const Color(0x1C2A060C)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F2A060C),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: C.rouge,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/marque/m.png',
                    width: 28,
                    height: 28,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '8TICKETS',
                    maxLines: 1,
                    style: titre(14, couleur: Colors.white),
                  ),
                ),
                Text(
                  'BILLET ${i + 1}/${_qrs.length}',
                  style: texte(
                    12,
                    couleur: Colors.white,
                    gras: true,
                    espace: 1,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              children: [
                Vignette(e),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.nom,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: titre(20),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${dateLongue(e.jour)} à ${heure(e.debut)}',
                        style: texte(13, couleur: C.doux),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          CustomPaint(
            painter: _Dechirure(fond),
            child: const SizedBox(height: 28),
          ),
          Center(
            child: SizedBox(
              width: 208,
              height: 208,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Semantics(
                      label: 'QR code du billet ${i + 1} sur ${_qrs.length}',
                      image: true,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _DessinQr(
                            _qrs[i],
                            _temps,
                            balaye: widget.imprime,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (s.entree case final h?) _bienvenue(h),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 30,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Text(
                  s.numero,
                  style: texte(13, couleur: C.doux, gras: true, espace: 2),
                ),
                if (widget.imprime)
                  Positioned(right: 8, top: 2, child: _tamponPaye()),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              children: [
                _ligne(('Place', place), (bloc, s.categorie)),
                const SizedBox(height: 10),
                _ligne(
                  ('Salle', e.lieu),
                  reste > 0
                      ? ('Dans', reste > 1 ? '$reste jours' : '1 jour')
                      : ('Date', reste == 0 ? 'Aujourd’hui' : 'Passé'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static DateTime get _aujourdhui {
    final d = DateTime.now().toUtc();
    return DateTime.utc(d.year, d.month, d.day);
  }

  Widget _ligne((String, String) a, (String, String) b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 14,
    children: [
      for (final (nom, valeur) in [a, b])
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nom.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: texte(11, couleur: C.doux, espace: .55),
              ),
              Text(
                valeur,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: texte(15, gras: true, hauteur: 1.25),
              ),
            ],
          ),
        ),
    ],
  );

  Widget _tamponPaye() => AnimatedBuilder(
    animation: _temps,
    builder: (_, mot) {
      final k = ((_temps.value * _duree - _tampon) / .5).clamp(0.0, 1.0);
      return Opacity(
        opacity: (k * 2.5).clamp(0, .9),
        child: Transform.rotate(
          angle: -12 * pi / 180,
          child: Transform.scale(
            scale: 3 - 2 * const Cubic(.3, 1.6, .5, 1).transform(k),
            child: mot,
          ),
        ),
      );
    },
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xDDFFFFFF),
        border: Border.all(color: C.rouge, width: 3),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        widget.commande.total == 0 ? 'OFFERT' : 'PAYÉ',
        style: titre(19, couleur: C.rouge, hauteur: 1),
      ),
    ),
  );

  Widget _points(int n) => ExcludeSemantics(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 7,
      children: [
        for (var i = 0; i < n; i++)
          AnimatedContainer(
            duration: Duration(milliseconds: calme(context) ? 0 : 400),
            curve: douceur,
            width: i == _n ? 24 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == _n ? C.rouge : const Color(0x262A060C),
              borderRadius: BorderRadius.circular(5),
            ),
          ),
      ],
    ),
  );

  /// Posé sur le QR code une fois scanné : il ne sert plus.
  Widget _bienvenue(DateTime h) => Positioned.fill(
    child: Semantics(
      liveRegion: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: calme(context) ? 0 : 500),
        curve: ressort,
        builder: (_, k, mot) => ColoredBox(
          color: Colors.white.withValues(alpha: (.94 * k).clamp(0, .94)),
          child: Transform.scale(scale: k, child: mot),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: C.rouge,
                  shape: BoxShape.circle,
                ),
                child: const Dessin(
                  Icone.coche,
                  taille: 34,
                  trait: 3,
                  couleur: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Text('Bienvenue !', style: titre(26)),
              const SizedBox(height: 4),
              Text(
                'Entré à ${heure(h)}',
                style: texte(15, couleur: C.doux, gras: true),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _pastilles() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        if (_feu)
          Boucle(
            secondes: 1,
            dessine: (k, _) => _pastille(
              Icone.soleil,
              'Luminosité au maximum',
              fond: Color.lerp(
                widget.imprime ? C.poudre : Colors.white,
                const Color(0xFFFFF3B0),
                k,
              ),
              lueur: k,
            ),
          ),
        _pastille(Icone.horsLigne, 'Marche sans connexion'),
      ],
    ),
  );

  Widget _pastille(Icone i, String mot, {Color? fond, double lueur = 0}) =>
      Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: fond ?? (widget.imprime ? C.poudre : Colors.white),
          borderRadius: BorderRadius.circular(99),
          boxShadow: lueur == 0
              ? null
              : [
                  BoxShadow(
                    color: const Color(
                      0xFFFFD23F,
                    ).withValues(alpha: .53 * lueur),
                    blurRadius: 18,
                  ),
                ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Dessin(i, taille: 16, trait: 2),
            const SizedBox(width: 8),
            Flexible(child: Text(mot, style: texte(12.5, gras: true))),
          ],
        ),
      );
}

/// Pointillé et encoches, entre le titre et le QR code.
class _Dechirure extends CustomPainter {
  const _Dechirure(this.fond);
  final Color fond;

  @override
  void paint(Canvas canvas, Size s) {
    final y = s.height / 2, trait = Paint()..color = const Color(0x2E2A060C);
    for (var x = 18.0; x < s.width - 18; x += 11) {
      canvas.drawRect(Rect.fromLTWH(x, y - 1.25, 7, 2.5), trait);
    }
    for (final x in [0.0, s.width]) {
      canvas
        ..drawCircle(Offset(x, y), 13, Paint()..color = fond)
        ..drawCircle(
          Offset(x, y),
          12.5,
          Paint()
            ..color = const Color(0x1C2A060C)
            ..style = PaintingStyle.stroke,
        );
    }
  }

  @override
  bool shouldRepaint(_Dechirure avant) => avant.fond != fond;
}

/// Le QR code, point par point. Les points se touchent : il doit se lire du premier coup.
class _DessinQr extends CustomPainter {
  _DessinQr(this.qr, this.temps, {required this.balaye})
    : super(repaint: temps);
  final Qr qr;
  final Animation<double> temps;
  final bool balaye;

  @override
  void paint(Canvas canvas, Size s) {
    final t = temps.value * _duree,
        c = (s.width - 12) / qr.taille,
        encre = Paint()..color = C.vin;
    final total = qr.points.length;
    for (final (i, (x, y)) in qr.points.indexed) {
      final k = ((t - 1.2 - .7 * i / total) / .3).clamp(0.0, 1.0);
      if (k == 0) continue;
      final cote = (c + .3) * k, centre = 6 + c / 2;
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(centre + x * c, centre + y * c),
          width: cote,
          height: cote,
        ),
        encre,
      );
    }
    // Deux passages après l'impression, puis plus rien : le trait gênerait le scan.
    final p = (t - _sortie) / 2.6;
    if (!balaye || p <= 0 || p >= 2 || temps.isCompleted) return;
    final y =
        6 + (s.height - 12) * Curves.easeInOut.transform(p < 1 ? p : 2 - p);
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, y - 1.5, s.width, 3),
      const Radius.circular(3),
    );
    canvas
      ..drawRRect(
        r.inflate(3),
        Paint()
          ..color = const Color(0x88E31837)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      )
      ..drawRRect(r, Paint()..color = C.rouge);
  }

  @override
  bool shouldRepaint(_DessinQr avant) => avant.qr != qr;
}

class _Confettis extends CustomPainter {
  _Confettis(this.temps) : super(repaint: temps);
  final Animation<double> temps;
  static const _couleurs = [C.rouge, C.rose, C.vin, Color(0xFFF2994A), C.rouge];
  static final _grains = () {
    final h = Random();
    return [
      for (var i = 0; i < 70; i++)
        (
          vx: (h.nextDouble() - .5) * 13,
          vy: -h.nextDouble() * 9 - 1.5,
          r: 3.5 + h.nextDouble() * 4.5,
          c: _couleurs[i % 5],
          a: h.nextDouble() * 6,
          va: (h.nextDouble() - .5) * .4,
          carre: h.nextDouble() > .4,
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size s) {
    final n = (temps.value * _duree - _tampon) * 60;
    if (n <= 0 || n >= 120) return;
    final avance = (1 - pow(.985, n)) / .015;
    for (final g in _grains) {
      canvas
        ..save()
        ..translate(
          s.width / 2 + g.vx * avance,
          s.height * .42 + g.vy * n + .15 * n * n,
        )
        ..rotate(g.a + g.va * n);
      final p = Paint()..color = g.c.withValues(alpha: 1 - n / 120);
      g.carre
          ? canvas.drawRect(Rect.fromLTWH(-g.r / 2, -g.r / 4, g.r, g.r / 2), p)
          : canvas.drawCircle(Offset.zero, g.r / 2.4, p);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confettis avant) => false;
}
