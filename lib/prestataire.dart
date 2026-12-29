import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'briques.dart';
import 'service.dart';
import 'talon.dart';
import 'theme.dart';
import 'langue.dart';

/// Référence rapportée par la page de retour du site ; rien si `u` n'est pas cette page.
String? referenceDeRetour(Uri u, String jeton) {
  final s = Uri.parse(site);
  if (u.scheme != s.scheme || u.host != s.host || u.port != s.port) return null;
  final p = u.pathSegments;
  if (p.length < 2 ||
      !const {'commande', 'retour-app'}.contains(p[0]) ||
      p[1] != jeton) {
    return null;
  }
  return u.queryParameters['reference'] ?? '';
}

/// Adresse d'une app de paiement (Wave, Orange…). Android l'écrit parfois « intent: ».
Uri? adresseApp(Uri u) {
  if (const {
    'http',
    'https',
    'about',
    'data',
    'blob',
    'javascript',
    '',
  }.contains(u.scheme)) {
    return null;
  }
  if (u.scheme != 'intent') return u;
  final t = u.toString(), fin = t.indexOf('#Intent;');
  final s = RegExp(r';scheme=([A-Za-z][\w.+-]*)').firstMatch(t);
  return fin < 0 || s == null
      ? null
      : Uri.tryParse('${s[1]}:${t.substring('intent:'.length, fin)}');
}

/// La page sécurisée du prestataire, dans l'app. Se ferme seule au retour :
/// elle rend la référence du paiement, ou rien si l'acheteur l'a fermée.
class PagePrestataire extends StatefulWidget {
  const PagePrestataire(
    this.adresse, {
    super.key,
    required this.jeton,
    required this.nom,
    required this.dejaPaye,
  });
  final Uri adresse;
  final String jeton, nom;

  /// Le paiement est parfois validé dans une autre app, sans retour ici.
  final Future<bool> Function() dejaPaye;

  @override
  State<PagePrestataire> createState() => _PagePrestataireState();
}

class _PagePrestataireState extends State<PagePrestataire>
    with WidgetsBindingObserver {
  late final WebViewController _web;
  Timer? _releve;
  bool _charge = true, _panne = false, _fini = false, _demande = false;

  /// L'acheteur revient d'une autre app : il attend une réponse, pas une page qui tourne.
  bool _revenu = false;
  late String _hote = widget.adresse.host;

  /// Retour de Wave ou d'Orange Money : le paiement est peut-être déjà passé.
  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (etat != AppLifecycleState.resumed || _fini) return;
    setState(() => _revenu = true);
    unawaited(_verifier());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _suivre,
          onPageStarted: (u) {
            if (_retour(Uri.tryParse(u))) return;
            if (mounted) {
              setState(() {
                _charge = true;
                _panne = false;
                _hote = Uri.tryParse(u)?.host ?? _hote;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _charge = false);
          },
          onUrlChange: (c) => _retour(Uri.tryParse(c.url ?? '')),
          onWebResourceError: (e) {
            // -999 et 102 : une page que nous avons nous-mêmes arrêtée.
            if (e.isForMainFrame != true ||
                const {-999, 102}.contains(e.errorCode)) {
              return;
            }
            if (mounted && !_fini) {
              setState(() {
                _charge = false;
                _panne = true;
              });
            }
          },
        ),
      );
    _ouvrir();
    _releve = Timer.periodic(const Duration(seconds: 4), (_) => _verifier());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _releve?.cancel();
    super.dispose();
  }

  void _ouvrir() {
    final a = widget.adresse;
    // Seule la page d'essai est écrite dans l'app.
    unawaited(
      a.isScheme('data')
          ? _web.loadHtmlString(a.data!.contentAsString(encoding: utf8))
          : _web.loadRequest(a),
    );
  }

  Future<void> _verifier() async {
    if (_demande || _fini) return;
    _demande = true;
    final paye = await widget.dejaPaye().catchError((_) => false);
    _demande = false;
    if (paye) _fermer('');
  }

  void _fermer(String? reference) {
    if (_fini || !mounted) return;
    _fini = true;
    Navigator.of(context).pop(reference);
  }

  bool _retour(Uri? u) {
    final r = u == null ? null : referenceDeRetour(u, widget.jeton);
    if (r == null) return false;
    _fermer(r);
    return true;
  }

  NavigationDecision _suivre(NavigationRequest r) {
    final u = Uri.tryParse(r.url);
    if (u == null) return NavigationDecision.prevent;
    if (r.isMainFrame && _retour(u)) return NavigationDecision.prevent;
    if (u.isScheme('intent') || adresseApp(u) != null) {
      unawaited(_ouvrirApp(adresseApp(u)));
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  Future<void> _ouvrirApp(Uri? app) async {
    final ouverte =
        app != null &&
        await launchUrl(
          app,
          mode: LaunchMode.externalApplication,
        ).catchError((_) => false);
    if (!ouverte && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: C.bandeau,
          content: Text(
            tr('Cette app de paiement n’est pas installée sur ce téléphone.'),
            style: texte(14, couleur: Colors.white),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: C.barres,
    child: Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Paiement avec {0}', [widget.nom]),
                          style: titre(18),
                        ),
                        const SizedBox(height: 3),
                        if (_hote.isNotEmpty)
                          Row(
                            children: [
                              Dessin(
                                Icone.cadenas,
                                taille: 14,
                                couleur: C.doux,
                                trait: 2.2,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  _hote,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: texte(12.5, couleur: C.doux),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Appui(
                    label: tr('Fermer la page de paiement'),
                    creux: .9,
                    onTap: () => _fermer(null),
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
            ),
            SizedBox(
              height: 3,
              child: _charge ? const Navette(hauteur: 3) : null,
            ),
            if (_revenu)
              Semantics(
                liveRegion: true,
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: C.poudre,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Nous vérifions votre paiement'),
                        style: texte(15, gras: true),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        tr(
                          'Si vous avez validé, ne payez pas une deuxième fois : votre billet s’affichera tout seul.',
                        ),
                        style: texte(13.5, couleur: C.doux),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: _panne
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              tr('La page de paiement ne s’ouvre pas.'),
                              textAlign: TextAlign.center,
                              style: titre(20),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              tr(
                                'Vérifiez votre connexion. Vos places restent gardées.',
                              ),
                              textAlign: TextAlign.center,
                              style: texte(15, couleur: C.doux),
                            ),
                            const SizedBox(height: 20),
                            Bouton(
                              tr('Réessayer'),
                              onTap: () {
                                setState(() {
                                  _panne = false;
                                  _charge = true;
                                });
                                _ouvrir();
                              },
                            ),
                          ],
                        ),
                      ),
                    )
                  : WebViewWidget(controller: _web),
            ),
          ],
        ),
      ),
    ),
  );
}
