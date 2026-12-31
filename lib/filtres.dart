import 'evenement.dart';
import 'langue.dart';

/// Jour d'Abidjan, à minuit.
DateTime jourDe(DateTime d) {
  final u = d.toUtc();
  return DateTime.utc(u.year, u.month, u.day);
}

/// Un raccourci sous le calendrier.
class Filtre {
  const Filtre(this.nom, this.garde, {this.coeur = false, this.nombre});
  final String nom;
  final bool Function(Evenement) garde;
  final bool coeur;

  /// « En revente » : combien de billets sont à prendre.
  final int? nombre;
}

String get favorisNom => tr('Mes favoris');
String get reventeNom => tr('En revente');

/// Seulement les filtres utiles : aucun ne mène à une page vide, ni à la liste entière.
List<Filtre> filtres(
  List<Evenement> liste,
  bool Function(Evenement) favori,
  DateTime maintenant, {
  int? reventes,
}) {
  final auj = jourDe(maintenant),
      dimanche = auj.add(Duration(days: DateTime.sunday - auj.weekday)),
      vendredi = dimanche.subtract(const Duration(days: 2));
  final genres = <String>{for (final e in liste) e.genre};
  return [
    Filtre(favorisNom, favori, coeur: true),
    Filtre(
      tr('Ce week-end'),
      (e) => !e.jour.isBefore(vendredi) && !e.jour.isAfter(dimanche),
    ),
    if (reventes != null) Filtre(reventeNom, (_) => true, nombre: reventes),
    Filtre(
      tr('Ce mois-ci'),
      (e) => e.jour.year == auj.year && e.jour.month == auj.month,
    ),
    for (final g in genres) Filtre(tr(g), (e) => e.genre == g),
    Filtre(tr('Gratuit'), (e) => e.prixMin == 0),
  ].where((f) {
    final n = liste.where(f.garde).length;
    return n > 0 && (f.coeur || f.nombre != null || n < liste.length);
  }).toList();
}

/// Sortie à la une : une de celles du super admin, sinon la prochaine en vente.
/// [hasard], de 0 à 1 non compris, choisit laquelle quand il y en a plusieurs.
Evenement? aLaUne(List<Evenement> liste, [double hasard = 0]) {
  if (liste.length < 2) return null;
  final unes = liste.where((e) => e.aLaUne).toList();
  if (unes.isNotEmpty) return unes[(hasard * unes.length).floor()];
  return liste
      .where((e) => e.venteOuverte && e.stock != Stock.none)
      .firstOrNull;
}
