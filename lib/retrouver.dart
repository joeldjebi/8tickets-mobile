import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'billet.dart';
import 'briques.dart';
import 'portefeuille.dart';
import 'service.dart';
import 'theme.dart';
import 'langue.dart';
import 'verrou.dart';

/// Nouveau téléphone, app effacée : on retrouve ses billets avec un code reçu par e-mail.
/// Un numéro ou une adresse ne suffit jamais à les afficher.
class PageRetrouver extends StatefulWidget {
  const PageRetrouver({super.key, required this.service});
  final Service service;

  @override
  State<PageRetrouver> createState() => _PageRetrouverState();
}

class _PageRetrouverState extends State<PageRetrouver> {
  final _contact = TextEditingController(), _code = TextEditingController();
  final _focus = FocusNode();
  Recherche? _recherche;
  String _erreur = '';
  bool _occupe = false;

  @override
  void dispose() {
    _contact.dispose();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _faire(Future<void> Function() quoi) async {
    if (_occupe) return;
    setState(() {
      _occupe = true;
      _erreur = '';
    });
    var erreur = '';
    try {
      await quoi();
    } on Refus catch (r) {
      erreur = r.message;
    } catch (_) {
      erreur = tr('Pas de connexion. Réessayez dans un instant.');
    }
    if (!mounted) return;
    if (erreur.isNotEmpty) HapticFeedback.heavyImpact();
    setState(() {
      _occupe = false;
      _erreur = erreur;
    });
  }

  Future<void> _envoyer() => _faire(() async {
    final c = _contact.text.trim();
    if (c.isEmpty) throw Refus(tr('Entrez votre e-mail ou votre numéro.'), 0);
    final r = await widget.service.rechercher(c);
    if (!mounted) return;
    _code.clear();
    setState(() => _recherche = r);
  });

  Future<void> _ouvrir() => _faire(() async {
    if (_code.text.length < 6) {
      throw Refus(tr('Entrez les 6 chiffres du code.'), 0);
    }
    final p = widget.service.portefeuille;
    final List<Achat> trouves;
    try {
      trouves = await p.retrouver(_recherche!.id, _code.text);
    } on Refus {
      _code.clear();
      _focus.requestFocus();
      rethrow;
    }
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    p.onglet.value = 1;
    final nav = Navigator.of(context);
    if (trouves.length != 1 || !trouves.first.commande.payee) return nav.pop();
    final a = trouves.first;
    nav.pushReplacement(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => Protege(
          p.verrou,
          libre: true,
          child: PageBillet(
            evenement: a.evenement,
            commande: a.commande,
            portefeuille: p,
          ),
        ),
      ),
    );
  });

