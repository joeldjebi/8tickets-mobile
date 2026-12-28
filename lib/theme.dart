import 'package:flutter/material.dart';

/// Couleurs, polices et mouvements de la maquette B « Le Billet ».
abstract final class C {
  static const rouge = Color(0xFFE31837);
  static const rose = Color(0xFFFF93A3);
  static const poudre = Color(0xFFFCE8EB);
  static const vin = Color(0xFF2A060C);
  static const nuit = Color(0xFF1C0408);
  static const doux = Color(0xFF76454D);
  static const trait = Color(0x142A060C);
}

const ressort = Cubic(.2, 1.5, .4, 1);
const douceur = Cubic(.2, .9, .25, 1);

TextStyle titre(
  double taille, {
  Color couleur = C.vin,
  double hauteur = 1.05,
}) => TextStyle(
  fontFamily: 'Bricolage',
  fontWeight: FontWeight.w800,
  fontSize: taille,
  height: hauteur,
  letterSpacing: -.02 * taille,
  color: couleur,
);

TextStyle texte(
  double taille, {
  Color couleur = C.vin,
  bool gras = false,
  double hauteur = 1.4,
  double espace = 0,
}) => TextStyle(
  fontFamily: 'Inter',
  fontWeight: gras ? FontWeight.w600 : FontWeight.w400,
  fontSize: taille,
  height: hauteur,
  letterSpacing: espace,
  color: couleur,
);

/// Vrai quand le téléphone demande moins de mouvements.
bool calme(BuildContext context) => MediaQuery.disableAnimationsOf(context);
