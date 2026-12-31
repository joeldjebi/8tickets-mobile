import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'billet.dart';
import 'assurance.dart';
import 'briques.dart';
import 'commande.dart';
import 'evenement.dart';
import 'prestataire.dart';
import 'service.dart';
import 'talon.dart';
import 'theme.dart';
import 'tranches.dart';
import 'langue.dart';
import 'verrou.dart';
import 'vendre.dart';

/// Nom court et couleurs de chaque opérateur : on le reconnaît d'un coup d'œil.
const _operateurs = {
  'orange': ('orange', Color(0xFFFF7900), Colors.white),
  'mtn': ('MTN', Color(0xFFFFCB05), Color(0xFF1B1B1B)),
  'moov': ('moov', Color(0xFF0066B3), Colors.white),
  'wave': ('wave', Color(0xFF1DC3F3), Color(0xFF0B2A3A)),
};

/// Ce que montre le panneau du bas.
enum _Panneau { ferme, saisie, attente, sansReponse, tropTard }

/// Deuxième étape : le moyen de paiement, le numéro, puis la page du prestataire.
/// Rend `true` si le temps s'est écoulé.
class PagePaiement extends StatefulWidget {
  const PagePaiement(
    this.evenement, {
    super.key,
    required this.commande,
    required this.places,
    required this.service,
    this.ouvrir,
    this.recu = false,
  });
  final Evenement evenement;
  final Commande commande;
  final List<String> places;
  final Service service;

  /// On arrive ici juste après un versement réussi.
  final bool recu;

  /// Remplace la page du prestataire dans les vérifications automatiques.
  final Future<String?> Function(Uri)? ouvrir;

  @override
  State<PagePaiement> createState() => _PagePaiementState();
}

