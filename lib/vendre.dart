import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'briques.dart';
import 'commande.dart';
import 'evenement.dart';
import 'langue.dart';
import 'service.dart';
import 'sortie.dart';
import 'theme.dart';

// Partage, itinéraire, agenda, liste d'attente, lien de suivi et code promo :
// ce qui entoure l'achat, comme sur le site.

/// Le téléphone : panneau de partage, agenda, et liens du site qui ouvrent l'app.
const _canal = MethodChannel('8tickets/liens');

Future<bool> _telephone(String quoi, Map<String, Object?> avec) async {
  try {
    return await _canal.invokeMethod<bool>(quoi, avec) ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

Future<bool> _ouvrir(String adresse) => launchUrl(
  Uri.parse(adresse),
  mode: LaunchMode.externalApplication,
).catchError((_) => false);

String adresseDe(Evenement e) => '$site/evenement/${e.slug}';

String _endroit(Evenement e) =>
    tr('{0}, Côte d’Ivoire', ['${e.lieu}, ${e.commune}']);

String motPartage(Evenement e) =>
    '${e.nom}, ${tr('{0} à {1}', [langue == 'fr' ? dateLongue(e.debut).toLowerCase() : dateLongue(e.debut), heure(e.debut)])}, ${e.lieu}, ${e.commune}. ${adresseDe(e)}';

/// WhatsApp absent, la même adresse s'ouvre dans le navigateur.
Future<bool> surWhatsApp(Evenement e) =>
    _ouvrir('https://wa.me/?text=${Uri.encodeComponent(motPartage(e))}');

/// Le panneau du téléphone ; à défaut, le lien est copié. Vrai s'il l'a été.
Future<bool> partager(Evenement e) async {
  if (await _telephone('partager', {'texte': motPartage(e), 'titre': e.nom})) {
    return false;
  }
  await Clipboard.setData(ClipboardData(text: adresseDe(e)));
  return true;
}

Future<bool> itineraire(Evenement e) => _ouvrir(
  'https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(_endroit(e))}',
);

/// Android remplit une page de son agenda ; ailleurs, le site donne le fichier.
Future<bool> dansAgenda(Evenement e) async =>
    await _telephone('agenda', {
      'titre': e.nom,
      'lieu': _endroit(e),
      'note':
          '${tr('Ouverture des portes à {0}.', [heure(e.portes)])}\n${adresseDe(e)}',
      'debut': e.debut.millisecondsSinceEpoch,
    }) ||
    await _ouvrir(
      '$site/api/events/${Uri.encodeComponent(e.slug)}/calendar.ics',
    );

/// Un petit bouton rond et long, à plusieurs sur une ligne.
class Geste extends StatelessWidget {
  const Geste(this.icone, this.mot, {super.key, required this.onTap});
  final Icone icone;
  final String mot;
  final Future<bool> Function() onTap;

  @override
  Widget build(BuildContext context) => Appui(
    creux: .94,
    onTap: () async {
      final oui = await onTap();
      if (!oui && context.mounted) {
        dire(context, tr('Impossible à ouvrir ici.'));
      }
    },
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
      decoration: BoxDecoration(
        color: C.poudre,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Dessin(icone, taille: 18, trait: 2.2),
          const SizedBox(width: 8),
          Flexible(child: Text(mot, style: texte(14, gras: true))),
        ],
      ),
    ),
  );
}

class Gestes extends StatelessWidget {
  const Gestes(this.gestes, {super.key});
  final List<Widget> gestes;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 8, children: gestes);
}

// ---------- Liens du site ----------
/// `https://8tickets.com/evenement/<slug>?de=<code>` : la sortie, et le lien suivi.
({String slug, String? de})? lireLien(String? adresse) {
  final u = Uri.tryParse(adresse ?? '');
  if (u == null || u.host != Uri.parse(site).host) return null;
  final s = u.pathSegments;
  if (s.length < 2 || s.first != 'evenement' || s[1].isEmpty) return null;
  final de = u.queryParameters['de'];
  return (
    slug: s[1],
    de: de != null && RegExp(r'^[a-z0-9]{4,20}$').hasMatch(de) ? de : null,
  );
}

