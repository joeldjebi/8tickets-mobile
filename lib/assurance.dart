import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'briques.dart';
import 'commande.dart';
import 'evenement.dart';
import 'langue.dart';
import 'portefeuille.dart';
import 'revente.dart';
import 'service.dart';
import 'talon.dart';
import 'theme.dart';

// ---------- Avant de payer ----------
/// Assurer ses billets. Jamais allumé d'avance.
class CarteAssurance extends StatefulWidget {
  const CarteAssurance(
    this.commande, {
    super.key,
    required this.service,
    required this.fait,
  });
  final Commande commande;
  final Service service;

  /// Reçoit la commande et son nouveau prix.
  final ValueChanged<Commande> fait;

  @override
  State<CarteAssurance> createState() => _CarteAssuranceState();
}

class _CarteAssuranceState extends State<CarteAssurance> {
  bool _occupe = false;
  String _erreur = '';

  Future<void> _basculer() async {
    setState(() {
      _occupe = true;
      _erreur = '';
    });
    HapticFeedback.selectionClick();
    var erreur = '';
    try {
      final c = await widget.service.assurer(
        widget.commande.jeton,
        !widget.commande.couverture!.oui,
      );
      if (mounted) widget.fait(c);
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
    final a = widget.commande.couverture!, s = a.places > 1;
    final nom = s
        ? tr('Assurer mes {0} billets', [a.places])
        : tr('Assurer mon billet');
    return AnimatedContainer(
      duration: Duration(milliseconds: calme(context) ? 0 : 250),
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: a.oui ? C.poudre : C.carte,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: a.oui ? C.accent : C.voile(0x1F), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            toggled: a.oui,
            child: Appui(
              label: nom,
              onTap: _occupe ? null : () => unawaited(_basculer()),
              child: Row(
                children: [
                  Expanded(child: Text(nom, style: titre(19))),
                  const SizedBox(width: 12),
                  ExcludeSemantics(
                    child: IgnorePointer(
                      child: CupertinoSwitch(
                        value: a.oui,
                        activeTrackColor: C.rouge,
                        onChanged: (_) {},
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              text: tr('Un empêchement ? Vous récupérez '),
              children: [
                TextSpan(
                  text: s
                      ? tr('100 % du prix des billets')
                      : tr('100 % du prix du billet'),
                  style: TextStyle(
                    color: C.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(text: tr(', soit {0}.', [francs(a.montant)])),
              ],
            ),
            style: texte(14),
          ),
          const SizedBox(height: 8),
          Text(
            tr('{0}, avec un justificatif. Proposé par {1}.', [
              [
                for (final (i, c) in a.cas.indexed)
                  i == 0
                      ? c.nom
                      : c.nom.replaceRange(0, 1, c.nom[0].toLowerCase()),
              ].join(', '),
              a.assureur,
            ]),
            style: texte(13.5, couleur: C.doux),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Appui(
                    onTap: () => unawaited(
                      feuille<void>(context, _Couvert(widget.commande)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        tr('Voir ce qui est couvert'),
                        style: texte(
                          14,
                        ).copyWith(decoration: TextDecoration.underline),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text('+ ${francs(a.prime)}', style: titre(17, couleur: C.accent)),
            ],
          ),
          Alerte(_erreur),
        ],
      ),
    );
  }
}

/// Une erreur en rouge ; rien quand tout va bien.
class Alerte extends StatelessWidget {
  const Alerte(this.mot, {super.key});
  final String mot;

  @override
  Widget build(BuildContext context) => mot.isEmpty
      ? const SizedBox()
      : Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Semantics(
            liveRegion: true,
            child: Text(mot, style: texte(14, gras: true, couleur: C.accent)),
          ),
        );
}

class _Couvert extends StatelessWidget {
  const _Couvert(this.commande);
  final Commande commande;

  @override
  Widget build(BuildContext context) {
    final a = commande.couverture!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Ce qui est couvert'), style: titre(26)),
        const SizedBox(height: 14),
        for (final c in a.cas)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.nom, style: texte(15, gras: true)),
                Text(c.preuve, style: texte(13.5, couleur: C.doux)),
              ],
            ),
          ),
        Divider(height: 20, color: C.trait),
        for (final mot in [
          tr('Demandez avant le {0}.', [jusquA(a.fin)]),
          tr('Les {0} d’assurance ne sont pas rendus.', [francs(a.prime)]),
          tr('Si vous envoyez ou revendez un billet, il n’est plus assuré.'),
          tr('Événement annulé : vous êtes remboursé même sans assurance.'),
        ])
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(mot, style: texte(14)),
          ),
        const SizedBox(height: 20),
        Bouton(tr('J’ai compris'), onTap: () => Navigator.of(context).pop()),
      ],
    );
  }
}

