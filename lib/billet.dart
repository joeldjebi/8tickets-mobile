import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'assurance.dart';
import 'avis.dart';
import 'briques.dart';
import 'cle.dart';
import 'commande.dart';
import 'ecran.dart';
import 'envoi.dart';
import 'evenement.dart';
import 'portefeuille.dart';
import 'revente.dart';
import 'service.dart';
import 'talon.dart';
import 'theme.dart';
import 'langue.dart';
import 'vendre.dart';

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
  late Commande _c = widget.commande;

  /// QR codes fixes des billets standard.
  late List<Qr> _qrs = _fixes();
  List<Qr> _fixes() => [for (final s in _c.sieges) Qr.lire(s.qr ?? '')];
  late final Timer _releve;
  bool _tamponne = false, _feu = false, _demande = false;
  int _n = 0;

  // Billets renforcés.
  Cle? _cle;
  bool _sansCle = false, _occupe = false;
  String _erreur = '';
  Timer? _seconde, _messages;
  bool get _ici => _cle != null && _c.porteur == _cle!.nom;
  bool get _visible =>
      _c.apparition == null || !Horloge.maintenant.isBefore(_c.apparition!);

  @override
  void initState() {
    super.initState();
    unawaited(_eclairer());
    if (_c.renforce) unawaited(_renforcer());
    unawaited(_relire());
    // Le billet vient de sortir : c'est le moment où un message a du sens.
    if (widget.imprime) {
      _messages = Timer(const Duration(seconds: 4), () {
        unawaited(widget.portefeuille.demanderMessages());
      });
    }
    _releve = Timer.periodic(const Duration(seconds: 6), (_) => _relire());
  }

  /// Prépare ce téléphone à porter les billets. La première fois, il les prend seul ;
  /// s'ils sont déjà ailleurs, l'acheteur doit le demander.
  Future<void> _renforcer() async {
    unawaited(proteger(true));
    _seconde ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _c.renforce) setState(() {});
    });
    final cle = await Cle.laCle();
    if (!mounted) return;
    setState(() {
      _cle = cle;
      _sansCle = cle == null;
    });
    if (cle != null && _c.porteur == null) await _installer(cle);
  }

  Future<void> _installer(Cle cle) =>
      _faire(() => widget.portefeuille.installer(widget.evenement, _c, cle));

  /// Un geste qui passe par le site. Rend vrai s'il a réussi.
  Future<bool> _faire(Future<Commande?> Function() quoi) async {
    if (_occupe) return false;
    setState(() {
      _occupe = true;
      _erreur = '';
    });
    var erreur = '';
    try {
      final c = await quoi();
      if (c != null && mounted) _changer(c);
    } on Refus catch (r) {
      erreur = r.message;
    } catch (_) {
      erreur = tr('Pas de connexion. Réessayez dans un instant.');
    }
    if (!mounted) return false;
    setState(() {
      _occupe = false;
      _erreur = erreur;
    });
    return erreur.isEmpty;
  }

  void _changer(Commande c) {
    final avant = _c.renforce;
    setState(() {
      _c = c;
      _qrs = _fixes();
    });
    if (c.renforce && !avant) unawaited(_renforcer());
    if (!c.renforce && avant) unawaited(proteger(false));
  }

  Future<void> _deplacer() async {
    final cle = _cle!;
    (String, String)? envoi;
    final parti = await _faire(() async {
      envoi = await widget.portefeuille.demanderCode(_c);
      return null;
    });
    if (!parti || !mounted) return;
    await demander(
      context,
      titre: tr('Entrez le code'),
      phrase: tr(
        'Nous l’avons envoyé à {0}. Regardez aussi dans les indésirables.',
        [envoi!.$2],
      ),
      nom: tr('Code à 6 chiffres'),
      chiffres: true,
      bouton: tr('Mettre sur ce téléphone'),
      suite: (v) async {
        final c = await widget.portefeuille.installer(
          widget.evenement,
          _c,
          cle,
          demande: envoi!.$1,
          code: v,
        );
        if (c != null && mounted) _changer(c);
      },
    );
  }

  Future<void> _envoyer(Siege s) async {
    final (bloc, place) = s.ou;
    if (!await widget.portefeuille.verrou.confirmer() || !mounted) return;
    await demander(
      context,
      titre: tr('Envoyer à un ami'),
      phrase: tr(
        '{0}, {1} quittera ce téléphone et n’ouvrira l’entrée que sur celui de votre ami.',
        [bloc, place],
      ),
      nom: tr('E-mail de votre ami'),
      bouton: tr('Envoyer le billet'),
      suite: (v) async {
        final c = await widget.portefeuille.envoyer(
          widget.evenement,
          _c,
          _cle!,
          s,
          v.toLowerCase(),
        );
        if (c != null && mounted) _changer(c);
      },
    );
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
        _c.annulee ||
        (_c.toutEntre && !_c.suivie) ||
        (etat != null && etat != AppLifecycleState.resumed)) {
      return;
    }
    _demande = true;
    try {
      final c = await widget.portefeuille.relire(widget.evenement, _c);
      if (c == null || !mounted) return;
      final entres = c.sieges.where((s) => s.entree != null).length;
      if (entres > _c.sieges.where((s) => s.entree != null).length) {
        HapticFeedback.heavyImpact();
      }
      _changer(c);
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
    _messages?.cancel();
    _seconde?.cancel();
    if (_c.renforce) unawaited(proteger(false));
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
        fond = imprime ? C.fond : C.poudre,
        n = _c.sieges.length;
    return AnnotatedRegion(
      value: C.barres,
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
                                color: C.bandeau,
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
                              tr('Mes billets'),
                              onTap: () => _fermer(1),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 5,
                            child: Bouton(
                              tr('Agenda'),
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
          label: tr('Fermer le billet'),
          creux: .9,
          onTap: _fermer,
          child: Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.carte, shape: BoxShape.circle),
            child: Dessin(Icone.croix, couleur: C.vin, trait: 2.4),
          ),
        ),
        Expanded(
          child: Text(
            _c.sieges.length > 1 ? tr('Mes billets') : tr('Mon billet'),
            textAlign: TextAlign.center,
            style: titre(17),
          ),
        ),
        Appui(
          label: tr('Itinéraire vers la salle'),
          creux: .9,
          onTap: () => unawaited(itineraire(widget.evenement)),
          child: Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.carte, shape: BoxShape.circle),
            child: const Dessin(Icone.repere, trait: 2.2),
          ),
        ),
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
        color: C.carte,
        borderRadius: BorderRadius.vertical(
          top: widget.imprime ? Radius.zero : const Radius.circular(26),
          bottom: const Radius.circular(26),
        ),
        border: Border.all(color: C.voile(0x1C)),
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
                  tr('BILLET {0}/{1}', [i + 1, _c.sieges.length]),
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
                        tr('{0} à {1}', [dateLongue(e.jour), heure(e.debut)]),
                        style: texte(13, couleur: C.doux),
                      ),
                      if (_c.provenance case final mot?)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            mot,
                            style: texte(13, gras: true, couleur: C.accent),
                          ),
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
              width: _c.renforce ? 244 : 208,
              height: _c.renforce ? 244 : 208,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _c.annulee
                        ? _etat(
                            tr('Événement annulé'),
                            [
                              _c.annulation!,
                              if (_c.rendu)
                                tr('Nous vous avons remboursé {0}.', [
                                  francs(_c.aRendre),
                                ])
                              else if (_c.aRembourser)
                                tr(
                                  'Nous vous remboursons {0}. Suivez-le dans « Mes billets ».',
                                  [francs(_c.aRendre)],
                                ),
                            ].join(' '),
                          )
                        : _c.renforce || s.envoye != null
                        ? _renforce(i, s)
                        : _dessin(i, _qrs[i]),
                  ),
                  if (s.entree case final h? when s.envoye == null)
                    _bienvenue(h),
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
                _ligne((tr('Place'), place), (bloc, s.categorie)),
                if (s.porte case final p?) ...[
                  const SizedBox(height: 10),
                  _ligne((tr('Votre porte'), trSite(p))),
                ],
                const SizedBox(height: 10),
                _ligne(
                  (tr('Salle'), e.lieu),
                  reste > 0
                      ? (
                          tr('Dans'),
                          reste > 1 ? tr('{0} jours', [reste]) : tr('1 jour'),
                        )
                      : (
                          tr('Date'),
                          reste == 0 ? tr('Aujourd’hui') : tr('Passé'),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dessin(int i, Qr qr) => Semantics(
    label: tr('QR code du billet {0} sur {1}', [i + 1, _c.sieges.length]),
    image: true,
    // Toujours noir sur blanc, même en mode sombre : les lecteurs l'exigent.
    child: Container(
      padding: EdgeInsets.all(C.sombre ? 8 : 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(C.sombre ? 14 : 0),
      ),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _DessinQr(
            qr,
            _temps,
            balaye: widget.imprime && !_c.renforce,
          ),
        ),
      ),
    ),
  );

  /// À la place du QR code fixe : le QR tournant, ou ce qu'il manque pour le voir.
  Widget _renforce(int i, Siege s) {
    if (s.assurance case final a? when a.etat == EtatAssurance.acceptee) {
      return _etat(
        tr('Demande acceptée'),
        a.rendu
            ? tr('Nous vous avons remboursé {0} sur le numéro qui a payé.', [
                francs(a.montant),
              ])
            : tr(
                'Vous récupérez {0} sur le numéro qui a payé. Un e-mail vous préviendra quand l’argent est parti.',
                [francs(a.montant)],
              ),
        icone: Icone.coche,
      );
    }
    if (s.revente case final r? when r.etat == EtatRevente.vendue) {
      return _etat(
        tr('Billet revendu'),
        r.rendu
            ? tr('Nous vous avons remboursé {0}.', [francs(r.rend)])
            : tr(
                'Nous vous remboursons {0}. Un e-mail vous préviendra quand l’argent est parti.',
                [francs(r.rend)],
              ),
        icone: Icone.coche,
      );
    }
    if (s.envoye case final v?) {
      return _etat(
        tr('Billet envoyé'),
        v.a.isEmpty
            ? tr('Il est à une autre personne.')
            : tr('Il est maintenant à {0}.', [v.a]),
        bouton: v.reprenable && _ici ? tr('Le reprendre') : null,
        onTap: () => _faire(
          () => widget.portefeuille.reprendreEnvoi(
            widget.evenement,
            _c,
            _cle!,
            s,
          ),
        ),
      );
    }
    if (s.entree != null) return const SizedBox();
    if (_sansCle) {
      return _etat(
        tr('Téléphone non compatible'),
        tr('Présentez-vous au guichet avec le numéro et l’e-mail de l’achat.'),
      );
    }
    if (!_ici) {
      final ailleurs = _c.porteur != null;
      if (_cle == null || (!ailleurs && _occupe)) {
        return _etat(tr('Un instant'), tr('Nous préparons votre billet.'));
      }
      return _etat(
        ailleurs
            ? tr('Billet lié à un autre appareil')
            : tr('Pas encore sur ce téléphone'),
        ailleurs
            ? tr(
                'C’est normal si vous avez réinstallé l’app ou ouvert le billet dans votre navigateur. Demandez un code par e-mail.',
              )
            : tr('Il faut du réseau une fois, pour le préparer.'),
        bouton: tr('Utiliser ce téléphone'),
        onTap: () => ailleurs ? _deplacer() : _installer(_cle!),
      );
    }
    if (!_visible) {
      final d = _c.apparition!;
      return _etat(
        tr('Le QR code arrive'),
        tr('Il apparaîtra ici le {0} à {1}, même sans réseau.', [
          dateLongue(d),
          heure(d),
        ]),
        icone: Icone.cadenas,
      );
    }
    return ValueListenableBuilder(
      valueListenable: filme,
      builder: (_, vu, _) => vu
          ? _etat(
              tr('Écran filmé'),
              tr(
                'Arrêtez l’enregistrement ou le partage d’écran pour voir le QR code.',
              ),
            )
          : _QrTournant(
              cle: _cle!,
              reference: s.ref!,
              calme: calme(context),
              dessin: (qr) => _dessin(i, qr),
            ),
    );
  }

  Widget _etat(
    String mot,
    String phrase, {
    Icone? icone,
    String? bouton,
    VoidCallback? onTap,
  }) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: C.poudre,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          // Un long motif prend plus de largeur, pour rester lisible.
          width: phrase.length > 160 ? 300 : 212,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icone != null) ...[
                Dessin(icone, taille: 38, couleur: C.accent),
                const SizedBox(height: 10),
              ],
              Text(mot, textAlign: TextAlign.center, style: titre(20)),
              const SizedBox(height: 8),
              Text(
                phrase,
                textAlign: TextAlign.center,
                style: texte(13.5, couleur: C.doux),
              ),
              if (bouton != null) ...[
                const SizedBox(height: 14),
                Bouton(bouton, onTap: _occupe ? null : onTap),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  static DateTime get _aujourdhui {
    final d = DateTime.now().toUtc();
    return DateTime.utc(d.year, d.month, d.day);
  }

  Widget _ligne((String, String) a, [(String, String)? b]) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 14,
    children: [
      for (final (nom, valeur) in [a, ?b])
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
        widget.commande.total == 0 ? tr('OFFERT') : tr('PAYÉ'),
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
              color: i == _n ? C.rouge : C.voile(0x26),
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
          color: C.carte.withValues(alpha: (.94 * k).clamp(0, .94)),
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
              Text(tr('Bienvenue !'), style: titre(26)),
              const SizedBox(height: 4),
              Text(
                tr('Entré à {0}', [heure(h)]),
                style: texte(15, couleur: C.doux, gras: true),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _pastilles() {
    final s = _c.sieges[min(_n, _c.sieges.length - 1)];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_erreur.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _erreur,
                textAlign: TextAlign.center,
                style: texte(13.5, gras: true, couleur: C.accent),
              ),
            ),
          ),
        if (!_c.annulee && s.entree == null && s.envoye == null) _gestes(s),
        if (avisPossible(widget.evenement, _c))
          DonnerAvis(widget.portefeuille.avis, widget.evenement, _c)
        else if (!_c.annulee && s.envoye == null)
          _reperes(),
      ],
    );
  }

  /// Se faire rembourser, donner ou revendre ce billet, tant qu'il est à lui.
  Widget _gestes(Siege s) {
    final mien = !_c.renforce || _ici, r = s.revente;
    Future<void> suivre(Future<Commande?> quoi) async {
      final c = await quoi;
      if (c != null && mounted) _changer(c);
    }

    Widget lien(String mot, VoidCallback onTap) => Appui(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
        child: Text(mot, style: texte(15, gras: true, couleur: C.accent)),
      ),
    );
    final e = widget.evenement, p = widget.portefeuille;
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        if (s.enDemande)
          lien(
            tr('Demande envoyée : suivre'),
            () => unawaited(suivre(suivreDemande(context, p, e, _c, s))),
          )
        else if (r != null && r.active)
          lien(
            tr('{0} : vous récupérez {1}', [r.mot, francs(r.rend)]),
            () => unawaited(suivre(suivreRevente(context, p, e, _c, s))),
          )
        else ...[
          if (mien && (s.assurance?.demandable ?? false))
            lien(
              tr('Demander le remboursement'),
              () => unawaited(
                suivre(demanderRemboursement(context, p, e, _c, s)),
              ),
            ),
          if (_c.renforce && _ici)
            lien(
              r == null
                  ? tr('Envoyer ce billet à un ami')
                  : tr('Envoyer à un ami'),
              () => _envoyer(s),
            ),
          if (r != null && mien)
            lien(
              tr('Revendre'),
              () => unawaited(suivre(revendre(context, p, e, _c, s))),
            ),
        ],
      ],
    );
  }

  Widget _reperes() => Padding(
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
              tr('Luminosité au maximum'),
              fond: Color.lerp(widget.imprime ? C.poudre : C.carte, C.eclat, k),
              lueur: k,
            ),
          ),
        if (!_c.renforce || _ici)
          _pastille(Icone.horsLigne, tr('Marche sans connexion')),
      ],
    ),
  );

  Widget _pastille(Icone i, String mot, {Color? fond, double lueur = 0}) =>
      Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: fond ?? (widget.imprime ? C.poudre : C.carte),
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

