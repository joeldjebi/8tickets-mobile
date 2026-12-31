import 'dart:async';
import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'assurance.dart';
import 'cle.dart';
import 'commande.dart';
import 'essai.dart';
import 'evenement.dart';
import 'favoris.dart';
import 'nouveautes.dart';
import 'portefeuille.dart';
import 'push.dart';
import 'revente.dart';
import 'langue.dart';
import 'mise_a_jour.dart';
import 'vendre.dart';
import 'verrou.dart';

/// Autre serveur pour un essai : flutter run --dart-define=SITE=http://localhost:3100
const site = String.fromEnvironment(
  'SITE',
  defaultValue: 'https://8tickets.com',
);

/// Paiement simulé dans l'app (voir essai.dart).
const essai = bool.fromEnvironment('ESSAI');

/// Le site a répondu non ; le message est à montrer tel quel.
class Refus implements Exception {
  const Refus(this.message, this.code);
  final String message;
  final int code;
}

/// Le code est parti. L'adresse reste masquée ; sans numéro reconnu, elle n'est pas sûre.
class Recherche {
  Recherche.lire(Map<String, dynamic> j)
    : id = j['id'] as String,
      adresses = (j['sentTo'] as List).cast<String>(),
      sure = j['sure'] == true;
  final String id;
  final List<String> adresses;
  final bool sure;
}

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s.]{2,}$');
bool emailValide(String s) => _email.hasMatch(s);

class Agenda {
  const Agenda(this.evenements, {this.horsLigne = false});
  final List<Evenement> evenements;

  /// La liste vient de la dernière visite, faute de réseau.
  final bool horsLigne;
}

/// Les places déjà prises ; sans numéro, ce qui reste dans chaque zone.
class Prises {
  const Prises(this.places, this.reste);
  final Set<String> places;
  final Map<String, int>? reste;
}

class Service {
  factory Service([http.Client? client, Cloche? cloche, Push? push]) {
    final c = cloche ?? Cloche();
    return Service._(
      client ?? (essai ? ClientEssai() : http.Client()),
      c,
      // En essai et dans les tests, les commandes n'existent pas sur le site.
      push ?? (client == null && !essai ? Push(c) : null),
    );
  }
  Service._(this._client, this.cloche, this.push) : favoris = Favoris(cloche);

  final Cloche cloche;
  final Push? push;
  final http.Client _client;
  late final portefeuille = Portefeuille(this);
  late final nouveautes = Nouveautes(this);
  late final verrou = Verrou();
  late final majs = MiseAJour(this);
  late final suivi = Suivi((code) => _post('links/$code', {}));
  final Favoris favoris;
  static const _cle = 'agenda';

