import 'package:intl/intl.dart';

import 'salle.dart';
import 'langue.dart';

class Categorie {
  const Categorie(this.nom, this.prix, this.couleur, {this.tranches = false});
  final String nom;
  final int prix;
  final int couleur;

  /// Payable en plusieurs fois.
  final bool tranches;
}

/// Ce qui reste à vendre, dans les mots du site.
enum Stock { none, few, many }

DateTime? _date(Object? iso) =>
    iso is String ? DateTime.parse(iso).toUtc() : null;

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
      _ouverte = j['salesOpen'] as bool? ?? true,
      annulation = j['cancelled'] as String?,
      ouverture = _date(j['salesOpenAt']),
      publie = _date(j['publishedAt']),
      aLaUne = j['featured'] == true,
      stock = Stock.values.asNameMap()[j['stock']] ?? Stock.many,
      categories = [
        for (final t in j['ticketTypes'] as List)
          Categorie(
            t['name'] as String,
            (t['priceXof'] as num).toInt(),
            0xFF000000 |
                int.parse((t['color'] as String).substring(1), radix: 16),
            tranches: t['instalments'] == true,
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
  final bool _ouverte;

  /// Vente fermée : date où elle s'ouvre seule, si elle est fixée.
  final DateTime? ouverture;
  final DateTime? publie;

  /// Pourquoi il est annulé ; vide, il a lieu.
  final String? annulation;

  /// Choisi par le super admin pour la tête de l'agenda.
  final bool aLaUne;
  final Stock stock;

  /// Suit l'heure : une ouverture programmée compte dès qu'elle est passée.
  bool get venteOuverte =>
      _ouverte || !(ouverture?.isAfter(DateTime.now()) ?? true);

  /// La seule chose à savoir d'un coup d'œil, ou rien.
  String? get etiquette {
    if (stock == Stock.none) return tr('Complet');
    if (!venteOuverte) {
      return ouverture == null
          ? tr('Vente fermée')
          : tr('Vente le {0} {1}', [ouverture!.day, mois(ouverture!)]);
    }
    if (stock == Stock.few) return tr('Bientôt complet');
    final p = publie;
    return p != null && DateTime.now().difference(p).inDays < 7
        ? tr('Nouveau')
        : null;
  }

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
    '${NumberFormat.decimalPattern(langue).format(n).replaceAll(RegExp(r'\s'), '\u00a0')}\u00a0F';
String heure(DateTime d) =>
    '${d.hour}${enAnglais ? ':' : '\u00a0h\u00a0'}${d.minute.toString().padLeft(2, '0')}';
String _ecrire(String modele, DateTime d) =>
    DateFormat(modele, langue).format(d);
String mois(DateTime d) => _ecrire('MMM', d);
String moisEntier(DateTime d) => _ecrire('MMMM', d);
String jourCourt(DateTime d) => _ecrire('EEE', d);
String jourLettre(DateTime d) => _ecrire('EEEEE', d);
String dateLongue(DateTime d) {
  final t = _ecrire('EEEE d MMMM', d);
  return t[0].toUpperCase() + t.substring(1);
}

String dateCourte(DateTime d) => _ecrire('EEE d MMMM', d);
