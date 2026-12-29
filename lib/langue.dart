import 'anglais.dart';

/// Langue de l'app : 'fr' ou 'en'. Choisie dans [Reglages], suivie partout par [tr].
String langue = 'fr';
bool get enAnglais => langue == 'en';

/// Le texte dans la langue de l'app. Le français sert de clé : un texte sans
/// traduction reste en français, rien ne casse. `{0}`, `{1}`… prennent les valeurs.
/// À compléter dans `anglais.dart` ; `test/langue_test.dart` liste ce qui manque.
String tr(String francais, [List<Object?> valeurs = const []]) {
  final modele = enAnglais ? anglais[francais] ?? francais : francais;
  return valeurs.isEmpty ? modele : _remplir(modele, valeurs);
}

String _remplir(String modele, List<Object?> valeurs) =>
    modele.replaceAllMapped(
      RegExp(r'\{(\d)\}'),
      (m) => '${valeurs[int.parse(m[1]!)]}',
    );

/// Phrases à trous du site, pour reconnaître « Bloc A » ou un message d'erreur.
final _modeles = [
  for (final k in anglais.keys)
    if (k.contains('{0}'))
      (
        RegExp(
          '^${RegExp.escape(k).replaceAll(RegExp(r'\\\{\d\\\}'), '(.+?)')}\$',
          dotAll: true,
        ),
        k,
      ),
];

/// Un texte déjà composé par le site (message d'erreur, porte, bloc) : traduit s'il
/// est connu, laissé tel quel sinon.
String trSite(String texte) {
  if (!enAnglais) return texte;
  final entier = anglais[texte];
  if (entier != null) return entier;
  for (final (forme, cle) in _modeles) {
    final m = forme.firstMatch(texte);
    if (m != null) {
      return tr(cle, [for (var i = 1; i <= m.groupCount; i++) trSite(m[i]!)]);
    }
  }
  return texte;
}