  Future<Agenda> agenda() async {
    final garde = await SharedPreferences.getInstance();
    try {
      final r = await _client
          .get(Uri.parse('$site/api/events'))
          .timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) throw http.ClientException('${r.statusCode}');
      final texte = utf8.decode(r.bodyBytes);
      final liste = _lire(texte);
      await garde.setString(_cle, texte);
      unawaited(portefeuille.rafraichir(liste));
      unawaited(favoris.suivre(liste));
      return Agenda(liste);
    } catch (_) {
      final ancien = garde.getString(_cle);
      if (ancien == null) rethrow;
      return Agenda(_lire(ancien), horsLigne: true);
    }
  }

  Future<Object?> _get(String chemin) => _lireReponse(
    _client
        .get(Uri.parse('$site/api/$chemin'))
        .timeout(const Duration(seconds: 12)),
  );

  Future<Object?> _post(String chemin, Map<String, Object?> corps) =>
      _lireReponse(
        _client
            .post(
              Uri.parse('$site/api/$chemin'),
              // Le site n'accepte les écritures que de sa propre adresse.
              headers: {'Content-Type': 'application/json', 'Origin': site},
              body: jsonEncode(corps),
            )
            // Le prestataire de paiement a quinze secondes pour répondre.
            .timeout(const Duration(seconds: 25)),
      );

  Future<Object?> _lireReponse(Future<http.Response> attente) async {
    final r = await attente;
    Object? j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      throw http.ClientException('réponse illisible (${r.statusCode})');
    }
    if (r.statusCode < 400) {
      if (j is Map) Horloge.regler(j['now']);
      return j;
    }
    if (r.statusCode == 429) {
      throw Refus(tr('Trop d’essais. Attendez une minute.'), 429);
    }
    if (r.statusCode == 500) throw http.ClientException('500');
    final m = j is Map ? j['message'] : null;
    throw Refus(
      trSite(m is List ? '${m.first}' : '${m ?? 'Le site ne répond pas.'}'),
      r.statusCode,
    );
  }

  Future<Prises> prises(String slug) async {
    final j = await _get('events/${Uri.encodeComponent(slug)}/seats') as Map;
    return Prises({
      ...(j['taken'] as List).cast<String>(),
    }, (j['left'] as Map?)?.cast<String, int>());
  }

  /// Frais ajoutés à chaque commande payante.
  Future<int> frais() async =>
      ((await _get('payments/options') as Map)['feeXof'] as num).toInt();

  Future<List<Moyen>> moyens() async => [
    for (final m in (await _get('payments/options') as Map)['methods'] as List)
      Moyen.lire(m as Map<String, dynamic>),
  ];

  // ---------- Commande ----------
  Commande _commande(Object? j) => Commande.lire(j as Map<String, dynamic>);

  /// Garde les places dix minutes. `remplace` : la commande précédente, à libérer.
  Future<Commande> reserver(
    String slug,
    List<String> places, {
    String? remplace,
  }) async => _commande(
    await _post('orders', {
      'event': slug,
      'seats': places,
      'replaces': ?remplace,
      'from': ?await suivi.de(slug),
    }),
  );

  // ---------- Revente ----------
  /// Billets rendus par des spectateurs, du moins cher au plus cher.
  Future<List<Offre>> reventes(String slug) async => [
    for (final o
        in await _get('events/${Uri.encodeComponent(slug)}/resales') as List)
      Offre.lire(o as Map<String, dynamic>),
  ];

  /// Tout ce qui est en revente, tous événements confondus.
  Future<List<Offre>> toutesReventes() async => [
    for (final o in await _get('resales') as List)
      Offre.lire(o as Map<String, dynamic>),
  ];

  /// Garde cette place le temps de payer.
  Future<Commande> prendreRevente(
    String slug,
    String id, {
    String? remplace,
  }) async => _commande(
    await _post('events/${Uri.encodeComponent(slug)}/resales/$id/order', {
      'replaces': ?remplace,
    }),
  );

  /// Remet un billet en vente. `cle` : il est lié à ce téléphone, qui signe.
  Future<void> revendre(String jeton, Cle? cle, String ref) async => cle == null
      ? await _post('orders/$jeton/resale', {'ref': ref})
      : await _signee(jeton, 'resale', cle, 'revente', ref);
  Future<void> retirerRevente(String jeton, String ref) =>
      _post('orders/$jeton/resale/withdraw', {'ref': ref});

  // ---------- Assurance ----------
  /// Assure la commande, ou non. Rend la commande et son nouveau prix.
  Future<Commande> assurer(String jeton, bool oui) async =>
      _commande(await _post('orders/$jeton/insurance', {'on': oui}));

  /// Envoie la demande et son justificatif. `cle` : le billet est lié à ce téléphone, qui signe.
  Future<void> demanderRemboursement(
    String jeton,
    Cle? cle,
    String ref, {
    required String cas,
    required Piece piece,
    required String nom,
    required String note,
  }) async {
    final r =
        http.MultipartRequest(
            'POST',
            Uri.parse('$site/api/orders/$jeton/claims'),
          )
          ..headers['Origin'] = site
          ..fields.addAll({'ref': ref, 'code': cas, 'name': nom})
          ..files.add(
            http.MultipartFile.fromBytes(
              'proof',
              piece.octets,
              filename: piece.nom,
            ),
          );
    if (note.isNotEmpty) r.fields['note'] = note;
    if (cle != null) {
      final t = Horloge.maintenant.millisecondsSinceEpoch ~/ 1000;
      r.fields['at'] = '$t';
      r.fields['signature'] = await cle.signer('8tickets/assurance/$ref/$t');
    }
    // Une photo peut mettre du temps à partir sur un petit réseau.
    await _lireReponse(
      _client
          .send(r)
          .then(http.Response.fromStream)
          .timeout(const Duration(minutes: 2)),
    );
  }

  Future<void> annulerDemande(String jeton, String ref) =>
      _post('orders/$jeton/claims/cancel', {'ref': ref});

  /// Applique un code promo ; vide, le retire. Rend la commande et son nouveau prix.
  Future<Commande> promo(String jeton, String code) async =>
      _commande(await _post('orders/$jeton/promo', {'code': code}));

  /// « Prévenez-moi » : un seul message, par e-mail ou sur ce téléphone.
  Future<void> attendre(String slug, {String? email, String? adresse}) => _post(
    'events/${Uri.encodeComponent(slug)}/waitlist',
    {'email': ?email, 'token': ?adresse},
  );

  Future<Commande> commande(String jeton) async =>
      _commande(await _get('orders/$jeton'));

  /// Ce que sont devenus les billets : entrées, téléphone porteur, envois.
  Future<Map<String, dynamic>> etat(String jeton) async =>
      await _get('orders/$jeton/tickets/screen') as Map<String, dynamic>;

  /// Note et mot laissés après l'événement ; `note` vide : seulement les lire.
  Future<Map<String, dynamic>> avis(
    String jeton, [
    int? note,
    String mot = '',
  ]) async =>
      await (note == null
              ? _get('orders/$jeton/review')
              : _lireReponse(
                  _client
                      .put(
                        Uri.parse('$site/api/orders/$jeton/review'),
                        headers: {
                          'Content-Type': 'application/json',
                          'Origin': site,
                        },
                        body: jsonEncode({'rating': note, 'comment': mot}),
                      )
                      .timeout(const Duration(seconds: 12)),
                ))
          as Map<String, dynamic>;

  /// Donne l'adresse de ce téléphone, pour les messages de cette commande.
  Future<void> prevenir(String jeton, String adresse, String plateforme) =>
      _post('orders/$jeton/push', {'token': adresse, 'platform': plateforme});

  /// L'adresse de ce téléphone a changé : le site doit connaître la nouvelle.
  void adresseChangee() {
    unawaited(portefeuille.prevenir());
    unawaited(nouveautes.synchroniser());
  }

  /// Ce téléphone veut les nouveautés, ou n'en veut plus.
  Future<void> suivreNouveautes(String adresse, String plateforme) =>
      _post('news', {'token': adresse, 'platform': plateforme});
  Future<void> quitterNouveautes(String adresse) =>
      _post('news/off', {'token': adresse});

  /// Prévient le site de la première ouverture, une seule fois. Rien n'identifie ce téléphone.
  Future<void> compterInstallation() async {
    const cle = 'installee';
    final garde = await SharedPreferences.getInstance();
    if (garde.getBool(cle) ?? false) return;
    try {
      await _post('app/installs', {'platform': Push.plateforme});
      await garde.setBool(cle, true);
    } catch (_) {
      // Sans réseau : ce sera à la prochaine ouverture.
    }
  }

  /// Version à installer, s'il y en a une. La réponse n'est pas attendue longtemps.
  Future<Version?> miseAJour(String ici) async {
    final j =
        await _get(
              'app/update?platform=${Push.plateforme}&version=${Uri.encodeQueryComponent(ici)}',
            ).timeout(const Duration(seconds: 4))
            as Map;
    final m = j['update'] as Map<String, dynamic>?;
    return m == null ? null : Version.lire(m);
  }

  // ---------- Billets renforcés ----------
  /// Met les billets sur ce téléphone. Un autre les porte déjà : il faut le code reçu par e-mail.
  Future<Map<String, dynamic>> installer(
    String jeton,
    Cle cle, {
    String? demande,
    String? code,
  }) async =>
      await _post('orders/$jeton/device', {
            'key': cle.publique,
            'request': ?demande,
            'code': ?code,
          })
          as Map<String, dynamic>;

  /// Demande ce code. Rend la demande et l'adresse masquée.
  Future<(String, String)> demanderCode(String jeton) async {
    final j = await _post('orders/$jeton/device/code', {}) as Map;
    return (j['id'] as String, j['sentTo'] as String);
  }

  Future<Map<String, dynamic>> envoyer(
    String jeton,
    Cle cle,
    String ref,
    String email,
  ) => _signee(jeton, 'send', cle, 'envoi', ref, email);
  Future<Map<String, dynamic>> reprendre(String jeton, Cle cle, String ref) =>
      _signee(jeton, 'take-back', cle, 'reprise', ref);

  /// Seul le téléphone porteur peut donner un billet : il signe la demande.
  Future<Map<String, dynamic>> _signee(
    String jeton,
    String chemin,
    Cle cle,
    String mot,
    String ref, [
    String? email,
  ]) async {
    final t = Horloge.maintenant.millisecondsSinceEpoch ~/ 1000;
    return await _post('orders/$jeton/$chemin', {
          'ref': ref,
          'at': t,
          'email': ?email,
          'signature': await cle.signer(
            ['8tickets', mot, ref, ?email, t].join('/'),
          ),
        })
        as Map<String, dynamic>;
  }

  /// Adresse de la page du prestataire, ou rien quand la commande est gratuite.
  Future<Uri?> payer(
    String jeton,
    String moyen,
    String? telephone, {
    String? email,
  }) async {
    final j =
        await _post('orders/$jeton/pay', {
              'method': moyen,
              'phone': ?telephone,
              'email': ?email,
              // La page de fin de paiement rouvre l'app.
              'app': true,
            })
            as Map;
    final url = j['url'] as String?;
    return url == null ? null : Uri.parse(url);
  }

  /// Un versement. Comme [payer], rend l'adresse de la page du prestataire.
  Future<Uri?> verser(
    String jeton,
    int somme,
    String moyen,
    String? telephone, {
    String? email,
  }) async {
    final j =
        await _post('orders/$jeton/instalments', {
              'amountXof': somme,
              'method': moyen,
              'phone': ?telephone,
              'email': ?email,
              'app': true,
            })
            as Map;
    final url = j['url'] as String?;
    return url == null ? null : Uri.parse(url);
  }

  /// Arrête le paiement en plusieurs fois : la commande est annulée.
  Future<Commande> arreter(String jeton) async =>
      _commande(await _post('orders/$jeton/instalments/quit', {}));

  /// Événement reporté : le client garde ses versements.
  Future<Commande> garderPlan(String jeton) async =>
      _commande(await _post('orders/$jeton/instalments/keep', {}));

  /// Fait vérifier le paiement par le site, qui interroge le prestataire.
  Future<Commande> confirmer(String jeton, String? reference) async =>
      _commande(
        await _post('orders/$jeton/confirm', {'reference': ?reference}),
      );

  // ---------- Billets perdus ----------
  /// Fait envoyer un code à l'e-mail de l'achat. `contact` : numéro ou e-mail.
  Future<Recherche> rechercher(String contact) async => Recherche.lire(
    await _post('retrievals', {'contact': contact}) as Map<String, dynamic>,
  );

  /// Jeton et événement de chaque commande trouvée.
  Future<List<(String, String)>> ouvrirRecherche(
    String demande,
    String code, {
    String? cle,
  }) async => [
    for (final o
        in (await _post('retrievals/$demande', {'code': code, 'key': ?cle})
                as Map)['orders']
            as List)
      ((o as Map)['token'] as String, o['event'] as String),
  ];

  Future<Evenement> evenement(String slug) async => Evenement.lire(
    await _get('events/${Uri.encodeComponent(slug)}') as Map<String, dynamic>,
  );

  List<Evenement> _lire(String texte) {
    final maintenant = DateTime.now();
    return [
        for (final e in jsonDecode(texte) as List)
          Evenement.lire(e as Map<String, dynamic>),
      ].where((e) => e.debut.isAfter(maintenant)).toList()
      ..sort((a, b) => a.debut.compareTo(b.debut));
  }
}

const _dessins = {
  'demo-bal-des-masques.svg',
  'demo-derby-des-rives.svg',
  'demo-lagune-jazz.svg',
  'demo-nuit-coupe-decale.svg',
  'demo-rire-a-babi.svg',
};

/// Les affiches par défaut sont des dessins SVG que Flutter ne sait pas lire :
/// leur version image est dans l'app. Celles des organisateurs viennent du site.
ImageProvider imageAffiche(Evenement e) => _dessins.contains(e.affiche)
    ? AssetImage('assets/affiches/${e.affiche.replaceAll('.svg', '.webp')}')
    : NetworkImage('$site/api/covers/${Uri.encodeComponent(e.affiche)}')
          as ImageProvider;
