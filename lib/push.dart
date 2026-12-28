import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'favoris.dart';

/// Repère d'une commande dans une notification : il permet de la reconnaître, pas de l'ouvrir ailleurs.
String repere(String jeton) =>
    sha256.convert(utf8.encode(jeton)).toString().substring(0, 16);

/// Les messages envoyés par le site : billets prêts, QR code arrivé, date changée.
/// Sans Firebase (mode essai, vieux téléphone), l'app marche pareil, en silence.
class Push {
  Push(this._cloche);
  final Cloche _cloche;
  Future<bool>? _pret;
  void Function()? _change;

  static String get plateforme => Platform.isIOS ? 'ios' : 'android';

  /// `change` : l'adresse de ce téléphone a changé, il faut la redonner au site.
  Future<bool> ouvrir({void Function()? change}) {
    _change = change ?? _change;
    return _pret ??= _ouvrir();
  }

  Future<bool> _ouvrir() async {
    try {
      await Firebase.initializeApp();
      final m = FirebaseMessaging.instance;
      m.onTokenRefresh.listen((_) => _change?.call());
      // L'iPhone montre lui-même le message quand l'app est ouverte ; pas Android.
      await m.setForegroundNotificationPresentationOptions(
        alert: true,
        sound: true,
      );
      if (Platform.isAndroid) {
        await _cloche.preparer();
        FirebaseMessaging.onMessage.listen((r) {
          final n = r.notification;
          if (n != null) {
            unawaited(
              _cloche.montrer(
                n.title ?? '',
                n.body ?? '',
                '${r.data['billet'] ?? ''}',
              ),
            );
          }
        });
      }
      FirebaseMessaging.onMessageOpenedApp.listen(_touche);
      final depart = await m.getInitialMessage();
      if (depart != null) _touche(depart);
      return true;
    } catch (_) {
      return false;
    }
  }

  void _touche(RemoteMessage r) {
    final b = r.data['billet'];
    if (b is String && b.isNotEmpty) _cloche.billet.value = b;
  }

  /// Adresse de ce téléphone ; rien tant qu'Apple ou Google ne l'a pas donnée.
  Future<String?> adresse() async {
    if (!await ouvrir()) return null;
    try {
      return await FirebaseMessaging.instance.getToken().timeout(
        const Duration(seconds: 15),
      );
    } catch (_) {
      return null;
    }
  }
}
