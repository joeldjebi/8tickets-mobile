import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'affichage.dart';
import 'agenda.dart';
import 'assurance.dart';
import 'avis.dart';
import 'billet.dart';
import 'briques.dart';
import 'commande.dart';
import 'evenement.dart';
import 'invitation.dart';
import 'paiement.dart';
import 'portefeuille.dart';
import 'push.dart';
import 'retrouver.dart';
import 'revente.dart';
import 'reventes.dart';
import 'service.dart';
import 'talon.dart';
import 'theme.dart';
import 'teintes.dart';
import 'tranches.dart';
import 'langue.dart';
import 'mise_a_jour.dart';
import 'verrou.dart';

/// Les deux onglets de l'app.
class Accueil extends StatefulWidget {
  const Accueil({super.key, required this.service});
  final Service service;

  @override
  State<Accueil> createState() => _AccueilState();
}

class _AccueilState extends State<Accueil> {
  late final Portefeuille _p = widget.service.portefeuille;
  final _cleAgenda = GlobalKey<PageAgendaState>();
  late final _verrou = widget.service.verrou;
  late final _majs = widget.service.majs;
  late final _invitation = Invitation(widget.service);
  late final _reveil = AppLifecycleListener(
    onHide: _verrou.partir,
    onShow: _verrou.revenir,
    onResume: _reprendre,
  );

  @override
  void initState() {
    super.initState();
    _reveil;
    _reprendre();
    _p.addListener(_messageTouche);
    _p.onglet.addListener(_questionner);
    widget.service.cloche.billet.addListener(_messageTouche);
    _messageTouche();
  }

  void _reprendre() {
    _p.reprendre();
    widget.service.nouveautes.synchroniser();
    _assez = false;
    _questionner(verifier: true);
  }

  /// Une seule feuille à la fois : la mise à jour d'abord, puis les notifications,
  /// les nouveautés, et la protection des billets.
  bool _occupe = false, _assez = false;
  void _questionner({bool verifier = false}) {
    if (_occupe || _assez) return;
    _occupe = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (verifier) {
          final v = await _majs.chercher();
          if (v != null && !v.obligatoire) {
            if (!mounted) return;
            _assez = await _majs.proposer(context, v, _libre);
          }
        }
        if (_assez || _majs.obligatoire.value != null || !mounted) return;
        _assez = await _invitation.proposer(context, _libre);
        if (_assez || !mounted || !_p.billets.any(_encore)) return;
        await _verrou.proposer(context, _libre);
      } catch (_) {
        // Une question manquée ne doit jamais gêner l'app.
      } finally {
        _occupe = false;
      }
    });
  }

  /// De retour d'un achat ou d'un billet.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.of(context)?.isCurrent ?? false) _questionner();
  }

  /// Rien n'est ouvert par-dessus : ni sortie, ni paiement, ni billet.
  bool _libre() =>
      mounted &&
      (ModalRoute.of(context)?.isCurrent ?? false) &&
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused;

  /// Un message du site a été touché : on ouvre son billet, dès qu'il est lu.
  void _messageTouche() {
    final cible = widget.service.cloche.billet;
    final r = cible.value;
    if (r == null) return;
    final a = _p.billets
        .where(
          (a) =>
              (a.commande.payee || a.commande.enPlan || a.commande.annulee) &&
              repere(a.commande.jeton) == r,
        )
        .firstOrNull;
    if (a == null) return;
    cible.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _p.onglet.value = 1;
      Navigator.of(context)
        ..popUntil((p) => p.isFirst)
        ..push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => pageAchat(a, widget.service),
          ),
        );
    });
    // Écran immobile : sans cela, rien ne se passerait avant le prochain mouvement.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _p.removeListener(_messageTouche);
    _p.onglet.removeListener(_questionner);
    widget.service.cloche.billet.removeListener(_messageTouche);
    _reveil.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: C.barres,
    child: ListenableBuilder(
      listenable: Listenable.merge([_p, _p.onglet, _majs.obligatoire]),
      builder: (context, _) {
        final onglet = _p.onglet.value, maj = _majs.obligatoire.value;
        return Scaffold(
          extendBody: true,
          body: IndexedStack(
            index: onglet,
            children: [
              TickerMode(
                enabled: onglet == 0,
                child: maj != null
                    ? PageMiseAJour(maj)
                    : PageAgenda(key: _cleAgenda, service: widget.service),
              ),
              Protege(
                _verrou,
                page: false,
                devant: onglet == 1,
                child: PageBillets(service: widget.service),
              ),
            ],
          ),
          bottomNavigationBar: _Barre(
            onglet: onglet,
            billets: _aVenir(_p),
            choisir: (i) {
              // Déjà sur l'agenda : on remonte en haut.
              if (i == 0 && onglet == 0) _cleAgenda.currentState?.debut();
              _p.onglet.value = i;
              if (i == 1) _p.reprendre();
            },
          ),
        );
      },
    ),
  );
}

