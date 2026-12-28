import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

import 'commande.dart';

/// L'heure du site, même si celle du téléphone est mal réglée. Chaque réponse la corrige.
class Horloge {
  static Duration decalage = Duration.zero;
  static DateTime get maintenant => DateTime.now().toUtc().add(decalage);
  static void regler(Object? iso) {
    final d = iso is String ? DateTime.tryParse(iso) : null;
    if (d != null) decalage = d.toUtc().difference(DateTime.now().toUtc());
  }
}

/// La clé de ce téléphone, gardée par sa puce sécurisée : elle ne peut pas en sortir.
/// Elle signe le QR code qui change toutes les quinze secondes ; la porte le vérifie
/// avec la moitié publique, même sans réseau.
class Cle {
  Cle._(this.publique)
    : nom = sha256.convert(utf8.encode(publique)).toString().substring(0, 16);

  /// Point P-256 en base64url, donné au site.
  final String publique;

  /// Nom court, le même que celui donné par le site.
  final String nom;

  static const pas = 15;
  static const _canal = MethodChannel('8tickets/cle');
  static Future<Cle?>? _cle;

  /// Rien si ce téléphone ne sait pas garder une clé.
  static Future<Cle?> laCle() => _cle ??= _lire();
  static Future<Cle?> _lire() async {
    try {
      final p = await _canal.invokeMethod<String>('publique');
      return p == null ? null : Cle._(p);
    } on PlatformException {
      _cle = null;
      return null;
    } on MissingPluginException {
      _cle = null;
      return null;
    }
  }

  /// Les tests changent de téléphone.
  static void oublier() => _cle = null;

  Future<Uint8List> _signe(String message) async =>
      (await _canal.invokeMethod<Uint8List>('signer', message))!;
  Future<String> signer(String message) async =>
      base64Url.encode(await _signe(message)).replaceAll('=', '');

  static int trancheDe(DateTime d) => d.millisecondsSinceEpoch ~/ 1000 ~/ pas;

  /// Le contenu du QR code d'un billet pour une tranche de quinze secondes.
  Future<String> contenu(String ref, int tranche) async {
    final tout = Uint8List(76);
    for (var i = 0; i < 8; i++) {
      tout[i] = int.parse(ref.substring(i * 2, i * 2 + 2), radix: 16);
    }
    ByteData.sublistView(tout).setUint32(8, tranche);
    tout.setAll(12, await _signe('8tickets/entree/$ref/$tranche'));
    final code = StringBuffer('8R');
    for (var i = 0; i < tout.length; i += 2) {
      final n = tout[i] * 256 + tout[i + 1];
      code
        ..write(_chiffres[n ~/ 1681])
        ..write(_chiffres[n ~/ 41 % 41])
        ..write(_chiffres[n % 41]);
    }
    return code.toString();
  }

  Future<Qr> qr(String ref, int tranche) async {
    final image = QrImage(
      QrCode(5, QrErrorCorrectLevel.M)
        ..addAlphaNumeric(await contenu(ref, tranche)),
    );
    return Qr([
      for (var y = 0; y < image.moduleCount; y++)
        for (var x = 0; x < image.moduleCount; x++)
          if (image.isDark(y, x)) (x, y),
    ]);
  }

  static const _chiffres = r'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ$*+-/';
}
