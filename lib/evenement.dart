import 'package:intl/intl.dart';

import 'salle.dart';

class Categorie {
  const Categorie(this.nom, this.prix, this.couleur);
  final String nom;
  final int prix;
  final int couleur;
}

/// Un événement tel que le site public le donne (`/api/events`).
class Evenement {
  Evenement.lire(Map<String, dynamic> j)
    : _brut = j,
      slug = j['slug'] as String,
      nom = j['title'] as String,
      genre = j['category'] as String,
      description = j['description'] as String,
      lieu = j['venueName'] as String,
      commune = j['commune'] as String,
      organisateur = j['organization'] as String,
      // Abidjan vit à l'heure UTC : on garde l'heure du spectacle, où que soit le téléphone.
      debut = DateTime.parse(j['startsAt'] as String).toUtc(),
      portes = DateTime.parse(j['doorsAt'] as String).toUtc(),
      affiche = j['coverFile'] as String,
      format = (j['coverWidth'] as num) / (j['coverHeight'] as num),
      _plan = j['plan'] as Map<String, dynamic>? ?? const {},
      _zones = j['zones'] as Map<String, dynamic>? ?? const {},
      venteOuverte = j['salesOpen'] as bool? ?? true,
      categories = [
        for (final t in j['ticketTypes'] as List)
          Categorie(
            t['name'] as String,
            (t['priceXof'] as num).toInt(),
            0xFF000000 |
                int.parse((t['color'] as String).substring(1), radix: 16),
          ),
      ];

  final String slug,
      nom,
      genre,
      description,
      lieu,
      commune,
      organisateur,
      affiche;
  final DateTime debut, portes;

  /// Largeur de l'affiche divisée par sa hauteur.
  final double format;
  final bool venteOuverte;
  final Map<String, dynamic> _brut, _plan, _zones;

  /// De quoi réafficher un billet sans réseau : tout, sauf la salle.
  Map<String, dynamic> get resume => {..._brut}
    ..remove('plan')
    ..remove('zones');

  /// Places non numérotées : on choisit seulement une catégorie.
  bool get placesLibres => _plan['placement'] == 'libre';

  Salle salle() {
    final plan = Plan.lire(_plan),
        zones = {
          for (final z in _zones.entries) z.key: (z.value as List).cast<int>(),
        };
    return placesLibres
        ? Salle.zones(plan, zones, [for (final c in categories) c.nom])
        : Salle(plan, zones);
  }

  final List<Categorie> categories;

  DateTime get jour => DateTime.utc(debut.year, debut.month, debut.day);
  int get prixMin =>
      categories.map((c) => c.prix).reduce((a, b) => a < b ? a : b);
}

String francs(int n) =>
    '${NumberFormat.decimalPattern('fr').format(n).replaceAll(RegExp(r'\s'), '\u00a0')}\u00a0F';
String heure(DateTime d) =>
    '${d.hour}\u00a0h\u00a0${d.minute.toString().padLeft(2, '0')}';
String _ecrire(String modele, DateTime d) => DateFormat(modele, 'fr').format(d);
String mois(DateTime d) => _ecrire('MMM', d);
String moisEntier(DateTime d) => _ecrire('MMMM', d);
String jourCourt(DateTime d) => _ecrire('EEE', d);
String jourLettre(DateTime d) => _ecrire('EEEEE', d);
String dateLongue(DateTime d) {
  final t = _ecrire('EEEE d MMMM', d);
  return t[0].toUpperCase() + t.substring(1);
}

String dateCourte(DateTime d) => _ecrire('EEE d MMMM', d);