/// Ce qu'ouvre un achat : ses billets, ou ses versements tant que tout n'est pas payé.
Widget pageAchat(Achat a, Service service) => a.commande.enPlan
    ? PagePaiement(
        a.evenement,
        commande: a.commande,
        places: [
          for (final l in a.commande.lots) '${l.nombre} × ${l.categorie}',
        ],
        service: service,
      )
    : a.commande.payee &&
          a.commande.rembourses.length == a.commande.sieges.length
    ? PageAcceptee(a.evenement, a.commande, portefeuille: service.portefeuille)
    : Protege(
        service.verrou,
        child: PageBillet(
          evenement: a.evenement,
          commande: a.commande,
          portefeuille: service.portefeuille,
        ),
      );

bool _encore(Achat a) => a.commande.payee && !_passe(a);

bool _passe(Achat a) => a.evenement.debut.isBefore(
  DateTime.now().subtract(const Duration(hours: 12)),
);

/// Places de cet achat prêtes pour l'entrée : ni entrées, ni envoyées.
int _prets(Achat a) => _encore(a)
    ? a.commande.sieges
          .where((s) => s.entree == null && s.envoye == null)
          .length
    : 0;

/// Places prêtes dont le remboursement est demandé.
int _demandes(Achat a) => _encore(a)
    ? a.commande.sieges
          .where((s) => s.enDemande && s.entree == null && s.envoye == null)
          .length
    : 0;

/// Places mises en vente, jusqu'à ce que l'argent soit parti.
List<Siege> _reventes(Achat a) => [
  if (a.commande.payee)
    for (final s in a.commande.sieges)
      if (s.revente?.suivie ?? false) s,
];

/// Places parties chez quelqu'un d'autre, et réglées.
int _partis(Achat a) => a.commande.payee
    ? a.commande.sieges
          .where((s) => s.envoye != null && !(s.revente?.suivie ?? false))
          .length
    : 0;

/// « En vente », ou « 1 sur 2 en vente ». Vide quand rien n'est en vente.
String? _enVente(Achat a) {
  final l = _reventes(a).where((s) => s.revente!.active).toList(),
      n = _prets(a);
  if (l.isEmpty) return null;
  final mots = {for (final s in l) s.revente!.court};
  return l.length < n && mots.any((m) => m != tr('Demande envoyée')) ||
          mots.length > 1
      ? tr('{0} sur {1} en vente', [l.length, n])
      : mots.first;
}

/// De l'argent est encore en jeu : à verser, ou à recevoir.
bool _aFinir(Achat a) =>
    (a.commande.enPlan && !_passe(a)) ||
    (a.commande.aRembourser && !a.commande.rendu);

/// Jours d'ici l'événement ; 0, c'est aujourd'hui.
int _jours(Achat a) {
  final n = DateTime.now().toUtc();
  return a.evenement.jour
      .difference(DateTime.utc(n.year, n.month, n.day))
      .inDays;
}

/// Nombre de places prêtes pour l'entrée.
int _aVenir(Portefeuille p) => p.billets.fold(0, (n, a) => n + _prets(a));

class _Barre extends StatelessWidget {
  const _Barre({
    required this.onglet,
    required this.billets,
    required this.choisir,
  });
  final int onglet, billets;
  final ValueChanged<int> choisir;