/// Un lien touché ouvre la sortie dans l'app, même si elle était fermée.
Future<void> suivreLiens(Service service) async {
  void aller(Object? adresse) {
    final l = lireLien(adresse as String?);
    if (l == null) return;
    if (l.de case final de?) unawaited(service.suivi.venir(l.slug, de));
    service.cloche.aller(l.slug);
  }

  _canal.setMethodCallHandler((appel) async {
    if (appel.method == 'lien') aller(appel.arguments);
  });
  try {
    aller(await _canal.invokeMethod<String>('depart'));
  } on PlatformException {
    // Rien à ouvrir.
  } on MissingPluginException {
    // Rien à ouvrir.
  }
}

/// Le lien qui a amené l'acheteur : le dernier compte, pendant sept jours.
class Suivi {
  Suivi(this._visite);
  final Future<void> Function(String code) _visite;
  static const _cle = 'liens-suivis', _duree = Duration(days: 7);

  Map<String, dynamic> _lire(SharedPreferences g) {
    try {
      final limite = DateTime.now().subtract(_duree).millisecondsSinceEpoch;
      return (jsonDecode(g.getString(_cle) ?? '{}') as Map<String, dynamic>)
        ..removeWhere((_, v) => ((v as Map)['t'] as num) < limite);
    } catch (_) {
      return {};
    }
  }

  Future<void> venir(String slug, String de) async {
    final g = await SharedPreferences.getInstance();
    await g.setString(
      _cle,
      jsonEncode({
        ..._lire(g),
        slug: {'c': de, 't': DateTime.now().millisecondsSinceEpoch},
      }),
    );
    try {
      await _visite(de);
    } catch (_) {
      // Une visite non comptée ne gêne pas l'acheteur.
    }
  }

  Future<String?> de(String slug) async {
    try {
      final v = _lire(await SharedPreferences.getInstance())[slug];
      return v == null ? null : (v as Map)['c'] as String;
    } catch (_) {
      return null;
    }
  }
}

// ---------- Liste d'attente ----------
/// Complet, ou vente fermée : un seul message dès qu'on peut acheter.
/// Par notification si le téléphone l'accepte, sinon par e-mail.
class Attente extends StatefulWidget {
  const Attente(this.evenement, {super.key, required this.service});
  final Evenement evenement;
  final Service service;

  static bool utile(Evenement e) =>
      e.annulation == null && (e.stock == Stock.none || !e.venteOuverte);

  @override
  State<Attente> createState() => _AttenteState();
}

