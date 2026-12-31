import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'assurance.dart';
import 'briques.dart';
import 'commande.dart';
import 'evenement.dart';
import 'langue.dart';
import 'paiement.dart';
import 'portefeuille.dart';
import 'service.dart';
import 'theme.dart';

/// « samedi 27 février à 19 h 30 ».
String jusquA(DateTime d) =>
    tr('{0} à {1}', [dateLongue(d).toLowerCase(), heure(d)]);
String placeDe(Siege s) {
  final (bloc, place) = s.ou;
  return s.id.startsWith('Libre ')
      ? '${s.categorie}, ${place.toLowerCase()}'
      : '${s.categorie} · $bloc, $place';
}

// ---------- Celui qui revend ----------
/// Demande la revente d'une des places. Rend la commande si elle a changé.
Future<Commande?> revendre(
  BuildContext context,
  Portefeuille p,
  Evenement e,
  Commande c, [
  Siege? place,
]) async {
  final possibles = [
    for (final s in c.sieges)
      if (s.revente?.etat == EtatRevente.possible) s,
  ];
  if (possibles.isEmpty) return null;
  final s =
      place ??
      (possibles.length == 1
          ? possibles.first
          : await feuille<Siege>(
              context,
              Laquelle(tr('Quel billet revendre ?'), possibles),
            ));
  if (s == null || !await p.verrou.confirmer() || !context.mounted) return null;
  return feuille<Commande>(context, _Demande(p, e, c, s));
}

Future<T?> feuille<T>(BuildContext context, Widget contenu) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: C.carte,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          26,
          20,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        child: contenu,
      ),
    );

class Laquelle extends StatelessWidget {
  const Laquelle(this.question, this.sieges, {super.key});
  final String question;
  final List<Siege> sieges;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(question, style: titre(26)),
      const SizedBox(height: 16),
      for (final s in sieges)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Bouton(
            placeDe(s),
            clair: true,
            onTap: () => Navigator.of(context).pop(s),
          ),
        ),
    ],
  );
}

/// Ce que le client récupère, dit avant de demander.
class _Demande extends StatefulWidget {
  const _Demande(this.portefeuille, this.evenement, this.commande, this.siege);
  final Portefeuille portefeuille;
  final Evenement evenement;
  final Commande commande;
  final Siege siege;

  @override
  State<_Demande> createState() => _DemandeState();
}

class _DemandeState extends State<_Demande> {
  bool _occupe = false;
  String _erreur = '';

  Future<void> _envoyer() async {
    setState(() {
      _occupe = true;
      _erreur = '';
    });
    var erreur = '';
    try {
      final c = await widget.portefeuille.revendre(
        widget.evenement,
        widget.commande,
        widget.siege,
      );
      if (mounted) Navigator.of(context).pop(c);
      return;
    } on Refus catch (r) {
      erreur = r.message;
    } catch (_) {
      erreur = tr('Pas de connexion. Réessayez dans un instant.');
    }
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    setState(() {
      _occupe = false;
      _erreur = erreur;
    });
  }

