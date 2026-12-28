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