  /// Une barre flottante : la pastille rouge glisse d'un onglet à l'autre.
  @override
  Widget build(BuildContext context) {
    final duree = Duration(milliseconds: calme(context) ? 0 : 550);
    Widget bouton(int i, Icone icone, String nom, [int n = 0]) {
      final ici = i == onglet, couleur = ici ? Colors.white : C.vin;
      return Expanded(
        child: Appui(
          label: n > 0 ? '$nom, $n' : nom,
          choisi: ici,
          onTap: () => choisir(i),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    AnimatedScale(
                      scale: ici ? 1.1 : 1,
                      duration: duree,
                      curve: ressort,
                      child: Dessin(icone, taille: 23, couleur: couleur),
                    ),
                    const SizedBox(width: 9),
                    Text(
                      nom,
                      maxLines: 1,
                      style: texte(14.5, couleur: couleur, gras: true),
                    ),
                    if (n > 0) ...[
                      const SizedBox(width: 7),
                      Container(
                        constraints: const BoxConstraints(minWidth: 20),
                        height: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: ici ? Colors.white : C.rouge,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$n',
                          textScaler: TextScaler.noScaling,
                          style: texte(
                            11.5,
                            couleur: ici ? C.rouge : Colors.white,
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
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        0,
        22,
        max(MediaQuery.paddingOf(context).bottom - 8, 14),
      ),
      child: Center(
        heightFactor: 1,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          height: 66,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(33),
            boxShadow: const [
              BoxShadow(
                color: Color(0x402A060C),
                blurRadius: 34,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(33),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: C.verre,
                  borderRadius: BorderRadius.circular(33),
                  border: Border.all(color: C.verreBord),
                ),
                child: Stack(
                  children: [
                    AnimatedAlign(
                      alignment: Alignment(onglet == 0 ? -1 : 1, 0),
                      duration: duree,
                      curve: const Cubic(.3, 1.25, .4, 1),
                      child: const FractionallySizedBox(
                        widthFactor: .5,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: C.rouge,
                            borderRadius: BorderRadius.all(Radius.circular(27)),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x55E31837),
                                blurRadius: 14,
                                offset: Offset(0, 5),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        bouton(0, Icone.agenda, tr('Agenda')),
                        bouton(1, Icone.billet, tr('Mes billets'), billets),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Où se range un achat. Un onglet vide ne se montre pas.
enum _Onglet { venir, revente, envoyes, passes }

class PageBillets extends StatefulWidget {
  const PageBillets({super.key, required this.service});
  final Service service;

  @override
  State<PageBillets> createState() => _PageBilletsState();
}

class _PageBilletsState extends State<PageBillets> {
  Service get service => widget.service;
  Portefeuille get portefeuille => service.portefeuille;
  final _pages = PageController(), _mots = TextEditingController();

  /// La recherche n'aide qu'à partir de ce nombre de billets en revente.
  static const _beaucoup = 6;
  _Onglet? _choisi;
  List<_Onglet> _titres = [];

  /// Les cartes montent à l'arrivée, pas quand on glisse d'un onglet à l'autre.
  bool _glisse = false;

  @override
  void initState() {
    super.initState();
    portefeuille.onglet.addListener(_revenu);
  }

  @override
  void dispose() {
    portefeuille.onglet.removeListener(_revenu);
    _pages.dispose();
    _mots.dispose();
    super.dispose();
  }

  /// En revenant sur la page, on veut d'abord ses prochains billets.
  void _revenu() {
    setState(() => _choisi = null);
    if (_pages.hasClients) _pages.jumpToPage(0);
  }

  void _aller(int i) {
    if (calme(context)) return _pages.jumpToPage(i);
    unawaited(
      _pages.animateToPage(
        i,
        duration: const Duration(milliseconds: 400),
        curve: douceur,
      ),
    );
  }

  /// Un onglet est apparu ou s'est vidé : on reste sur celui qu'on lisait.
  void _suivre(List<_Onglet> titres) {
    if (listEquals(titres, _titres)) return;
    _titres = titres;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pages.hasClients) return;
      _pages.jumpToPage(max(0, _titres.indexOf(_choisi ?? _titres.first)));
    });
  }

  void _retrouver(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PageRetrouver(service: service),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = portefeuille.billets,
        n = _aVenir(portefeuille),
        demandes = l.fold(0, (n, a) => n + _demandes(a));
    if (l.isEmpty) return SafeArea(bottom: false, child: _vide(context));
    final aFinir = l.where(_aFinir).toList(),
        prets = l.where((a) => !_aFinir(a) && _prets(a) > 0).toList(),
            // La veille et le jour même, le billet passe avant ce qui reste à payer.
            urgent =
            prets.isNotEmpty && _jours(prets.first) <= 1;
    final listes = {
      _Onglet.venir: [
        if (urgent) prets.first,
        ...aFinir,
        ...prets.skip(urgent ? 1 : 0),
      ],
      _Onglet.revente: l.where((a) => _reventes(a).isNotEmpty).toList(),
      _Onglet.envoyes: l.where((a) => _partis(a) > 0).toList(),
      _Onglet.passes: [
        for (final a in l)
          if (!_aFinir(a) &&
              _prets(a) == 0 &&
              (a.commande.restantes > 0 ||
                  _partis(a) == 0 && _reventes(a).isEmpty))
            a,
      ],
    }..removeWhere((_, l) => l.isEmpty);
    final titres = listes.keys.toList();
    _suivre(titres);
    // Avec de simples billets à venir, un onglet seul n'apprend rien.
    final onglets = titres.length > 1 || titres.first != _Onglet.venir;
    return SafeArea(
      bottom: false,
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            sliver: SliverToBoxAdapter(
              child: _entete(switch (n) {
                0 =>
                  l.any(
                        (a) =>
                            _encore(a) &&
                            a.commande.sieges.any((s) => s.entree != null),
                      )
                      ? tr('Vous êtes entré. Bonne soirée !')
                      : tr('Aucune sortie à venir.'),
                // Tout ce qui reste attend l'assurance.
                _ when demandes == n =>
                  n > 1
                      ? tr('{0} demandes en cours', [n])
                      : tr('1 demande en cours'),
                1 => tr('1 place prête, même sans connexion'),
                _ => tr('{0} places prêtes, même sans connexion', [n]),
              }),
            ),
          ),
          SliverOverlapAbsorber(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
            sliver: onglets
                ? SliverPersistentHeader(
                    pinned: true,
                    delegate: _EnHaut(
                      _TitresSoulignes(
                        [
                          for (final o in titres)
                            switch (o) {
                              _Onglet.venir => tr('À venir'),
                              _Onglet.revente => tr('En revente'),
                              _Onglet.envoyes => _partisEn(listes[o]!),
                              _Onglet.passes => tr('Passés'),
                            },
                        ],
                        pages: _pages,
                        choisir: _aller,
                      ),
                    ),
                  )
                : const SliverToBoxAdapter(),
          ),
        ],
        body: PageView(
          controller: _pages,
          onPageChanged: (i) => setState(() {
            _choisi = titres[i];
            _glisse = true;
          }),
          children: [
            for (final o in titres)
              Builder(
                key: ValueKey(o),
                builder: (context) => CustomScrollView(
                  key: PageStorageKey(o),
                  slivers: [
                    SliverOverlapInjector(
                      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                        context,
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        onglets ? 18 : 0,
                        20,
                        MediaQuery.paddingOf(context).bottom + 24,
                      ),
                      sliver: SliverList.list(
                        children: [
                          if (o == _Onglet.revente) ..._ventes(listes[o]!),
                          ..._cartes(
                            o,
                            o == _Onglet.revente ? const [] : listes[o]!,
                            prochaine: prets.firstOrNull,
                            premier: o == titres.first,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _cartes(
    _Onglet ou,
    List<Achat> liste, {
    required Achat? prochaine,
    required bool premier,
  }) => [
    for (final (i, a) in liste.indexed)
      Padding(
        key: ValueKey(a.commande.jeton),
        padding: const EdgeInsets.only(bottom: 14),
        child: () {
          final carte = Column(
            children: [
              if (ou == _Onglet.venir && a == prochaine)
                _ProchaineSortie(a, ouvrir: () => _ouvrir(a))
              else
                _souche(a, ou),
              if (ou == _Onglet.venir && Empechement.utile(a.commande))
                Empechement(
                  portefeuille,
                  a.evenement,
                  a.commande,
                  envoyer: a.commande.renforce ? () => _ouvrir(a) : null,
                ),
              if (ou != _Onglet.envoyes &&
                  avisPossible(a.evenement, a.commande))
                DonnerAvis(portefeuille.avis, a.evenement, a.commande),
            ],
          );
          return premier && !_glisse ? Montee(rang: i, child: carte) : carte;
        }(),
      ),
    if (premier) ...[
      const SizedBox(height: 6),
      Bouton(
        tr('Il manque un billet ?'),
        clair: true,
        onTap: () => _retrouver(context),
      ),
    ],
  ];

  /// Une carte par place : où en est la vente, et ce que le client récupère.
  List<Widget> _ventes(List<Achat> liste) {
    final tout = [
      for (final a in liste)
        for (final s in _reventes(a)) (a, s),
    ];
    final cherche = tout.length >= _beaucoup;
    final l = [
      for (final v in tout)
        if (!cherche || trouve(_mots.text, v.$1.evenement, v.$2)) v,
    ];
    return [
      if (cherche)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Champ(
            controle: _mots,
            label: tr('Chercher un billet en revente'),
            indice: tr('Événement, artiste ou bloc'),
            effacer: tr('Effacer la recherche'),
            clavier: TextInputType.text,
            remplissage: const [],
            change: (_) => setState(() {}),
          ),
        ),
      for (final (a, s) in l)
        Padding(
          key: ValueKey('${a.commande.jeton} ${s.id}'),
          padding: const EdgeInsets.only(bottom: 14),
          child: _vente(a, s),
        ),
      if (l.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 30),
          child: Text(
            tr('Aucun billet trouvé'),
            textAlign: TextAlign.center,
            style: titre(20),
          ),
        )
      else if (l.any((v) => v.$2.revente!.active))
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: C.carte,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: C.voile(0x1F), width: 1.5),
          ),
          child: Text(
            tr(
              'Touchez un billet pour suivre la vente ou le retirer. Tant qu’il n’est pas acheté, il reste à vous.',
            ),
            style: texte(13, couleur: C.doux),
          ),
        ),
    ];
  }

  Widget _vente(Achat a, Siege s) {
    final r = s.revente!;
    return Appui(
      onTap: () => r.active
          ? unawaited(
              suivreRevente(context, portefeuille, a.evenement, a.commande, s),
            )
          : _ouvrir(a),
      child: FormeBillet(
        gauche: Row(
          children: [
            Vignette(a.evenement),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _EtatVente(r.court),
                  Text(
                    a.evenement.nom,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: titre(17),
                  ),
                  const SizedBox(height: 2),
                  Text(ouDe(s), style: texte(12.5, couleur: C.doux)),
                ],
              ),
            ),
          ],
        ),
        droite: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              child: Text(francs(r.rend), style: titre(19, couleur: C.accent)),
            ),
            Text(
              r.active ? tr('pour vous') : tr('à rembourser'),
              textAlign: TextAlign.center,
              style: texte(11, gras: true),
            ),
          ],
        ),
      ),
    );
  }

  /// Envoyés, revendus, remboursés, ou plusieurs à la fois.
  static String _partisEn(List<Achat> l) {
    final sortes = {
      for (final a in l) ...[
        if (a.commande.envois != null) tr('Envoyés'),
        if (a.commande.revendu != null) tr('Revendus'),
        if (a.commande.rembourse != null) tr('Remboursés'),
      ],
    };
    return sortes.length == 1 ? sortes.first : tr('Partis');
  }

  void _ouvrir(Achat a) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => pageAchat(a, service),
      ),
    ),
  );

  /// Le titre, les réglages en face, et ce qui est prêt, toujours sur une ligne.
  Widget _entete([String? mots]) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(tr('Mes billets'), style: titre(34, hauteur: 1)),
            ),
          ),
          const SizedBox(width: 12),
          // À part : sinon les lecteurs d'écran le lisent avec le titre.
          Semantics(container: true, child: BoutonReglages(service)),
        ],
      ),
      if (mots != null) ...[
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(mots, maxLines: 1, style: texte(15, couleur: C.doux)),
        ),
      ],
    ],
  );

  Widget _souche(Achat a, _Onglet ou) {
    final e = a.evenement,
        n = switch (ou) {
          _Onglet.venir || _Onglet.revente => _prets(a),
          _Onglet.envoyes => _partis(a),
          _Onglet.passes => a.commande.restantes,
        };
    return Appui(
      onTap: a.commande.payee || a.commande.enPlan || a.commande.annulee
          ? () => _ouvrir(a)
          : null,
      child: Opacity(
        // Plus rien à montrer à l'entrée. Le billet de ce soir reste bien lisible.
        opacity: _passe(a) || (ou == _Onglet.passes && !_encore(a)) ? .55 : 1,
        child: FormeBillet(
          gauche: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Vignette(e),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (ou == _Onglet.venir)
                          if (_enVente(a) case final mot?) _EtatVente(mot),
                        Text(
                          e.nom,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: titre(17),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          a.commande.annulee
                              ? '${tr('Événement annulé.')} ${a.commande.annulation}'
                              : a.commande.arretee
                              ? motifArret(a.commande)
                              : a.commande.enPlan
                              ? tr('Payez le reste avant le {0}', [
                                  limite(a.commande.plan!.conditions.fin),
                                ])
                              : a.commande.aRembourser
                              ? tr(
                                  'Paiement arrivé trop tard : nous allons vous rembourser.',
                                )
                              : '${dateCourte(e.jour)} · ${heure(e.debut)}',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: texte(12.5, couleur: C.doux),
                        ),
                        if (ou == _Onglet.envoyes
                                ? [
                                    ?a.commande.rembourse,
                                    ?a.commande.revendu,
                                    ?a.commande.envois,
                                  ].join('\n')
                                : a.commande.provenance
                            case final mot?)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              mot,
                              style: texte(12.5, gras: true, couleur: C.accent),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              // Toute la carte s'ouvre : ceci dit seulement quoi faire.
              if (a.commande.enPlan && !a.commande.plan!.reporte) ...[
                const SizedBox(height: 12),
                Container(
                  constraints: const BoxConstraints(minHeight: 42),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: C.rouge,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tr('Continuer le paiement'),
                      style: titre(15, couleur: Colors.white),
                    ),
                  ),
                ),
              ],
            ],
          ),
          droite: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: ou == _Onglet.envoyes && a.commande.envois == null
                ? [
                    FittedBox(
                      child: Text(
                        francs(
                          a.commande.revendues.fold(0, (n, r) => n + r.rend) +
                              a.commande.rembourses.fold(
                                0,
                                (n, r) => n + r.montant,
                              ),
                        ),
                        style: titre(19, couleur: C.accent),
                      ),
                    ),
                    Text(
                      a.commande.revendues.every((r) => r.rendu) &&
                              a.commande.rembourses.every((r) => r.rendu)
                          ? tr('remboursé')
                          : tr('à rembourser'),
                      style: texte(11, gras: true),
                    ),
                  ]
                : a.commande.aRembourser
                ? [
                    FittedBox(
                      child: Text(
                        francs(a.commande.aRendre),
                        style: titre(19, couleur: C.accent),
                      ),
                    ),
                    Text(
                      a.commande.rendu ? tr('remboursé') : tr('à rembourser'),
                      style: texte(11, gras: true),
                    ),
                  ]
                : a.commande.arretee
                ? [Text(tr('Arrêté'), style: texte(12.5, gras: true))]
                : a.commande.enPlan
                ? [
                    FittedBox(
                      child: Text(
                        francs(a.commande.plan!.reste),
                        style: titre(19, couleur: C.accent),
                      ),
                    ),
                    Text(tr('à payer'), style: texte(11, gras: true)),
                    const SizedBox(height: 6),
                    Jauge(
                      a.commande.plan!.verse / a.commande.total,
                      hauteur: 6,
                    ),
                  ]
                : a.commande.annulee
                ? [Text(tr('Annulé'), style: texte(12.5, gras: true))]
                : ou == _Onglet.passes && a.commande.toutEntre
                ? [
                    const Dessin(Icone.coche, taille: 26, trait: 3),
                    Text(tr('Entré'), style: texte(11.5, gras: true)),
                  ]
                : [
                    Text('$n', style: titre(24, couleur: C.accent)),
                    Text(
                      n > 1 ? tr('places') : tr('place'),
                      style: texte(11.5, gras: true),
                    ),
                  ],
          ),
        ),
      ),
    );
  }

  /// Tout défile ensemble : sur un petit téléphone, rien ne s'écrase.
  Widget _vide(BuildContext context) => CustomScrollView(
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        sliver: SliverFillRemaining(
          hasScrollBody: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _entete(),
              const SizedBox(height: 14),
              const Spacer(),
              Center(
                child: Column(
                  children: [
                    const Dessin(Icone.billet, taille: 56, trait: 1.4),
                    const SizedBox(height: 14),
                    Text(tr('Pas encore de billet'), style: titre(22)),
                    const SizedBox(height: 8),
                    Text(
                      tr('Vos places achetées apparaîtront ici.'),
                      textAlign: TextAlign.center,
                      style: texte(15, couleur: C.doux),
                    ),
                    const SizedBox(height: 22),
                    Bouton(
                      tr('Voir l’agenda'),
                      onTap: () => portefeuille.onglet.value = 0,
                    ),
                    const SizedBox(height: 10),
                    Bouton(
                      tr('J’ai déjà un billet'),
                      clair: true,
                      onTap: () => _retrouver(context),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
            ],
          ),
        ),
      ),
    ],
  );
}

