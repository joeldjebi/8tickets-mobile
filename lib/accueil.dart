import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'affichage.dart';
import 'agenda.dart';
import 'avis.dart';
import 'billet.dart';
import 'briques.dart';
import 'evenement.dart';
import 'invitation.dart';
import 'paiement.dart';
import 'portefeuille.dart';
import 'push.dart';
import 'retrouver.dart';
import 'service.dart';
import 'talon.dart';
import 'theme.dart';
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

/// Nombre de places prêtes pour l'entrée.
int _aVenir(Portefeuille p) => p.billets
    .where(_encore)
    .expand((a) => a.commande.sieges)
    .where((s) => s.entree == null && s.envoye == null)
    .length;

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

class PageBillets extends StatelessWidget {
  const PageBillets({super.key, required this.service});
  final Service service;
  Portefeuille get portefeuille => service.portefeuille;

  void _retrouver(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PageRetrouver(service: service),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = portefeuille.billets, n = _aVenir(portefeuille);
    return SafeArea(
      bottom: false,
      child: l.isEmpty
          ? _vide(context)
          : ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.paddingOf(context).bottom + 24,
              ),
              children: [
                _entete(switch (n) {
                  0 =>
                    l.any(_encore)
                        ? tr('Vous êtes entré. Bonne soirée !')
                        : tr('Aucune sortie à venir.'),
                  1 => tr('1 place prête, même sans connexion'),
                  _ => tr('{0} places prêtes, même sans connexion', [n]),
                }),
                const SizedBox(height: 16),
                for (final (i, a) in l.indexed) ...[
                  // Les sorties passées se rangent à part, sous les autres.
                  if (_passe(a) && (i == 0 || !_passe(l[i - 1])))
                    Padding(
                      padding: EdgeInsets.only(
                        top: i == 0 ? 0 : 10,
                        bottom: 12,
                      ),
                      child: Text(tr('Déjà passées'), style: titre(20)),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Montee(
                      rang: i,
                      child: avisPossible(a.evenement, a.commande)
                          ? Column(
                              children: [
                                _souche(context, a),
                                DonnerAvis(
                                  portefeuille.avis,
                                  a.evenement,
                                  a.commande,
                                ),
                              ],
                            )
                          : _souche(context, a),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Bouton(
                  tr('Il manque un billet ?'),
                  clair: true,
                  onTap: () => _retrouver(context),
                ),
              ],
            ),
    );
  }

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

  Widget _souche(BuildContext context, Achat a) {
    final e = a.evenement, n = a.commande.restantes;
    return Appui(
      onTap: a.commande.payee || a.commande.enPlan || a.commande.annulee
          ? () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                fullscreenDialog: true,
                builder: (_) => pageAchat(a, service),
              ),
            )
          : null,
      child: Opacity(
        opacity: _passe(a) && a.commande.payee ? .55 : 1,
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
                              : '${dateCourte(e.jour)} · ${heure(e.debut)}\n${e.lieu}',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: texte(12.5, couleur: C.doux),
                        ),
                        for (final mot in [
                          a.commande.provenance,
                          a.commande.envois,
                        ])
                          if (mot != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                mot,
                                style: texte(
                                  12.5,
                                  gras: true,
                                  couleur: C.accent,
                                ),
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
            children: a.commande.aRembourser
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
                : a.commande.toutEntre
                ? [
                    const Dessin(Icone.coche, taille: 26, trait: 3),
                    Text(
                      n == 0 ? tr('Envoyé') : tr('Entré'),
                      style: texte(11.5, gras: true),
                    ),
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