  Widget _ligne(String nom, String somme) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: Text(nom, style: texte(15))),
        const SizedBox(width: 12),
        Text(somme, style: texte(15, gras: true)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = widget.siege, r = s.revente!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Revendre mon billet'), style: titre(26)),
        const SizedBox(height: 6),
        Text(
          '${widget.evenement.nom} · ${placeDe(s)}',
          style: texte(14, couleur: C.doux),
        ),
        if (r.motif case final m?) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: C.poudre,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              tr('Votre dernière demande n’a pas abouti : {0}', [m]),
              style: texte(14),
            ),
          ),
        ],
        const SizedBox(height: 14),
        _ligne(tr('Vous l’avez payé'), francs(r.prix)),
        if (r.frais > 0)
          _ligne(tr('Frais de l’opérateur'), '− ${francs(r.frais)}'),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Divider(height: 1, color: C.trait),
        ),
        Row(
          children: [
            Expanded(child: Text(tr('Vous récupérez'), style: titre(18))),
            const SizedBox(width: 12),
            Text(francs(r.rend), style: titre(26, couleur: C.accent)),
          ],
        ),
        const SizedBox(height: 18),
        Fil([
          (
            vrai: true,
            nom: r.accord
                ? tr('8Tickets confirme, puis propose votre place')
                : tr('Votre place est proposée'),
            detail: tr(
              'Les acheteurs la voient à {0}, frais de revente compris.',
              [francs(r.total)],
            ),
          ),
          (
            vrai: true,
            nom: tr('Si elle est achetée'),
            detail: tr('Votre billet s’arrête et nous vous remboursons.'),
          ),
          (
            vrai: true,
            nom: tr('Si elle ne part pas'),
            detail: tr(
              'Après le {0}, votre billet reste à vous et marche à l’entrée.',
              [jusquA(r.fin)],
            ),
          ),
        ]),
        if (_erreur.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _erreur,
                style: texte(14, gras: true, couleur: C.accent),
              ),
            ),
          ),
        const SizedBox(height: 6),
        Bouton(
          r.accord ? tr('Demander la revente') : tr('Mettre en vente'),
          onTap: _occupe ? null : () => unawaited(_envoyer()),
        ),
        const SizedBox(height: 10),
        Bouton(
          tr('Garder mon billet'),
          clair: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// Des étapes reliées par un trait : pleines quand elles sont faites.
class Fil extends StatelessWidget {
  const Fil(this.etapes, {super.key});
  final List<({bool vrai, String nom, String detail})> etapes;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, e) in etapes.indexed)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 12,
                child: Column(
                  children: [
                    const SizedBox(height: 5),
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: e.vrai ? C.rouge : null,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: e.vrai ? C.rouge : C.voile(0x55),
                          width: 2,
                        ),
                      ),
                    ),
                    if (i < etapes.length - 1)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.only(top: 4),
                          color: C.trait,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.nom, style: texte(15, gras: true)),
                      Text(e.detail, style: texte(13.5, couleur: C.doux)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// Où en est la revente d'une place, et de quoi la retirer.
class SuiviRevente extends StatefulWidget {
  const SuiviRevente(
    this.portefeuille,
    this.evenement,
    this.commande,
    this.siege, {
    super.key,
    this.fait,
  });
  final Portefeuille portefeuille;
  final Evenement evenement;
  final Commande commande;
  final Siege siege;

  /// Reçoit la commande une fois la place retirée.
  final ValueChanged<Commande?>? fait;

  @override
  State<SuiviRevente> createState() => _SuiviReventeState();
}

class _SuiviReventeState extends State<SuiviRevente> {
  bool _occupe = false;
  String _erreur = '';

  Future<void> _retirer() async {
    setState(() {
      _occupe = true;
      _erreur = '';
    });
    var erreur = '';
    try {
      final c = await widget.portefeuille.retirerRevente(
        widget.evenement,
        widget.commande,
        widget.siege,
      );
      if (mounted) widget.fait?.call(c);
    } on Refus catch (r) {
      erreur = r.message;
    } catch (_) {
      erreur = tr('Pas de connexion. Réessayez dans un instant.');
    }
    if (!mounted) return;
    setState(() {
      _occupe = false;
      _erreur = erreur;
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.siege.revente!, demande = r.etat == EtatRevente.demandee;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(r.mot, style: titre(20)),
        const SizedBox(height: 3),
        Text(placeDe(widget.siege), style: texte(13.5, couleur: C.doux)),
        const SizedBox(height: 14),
        Fil([
          (
            vrai: true,
            nom: demande ? tr('Demande envoyée') : tr('Mise en vente'),
            detail: r.depuis == null ? '' : dateLongue(r.depuis!),
          ),
          (
            vrai: !demande,
            nom: tr('Proposée aux acheteurs'),
            detail: demande
                ? tr('Nous vérifions votre demande')
                : tr('à {0}, frais de revente compris', [francs(r.total)]),
          ),
          (
            vrai: false,
            nom: r.etat == EtatRevente.enAchat
                ? tr('Un acheteur est en train de payer')
                : tr('Achetée : vous récupérez {0}', [francs(r.rend)]),
            detail: tr('Fin des reventes : {0}', [jusquA(r.fin)]),
          ),
        ]),
        Text(
          tr('Tant qu’il n’est pas acheté, votre billet reste valable.'),
          style: texte(13.5, couleur: C.doux),
        ),
        if (_erreur.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _erreur,
                style: texte(14, gras: true, couleur: C.accent),
              ),
            ),
          ),
        if (r.etat != EtatRevente.enAchat) ...[
          const SizedBox(height: 14),
          Bouton(
            tr('Retirer de la vente'),
            clair: true,
            onTap: _occupe ? null : () => unawaited(_retirer()),
          ),
        ],
      ],
    );
  }
}

