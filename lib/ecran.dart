import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _canal = MethodChannel('8tickets/ecran');

/// Luminosité au maximum et écran qui ne s'éteint pas, ou retour à la normale.
/// Vrai si le téléphone l'a fait.
Future<bool> pleinFeu(bool oui) async {
  try {
    return await _canal.invokeMethod<bool>('pleinFeu', oui) ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// L'écran est filmé ou recopié (iPhone seulement ; Android le noircit lui-même).
final filme = ValueNotifier(false);

/// Interdit les captures tant qu'un billet renforcé est montré. Sur iPhone, Apple ne le
/// permet pas : l'app est seulement prévenue quand l'écran est filmé.
Future<void> proteger(bool oui) async {
  _canal.setMethodCallHandler((appel) async {
    if (appel.method == 'filme') filme.value = appel.arguments == true;
  });
  try {
    filme.value = await _canal.invokeMethod<bool>('proteger', oui) ?? false;
  } on PlatformException {
    filme.value = false;
  } on MissingPluginException {
    filme.value = false;
  }
}

/// Ouvre les réglages des notifications de l'app, dans le téléphone.
Future<bool> ouvrirReglages() async {
  try {
    return await _canal.invokeMethod<bool>('reglages', true) ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
