import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'evenement.dart';
import 'langue.dart';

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
        tr('La vente est ouverte'),
        tr('{0} : choisissez vos places.', [e.nom]),
        e.slug,
      ),
    if (veille(e).isAfter(maintenant))
      Rappel(
        veille(e),
        tr('C’est demain : {0}', [e.nom]),
        tr('Début à {0}, {1}.', [heure(e.debut), e.lieu]),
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

/// Les notifications du téléphone. Les rappels sont programmés sur place, sans serveur ;
/// les messages du site passent par [Push].
class Cloche {
  final _module = FlutterLocalNotificationsPlugin();
  final touche = ValueNotifier<String?>(null);

  /// Repère du billet à ouvrir, quand un message du site vient d'être touché.
  final billet = ValueNotifier<String?>(null);
  Future<bool>? _pret;

  /// Ouvre ce qu'une notification désigne.
  void aller(String? cible) {
    if (cible != null && cible.startsWith(prefixeBillet)) {
      billet.value = cible.substring(prefixeBillet.length);
    } else {
      touche.value = cible;
    }
  }

  static const prefixeBillet = 'billet:';
  static AndroidNotificationChannel get _canalBillets =>
      AndroidNotificationChannel(
        'billets',
        tr('Vos billets'),
        description: tr('Billets prêts, QR code arrivé, date ou lieu changés.'),
        importance: Importance.high,
      );

  static AndroidNotificationChannel get _canalNouveautes =>
      AndroidNotificationChannel(
        'nouveautes',
        tr('Nouveautés'),
        description: tr(
          'Nouvelles sorties et offres, si vous les avez demandées.',
        ),
      );

  /// Android range chaque message dans une catégorie, à créer d'avance.
  Future<void> preparer() async {
    if (!await _ouvrir()) return;
    final android = _module
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(_canalBillets);
    await android?.createNotificationChannel(_canalNouveautes);
  }

  /// Montre tout de suite un message du site.
  Future<void> montrer(
    String titre,
    String texte, {
    String? cible,
    bool nouveaute = false,
  }) async {
    if (!await _ouvrir()) return;
    final canal = nouveaute ? _canalNouveautes : _canalBillets;
    await _module.show(
      // Hors des numéros des rappels.
      id: 1000 + '$cible$titre'.hashCode % 100000,
      title: titre,
      body: texte,
      payload: cible,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          canal.id,
          canal.name,
          importance: canal.importance,
          priority: nouveaute ? Priority.defaultPriority : Priority.high,
          color: const Color(0xFFE31837),
        ),
      ),
    );
  }

  Future<bool> _ouvrir() => _pret ??= () async {
    try {
      await _module.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_rappel'),
          // La permission est demandée par l'invitation ou au premier cœur, pas ici.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (r) => aller(r.payload),
      );
      final d = await _module.getNotificationAppLaunchDetails();
      if (d?.didNotificationLaunchApp ?? false) {
        aller(d!.notificationResponse?.payload);
      }
      return true;
    } catch (_) {
      return false;
    }
  }();

  /// Le téléphone accepte-t-il les notifications ? Rien si on ne peut pas le savoir.
  Future<bool?> permise() async {
    if (!await _ouvrir()) return null;
    try {
      final ios = _module
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios != null) return (await ios.checkPermissions())?.isEnabled;
      return await _module
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.areNotificationsEnabled();
    } catch (_) {
      return null;
    }
  }

  static const _cleDemandee = 'notifications-demandees';

  /// Le téléphone a déjà posé sa question : il ne la reposera pas forcément.
  Future<bool> dejaDemandee() async =>
      (await SharedPreferences.getInstance()).getBool(_cleDemandee) ?? false;

  Future<bool> demander() async {
    if (!await _ouvrir()) return false;
    try {
      final g = await SharedPreferences.getInstance();
      await g.setBool(_cleDemandee, true);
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
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              'rappels',
              tr('Rappels de vos sorties'),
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