/// Où en est la vente d'un billet, en petit au-dessus de son nom.
class _EtatVente extends StatelessWidget {
  const _EtatVente(this.mot);
  final String mot;

  @override
  Widget build(BuildContext context) {
    final (fond, encre) = mot == tr('En vente')
        ? (C.rouge, Colors.white)
        : mot == tr('Un acheteur paie')
        ? (C.choix, C.surChoix)
        : (C.carte, C.vin);
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(99),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          children: [
            if (mot == tr('Vendu')) ...[
              const Dessin(Icone.coche, taille: 12, trait: 3),
              const SizedBox(width: 4),
            ],
            Text(
              mot,
              style: texte(11.5, gras: true, couleur: encre, hauteur: 1.3),
            ),
          ],
        ),
      ),
    );
  }
}

/// Les titres des onglets restent en haut quand la liste défile.
class _EnHaut extends SliverPersistentHeaderDelegate {
  const _EnHaut(this.titres);
  final Widget titres;

  @override
  double get minExtent => 48;
  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double _, bool _) => ColoredBox(
    color: C.fond,
    child: Container(
      height: maxExtent,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: titres,
    ),
  );

  @override
  bool shouldRebuild(_EnHaut ancien) => true;
}

/// Des titres, et un trait rouge qui suit le doigt vers celui qu'on lit.
class _TitresSoulignes extends StatelessWidget {
  const _TitresSoulignes(
    this.noms, {
    required this.pages,
    required this.choisir,
  });
  final List<String> noms;
  final PageController pages;
  final ValueChanged<int> choisir;

