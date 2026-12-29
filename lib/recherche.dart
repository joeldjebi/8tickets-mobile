import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';

import 'briques.dart';
import 'evenement.dart';
import 'fiche.dart';
import 'service.dart';
import 'sortie.dart';
import 'theme.dart';
import 'langue.dart';

const _avec = 'àâäáãçéèêëîïíôöóõùûüúñ’', _sans = 'aaaaaceeeeiiioooouuuun ';

/// Sans accents ni majuscules : « theatre » trouve « Théâtre ».
String simple(String s) => s
    .toLowerCase()
    .replaceAll('œ', 'oe')
    .replaceAll("'", ' ')
    .split('')
    .map((c) => _avec.contains(c) ? _sans[_avec.indexOf(c)] : c)
    .join();

/// Tous les mots doivent s'y trouver, dans n'importe quel ordre.
List<Evenement> chercher(List<Evenement> liste, String demande) {
  final mots = simple(demande).split(RegExp(r'\s+'))..remove('');
  return [
    for (final e in liste)
      if (() {
        final t = simple(
          '${e.nom} ${e.genre} ${tr(e.genre)} ${e.lieu} ${e.commune} ${e.organisateur} ${dateLongue(e.jour)}',
        );
        return mots.every(t.contains);
      }())
        e,
  ];
}

class PageRecherche extends StatefulWidget {
  const PageRecherche(this.evenements, {super.key, required this.service});
  final List<Evenement> evenements;
  final Service service;

  @override
  State<PageRecherche> createState() => _PageRechercheState();
}

class _PageRechercheState extends State<PageRecherche> {
  final _mots = TextEditingController(), _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _mots.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final liste = chercher(widget.evenements, _mots.text);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 20, 10),
              child: Row(
                children: [
                  Appui(
                    label: tr('Fermer la recherche'),
                    creux: .9,
                    onTap: () => Navigator.of(context).pop(),
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: Center(
                        child: Dessin(Icone.retour, couleur: C.vin, trait: 2.4),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Champ(
                      controle: _mots,
                      focus: _focus,
                      label: tr('Rechercher une sortie'),
                      indice: tr('Artiste, salle, commune…'),
                      clavier: TextInputType.text,
                      remplissage: const [],
                      change: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: liste.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(30, 60, 30, 0),
                      child: Column(
                        children: [
                          Text(tr('Aucune sortie trouvée'), style: titre(22)),
                          const SizedBox(height: 8),
                          Text(
                            tr('Essayez un autre mot, une commune ou un mois.'),
                            textAlign: TextAlign.center,
                            style: texte(15, couleur: C.doux),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        20,
                        8,
                        20,
                        MediaQuery.paddingOf(context).bottom + 24,
                      ),
                      children: [
                        for (final (i, e) in liste.indexed)
                          Padding(
                            key: ValueKey(e.slug),
                            padding: const EdgeInsets.only(bottom: 16),
                            child: CarteSortie(
                              e,
                              rang: i,
                              vol: false,
                              date: true,
                              favoris: widget.service.favoris,
                              ouvrir: () => Navigator.of(context).push(
                                CupertinoPageRoute<void>(
                                  builder: (_) =>
                                      PageFiche(e, service: widget.service),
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
    );
  }
}