class _PagePaiementState extends State<PagePaiement>
    with SingleTickerProviderStateMixin {
  late Commande _c = widget.commande;
  late final _dechire = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final Timer _seconde;
  List<Moyen>? _moyens;
  Moyen? _moyen;
  Uri? _adresse;
  _Panneau _panneau = _Panneau.ferme;
  String _titre = '', _phrase = '', _erreur = '', _numero = '';
  String? _avis;
  bool _sansReseau = false, _paye = false, _long = false;

  /// Change à chaque nouvelle démarche : arrête les vérifications précédentes.
  int _tour = 0;

  late final _email = TextEditingController(
    text: widget.service.portefeuille.email,
  );
  final _focusEmail = FocusNode();
  final _cleEmail = GlobalKey();
  String _erreurEmail = '';

  bool get _gratuit => _c.total == 0;

  // ---------- En plusieurs fois ----------
  bool _plusieurs = false, _accord = false, _accordManque = false;
  final _somme = TextEditingController();
  final _focusSomme = FocusNode();
  final _cleSomme = GlobalKey();
  String _erreurSomme = '';

  /// Ce qui était versé avant ce paiement : plus, c'est qu'il est arrivé.
  int _avant = 0;

  /// Le prochain paiement est un versement, le premier ou un suivant.
  bool get _enTranches => _c.enPlan || (_plusieurs && _c.offre != null);
  int get _auMoins => _c.plan?.auMoins ?? _c.offre?.premier ?? 0;
  int get _auPlus => _c.plan?.reste ?? _c.total;
  int get _versee =>
      int.tryParse(_somme.text.replaceAll(RegExp(r'\D'), '')) ?? 0;
  int get _aPayer => _enTranches ? _versee : _c.total;
  bool _verse(Commande c) => c.enPlan && c.plan!.verse > _avant;

  void _proposerSomme() {
    final p = _c.plan;
    _somme.text = '${p?.tenueJusqua != null ? p!.reste : _auMoins}';
  }

  /// Relit la commande : stock, date, places retenues.
  Future<void> _relire() async {
    final tour = _tour;
    try {
      final c = await widget.service.commande(_c.jeton);
      if (mounted && tour == _tour && _panneau == _Panneau.ferme && !_paye) {
        await _changer(c);
      }
    } catch (_) {
      // Sans réseau : ce qu'on voit déjà reste vrai pour ce qui est payé.
    }
  }

  /// La commande a changé pendant le suivi, ou par un geste du client.
  Future<void> _changer(Commande c) async {
    if (c.payee) {
      _c = c;
      return _imprimer(c);
    }
    final avant = _auMoins;
    setState(() => _c = c);
    if (c.enPlan && (_auMoins != avant || _aPayer > _auPlus)) _proposerSomme();
    await widget.service.portefeuille.garder(widget.evenement, c);
  }

  /// Somme et conditions, à vérifier avant de choisir un moyen de paiement.
  bool _trancheReglee() {
    if (!_enTranches) return true;
    final n = _aPayer;
    setState(() {
      _erreurSomme = n < _auMoins || n > _auPlus
          ? tr('Entrez une somme de {0} à {1}.', [
              francs(_auMoins),
              francs(_auPlus),
            ])
          : '';
      _accordManque = !_c.enPlan && !_accord;
    });
    if (_erreurSomme.isEmpty && !_accordManque) {
      _focusSomme.unfocus();
      return true;
    }
    HapticFeedback.heavyImpact();
    unawaited(
      Scrollable.ensureVisible(
        _cleSomme.currentContext!,
        alignment: _erreurSomme.isEmpty ? .9 : .2,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
        duration: Duration(milliseconds: calme(context) ? 0 : 400),
        curve: douceur,
      ),
    );
    return false;
  }

  /// Versement arrivé : on repart sur une page neuve, avec ce qui reste.
  Future<void> _versementRecu(Commande c) async {
    if (_paye) return;
    _paye = true;
    final p = widget.service.portefeuille;
    p.enCours.remove(widget.evenement.slug);
    HapticFeedback.heavyImpact();
    await p.garder(widget.evenement, c);
    if (!mounted) return;
    unawaited(p.demanderMessages());
    unawaited(
      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder<void>(
          transitionDuration: Duration(milliseconds: calme(context) ? 0 : 350),
          pageBuilder: (_, _, _) => PagePaiement(
            widget.evenement,
            commande: c,
            places: widget.places,
            service: widget.service,
            ouvrir: widget.ouvrir,
            recu: true,
          ),
          transitionsBuilder: (_, a, _, page) =>
              FadeTransition(opacity: a, child: page),
        ),
        (r) => r.isFirst,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _numero = widget.service.portefeuille.telephone;
    if (!_gratuit) unawaited(_lireMoyens());
    _proposerSomme();
    if (_c.enPlan) unawaited(_relire());
    _seconde = Timer.periodic(const Duration(seconds: 1), (_) => _tic());
  }

  @override
  void dispose() {
    _seconde.cancel();
    _tour = -1;
    _dechire.dispose();
    _email.dispose();
    _focusEmail.dispose();
    _somme.dispose();
    _focusSomme.dispose();
    super.dispose();
  }

  void _tic() {
    final libre = _panneau == _Panneau.ferme || _panneau == _Panneau.saisie;
    if (!libre || _paye || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    // Un paiement déjà lancé peut être validé tard, dans une autre app.
    if (_adresse != null && _seconde.tick % 5 == 0) unawaited(_guetter());
    // Un paiement en plusieurs fois n'a pas de compte à rebours, mais le stock bouge.
    if (_c.enPlan || _c.arretee) {
      if (_c.enPlan && _seconde.tick % 30 == 0) unawaited(_relire());
      return;
    }
    if (_c.reste > Duration.zero) return setState(() {});
    widget.service.portefeuille.enCours.remove(widget.evenement.slug);
    _seconde.cancel();
    Navigator.of(context).pop(true);
  }

  Future<void> _guetter() async {
    final tour = _tour;
    try {
      final c = await widget.service.commande(_c.jeton);
      if (tour == _tour && mounted && (c.payee || c.aRembourser || _verse(c))) {
        _suite(tour, c);
      }
    } catch (_) {
      // On redemandera.
    }
  }

  Future<void> _lireMoyens() async {
    if (_sansReseau) setState(() => _sansReseau = false);
    try {
      final m = await widget.service.moyens();
      if (mounted) setState(() => _moyens = m);
    } catch (_) {
      if (mounted) setState(() => _sansReseau = true);
    }
  }

  /// Le site a changé le prix : la commande gardée en route doit suivre.
  void _nouveauPrix(Commande c) {
    setState(() {
      _c = c;
      _avis = null;
      // Le premier versement suit le prix, sauf s'il convient encore.
      if (_somme.text.isEmpty || _versee < _auMoins || _versee > _auPlus) {
        _proposerSomme();
      }
    });
    widget.service.portefeuille.enCours[widget.evenement.slug] = c;
    if (!_gratuit && _moyens == null) unawaited(_lireMoyens());
  }

  void _choisir(Moyen m) {
    if (!_trancheReglee() || !_emailPret()) return;
    setState(() {
      _moyen = m;
      _avis = null;
      _erreur = '';
      _panneau = _Panneau.saisie;
    });
  }

  /// L'e-mail se vérifie avant de payer : c'est là que partent les billets.
  bool _emailPret() {
    final e = _email.text.trim();
    final erreur = e.isEmpty
        ? (!_c.enPlan && (_c.emailExige || _plusieurs)
              ? tr('Entrez votre adresse e-mail.')
              : '')
        : emailValide(e)
        ? ''
        : tr('Cette adresse n’est pas complète.');
    setState(() => _erreurEmail = erreur);
    if (erreur.isEmpty) {
      _focusEmail.unfocus();
      return true;
    }
    HapticFeedback.heavyImpact();
    _focusEmail.requestFocus();
    unawaited(
      Scrollable.ensureVisible(
        _cleEmail.currentContext!,
        alignment: .2,
        duration: Duration(milliseconds: calme(context) ? 0 : 400),
        curve: douceur,
      ),
    );
    return false;
  }

  void _attendre(String titre, String phrase) => setState(() {
    _panneau = _Panneau.attente;
    _long = false;
    _titre = titre;
    _phrase = phrase;
  });

  void _touche(String t) {
    setState(() {
      _numero = t == '<'
          ? _numero.substring(0, _numero.isEmpty ? 0 : _numero.length - 1)
          : _numero.length < 10
          ? _numero + t
          : _numero;
      _erreur = _numero.length >= 2 && !RegExp(r'^0[157]').hasMatch(_numero)
          ? tr('Le numéro commence par 01, 05 ou 07.')
          : '';
    });
    widget.service.portefeuille.telephone = _numero;
  }

  /// Le numéro d'avant n'est pas toujours celui qui paie aujourd'hui.
  void _viderNumero() {
    setState(() => _numero = _erreur = '');
    widget.service.portefeuille.telephone = '';
  }

  Future<void> _payer() async {
    final tour = ++_tour, m = _moyen, s = widget.service;
    final somme = _aPayer, tranche = _enTranches;
    _avant = _c.plan?.verse ?? 0;
    HapticFeedback.heavyImpact();
    _attendre(
      _gratuit ? tr('Un instant') : tr('Ouverture du paiement'),
      _gratuit
          ? tr('Nous préparons votre billet.')
          : tr('Vous allez payer avec {0}.', [m!.nom]),
    );
    try {
      // Avant tout paiement : si l'app se ferme en route, le billet se retrouve.
      await s.portefeuille.garder(widget.evenement, _c);
      final moyen = m?.code ?? 'orange',
          numero = _gratuit || m!.carte ? null : _numero,
          email = _email.text.trim().isEmpty || _c.enPlan
              ? null
              : _email.text.trim();
      await s.portefeuille.retenir(
        // Pendant le suivi d'un plan, l'e-mail n'est pas demandé.
        email: _c.enPlan ? null : email ?? '',
        numero: numero,
      );
      final url = await (tranche
          ? s.verser(_c.jeton, somme, moyen, numero, email: email)
          : s.payer(_c.jeton, moyen, numero, email: email));
      if (tour != _tour) return;
      if (url == null) {
        final c = await s.commande(_c.jeton);
        if (tour == _tour) _suite(tour, c);
        return;
      }
      _adresse = url;
    } on Refus catch (r) {
      if (tour != _tour) return;
      // Pendant le suivi, la page montre où en est vraiment la commande.
      if (_c.enPlan) {
        _echouer(r.message);
        return _relire();
      }
      // Le temps vient de s'écouler, ou un premier paiement est arrivé entre-temps.
      if (r.code == 409) {
        final c = await s
            .commande(_c.jeton)
            .then<Commande?>((c) => c, onError: (_) => null);
        if (tour != _tour || (c != null && _suite(tour, c))) return;
        return _expirer(r.message);
      }
      return _echouer(r.message);
    } catch (_) {
      if (tour != _tour) return;
      return _echouer(tr('Pas de connexion. Réessayez dans un instant.'));
    }
    await _chezPrestataire();
  }

  void _echouer(String message) {
    HapticFeedback.heavyImpact();
    setState(() {
      _avis = message;
      _panneau = _Panneau.ferme;
    });
  }

  void _expirer(String phrase) => setState(() {
    widget.service.portefeuille.enCours.remove(widget.evenement.slug);
    _panneau = _Panneau.tropTard;
    _titre = tr('Le temps est écoulé');
    _phrase = phrase;
  });

  Future<void> _chezPrestataire() async {
    final tour = ++_tour, jeton = _c.jeton, m = _moyen!;
    final reference = widget.ouvrir != null
        ? await widget.ouvrir!(_adresse!)
        : !mounted
        ? null
        : await Navigator.of(context).push<String>(
            MaterialPageRoute(
              fullscreenDialog: true,
              builder: (_) => PagePrestataire(
                _adresse!,
                jeton: jeton,
                nom: m.nom,
                dejaPaye: () async {
                  final c = await widget.service.commande(jeton);
                  return c.payee || _verse(c);
                },
              ),
            ),
          );
    if (tour != _tour) return;
    _attendre(
      tr('Vérification du paiement'),
      tr('Cela prend quelques secondes. Gardez cette page ouverte.'),
    );
    await _verifier(tour, reference);
  }

  /// Interroge le site jusqu'à une réponse sûre. Lui seul sait si l'argent est arrivé.
  Future<void> _verifier(int tour, String? reference) async {
    final ref = reference == null || reference.isEmpty ? null : reference;
    for (var i = 0; tour == _tour; i++) {
      Commande? c;
      try {
        c = ref == null
            ? await widget.service.commande(_c.jeton)
            : await widget.service.confirmer(_c.jeton, ref);
      } catch (_) {
        // Coupure de réseau : on redemande.
      }
      if (tour != _tour) return;
      if (c != null && _suite(tour, c)) return;
      // Page fermée sans retour : l'acheteur a peut-être renoncé.
      if (i == 1 && ref == null) {
        setState(() {
          _panneau = _Panneau.sansReponse;
          _titre = tr('Pas encore de paiement reçu');
          _phrase = _enTranches
              ? tr(
                  'Si vous venez de valider, patientez : votre versement s’affichera tout seul.',
                )
              : tr(
                  'Si vous venez de valider, patientez : votre billet s’affichera tout seul.',
                );
        });
      }
      if (i == 8 && ref != null) {
        setState(() {
          _long = true;
          _phrase = _enTranches
              ? tr(
                  'C’est plus long que prévu. Vous pouvez quitter cette page : votre versement s’affichera dans « Mes billets ».',
                )
              : tr(
                  'C’est plus long que prévu. Vous pouvez quitter cette page : votre billet arrivera dans « Mes billets ».',
                );
        });
      }
      await Future<void>.delayed(Duration(milliseconds: i < 8 ? 2500 : 8000));
    }
  }

  /// Vrai quand la réponse du site clôt la vérification.
  bool _suite(int tour, Commande c) {
    _c = c;
    if (c.payee) {
      unawaited(_imprimer(c));
      return true;
    }
    if (_verse(c)) {
      _tour++;
      unawaited(_versementRecu(c));
      return true;
    }
    if (c.arretee) {
      _tour++;
      setState(() => _panneau = _Panneau.ferme);
      unawaited(widget.service.portefeuille.garder(widget.evenement, c));
      return true;
    }
    if (c.aRembourser) {
      _tour++;
      unawaited(widget.service.portefeuille.garder(widget.evenement, c));
      _expirer(
        tr(
          'Votre paiement est arrivé après la fin de la réservation. Nous avons bien reçu l’argent et nous allons vous rembourser.',
        ),
      );
      setState(() => _titre = tr('Ces places ne sont plus libres'));
      return true;
    }
    if (c.echec) {
      _tour++;
      if (c.tenue || c.enPlan) {
        _echouer(tr('Le paiement n’a pas abouti. Vous pouvez réessayer.'));
      } else {
        _expirer(tr('Vos places ont été remises en vente.'));
      }
      return true;
    }
    return false;
  }

  /// Payé : la souche se déchire, puis le billet s'imprime.
  Future<void> _imprimer(Commande c) async {
    _tour++;
    if (_paye) return;
    _paye = true;
    final vite = calme(context), p = widget.service.portefeuille;
    p.enCours.remove(widget.evenement.slug);
    HapticFeedback.heavyImpact();
    _attendre(
      _gratuit ? tr('C’est confirmé') : tr('Paiement reçu'),
      c.sieges.length > 1
          ? tr('Vos billets sont en cours d’impression.')
          : tr('Votre billet est en cours d’impression.'),
    );
    await p.garder(widget.evenement, c);
    if (!vite) await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() => _panneau = _Panneau.ferme);
    if (!vite) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      await _dechire.forward();
      if (!mounted) return;
    }
    unawaited(
      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder<void>(
          transitionDuration: Duration(milliseconds: vite ? 0 : 250),
          pageBuilder: (_, _, _) => Protege(
            p.verrou,
            libre: !widget.commande.enPlan,
            child: PageBillet(
              evenement: widget.evenement,
              commande: c,
              portefeuille: p,
              imprime: true,
            ),
          ),
          transitionsBuilder: (_, a, _, page) =>
              FadeTransition(opacity: a, child: page),
        ),
        (r) => r.isFirst,
      ),
    );
  }

  void _retour() {
    switch (_panneau) {
      case _Panneau.saisie:
        setState(() => _panneau = _Panneau.ferme);
      case _Panneau.ferme when !_paye:
        Navigator.of(context).pop();
      case _Panneau.sansReponse:
        _autreMoyen();
      case _Panneau.tropTard:
        Navigator.of(context).pop();
      default: // une vérification est en cours
    }
  }

  void _autreMoyen() {
    _tour++;
    if (!_c.tenue && !_c.enPlan) {
      return _expirer(tr('Vos places ont été remises en vente.'));
    }
    setState(() => _panneau = _Panneau.ferme);
  }

  @override
  Widget build(BuildContext context) {
    final ouvert = _panneau != _Panneau.ferme,
        duree = Duration(milliseconds: calme(context) ? 0 : 500);
    return PopScope(
      canPop: !ouvert && !_paye,
      onPopInvokedWithResult: (fait, _) => fait ? null : _retour(),
      child: AnnotatedRegion(
        value: C.barres,
        child: Scaffold(
          body: Stack(
            children: [
              SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Etapes(_paye ? 2 : 1, onRetour: _retour),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 40),
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                            child: Talon(
                              widget.evenement,
                              places: widget.places,
                              total: _c.total,
                              pose: true,
                              attente:
                                  _panneau == _Panneau.attente ||
                                  _panneau == _Panneau.sansReponse,
                              dechire: _dechire,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _c.arretee ? _arrete() : _choix(),
                          ),
                          const SizedBox(height: 14),
                          if (conditionsEnLigne)
                            Text(
                              tr(
                                'En continuant, vous acceptez les conditions de vente.',
                              ),
                              textAlign: TextAlign.center,
                              style: texte(13, couleur: C.doux),
                            ),
                          const Center(child: LiensLegaux()),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !ouvert,
                  child: GestureDetector(
                    onTap: _panneau == _Panneau.saisie ? _retour : () {},
                    child: AnimatedOpacity(
                      opacity: ouvert ? 1 : 0,
                      duration: duree,
                      child: ColoredBox(color: C.ombre),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: !ouvert,
                  child: ExcludeSemantics(
                    excluding: !ouvert,
                    child: AnimatedSlide(
                      offset: Offset(0, ouvert ? 0 : 1.15),
                      duration: duree,
                      curve: douceur,
                      child: _bas(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choix() {
    final r = _c.reste,
        temps =
            '${r.inMinutes}:${(r.inSeconds % 60).toString().padLeft(2, '0')}',
        moyens = _moyens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_c.enPlan)
          ..._suivi()
        else ...[
          _detail(),
          const SizedBox(height: 26),
          if (_c.offre != null) ..._facons(),
          Text(
            _c.sieges.length > 1
                ? tr('Où envoyer vos billets ?')
                : tr('Où envoyer votre billet ?'),
            key: _cleEmail,
            style: titre(24),
          ),
          const SizedBox(height: 12),
          Champ(
            controle: _email,
            focus: _focusEmail,
            label: tr('Adresse e-mail'),
            effacer: tr('Effacer l’e-mail'),
            indice: _c.emailExige || _plusieurs
                ? tr('Votre e-mail')
                : tr('Votre e-mail (facultatif)'),
            erreur: _erreurEmail,
            aide: _plusieurs
                ? tr('Vous y recevrez aussi le suivi de vos versements.')
                : tr(
                    'Il sert aussi à les retrouver si vous changez de téléphone.',
                  ),
            change: (v) {
              widget.service.portefeuille.email = v;
              if (_erreurEmail.isNotEmpty) setState(() => _erreurEmail = '');
            },
          ),
          const SizedBox(height: 28),
        ],
        Text(
          _gratuit
              ? tr('Vos places sont gratuites')
              : tr('Comment voulez-vous payer ?'),
          style: titre(24),
        ),
        const SizedBox(height: 6),
        if (!_c.enPlan)
          Text.rich(
            TextSpan(
              text: _c.sieges.length > 1
                  ? tr('Vos places sont gardées encore ')
                  : tr('Votre place est gardée encore '),
              children: [
                TextSpan(
                  text: temps,
                  style: TextStyle(
                    color: C.accent,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            style: texte(13.5, couleur: C.doux),
          ),
        const SizedBox(height: 12),
        if (_avis != null) ...[
          Semantics(
            liveRegion: true,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: C.poudre,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                _avis!,
                style: texte(14, gras: true, couleur: C.alerte),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_gratuit)
          SizedBox(
            width: double.infinity,
            child: Bouton(
              _c.sieges.length > 1
                  ? tr('Recevoir mes billets')
                  : tr('Recevoir mon billet'),
              onTap: () {
                if (_emailPret()) unawaited(_payer());
              },
            ),
          )
        else if (_sansReseau) ...[
          Text(tr('Pas de connexion.'), style: texte(15)),
          const SizedBox(height: 12),
          Bouton(tr('Réessayer'), onTap: _lireMoyens),
        ] else if (moyens == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Navette(),
          )
        else if (moyens.isEmpty)
          Text(
            tr(
              'Le paiement est momentanément indisponible. Réessayez dans quelques minutes.',
            ),
            style: texte(15),
          )
        else ...[
          LayoutBuilder(
            builder: (_, c) {
              // Les noms sont montrés pour tous, ou pour aucun.
              final logos = moyens.every((m) => !m.libelle);
              double largeur(int i) {
                if (logos) return ((c.maxWidth - 20) / 3).floorToDouble();
                final seul =
                    i.isEven && (i == moyens.length - 1 || moyens[i + 1].carte);
                return moyens[i].carte || seul
                    ? c.maxWidth
                    : (c.maxWidth - 10) / 2;
              }

              return SizedBox(
                width: c.maxWidth,
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (i, m) in moyens.indexed)
                      SizedBox(
                        width: largeur(i),
                        child: Montee(
                          rang: i,
                          child: _tuile(m, logos: logos),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          if (moyens.any((m) => m.essai))
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                tr('Paiement d’essai : aucun argent ne circule.'),
                style: texte(13, couleur: C.accent, gras: true),
              ),
            ),
        ],
        if (_c.enPlan) ...[
          const SizedBox(height: 34),
          SuiteDuPlan(
            _c,
            service: widget.service,
            fait: (c) => unawaited(_changer(c)),
            accueil: () {
              widget.service.portefeuille.onglet.value = 0;
              Navigator.of(context).popUntil((r) => r.isFirst);
            },
          ),
        ],
      ],
    );
  }

  Widget _champSomme() => Champ(
    key: _cleSomme,
    controle: _somme,
    focus: _focusSomme,
    label: tr('Combien versez-vous maintenant ?'),
    indice: '$_auMoins',
    clavier: TextInputType.number,
    remplissage: const [],
    erreur: _erreurSomme,
    aide: _auMoins >= _auPlus
        ? tr('C’est votre dernier versement : il solde tout.')
        : tr('De {0} à {1}.', [francs(_auMoins), francs(_auPlus)]),
    change: (_) => setState(() => _erreurSomme = ''),
  );

  /// Avant de payer : en une fois ou en plusieurs, puis la somme et les conditions.
  List<Widget> _facons() => [
    FaconDePayer(
      _c,
      plusieurs: _plusieurs,
      change: (v) => setState(() {
        _plusieurs = v;
        _erreurSomme = _erreurEmail = '';
        _accordManque = false;
      }),
    ),
    if (_plusieurs) ...[
      const SizedBox(height: 22),
      Text(tr('Combien versez-vous maintenant ?'), style: titre(20)),
      const SizedBox(height: 10),
      _champSomme(),
      const SizedBox(height: 18),
      LesConditions(_c.offre!),
      Accord(
        oui: _accord,
        faux: _accordManque,
        change: (v) => setState(() {
          _accord = v;
          _accordManque = false;
        }),
      ),
    ],
    const SizedBox(height: 26),
  ];

  /// Paiement commencé : où il en est, et la somme du prochain versement.
  List<Widget> _suivi() => [
    if (widget.recu) ...[
      Montee(
        child: Semantics(
          liveRegion: true,
          child: Row(
            children: [
              Dessin(Icone.coche, taille: 24, trait: 3, couleur: C.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(tr('Versement reçu. Merci !'), style: titre(20)),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
    ],
    Avancement(_c, places: [for (final l in _c.lots) l.ou].join(' ; ')),
    const SizedBox(height: 26),
    Text(tr('Combien versez-vous maintenant ?'), style: titre(20)),
    const SizedBox(height: 10),
    _champSomme(),
    const SizedBox(height: 26),
  ];

  /// Le paiement s'est arrêté avant la fin.
  Widget _arrete() => Semantics(
    liveRegion: true,
    child: Column(
      children: [
        Text(motifArret(_c), textAlign: TextAlign.center, style: titre(26)),
        const SizedBox(height: 10),
        Text(
          !_c.aRembourser
              ? tr(
                  'Selon les conditions acceptées, il n’y a rien à vous rendre.',
                )
              : _c.rendu
              ? tr('Nous vous avons remboursé {0}.', [francs(_c.aRendre)])
              : tr(
                  'Nous vous remboursons {0}. Suivez-le dans « Mes billets ».',
                  [francs(_c.aRendre)],
                ),
          textAlign: TextAlign.center,
          style: texte(15, couleur: C.doux),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: Bouton(
            tr('Aller à Mes billets'),
            onTap: () {
              widget.service.portefeuille.onglet.value = 1;
              Navigator.of(context).popUntil((r) => r.isFirst);
            },
          ),
        ),
      ],
    ),
  );

  /// Ce qu'on achète : quantité, catégorie, places et prix.
  Widget _detail() {
    Widget ligne(String nom, int somme, {bool fort = false}) => Row(
      children: [
        Expanded(
          child: Text(
            nom,
            style: fort ? titre(18) : texte(14, couleur: C.doux),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          somme == 0 ? tr('Gratuit') : francs(somme),
          style: fort
              ? titre(22, couleur: C.accent)
              : texte(14, couleur: C.doux, gras: true),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Votre commande'), style: titre(24)),
        const SizedBox(height: 14),
        for (final l in _c.lots)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: tr('{0} fois', [l.nombre]),
                  excludeSemantics: true,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 50),
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: C.bandeau,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${l.nombre} ×',
                      style: titre(20, couleur: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.categorie, style: titre(18, hauteur: 1.2)),
                      const SizedBox(height: 2),
                      Text(
                        [
                          l.ou,
                          if (l.nombre > 1 && l.plein > 0)
                            tr('{0} la place', [francs(l.plein)]),
                        ].join('\n'),
                        style: texte(13.5, couleur: C.doux),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  l.total == 0 ? tr('Gratuit') : francs(l.total),
                  style: titre(18, hauteur: 1.2),
                ),
              ],
            ),
          ),
        if (CodePromo.utile(_c)) ...[
          CodePromo(_c, service: widget.service, fait: _nouveauPrix),
          const SizedBox(height: 14),
        ],
        if (_c.frais > 0) ...[
          ligne(
            _c.revente ? tr('Frais de revente') : tr('Frais de commande'),
            _c.frais,
          ),
          const SizedBox(height: 14),
        ],
        if (_c.couverture case final a?) ...[
          CarteAssurance(_c, service: widget.service, fait: _nouveauPrix),
          const SizedBox(height: 16),
          if (a.oui) ...[
            ligne(tr('Assurance'), a.prime),
            const SizedBox(height: 14),
          ],
        ],
        Divider(height: 1, color: C.trait),
        const SizedBox(height: 14),
        ligne(tr('Total à payer'), _c.total, fort: true),
        if (_c.revente) ...[
          const SizedBox(height: 10),
          Text(
            tr(
              'Billet en revente, confirmé par 8Tickets. Il sera à votre nom et ne pourra pas être revendu.',
            ),
            style: texte(13.5, couleur: C.doux),
          ),
        ],
      ],
    );
  }

  /// Une petite carte aux couleurs de l'opérateur.
  Widget _embleme(Moyen m, {double l = 66}) => m.logo == null
      ? _dessine(m, l)
      : ExcludeSemantics(
          child: Transform.rotate(
            angle: -.09,
            child: Container(
              width: l,
              height: l * .64,
              padding: EdgeInsets.all(l * .05),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(l * .15),
                border: Border.all(color: C.voile(0x1F)),
              ),
              child: Image.network(
                '$site/api/payments/logos/${Uri.encodeComponent(m.logo!)}',
                fit: BoxFit.contain,
                // Image absente : au moins le nom.
                errorBuilder: (_, _, _) => Center(
                  child: FittedBox(
                    child: Text(
                      m.nom,
                      style: titre(l * .28, couleur: const Color(0xFF2A060C)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

  /// L'emblème d'origine, dessiné ici : aucun fichier à télécharger.
  Widget _dessine(Moyen m, double l) {
    final (nom, fond, encre) =
        _operateurs[m.code] ?? (m.carte ? '' : m.nom, C.bandeau, Colors.white);
    return ExcludeSemantics(
      child: Transform.rotate(
        angle: -.09,
        child: Container(
          width: l,
          height: l * .64,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fond,
            borderRadius: BorderRadius.circular(l * .15),
            boxShadow: [
              BoxShadow(
                color: fond.withValues(alpha: .35),
                blurRadius: 14,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: nom.isEmpty
              ? Dessin(Icone.carte, taille: l * .42, trait: 2, couleur: encre)
              : FittedBox(
                  child: Text(nom, style: titre(l * .28, couleur: encre)),
                ),
        ),
      ),
    );
  }

  Widget _tuile(Moyen m, {required bool logos}) => Appui(
    creux: .96,
    label: logos ? m.nom : null,
    onTap: () => _choisir(m),
    child: Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      alignment: logos ? Alignment.center : null,
      decoration: BoxDecoration(
        color: C.carte,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: C.voile(0x1F), width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D2A060C),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: logos
          ? _embleme(m, l: 60)
          : Row(
              children: [
                _embleme(m, l: 42),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    m.nom,
                    style: texte(14, gras: true, hauteur: 1.2),
                  ),
                ),
              ],
            ),
    ),
  );

  // ---------- Panneau du bas ----------
  Widget _bas() => Container(
    decoration: BoxDecoration(
      color: C.carte,
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 5,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: C.voile(0x26),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            if (_titre.isEmpty || _panneau == _Panneau.saisie)
              if (_moyen case final m?) _saisie(m) else const SizedBox()
            else
              _message(),
          ],
        ),
      ),
    ),
  );

  Widget _saisie(Moyen m) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          _embleme(m, l: 54),
          const SizedBox(width: 14),
          Expanded(child: Text(m.nom, style: titre(20))),
          Appui(
            label: tr('Fermer'),
            creux: .9,
            onTap: _retour,
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: C.poudre,
                shape: BoxShape.circle,
              ),
              child: const Dessin(Icone.croix, taille: 18, trait: 2.6),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (m.carte)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Text(
            tr(
              'Vous entrerez votre carte sur la page sécurisée de {0}. 8Tickets ne voit jamais son numéro.',
              [m.prestataire],
            ),
            style: texte(15, couleur: C.doux),
          ),
        )
      else ...[
        _numeroSaisi(),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 26),
          child: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _erreur.isEmpty
                    ? tr('Vous validerez sur la page sécurisée de {0}.', [
                        m.prestataire,
                      ])
                    : _erreur,
                style: texte(
                  13,
                  gras: _erreur.isNotEmpty,
                  couleur: _erreur.isEmpty ? C.doux : C.accent,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        for (final ligne in const ['123', '456', '789', ' 0<'])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              spacing: 8,
              children: [
                for (final t in ligne.split(''))
                  Expanded(child: t == ' ' ? const SizedBox() : _bouton(t)),
              ],
            ),
          ),
        const SizedBox(height: 4),
      ],
      Bouton(
        _enTranches
            ? tr('Verser {0}', [francs(_aPayer)])
            : tr('Payer {0}', [francs(_aPayer)]),
        onTap: m.carte || (_numero.length == 10 && _erreur.isEmpty)
            ? _payer
            : null,
      ),
    ],
  );

  static String _parDeux(String s) =>
      s.replaceAllMapped(RegExp(r'\d{2}(?=\d)'), (m) => '${m[0]} ');

  Widget _numeroSaisi() => Stack(
    alignment: Alignment.centerRight,
    children: [
      _cadreNumero(),
      if (_numero.isNotEmpty)
        CroixChamp(tr('Effacer le numéro'), onTap: _viderNumero),
    ],
  );

  Widget _cadreNumero() {
    final saisi = _parDeux(_numero),
        chiffres = titre(26).copyWith(
          letterSpacing: .8,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    return Semantics(
      label: tr('Numéro Mobile Money : {0}', [
        saisi.isEmpty ? tr('vide') : saisi,
      ]),
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        height: 62,
        padding: const EdgeInsets.fromLTRB(16, 0, 52, 0),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: C.poudre,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _erreur.isEmpty ? Colors.transparent : C.accent,
            width: 2,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              Text('+225', style: texte(18, couleur: C.doux, gras: true)),
              const SizedBox(width: 10),
              Text(saisi, style: chiffres),
              Boucle(
                secondes: 1,
                dessine: (k, _) => Container(
                  width: 2,
                  height: 28,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  color: C.accent.withValues(alpha: k < .5 ? 0 : 1),
                ),
              ),
              Text(
                _parDeux('0700000000').substring(saisi.length),
                style: chiffres.copyWith(color: C.voile(0x40)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bouton(String t) => Appui(
    label: t == '<' ? tr('Effacer') : t,
    creux: .92,
    onTap: () => _touche(t),
    child: Container(
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: C.voile(0x0D),
        borderRadius: BorderRadius.circular(16),
      ),
      child: t == '<'
          ? Dessin(Icone.effacer, taille: 26, couleur: C.vin, trait: 2)
          : Text(t, style: titre(24)),
    ),
  );

  Widget _message() => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_titre, textAlign: TextAlign.center, style: titre(24)),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 310),
            child: Text(
              _phrase,
              textAlign: TextAlign.center,
              style: texte(15, couleur: C.doux),
            ),
          ),
          const SizedBox(height: 18),
          if (_panneau == _Panneau.tropTard)
            SizedBox(
              width: double.infinity,
              child: Bouton(
                tr('Choisir d’autres places'),
                onTap: () => Navigator.of(context).pop(),
              ),
            )
          else
            const Navette(),
          if (_long && _panneau == _Panneau.attente) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: Bouton(
                tr('Aller à Mes billets'),
                clair: true,
                onTap: () {
                  widget.service.portefeuille.onglet.value = 1;
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
              ),
            ),
          ],
          if (_panneau == _Panneau.sansReponse) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: Bouton(
                tr('Reprendre le paiement'),
                onTap: _chezPrestataire,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: Bouton(
                tr('Choisir un autre moyen'),
                clair: true,
                onTap: _autreMoyen,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