/// Le suivi dans une feuille, depuis le billet. Rend la commande si elle a changé.
Future<Commande?> suivreRevente(
  BuildContext context,
  Portefeuille p,
  Evenement e,
  Commande c,
  Siege s,
) => feuille<Commande>(
  context,
  Builder(
    builder: (context) =>
        SuiviRevente(p, e, c, s, fait: (c) => Navigator.of(context).pop(c)),
  ),
);

/// Sous un billet : être remboursé, revendre, donner, ou suivre une demande.
/// Les reventes en cours ont leur onglet.
class Empechement extends StatelessWidget {
  const Empechement(
    this.portefeuille,
    this.evenement,
    this.commande, {
    super.key,
    required this.envoyer,
  });
  final Portefeuille portefeuille;
  final Evenement evenement;
  final Commande commande;

  /// Ouvre les billets, où chacun s'envoie. Vide quand ils ne s'envoient pas.
  final VoidCallback? envoyer;

  static bool utile(Commande c) => c.sieges.any(
    (s) =>
        s.envoye == null &&
        (s.revente?.etat == EtatRevente.possible ||
            _aRembourser(s) ||
            s.enDemande),
  );

  static bool _aRembourser(Siege s) => s.assurance?.demandable ?? false;

  Widget _cadre(Widget contenu) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: C.carte,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: C.voile(0x1F), width: 1.5),
    ),
    child: contenu,
  );

  @override
  Widget build(BuildContext context) {
    final assures = [...commande.sieges.where(_aRembourser)],
        revend = commande.sieges.any(
          (s) => s.revente?.etat == EtatRevente.possible,
        );
    return Column(
      children: [
        for (final s in commande.sieges)
          if (s.enDemande)
            _cadre(
              SuiviDemande(
                portefeuille,
                evenement,
                commande,
                s,
                key: ValueKey(s.assurance!.ref),
              ),
            ),
        if (assures.isNotEmpty || revend)
          _cadre(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr('Un empêchement ?'), style: titre(19)),
                const SizedBox(height: 4),
                Text(
                  assures.isNotEmpty
                      ? _promesse(assures)
                      : envoyer == null
                      ? tr('Revendez votre billet ici.')
                      : tr(
                          'Revendez votre billet ici, ou envoyez-le à un ami.',
                        ),
                  style: texte(14, couleur: C.doux),
                ),
                if (assures.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Bouton(
                    tr('Demander le remboursement'),
                    onTap: () => unawaited(
                      demanderRemboursement(
                        context,
                        portefeuille,
                        evenement,
                        commande,
                      ),
                    ),
                  ),
                ],
                if (revend || envoyer != null) ...[
                  SizedBox(height: assures.isEmpty ? 14 : 10),
                  Row(
                    spacing: 10,
                    children: [
                      if (revend)
                        Expanded(
                          child: Bouton(
                            tr('Revendre'),
                            clair: true,
                            onTap: () => unawaited(
                              revendre(
                                context,
                                portefeuille,
                                evenement,
                                commande,
                              ),
                            ),
                          ),
                        ),
                      if (envoyer != null)
                        Expanded(
                          child: Bouton(
                            tr('Envoyer'),
                            clair: true,
                            onTap: envoyer,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  static String _promesse(List<Siege> l) {
    final a = l.first.assurance!;
    if (l.length > 1) {
      return tr(
        'Vos billets sont assurés. Si votre cas est couvert, vous récupérez leur prix.',
      );
    }
    return a.motif == null
        ? tr(
            'Votre billet est assuré. Si votre cas est couvert, vous récupérez {0}.',
            [francs(a.montant)],
          )
        : tr('Votre dernière demande n’a pas abouti : {0}', [a.motif]);
  }
}

// ---------- Celui qui achète ----------
/// Un billet rendu par un spectateur, confirmé par 8Tickets.
class Offre {
  Offre.lire(Map<String, dynamic> j)
    : id = j['id'] as String,
      evenement = j['event'] as String?,
      siege = Siege.lire({
        'id': j['seat'],
        'category': j['category'],
        'entrance': j['entrance'],
      }),
      prix = (j['priceXof'] as num).toInt(),
      frais = (j['feeXof'] as num).toInt(),
      total = (j['totalXof'] as num).toInt();
  final String id;

  /// Son événement, dans la liste de tout le site.
  final String? evenement;
  final Siege siege;
  final int prix, frais, total;
}

String nombreDeBillets(int n) =>
    n > 1 ? tr('{0} billets', [n]) : tr('1 billet');

/// Prendre une place en revente, puis la payer.
mixin AchatRevente<T extends StatefulWidget> on State<T> {
  Service get service;

  /// Relit les billets encore à prendre.
  Future<void> relire();

  bool occupe = false;
  String erreur = '';

  Map<String, Commande> get _enCours => service.portefeuille.enCours;

  /// La place déjà réservée par cet acheteur, s'il est revenu en arrière.
  Commande? gardee(Evenement e) {
    final c = _enCours[e.slug];
    return c != null && c.revente && c.tenue ? c : null;
  }

  Future<void> prendre(Evenement e, Offre o) async {
    if (occupe) return;
    setState(() {
      occupe = true;
      erreur = '';
    });
    var souci = '';
    Commande? c;
    try {
      c = await service.prendreRevente(
        e.slug,
        o.id,
        remplace: _enCours[e.slug]?.jeton,
      );
      _enCours[e.slug] = c;
    } on Refus catch (r) {
      souci = r.message;
    } catch (_) {
      souci = tr('Pas de connexion. Réessayez dans un instant.');
    }
    if (!mounted) return;
    setState(() {
      occupe = false;
      erreur = souci;
    });
    if (c != null) return payer(e, c);
    HapticFeedback.heavyImpact();
    await relire();
  }

  Future<void> payer(Evenement e, Commande c) async {
    final fini = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PagePaiement(
          e,
          commande: c,
          places: [_etiquette(c.sieges.first)],
          service: service,
        ),
      ),
    );
    if (!mounted) return;
    setState(
      () => erreur = fini ?? false
          ? tr('Le temps est écoulé : la place n’est plus gardée.')
          : '',
    );
    await relire();
  }

  static String _etiquette(Siege s) => s.id.startsWith('Libre ')
      ? '1 × ${s.categorie}'
      : s.id.replaceAll('-', '·').replaceAll('/', ' ');
}

/// Les billets en revente d'un événement. Rien ne s'affiche s'il n'y en a pas.
/// `ligne` : un seul bouton, qui ouvre la liste.
class Reventes extends StatefulWidget {
  const Reventes(
    this.evenement, {
    super.key,
    required this.service,
    this.ligne = false,
  });
  final Evenement evenement;
  final Service service;
  final bool ligne;

  @override
  State<Reventes> createState() => _ReventesState();
}

class _ReventesState extends State<Reventes> with AchatRevente<Reventes> {
  @override
  Service get service => widget.service;

  static const _montrees = 3;
  List<Offre> _offres = [];
  bool _tout = false;
  Timer? _releve;

  @override
  void initState() {
    super.initState();
    unawaited(relire());
    _releve = Timer.periodic(const Duration(seconds: 20), (_) {
      if (ModalRoute.of(context)?.isCurrent ?? false) unawaited(relire());
    });
  }

  @override
  void dispose() {
    _releve?.cancel();
    super.dispose();
  }

  @override
  Future<void> relire() async {
    try {
      final l = await widget.service.reventes(widget.evenement.slug);
      if (mounted) setState(() => _offres = l);
    } catch (_) {
      // Sans réseau, ou sur un site plus ancien : il n'y a rien à proposer.
    }
  }

  @override
  Widget build(BuildContext context) {
    final prise = gardee(widget.evenement), n = _offres.length;
    if (n == 0 && prise == null && erreur.isEmpty) return const SizedBox();
    if (widget.ligne) {
      if (n == 0) return const SizedBox();
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Bouton(
          tr('{0} en revente, dès {1}', [
            nombreDeBillets(n),
            francs(_offres.first.total),
          ]),
          clair: true,
          icone: Icone.fleche,
          onTap: () => unawaited(
            feuille<void>(
              context,
              Reventes(widget.evenement, service: widget.service),
            ),
          ),
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: C.poudre,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            n > 0
                ? tr('{0} en revente', [nombreDeBillets(n)])
                : tr('Billet en revente'),
            style: titre(21),
          ),
          const SizedBox(height: 4),
          Text(
            n > 1
                ? tr(
                    'Rendus par des spectateurs qui ne peuvent plus venir. Un nouveau billet est créé pour vous.',
                  )
                : tr(
                    'Rendu par un spectateur qui ne peut plus venir. Un nouveau billet est créé pour vous.',
                  ),
            style: texte(13.5, couleur: C.doux),
          ),
          if (erreur.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  erreur,
                  style: texte(14, gras: true, couleur: C.accent),
                ),
              ),
            ),
          if (prise != null)
            _carte(
              prise.sieges.first,
              prise.total,
              tr('Cette place est gardée pour vous.'),
              tr('Continuer'),
              () => unawaited(payer(widget.evenement, prise)),
            ),
          for (final o in _tout ? _offres : _offres.take(_montrees))
            _carte(
              o.siege,
              o.total,
              o.frais > 0
                  ? tr('Billet {0} + frais de revente {1}', [
                      francs(o.prix),
                      francs(o.frais),
                    ])
                  : tr('Au prix de départ'),
              tr('Prendre cette place'),
              occupe ? null : () => unawaited(prendre(widget.evenement, o)),
            ),
          if (!_tout && n > _montrees)
            Appui(
              onTap: () => setState(() => _tout = true),
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  tr('Voir les {0} billets', [n]),
                  textAlign: TextAlign.center,
                  style: texte(15, gras: true, couleur: C.accent),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _carte(
    Siege s,
    int total,
    String detail,
    String bouton,
    VoidCallback? onTap,
  ) {
    final (bloc, place) = s.ou;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.carte,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(s.categorie, style: titre(17))),
              const SizedBox(width: 12),
              Text(francs(total), style: titre(19, couleur: C.accent)),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            s.id.startsWith('Libre ') ? place : '$bloc, $place',
            style: texte(14),
          ),
          Text(detail, style: texte(12.5, couleur: C.doux)),
          const SizedBox(height: 12),
          Bouton(bouton, onTap: onTap),
        ],
      ),
    );
  }
}
