import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'briques.dart';
import 'service.dart';
import 'theme.dart';
import 'langue.dart';

/// Une feuille avec un seul champ : l'e-mail d'un ami, ou un code reçu.
/// Elle se ferme quand `suite` réussit ; un refus du site s'affiche sous le champ.
Future<void> demander(
  BuildContext context, {
  required String titre,
  required String phrase,
  required String nom,
  required String bouton,
  required Future<void> Function(String) suite,
  bool chiffres = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: C.carte,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _Feuille(titre, phrase, nom, bouton, suite, chiffres),
);

class _Feuille extends StatefulWidget {
  const _Feuille(
    this.titre,
    this.phrase,
    this.nom,
    this.bouton,
    this.suite,
    this.chiffres,
  );
  final String titre, phrase, nom, bouton;
  final Future<void> Function(String) suite;
  final bool chiffres;

  @override
  State<_Feuille> createState() => _FeuilleState();
}

class _FeuilleState extends State<_Feuille> {
  final _champ = TextEditingController();
  String _erreur = '';
  bool _occupe = false;

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (_occupe) return;
    final v = _champ.text.trim();
    var erreur = widget.chiffres
        ? (v.length < 6 ? tr('Entrez les 6 chiffres du code.') : '')
        : emailValide(v)
        ? ''
        : tr('Cette adresse n’est pas complète.');
    if (erreur.isEmpty) {
      setState(() {
        _occupe = true;
        _erreur = '';
      });
      try {
        await widget.suite(v);
        if (mounted) Navigator.of(context).pop();
        return;
      } on Refus catch (r) {
        erreur = r.message;
      } catch (_) {
        erreur = tr('Pas de connexion. Réessayez dans un instant.');
      }
    }
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    setState(() {
      _occupe = false;
      _erreur = erreur;
    });
  }

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder bord(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c, width: 2),
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        24,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.titre, style: titre(26)),
          const SizedBox(height: 8),
          Text(widget.phrase, style: texte(15, couleur: C.doux)),
          const SizedBox(height: 18),
          Text(widget.nom, style: texte(14, gras: true)),
          const SizedBox(height: 7),
          TextField(
            controller: _champ,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textAlign: widget.chiffres ? TextAlign.center : TextAlign.start,
            style: widget.chiffres
                ? titre(28).copyWith(letterSpacing: 8)
                : texte(17, gras: true),
            keyboardType: widget.chiffres
                ? TextInputType.number
                : TextInputType.emailAddress,
            autofillHints: widget.chiffres
                ? const [AutofillHints.oneTimeCode]
                : null,
            inputFormatters: widget.chiffres
                ? [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ]
                : null,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.all(17),
              enabledBorder: bord(C.voile(0x22)),
              focusedBorder: bord(C.vin),
            ),
            onChanged: (_) {
              if (_erreur.isNotEmpty) setState(() => _erreur = '');
            },
            onSubmitted: (_) => _valider(),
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
          const SizedBox(height: 18),
          Bouton(widget.bouton, onTap: _occupe ? null : _valider),
        ],
      ),
    );
  }
}
