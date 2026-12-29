import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'briques.dart';
import 'langue.dart';
import 'service.dart';
import 'sortie.dart' show dire;
import 'theme.dart';
import 'verrou.dart' show question;

/// Une version plus récente, annoncée par le site.
class Version {
  Version.lire(Map<String, dynamic> j)
    : numero = j['version'] as String,
      obligatoire = j['level'] == 'major',
      _mots = j['notes'] as String? ?? '',
      _anglais = j['notesEn'] as String? ?? '',
      toutesLes = Duration(hours: (j['everyHours'] as num).toInt()),
      adresse = Uri.parse(j['url'] as String);
  final String numero, _mots, _anglais;
  final bool obligatoire;

  /// Délai avant de la proposer de nouveau.
  final Duration toutesLes;
  final Uri adresse;
  String get mots => langue == 'en' && _anglais.isNotEmpty ? _anglais : _mots;
}

/// Demande au site si l'app est à jour. Sans réponse, elle marche comme avant.
class MiseAJour {
  MiseAJour(this._service, {DateTime Function()? heure})
    : _heure = heure ?? DateTime.now;
  final Service _service;
  final DateTime Function() _heure;
  static const _cle = 'version-proposee', _cleQuand = 'version-proposee-le';

  /// Version sans laquelle on ne peut plus acheter. Les billets restent ouverts.
  final obligatoire = ValueNotifier<Version?>(null);

  Future<Version?> chercher() async {
    try {
      final ici = await const MethodChannel(
        '8tickets/liens',
      ).invokeMethod<String>('version');
      if (ici == null) return null;
      final v = await _service.miseAJour(ici);
      obligatoire.value = v != null && v.obligatoire ? v : null;
      return v;
    } catch (_) {
      return null;
    }
  }

  /// Vrai si la feuille a été montrée.
  Future<bool> proposer(
    BuildContext context,
    Version v,
    bool Function() libre,
  ) async {
    final g = await SharedPreferences.getInstance();
    final d = g.getInt(_cleQuand);
    if (g.getString(_cle) == v.numero && d != null) {
      final ecart = _heure().difference(DateTime.fromMillisecondsSinceEpoch(d));
      if (!ecart.isNegative && ecart < v.toutesLes) return false;
    }
    if (!context.mounted || !libre()) return false;
    await g.setString(_cle, v.numero);
    await g.setInt(_cleQuand, _heure().millisecondsSinceEpoch);
    if (!context.mounted) return false;
    final oui = await question(
      context,
      icone: Icone.etoile,
      nom: tr('Nouvelle version'),
      detail: v.mots,
      oui: tr('Mettre à jour'),
      non: tr('Plus tard'),
    );
    if (oui == true && context.mounted) await installer(context, v);
    return true;
  }
}

Future<void> installer(BuildContext context, Version v) async {
  var ouvert = false;
  try {
    ouvert = await launchUrl(v.adresse, mode: LaunchMode.externalApplication);
  } on PlatformException {
    // Pas de magasin sur ce téléphone.
  }
  if (!ouvert && context.mounted) {
    dire(
      context,
      tr('Ouvrez l’App Store ou le Play Store et cherchez 8Tickets.'),
    );
  }
}

/// Prend la place de l'agenda quand la version est trop ancienne pour acheter.
class PageMiseAJour extends StatelessWidget {
  const PageMiseAJour(this.version, {super.key});
  final Version version;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 40, 28, 110),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Dessin(Icone.etoile, taille: 54, couleur: C.accent),
              ),
              const SizedBox(height: 20),
              Text(
                tr('Mettez l’app à jour'),
                textAlign: TextAlign.center,
                style: titre(30),
              ),
              const SizedBox(height: 10),
              Text(
                version.mots,
                textAlign: TextAlign.center,
                style: texte(15, couleur: C.doux),
              ),
              const SizedBox(height: 24),
              Bouton(
                tr('Mettre à jour'),
                onTap: () => installer(context, version),
              ),
              const SizedBox(height: 16),
              Text(
                tr('Vos billets restent disponibles dans « Mes billets ».'),
                textAlign: TextAlign.center,
                style: texte(13.5, couleur: C.doux),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
