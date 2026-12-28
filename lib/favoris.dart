import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'evenement.dart';

/// Un message que le téléphone affichera seul, même app fermée et sans réseau.
class Rappel {
  const Rappel(this.quand, this.titre, this.texte, this.slug);
  final DateTime quand;
  final String titre, texte, slug;
}

/// Heure des rappels de la veille, à Abidjan (UTC).
const heureVeille = 17;

DateTime veille(Evenement e) =>
    e.jour.subtract(const Duration(hours: 24 - heureVeille));

/// Rappels encore à venir pour les sorties gardées.
List<Rappel> rappels(Iterable<Evenement> sorties, DateTime maintenant) => [
  for (final e in sorties) ...[
    if (!e.venteOuverte && (e.ouverture?.isAfter(maintenant) ?? false))
      Rappel(
        e.ouverture!,
        'La vente est ouverte',
        '${e.nom} : choisissez vos places.',
        e.slug,
      ),
    if (veille(e).isAfter(maintenant))
      Rappel(
        veille(e),
        'C’est demain : ${e.nom}',
        'Début à ${heure(e.debut)}, ${e.lieu}.',
        e.slug,
      ),
  ],
]..sort((a, b) => a.quand.compareTo(b.quand));

/// Les sorties gardées, sur ce téléphone seulement.
class Favoris extends ChangeNotifier {
  Favoris(this._cloche) {
    _pret = _lire();
  }
  final Cloche _cloche;
  final _slugs = <String>{};
  late final Future<void> _pret;
  Future<void> _file = Future.value();
  List<Evenement> _agenda = const [];
  static const _cle = 'favoris';

  /// Sortie à ouvrir, quand un rappel vient d'être touché.
  ValueNotifier<String?> get touche => _cloche.touche;

  bool contient(Evenement e) => _slugs.contains(e.slug);

  Future<void> _lire() async {
    try {
      final g = await SharedPreferences.getInstance();
      _slugs.addAll(g.getStringList(_cle) ?? const []);
      if (_slugs.isNotEmpty) notifyListeners();
    } catch (_) {
      // Sans mémoire, on repart de zéro.
    }
  }

  /// L'agenda vient d'arriver : une date a pu changer, une vente s'ouvrir.
  Future<void> suivre(List<Evenement> agenda) async {
    _agenda = agenda;
    await _pret;
    await _programmer();
  }

  /// Garde ou retire. Rend vrai si le téléphone accepte les rappels.
  Future<bool> basculer(Evenement e) async {
    await _pret;
    final ajout = _slugs.add(e.slug);
    if (!ajout) _slugs.remove(e.slug);
    notifyListeners();
    final g = await SharedPreferences.getInstance();
    await g.setStringList(_cle, _slugs.toList());
    final oui = ajout && await _cloche.demander();
    await _programmer();
    return oui;
  }

  /// Un programme à la fois : deux touchers rapides ne se mélangent pas.
  Future<void> _programmer() => _file = _file.then(
    (_) => _cloche.poser(rappels(_agenda.where(contient), DateTime.now())),
  );
}

/// Les notifications du téléphone. Aucun serveur : tout est programmé sur place.
class Cloche {
  final _module = FlutterLocalNotificationsPlugin();
  final touche = ValueNotifier<String?>(null);
  Future<bool>? _pret;

  Future<bool> _ouvrir() => _pret ??= () async {
    try {
      await _module.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_rappel'),
          // La permission est demandée au premier cœur, pas au lancement.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (r) => touche.value = r.payload,
      );
      final d = await _module.getNotificationAppLaunchDetails();
      if (d?.didNotificationLaunchApp ?? false) {
        touche.value = d!.notificationResponse?.payload;
      }
      return true;
    } catch (_) {
      return false;
    }
  }();

  Future<bool> demander() async {
    if (!await _ouvrir()) return false;
    try {
      return await _module
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, sound: true) ??
          await _module
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Remplace tous les rappels en attente.
  Future<void> poser(List<Rappel> liste) async {
    if (!await _ouvrir()) return;
    try {
      await _module.cancelAllPendingNotifications();
      // iOS garde 64 rappels au plus.
      for (final (i, r) in liste.take(60).indexed) {
        await _module.zonedSchedule(
          id: i,
          title: r.titre,
          body: r.texte,
          payload: r.slug,
          scheduledDate: tz.TZDateTime.from(r.quand, tz.UTC),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'rappels',
              'Rappels de vos sorties',
              importance: Importance.high,
              priority: Priority.high,
              color: Color(0xFFE31837),
            ),
            iOS: DarwinNotificationDetails(),
          ),
        );
      }
    } catch (_) {
      // Un rappel manqué ne doit jamais gêner l'app.
    }
  }
}