class _AttenteState extends State<Attente> {
  late final _email = TextEditingController(
    text: widget.service.portefeuille.email,
  );
  bool _parEmail = false, _occupe = false, _fait = false;
  String _erreur = '';

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _inscrire() async {
    if (_occupe) return;
    final s = widget.service, email = _email.text.trim();
    if (_parEmail && !emailValide(email)) {
      return setState(() => _erreur = tr('Entrez votre adresse e-mail.'));
    }
    setState(() {
      _occupe = true;
      _erreur = '';
    });
    var erreur = '';
    try {
      if (_parEmail) {
        await s.portefeuille.retenir(email: email);
        await s.attendre(widget.evenement.slug, email: email);
      } else {
        final adresse = await s.cloche.demander()
            ? await s.push?.adresse()
            : null;
        if (adresse == null) {
          if (mounted) {
            setState(() {
              _parEmail = true;
              _occupe = false;
            });
          }
          return;
        }
        await s.attendre(widget.evenement.slug, adresse: adresse);
      }
      _fait = true;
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
    final complet = widget.evenement.stock == Stock.none;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: C.voile(0x1F), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _fait
                ? tr('C’est noté')
                : complet
                ? tr('C’est complet pour l’instant')
                : tr('La vente n’est pas ouverte'),
            style: titre(20),
          ),
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(
              _fait
                  ? tr(
                      'Vous recevrez un seul message, dès qu’on peut acheter. Rien n’est réservé : les premiers arrivés sont les premiers servis.',
                    )
                  : _parEmail
                  ? tr(
                      'Les notifications sont éteintes. Laissez votre e-mail pour être prévenu.',
                    )
                  : complet
                  ? tr('Nous vous prévenons si des places se libèrent.')
                  : tr('Nous vous prévenons quand elle ouvre.'),
              style: texte(14, couleur: C.doux),
            ),
          ),
          if (!_fait) ...[
            const SizedBox(height: 14),
            if (_parEmail) ...[
              Champ(
                controle: _email,
                effacer: tr('Effacer l’e-mail'),
                label: tr('Adresse e-mail'),
                indice: tr('Votre e-mail'),
                erreur: _erreur,
                change: (_) =>
                    _erreur.isEmpty ? null : setState(() => _erreur = ''),
                valider: () => unawaited(_inscrire()),
              ),
              const SizedBox(height: 12),
            ] else if (_erreur.isNotEmpty) ...[
              Text(_erreur, style: texte(14, gras: true, couleur: C.accent)),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              child: Bouton(
                tr('Prévenez-moi'),
                icone: Icone.cloche,
                onTap: _occupe ? null : () => unawaited(_inscrire()),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------- Code promo ----------
/// Écrire un code, ou retirer celui qui est appliqué. Le site calcule le prix.
class CodePromo extends StatefulWidget {
  const CodePromo(
    this.commande, {
    super.key,
    required this.service,
    required this.fait,
  });
  final Commande commande;
  final Service service;
  final ValueChanged<Commande> fait;

  static bool utile(Commande c) => c.promo != null || c.aDesCodes;

  @override
  State<CodePromo> createState() => _CodePromoState();
}

class _CodePromoState extends State<CodePromo> {
  final _code = TextEditingController();
  bool _occupe = false;
  String _erreur = '';

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _envoyer(String code) async {
    if (_occupe) return;
    setState(() {
      _occupe = true;
      _erreur = '';
    });
    var erreur = '';
    try {
      final c = await widget.service.promo(widget.commande.jeton, code);
      if (!mounted) return;
      _code.clear();
      FocusScope.of(context).unfocus();
      HapticFeedback.mediumImpact();
      widget.fait(c);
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

  void _appliquer() {
    final c = _code.text.trim();
    if (c.isEmpty) return setState(() => _erreur = tr('Entrez votre code.'));
    unawaited(_envoyer(c));
  }

  @override
  Widget build(BuildContext context) {
    final pris = widget.commande.promo;
    if (pris != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Code {0}', [pris]),
                  style: texte(14, gras: true),
                ),
              ),
              Text(
                '−\u00a0${francs(widget.commande.remise)}',
                style: texte(14, gras: true, couleur: C.accent),
              ),
            ],
          ),
          Appui(
            onTap: _occupe ? null : () => unawaited(_envoyer('')),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.centerLeft,
              child: Text(
                tr('Retirer le code'),
                style: texte(
                  13.5,
                  couleur: C.doux,
                ).copyWith(decoration: TextDecoration.underline),
              ),
            ),
          ),
          if (_erreur.isNotEmpty)
            Text(_erreur, style: texte(13.5, gras: true, couleur: C.accent)),
        ],
      );
    }
    return Column(
      children: [
        Champ(
          controle: _code,
          label: tr('Code promo'),
          indice: tr('Code promo'),
          erreur: _erreur,
          clavier: TextInputType.text,
          remplissage: const [],
          change: (_) => _erreur.isEmpty ? null : setState(() => _erreur = ''),
          valider: _appliquer,
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: Bouton(
            tr('Appliquer le code'),
            clair: true,
            onTap: _occupe ? null : _appliquer,
          ),
        ),
      ],
    );
  }
}