  static const _ecart = 26.0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: pages,
    builder: (context, _) => _dessin(
      context,
      (pages.hasClients && pages.position.hasContentDimensions
              ? pages.page ?? 0.0
              : 0.0)
          .clamp(0.0, noms.length - 1.0),
    ),
  );

  Widget _dessin(BuildContext context, double page) {
    final ici = page.round(), de = page.floor(), vers = page.ceil();
    final largeurs = [
      for (final nom in noms)
        () {
          final p = TextPainter(
            text: TextSpan(text: nom, style: titre(19)),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          final l = p.width.ceilToDouble() + 1;
          p.dispose();
          return l;
        }(),
    ];
    double debut(int i) => largeurs.take(i).fold(0, (x, l) => x + l + _ecart);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: C.trait, width: 1.5)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.bottomLeft,
        child: SizedBox(
          width: debut(noms.length),
          height: 48,
          child: Stack(
            children: [
              for (final (i, nom) in noms.indexed)
                Positioned(
                  left: debut(i) - (i == 0 ? 0 : _ecart / 2),
                  width: largeurs[i] + (i == 0 ? _ecart / 2 : _ecart),
                  top: 0,
                  bottom: 4,
                  child: Appui(
                    choisi: i == ici,
                    onTap: () => choisir(i),
                    child: Container(
                      color: Colors.transparent,
                      padding: EdgeInsets.only(left: i == 0 ? 0 : _ecart / 2),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        nom,
                        maxLines: 1,
                        softWrap: false,
                        style: titre(19, couleur: i == ici ? C.vin : C.doux),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: lerpDouble(debut(de), debut(vers), page - de),
                width: lerpDouble(largeurs[de], largeurs[vers], page - de),
                bottom: 0,
                height: 4,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: C.rouge,
                    borderRadius: BorderRadius.all(Radius.circular(4)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La prochaine sortie, en grand : l'affiche entière, dans combien de jours, par où entrer.
class _ProchaineSortie extends StatefulWidget {
  const _ProchaineSortie(this.achat, {required this.ouvrir});
  final Achat achat;
  final VoidCallback ouvrir;

  @override
  State<_ProchaineSortie> createState() => _ProchaineSortieState();
}

class _ProchaineSortieState extends State<_ProchaineSortie> {
  final _souche = GlobalKey();

  /// Les encoches sont à la jonction de l'affiche et de la souche.
  late final _forme = BordEncoches(
    rayon: 26,
    bas: () =>
        (_souche.currentContext?.findRenderObject() as RenderBox?)
            ?.size
            .height ??
        0,
  );

  @override
  Widget build(BuildContext context) {
    final achat = widget.achat,
        e = achat.evenement,
        n = _prets(achat),
        j = _jours(achat);
    final portes = {
      for (final s in achat.commande.sieges)
        if (s.entree == null && s.envoye == null) s.porte,
    };
    return Appui(
      creux: .98,
      onTap: widget.ouvrir,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: _forme,
          shadows: const [
            BoxShadow(
              color: Color(0x332A060C),
              blurRadius: 30,
              offset: Offset(0, 14),
            ),
          ],
        ),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: _forme),
          child: Column(
            children: [
              AvecTeintes(e, builder: (_, t) => _affiche(context, e, t, j)),
              Container(
                key: _souche,
                color: C.poudre,
                padding: const EdgeInsets.fromLTRB(20, 18, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            n > 1
                                ? tr('{0} places', [n])
                                : tr('{0} place', [n]),
                            style: titre(21, hauteur: 1.15),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            (portes.length == 1 ? portes.first : null) ??
                                e.lieu,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: texte(13.5, couleur: C.doux),
                          ),
                          if (achat.commande.provenance case final mot?)
                            Text(
                              mot,
                              style: texte(12.5, gras: true, couleur: C.accent),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (_demandes(achat) == n)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            francs(
                              achat.commande.sieges
                                  .where((s) => s.enDemande)
                                  .fold(0, (t, s) => t + s.assurance!.montant),
                            ),
                            style: titre(19, couleur: C.accent),
                          ),
                          Text(
                            tr('si c’est accepté'),
                            style: texte(12.5, couleur: C.doux),
                          ),
                        ],
                      )
                    else
                      // Toute la carte s'ouvre : ceci dit seulement quoi faire.
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * .42,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          decoration: BoxDecoration(
                            color: C.rouge,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              n > 1
                                  ? tr('Voir mes billets')
                                  : tr('Voir mon billet'),
                              style: titre(15, couleur: Colors.white),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pastille(String mot, {bool clair = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: BoxDecoration(
      color: clair ? Colors.white : C.rouge,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      mot,
      style: texte(
        12.5,
        gras: true,
        couleur: clair ? const Color(0xFF2A060C) : Colors.white,
      ),
    ),
  );

  Widget _affiche(BuildContext context, Evenement e, Teintes t, int j) {
    final l = min(142 * e.format, MediaQuery.sizeOf(context).width * .36);
    return Container(
      constraints: const BoxConstraints(minHeight: 176),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [t.fond, Color.lerp(t.fond, C.nuit, .75)!],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: l,
            height: l / e.format,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x77000000),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image(
                image: ResizeImage(imageAffiche(e), width: 500),
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                // Sans réseau, l'affiche d'un organisateur peut manquer.
                errorBuilder: (_, _, _) => const ColoredBox(
                  color: Color(0x33000000),
                  child: Center(
                    child: Dessin(
                      Icone.billet,
                      taille: 40,
                      couleur: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (_demandes(widget.achat) > 0)
                      _pastille(tr('Demande envoyée'), clair: true)
                    else ...[
                      _pastille(
                        j <= 0
                            ? tr('Aujourd’hui')
                            : j == 1
                            ? tr('Demain')
                            : tr('Dans {0} jours', [j]),
                      ),
                      if (widget.achat.commande.sieges.any(
                        (s) => s.assurance?.etat == EtatAssurance.assuree,
                      ))
                        _pastille(tr('Assuré'), clair: true),
                      if (_enVente(widget.achat) case final mot?)
                        _pastille(mot, clair: true),
                    ],
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  e.nom,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: titre(24, couleur: Colors.white, hauteur: 1.1),
                ),
                const SizedBox(height: 6),
                Text(
                  '${dateCourte(e.jour)} · ${heure(e.debut)}\n${e.commune}',
                  style: texte(
                    13,
                    couleur: const Color(0xDDFFFFFF),
                    hauteur: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
