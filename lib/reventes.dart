import 'dart:async';

import 'package:flutter/material.dart';

import 'briques.dart';
import 'commande.dart';
import 'evenement.dart';
import 'langue.dart';
import 'recherche.dart';
import 'revente.dart';
import 'service.dart';
import 'talon.dart';
import 'theme.dart';

/// « Bloc C, rang 1 · siège 12 ».
String ouDe(Siege s) {
  final (bloc, place) = s.ou;
  return s.id.startsWith('Libre ') ? place : '$bloc, $place';
}

final _bloc = RegExp(r'\b(?:bloc|block)\s+(\S+)');

/// Tous les mots s'y trouvent. « bloc c » vise ce bloc, pas tous les mots avec un c.
bool trouve(String demande, Evenement e, Siege s) {
  var mots = simple(demande).trim();
  final texte = simple(
    '${e.nom} ${e.genre} ${tr(e.genre)} ${e.description} ${e.lieu} ${e.commune} '
    '${e.organisateur} ${dateLongue(e.jour)} ${s.categorie} ${ouDe(s)}',
  ).replaceAll('block ', 'bloc ');
  final bloc = _bloc.firstMatch(mots);
  if (bloc != null) {
    if (!texte.contains(RegExp('\\bbloc ${RegExp.escape(bloc[1]!)}\\b'))) {
      return false;
    }
    mots = mots.replaceRange(bloc.start, bloc.end, ' ');
  }
  return mots.split(RegExp(r'\s+')).every(texte.contains);
}

enum Tri {
  moinsCher,
  plusCher,
  date;

  String get nom => switch (this) {
    moinsCher => tr('Moins cher d’abord'),
    plusCher => tr('Plus cher d’abord'),
    date => tr('Date la plus proche'),
  };
}

/// Tous les billets en revente, à chercher et à prendre.
class ListeReventes extends StatefulWidget {
  const ListeReventes(
    this.offres, {
    super.key,
    required this.evenements,
    required this.service,
    required this.relire,
    required this.ouvrir,
  });
  final List<(Evenement, Offre)> offres;
  final List<Evenement> evenements;
  final Service service;
  final Future<void> Function() relire;
  final ValueChanged<Evenement> ouvrir;

  @override
  State<ListeReventes> createState() => _ListeReventesState();
}

class _ListeReventesState extends State<ListeReventes>
    with AchatRevente<ListeReventes> {
  final _mots = TextEditingController();
  Tri _tri = Tri.moinsCher;
  Timer? _releve;

  @override
  Service get service => widget.service;
  @override
  Future<void> relire() => widget.relire();

  @override
  void initState() {
    super.initState();
    _releve = Timer.periodic(const Duration(seconds: 20), (_) {
      if (service.portefeuille.onglet.value == 0 &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        unawaited(relire());
      }
    });
  }

  @override
  void dispose() {
    _releve?.cancel();
    _mots.dispose();
    super.dispose();
  }

  Future<void> _trier() async {
    final t = await feuille<Tri>(
      context,
      Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Trier les billets'), style: titre(26)),
            const SizedBox(height: 16),
            for (final t in Tri.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Bouton(
                  t.nom,
                  clair: t != _tri,
                  onTap: () => Navigator.of(context).pop(t),
                ),
              ),
          ],
        ),
      ),
    );
    if (t != null && mounted) setState(() => _tri = t);
  }

  @override
  Widget build(BuildContext context) {
    final l = [
      for (final o in widget.offres)
        if (trouve(_mots.text, o.$1, o.$2.siege)) o,
    ];
    int prix((Evenement, Offre) a, (Evenement, Offre) b) =>
        a.$2.total.compareTo(b.$2.total);
    l.sort(switch (_tri) {
      Tri.moinsCher => prix,
      Tri.plusCher => (a, b) => prix(b, a),
      Tri.date => (a, b) {
        final d = a.$1.debut.compareTo(b.$1.debut);
        return d == 0 ? prix(a, b) : d;
      },
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Champ(
          controle: _mots,
          label: tr('Chercher un billet en revente'),
          indice: tr('Événement, artiste ou bloc'),
          effacer: tr('Effacer la recherche'),
          clavier: TextInputType.text,
          remplissage: const [],
          change: (_) => setState(() {}),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                tr('{0} en revente', [nombreDeBillets(l.length)]),
                style: texte(14.5, gras: true),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Appui(
                onTap: () => unawaited(_trier()),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        Text(
                          _tri.nom,
                          style: texte(14, gras: true, couleur: C.accent),
                        ),
                        const SizedBox(width: 5),
                        RotatedBox(
                          quarterTurns: 1,
                          child: Dessin(
                            Icone.chevron,
                            taille: 14,
                            couleur: C.accent,
                            trait: 2.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (erreur.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Semantics(
              liveRegion: true,
              child: Text(
                erreur,
                style: texte(14, gras: true, couleur: C.accent),
              ),
            ),
          ),
        for (final e in widget.evenements)
          if (gardee(e) case final c?)
            _carte(
              e,
              c.sieges.first,
              c.total,
              tr('Cette place est gardée pour vous.'),
              tr('Continuer'),
              () => unawaited(payer(e, c)),
            ),
        if (l.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 40, 10, 20),
            child: Column(
              children: [
                Text(
                  widget.offres.isEmpty
                      ? tr('Plus aucun billet en revente')
                      : tr('Aucun billet trouvé'),
                  textAlign: TextAlign.center,
                  style: titre(22),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.offres.isEmpty
                      ? tr('Revenez plus tard : il en arrive de nouveaux.')
                      : tr('Essayez un autre mot ou un autre bloc.'),
                  textAlign: TextAlign.center,
                  style: texte(15, couleur: C.doux),
                ),
              ],
            ),
          ),
        for (final (e, o) in l)
          _carte(
            e,
            o.siege,
            o.total,
            o.frais > 0 ? tr('tout compris') : tr('Au prix de départ'),
            tr('Prendre cette place'),
            occupe ? null : () => unawaited(prendre(e, o)),
          ),
      ],
    );
  }

  Widget _carte(
    Evenement e,
    Siege s,
    int total,
    String detail,
    String bouton,
    VoidCallback? onTap,
  ) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: C.carte,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: C.voile(0x1F), width: 1.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Appui(
          onTap: () => widget.ouvrir(e),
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
                      style: titre(18),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${dateCourte(e.jour)} · ${heure(e.debut)}',
                      style: texte(13, couleur: C.doux),
                    ),
                    Text(
                      '${s.categorie} · ${ouDe(s)}',
                      style: texte(13, gras: true),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Divider(height: 1, color: C.trait),
        ),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(francs(total), style: titre(21)),
                  ),
                  Text(detail, style: texte(12, couleur: C.doux)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              flex: 0,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .46,
                ),
                child: Appui(
                  onTap: onTap,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 46),
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: C.rouge.withValues(alpha: onTap == null ? .5 : 1),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        bouton,
                        style: titre(15, couleur: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