  @override
  Widget build(BuildContext context) {
    final r = _recherche;
    return AnnotatedRegion(
      value: C.barres,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                child: Appui(
                  label: r == null ? tr('Fermer') : tr('Retour'),
                  creux: .9,
                  onTap: r == null
                      ? () => Navigator.of(context).pop()
                      : () => setState(() {
                          _recherche = null;
                          _erreur = '';
                        }),
                  child: Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: C.carte,
                      shape: BoxShape.circle,
                      border: Border.all(color: C.voile(0x22), width: 1.5),
                    ),
                    child: Dessin(
                      r == null ? Icone.croix : Icone.retour,
                      couleur: C.vin,
                      trait: 2.4,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                  child: AnimatedSwitcher(
                    duration: Duration(milliseconds: calme(context) ? 0 : 450),
                    switchInCurve: douceur,
                    transitionBuilder: (page, k) => FadeTransition(
                      opacity: k,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(.12, 0),
                          end: Offset.zero,
                        ).animate(k),
                        child: page,
                      ),
                    ),
                    layoutBuilder: (page, anciennes) => Stack(
                      alignment: Alignment.topCenter,
                      children: [...anciennes, ?page],
                    ),
                    child: r == null ? _demande() : _saisie(r),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Deux billets qui flottent, l'un derrière l'autre.
  Widget _image(Icone icone) => ExcludeSemantics(
    child: Center(
      child: SizedBox(
        height: 130,
        width: 200,
        child: Boucle(
          secondes: 3,
          dessine: (k, _) => Stack(
            alignment: Alignment.center,
            children: [
              for (final (angle, fond, encre) in [
                (-.2 - .05 * k, C.rose, null),
                (.06 + .05 * k, C.rouge, Colors.white),
              ])
                Transform.translate(
                  offset: Offset(0, encre == null ? 4 * k : -6 * k),
                  child: Transform.rotate(
                    angle: angle,
                    child: Container(
                      width: 138,
                      height: 86,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: fond,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x402A060C),
                            blurRadius: 22,
                            offset: Offset(0, 12),
                          ),
                        ],
                      ),
                      child: encre == null
                          ? null
                          : Dessin(icone, taille: 44, couleur: encre),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _page(
    String cle, {
    required Icone icone,
    required String nom,
    required String phrase,
    required Widget champ,
    required String bouton,
    required VoidCallback suite,
    Widget? fin,
  }) => Column(
    key: ValueKey(cle),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _image(icone),
      const SizedBox(height: 18),
      Semantics(header: true, child: Text(nom, style: titre(32))),
      const SizedBox(height: 10),
      Text(phrase, style: texte(16, couleur: C.doux)),
      const SizedBox(height: 22),
      champ,
      const SizedBox(height: 18),
      SizedBox(
        width: double.infinity,
        child: Bouton(
          _occupe ? tr('Un instant…') : bouton,
          onTap: _occupe ? null : suite,
        ),
      ),
      ?fin,
    ],
  );

  Widget _demande() => _page(
    'demande',
    icone: Icone.billet,
    nom: tr('Mettre un billet sur ce téléphone'),
    phrase: tr(
      'Entrez l’e-mail ou le numéro de l’achat. Un ami vous a envoyé un billet ? Entrez l’e-mail où vous l’avez reçu.',
    ),
    champ: Champ(
      controle: _contact,
      label: tr('E-mail ou numéro de téléphone'),
      indice: tr('E-mail ou numéro'),
      erreur: _erreur,
      change: (_) => _erreur.isEmpty ? null : setState(() => _erreur = ''),
      valider: _envoyer,
    ),
    bouton: tr('Recevoir le code'),
    suite: _envoyer,
    fin: Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Text(
        tr('Un billet que vous avez envoyé ne revient pas ici.'),
        style: texte(13.5, couleur: C.doux),
      ),
    ),
  );

  Widget _saisie(Recherche r) {
    final ou = r.adresses.join(tr(' et '));
    return _page(
      'code',
      icone: Icone.cadenas,
      nom: tr('Entrez le code'),
      phrase: r.sure
          ? tr(
              'Nous l’avons envoyé à {0}. Regardez aussi dans les indésirables.',
              [ou],
            )
          : tr(
              'Si des billets à venir sont liés à {0}, le code vient d’y être envoyé. Regardez aussi dans les indésirables.',
              [ou],
            ),
      champ: _cases(),
      bouton: tr('Voir mes billets'),
      suite: _ouvrir,
      fin: Center(
        child: Appui(
          onTap: _occupe ? null : _envoyer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              tr('Renvoyer un code'),
              style: texte(15, gras: true, couleur: C.accent),
            ),
          ),
        ),
      ),
    );
  }

  /// Six cases, avec un vrai champ invisible par-dessus : le clavier peut proposer le code.
  Widget _cases() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Stack(
        children: [
          ExcludeSemantics(
            child: ListenableBuilder(
              listenable: Listenable.merge([_code, _focus]),
              builder: (_, _) => Row(
                spacing: 8,
                children: [
                  for (var i = 0; i < 6; i++)
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: C.poudre,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            width: 2,
                            color: _erreur.isNotEmpty
                                ? C.accent
                                : _focus.hasFocus && i == _code.text.length
                                ? C.vin
                                : Colors.transparent,
                          ),
                        ),
                        child: Text(
                          i < _code.text.length ? _code.text[i] : '',
                          textScaler: TextScaler.noScaling,
                          style: titre(28),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              alwaysIncludeSemantics: true,
              child: Semantics(
                label: tr('Code à 6 chiffres'),
                child: TextField(
                  controller: _code,
                  focusNode: _focus,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  scrollPadding: const EdgeInsets.all(130),
                  onChanged: (v) {
                    if (_erreur.isNotEmpty) setState(() => _erreur = '');
                    if (v.length == 6) _ouvrir();
                  },
                ),
              ),
            ),
          ),
        ],
      ),
      if (_erreur.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _erreur,
              style: texte(13.5, gras: true, couleur: C.accent),
            ),
          ),
        ),
    ],
  );
}
