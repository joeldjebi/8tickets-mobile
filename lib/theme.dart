import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Couleurs, polices et mouvements de la maquette B « Le Billet ».
///
/// En clair et en sombre : écrire `C.fond`, `C.carte`, `C.vin`… et jamais une couleur
/// en dur, sauf sur ce qui ne change pas (affiche, scène, bouton rouge).
abstract final class C {
  /// Choisi dans les réglages de l'app, ou suivi du téléphone.
  static bool sombre = false;

  // Les mêmes dans les deux modes.
  static const rouge = Color(0xFFE31837);
  static const rose = Color(0xFFFF93A3);
  static const nuit = Color(0xFF1C0408);

  /// Points du QR code : toujours sombres, sur du blanc.
  static const encre = Color(0xFF1C0408);

  /// Fond de page.
  static Color get fond => sombre ? const Color(0xFF170508) : Colors.white;

  /// Carte, feuille et bouton rond posés sur la page.
  static Color get carte => sombre ? const Color(0xFF2A0C13) : Colors.white;
  static Color get poudre =>
      sombre ? const Color(0xFF3B121B) : const Color(0xFFFCE8EB);

  /// Textes.
  static Color get vin =>
      sombre ? const Color(0xFFFFF1F3) : const Color(0xFF2A060C);
  static Color get doux =>
      sombre ? const Color(0xFFDCB0B8) : const Color(0xFF76454D);

  /// Le rouge des textes et des dessins ; [rouge] est celui des fonds.
  static Color get accent => sombre ? const Color(0xFFFF7A8C) : rouge;
  static Color get alerte =>
      sombre ? const Color(0xFFFF9DAA) : const Color(0xFFB3112B);

  /// Fond d'un choix sélectionné, et ce qu'on écrit dessus.
  static Color get choix => vin;
  static Color get surChoix => sombre ? const Color(0xFF2A060C) : Colors.white;

  /// Bandeau foncé dans les deux modes, écrit en blanc.
  static Color get bandeau =>
      sombre ? const Color(0xFF541522) : const Color(0xFF2A060C);
  static Color get eteint =>
      sombre ? const Color(0xFF452730) : const Color(0xFFE6DDDE);
  static Color get eclat =>
      sombre ? const Color(0xFF6B4E12) : const Color(0xFFFFF3B0);

  /// Barre flottante, laissant deviner la page dessous.
  static Color get verre =>
      sombre ? const Color(0xE63B121B) : const Color(0xE0FFFFFF);
  static Color get verreBord =>
      sombre ? const Color(0x26FFFFFF) : const Color(0x99FFFFFF);

  /// Voile posé sur la page derrière une feuille.
  static Color get ombre =>
      sombre ? const Color(0xB3000000) : const Color(0x662A060C);

  /// Traits et fonds légers : l'encre du mode, presque transparente.
  static Color voile(int alpha) =>
      (sombre ? Colors.white : const Color(0xFF2A060C)).withAlpha(alpha);
  static Color get trait => voile(sombre ? 0x24 : 0x14);

  /// Heure et batterie du téléphone, lisibles sur [fond].
  static SystemUiOverlayStyle get barres =>
      sombre ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
}

const ressort = Cubic(.2, 1.5, .4, 1);
const douceur = Cubic(.2, .9, .25, 1);

TextStyle titre(double taille, {Color? couleur, double hauteur = 1.05}) =>
    TextStyle(
      fontFamily: 'Bricolage',
      fontWeight: FontWeight.w800,
      fontSize: taille,
      height: hauteur,
      letterSpacing: -.02 * taille,
      color: couleur ?? C.vin,
    );

TextStyle texte(
  double taille, {
  Color? couleur,
  bool gras = false,
  double hauteur = 1.4,
  double espace = 0,
}) => TextStyle(
  fontFamily: 'Inter',
  fontWeight: gras ? FontWeight.w600 : FontWeight.w400,
  fontSize: taille,
  height: hauteur,
  letterSpacing: espace,
  color: couleur ?? C.vin,
);

/// Vrai quand le téléphone demande moins de mouvements.
bool calme(BuildContext context) => MediaQuery.disableAnimationsOf(context);