// ---------- Le justificatif ----------
enum SourcePiece { appareil, photos, fichier }

class Piece {
  const Piece(this.nom, this.octets);
  final String nom;
  final Uint8List octets;

  /// La limite du site.
  static const limite = 8 * 1024 * 1024;
}

/// Remplacé dans les vérifications automatiques.
Future<Piece?> Function(SourcePiece) prendrePiece = _prendrePiece;
Future<Piece?> _prendrePiece(SourcePiece d) async {
  final f = d == SourcePiece.fichier
      ? await openFile(
          acceptedTypeGroups: const [
            XTypeGroup(
              label: 'PDF',
              extensions: ['pdf'],
              mimeTypes: ['application/pdf'],
              uniformTypeIdentifiers: ['com.adobe.pdf'],
            ),
          ],
        )
      // Réduite ici : elle part vite, et l'écriture reste lisible.
      : await ImagePicker().pickImage(
          source: d == SourcePiece.appareil
              ? ImageSource.camera
              : ImageSource.gallery,
          maxWidth: 2400,
          maxHeight: 2400,
          imageQuality: 85,
          requestFullMetadata: false,
        );
  return f == null ? null : Piece(f.name, await f.readAsBytes());
}

// ---------- Après l'achat ----------
/// Demande le remboursement d'un billet assuré. Rend la commande si elle a changé.
Future<Commande?> demanderRemboursement(
  BuildContext context,
  Portefeuille p,
  Evenement e,
  Commande c, [
  Siege? place,
]) async {
  final possibles = [
    for (final s in c.sieges)
      if (s.assurance?.demandable ?? false) s,
  ];
  if (possibles.isEmpty) return null;
  final s =
      place ??
      (possibles.length == 1
          ? possibles.first
          : await feuille<Siege>(
              context,
              Laquelle(tr('Quel billet rembourser ?'), possibles),
            ));
  if (s == null || !await p.verrou.confirmer() || !context.mounted) return null;
  return Navigator.of(context).push<Commande>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PageDemande(p, e, c, s),
    ),
  );
}

/// « Que se passe-t-il ? » : le cas, le justificatif, ce qu'il récupère.
class PageDemande extends StatefulWidget {
  const PageDemande(
    this.portefeuille,
    this.evenement,
    this.commande,
    this.siege, {
    super.key,
  });
  final Portefeuille portefeuille;
  final Evenement evenement;
  final Commande commande;
  final Siege siege;

  @override
  State<PageDemande> createState() => _PageDemandeState();
}

class _PageDemandeState extends State<PageDemande> {
  Cas? _cas;
  Piece? _piece;
  bool _occupe = false;
  String _erreur = '', _erreurNom = '';
  final _nom = TextEditingController(), _note = TextEditingController();
  final _focusNom = FocusNode();

  @override
  void dispose() {
    _nom.dispose();
    _note.dispose();
    _focusNom.dispose();
    super.dispose();
  }