/// Signé à nouveau par ce téléphone toutes les quinze secondes. Le trait qui se vide
/// montre à l'agent que l'écran est vivant.
class _QrTournant extends StatefulWidget {
  const _QrTournant({
    required this.cle,
    required this.reference,
    required this.dessin,
    required this.calme,
  });
  final Cle cle;
  final String reference;
  final bool calme;
  final Widget Function(Qr) dessin;

  @override
  State<_QrTournant> createState() => _QrTournantState();
}

class _QrTournantState extends State<_QrTournant> {
  Qr? _qr;
  int? _tranche;

  @override
  void initState() {
    super.initState();
    unawaited(_suivre());
  }

  /// La page se redessine chaque seconde : c'est elle qui donne le rythme.
  @override
  void didUpdateWidget(_QrTournant avant) {
    super.didUpdateWidget(avant);
    unawaited(_suivre());
  }

  Future<void> _suivre() async {
    final t = Cle.trancheDe(Horloge.maintenant);
    if (t == _tranche) return;
    _tranche = t;
    try {
      final qr = await widget.cle.qr(widget.reference, t);
      if (mounted && t == _tranche) setState(() => _qr = qr);
    } on PlatformException {
      _tranche = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final qr = _qr;
    if (qr == null) return const SizedBox();
    final s = Horloge.maintenant.millisecondsSinceEpoch / 1000 % Cle.pas;
    return Column(
      children: [
        Expanded(child: AspectRatio(aspectRatio: 1, child: widget.dessin(qr))),
        const SizedBox(height: 4),
        SizedBox(
          width: 200,
          height: 5,
          child: Align(
            alignment: Alignment.centerLeft,
            child: AnimatedFractionallySizedBox(
              duration: Duration(seconds: widget.calme || s < 1 ? 0 : 1),
              widthFactor: (1 - s / Cle.pas).clamp(0, 1),
              heightFactor: 1,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: C.rouge,
                  borderRadius: BorderRadius.all(Radius.circular(5)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Pointillé et encoches, entre le titre et le QR code.
class _Dechirure extends CustomPainter {
  const _Dechirure(this.fond);
  final Color fond;

  @override
  void paint(Canvas canvas, Size s) {
    final y = s.height / 2, trait = Paint()..color = C.voile(0x2E);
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
            ..color = C.voile(0x1C)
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
        encre = Paint()..color = C.encre;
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
  static const _couleurs = [
    C.rouge,
    C.rose,
    C.encre,
    Color(0xFFF2994A),
    C.rouge,
  ];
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