  Future<void> _joindre() async {
    final d = await feuille<SourcePiece>(
      context,
      Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Votre justificatif'), style: titre(26)),
            const SizedBox(height: 16),
            for (final (d, mot) in [
              (SourcePiece.appareil, tr('Prendre une photo')),
              (SourcePiece.photos, tr('Choisir une photo')),
              (SourcePiece.fichier, tr('Choisir un PDF')),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Bouton(
                  mot,
                  clair: true,
                  onTap: () => Navigator.of(context).pop(d),
                ),
              ),
          ],
        ),
      ),
    );
    if (d == null) return;
    var erreur = '';
    Piece? p;
    try {
      p = await prendrePiece(d);
    } catch (_) {
      erreur = d == SourcePiece.fichier
          ? tr('Ce fichier ne s’ouvre pas. Choisissez-en un autre.')
          : tr(
              'L’app n’a pas accès à vos photos. Autorisez-la dans les réglages du téléphone, ou choisissez un PDF.',
            );
    }
    if (p != null && p.octets.length > Piece.limite) {
      p = null;
      erreur = tr('Ce fichier est trop lourd : 8 Mo au maximum.');
    }
    if (!mounted) return;
    setState(() {
      _piece = p ?? _piece;
      _erreur = erreur;
    });
  }

  Future<void> _envoyer() async {
    final nom = _nom.text.trim();
    setState(() {
      _erreurNom = nom.length < 2
          ? tr('Entrez votre nom et votre prénom.')
          : '';
      _erreur = _cas == null
          ? tr('Dites ce qui se passe.')
          : _piece == null
          ? tr('Ajoutez votre justificatif.')
          : '';
    });
    if (_erreur.isNotEmpty || _erreurNom.isNotEmpty) {
      HapticFeedback.heavyImpact();
      if (_erreur.isEmpty) _focusNom.requestFocus();
      return;
    }
    setState(() => _occupe = true);
    var erreur = '';
    try {
      final c = await widget.portefeuille.demanderRemboursement(
        widget.evenement,
        widget.commande,
        widget.siege,
        cas: _cas!.code,
        piece: _piece!,
        nom: nom,
        note: _note.text.trim(),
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

  Widget _choix(Cas c) {
    final ici = c.code == _cas?.code;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: ici,
        child: Appui(
          creux: .98,
          onTap: () => setState(() {
            _cas = c;
            _erreur = '';
          }),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: ici ? C.poudre : C.carte,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: ici ? C.accent : C.voile(0x22),
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: C.carte,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ici ? C.rouge : C.voile(0x55),
                      width: ici ? 7 : 2,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(c.dit, style: texte(15.5, gras: true))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.siege.assurance!;
    return AnnotatedRegion(
      value: C.barres,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            children: [
              Text(tr('Que se passe-t-il ?'), style: titre(28)),
              const SizedBox(height: 6),
              Text(
                '${widget.evenement.nom} · ${placeDe(widget.siege)}',
                style: texte(14, couleur: C.doux),
              ),
              const SizedBox(height: 20),
              for (final c in a.cas) _choix(c),
              const SizedBox(height: 14),
              Text(tr('Votre justificatif'), style: titre(20)),
              const SizedBox(height: 10),
              Appui(
                creux: .98,
                onTap: _occupe ? null : () => unawaited(_joindre()),
                child: CustomPaint(
                  painter: _Pointille(C.voile(0x40)),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _piece?.nom ??
                                    _cas?.preuve ??
                                    tr('Une photo ou un PDF'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: texte(15, gras: true),
                              ),
                              Text(
                                tr('Seule l’assurance le voit'),
                                style: texte(13.5, couleur: C.doux),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _piece == null ? tr('Ajouter') : tr('Changer'),
                          style: texte(
                            14.5,
                          ).copyWith(decoration: TextDecoration.underline),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Champ(
                controle: _nom,
                focus: _focusNom,
                label: tr('Votre nom et prénom'),
                indice: tr('Votre nom et prénom'),
                clavier: TextInputType.name,
                remplissage: const [AutofillHints.name],
                erreur: _erreurNom,
                change: (_) {
                  if (_erreurNom.isNotEmpty) setState(() => _erreurNom = '');
                },
              ),
              const SizedBox(height: 10),
              Champ(
                controle: _note,
                label: tr('Un détail à ajouter (facultatif)'),
                indice: tr('Un détail à ajouter (facultatif)'),
                clavier: TextInputType.text,
                remplissage: const [],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Divider(height: 1, color: C.trait),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(tr('Si c’est accepté'), style: titre(18)),
                  ),
                  const SizedBox(width: 12),
                  Text(francs(a.montant), style: titre(26, couleur: C.accent)),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                tr(
                  'Votre billet s’arrêtera. Les {0} d’assurance ne sont pas rendus.',
                  [francs(a.prime)],
                ),
                style: texte(14, couleur: C.doux),
              ),
              const SizedBox(height: 14),
              Alerte(_erreur),
              Bouton(
                _occupe ? tr('Envoi en cours…') : tr('Envoyer ma demande'),
                onTap: _occupe ? null : () => unawaited(_envoyer()),
              ),
              const SizedBox(height: 10),
              Bouton(
                tr('Garder mon billet'),
                clair: true,
                onTap: _occupe ? null : () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pointille extends CustomPainter {
  const _Pointille(this.couleur);
  final Color couleur;

  @override
  void paint(Canvas canvas, Size taille) {
    final trait = Paint()
      ..color = couleur
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final tour = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & taille,
          const Radius.circular(18),
        ),
      );
    for (final m in tour.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, d + 6), trait);
      }
    }
  }

  @override
  bool shouldRepaint(_Pointille avant) => avant.couleur != couleur;
}

/// Où en est la demande, et de quoi l'annuler.
class SuiviDemande extends StatefulWidget {
  const SuiviDemande(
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
  final ValueChanged<Commande?>? fait;

  @override
  State<SuiviDemande> createState() => _SuiviDemandeState();
}

class _SuiviDemandeState extends State<SuiviDemande> {
  bool _occupe = false;
  String _erreur = '';

  Future<void> _annuler() async {
    setState(() {
      _occupe = true;
      _erreur = '';
    });
    var erreur = '';
    try {
      final c = await widget.portefeuille.annulerDemande(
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
    final a = widget.siege.assurance!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.commande.sieges.length > 1) ...[
          Text(placeDe(widget.siege), style: texte(13.5, couleur: C.doux)),
          const SizedBox(height: 12),
        ],
        Fil([
          (
            vrai: true,
            nom: tr('Demande envoyée'),
            detail: a.depuis == null ? '' : jusquA(a.depuis!),
          ),
          (
            vrai: false,
            nom: tr('Réponse de l’assurance'),
            detail: a.reponse == null
                ? ''
                : tr('Avant le {0}', [jusquA(a.reponse!)]),
          ),
          (
            vrai: false,
            nom: tr('Remboursement'),
            detail: tr('{0} sur le numéro qui a payé', [francs(a.montant)]),
          ),
        ]),
        Text(
          tr('En attendant la réponse, votre billet reste valable.'),
          style: texte(13.5, couleur: C.doux),
        ),
        Alerte(_erreur),
        const SizedBox(height: 14),
        Bouton(
          tr('Annuler ma demande'),
          clair: true,
          onTap: _occupe ? null : () => unawaited(_annuler()),
        ),
      ],
    );
  }
}

/// Le suivi dans une feuille, depuis le billet.
Future<Commande?> suivreDemande(
  BuildContext context,
  Portefeuille p,
  Evenement e,
  Commande c,
  Siege s,
) => feuille<Commande>(
  context,
  Builder(
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Votre demande'), style: titre(26)),
        const SizedBox(height: 14),
        SuiviDemande(p, e, c, s, fait: (c) => Navigator.of(context).pop(c)),
      ],
    ),
  ),
);

/// Plus aucun billet à montrer : l'assurance a tout remboursé.
class PageAcceptee extends StatelessWidget {
  const PageAcceptee(
    this.evenement,
    this.commande, {
    super.key,
    required this.portefeuille,
  });
  final Evenement evenement;
  final Commande commande;
  final Portefeuille portefeuille;

  @override
  Widget build(BuildContext context) {
    final l = commande.rembourses,
        somme = francs(l.fold(0, (n, a) => n + a.montant)),
        parti = l.every((a) => a.rendu),
        n = l.length;
    return AnnotatedRegion(
      value: C.barres,
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 70, 20, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 88,
                            height: 88,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: C.rouge,
                              shape: BoxShape.circle,
                            ),
                            child: const Dessin(
                              Icone.coche,
                              taille: 38,
                              trait: 3,
                              couleur: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          tr('Demande acceptée'),
                          textAlign: TextAlign.center,
                          style: titre(30),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          parti
                              ? tr(
                                  'Nous vous avons remboursé {0} sur le numéro qui a payé.',
                                  [somme],
                                )
                              : tr(
                                  'Vous récupérez {0} sur le numéro qui a payé.',
                                  [somme],
                                ),
                          textAlign: TextAlign.center,
                          style: texte(16),
                        ),
                        const SizedBox(height: 24),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: C.poudre,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Vignette(evenement),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(evenement.nom, style: titre(18)),
                                    const SizedBox(height: 2),
                                    Text(
                                      n > 1
                                          ? tr('{0} places', [n])
                                          : placeDe(commande.sieges.first),
                                      style: texte(13.5, couleur: C.doux),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    somme,
                                    style: titre(18, couleur: C.accent),
                                  ),
                                  Text(
                                    parti
                                        ? tr('remboursé')
                                        : tr('à rembourser'),
                                    style: texte(12.5, gras: true),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          [
                            n > 1
                                ? tr('Vos billets ne marchent plus.')
                                : tr('Votre billet ne marche plus.'),
                            if (!parti)
                              tr(
                                'Un e-mail vous préviendra quand l’argent est parti.',
                              ),
                          ].join(' '),
                          textAlign: TextAlign.center,
                          style: texte(14, couleur: C.doux),
                        ),
                        const SizedBox(height: 20),
                        Bouton(
                          tr('Voir l’agenda'),
                          onTap: () {
                            portefeuille.onglet.value = 0;
                            Navigator.of(context).popUntil((r) => r.isFirst);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 12,
                child: Appui(
                  label: tr('Fermer'),
                  onTap: () => Navigator.of(context).pop(),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: Dessin(Icone.croix, taille: 24, couleur: C.vin),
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
}
