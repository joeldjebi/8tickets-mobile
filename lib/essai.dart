import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'evenement.dart';
import 'service.dart';

/// Vrais événements, faux paiement : rien n'est réservé, rien n'est débité.
/// flutter run --dart-define=ESSAI=true
class ClientEssai extends http.BaseClient {
  ClientEssai([
    http.Client? vrai,
    this.renforce = const bool.fromEnvironment('RENFORCE'),
    this.tranches = const bool.fromEnvironment('TRANCHES'),
  ]) : _vrai = vrai ?? http.Client();
  final http.Client _vrai;

  /// --dart-define=RENFORCE=true : billets renforcés, avec leur QR code tout de suite.
  final bool renforce;

  /// --dart-define=TRANCHES=true : le paiement en plusieurs fois est proposé.
  final bool tranches;
  final _commandes = <String, Map<String, dynamic>>{};
  List<Evenement>? _evenements;
  int _n = DateTime.now().millisecondsSinceEpoch;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    final chemin = r.url.pathSegments.skip(1).toList();
    if (chemin.first == 'payments') {
      return _repond({
        'feeXof': 0,
        'methods': [
          for (final (code, nom) in const [
            ('orange', 'Orange Money'),
            ('mtn', 'MTN MoMo'),
            ('moov', 'Moov Money'),
            ('wave', 'Wave'),
            ('card', 'Carte bancaire'),
          ])
            {'code': code, 'name': nom, 'provider': 'Essai', 'test': true},
        ],
      });
    }
    if (chemin.first == 'retrievals') return _rechercher(chemin, r);
    // Rien n'est noté : ni visite, ni attente.
    if (chemin.first == 'links' || chemin.last == 'waitlist') {
      return _repond({'ok': true});
    }
    if (chemin.first != 'orders') {
      if (r.method != 'GET') throw http.ClientException('Refusé en essai');
      return _vrai.send(r);
    }
    final corps = r is http.Request && r.body.isNotEmpty
        ? jsonDecode(r.body) as Map<String, dynamic>
        : const <String, dynamic>{};
    if (chemin.length == 1) return _repond(await _creer(corps), 201);
    final c = _commandes[chemin[1]];
    if (c == null) return _repond({'message': 'Commande introuvable.'}, 404);
    switch (chemin.elementAtOrNull(2)) {
      case 'tickets':
        return _repond(_etat(c));
      case 'device' when chemin.length == 4:
        return _repond({'id': 'essai', 'sentTo': 'e•••@essai.test'});
      case 'device':
        c['device'] = sha256
            .convert(utf8.encode(corps['key'] as String))
            .toString()
            .substring(0, 16);
        return _repond(_etat(c));
      case 'send' || 'take-back':
        final s = (c['seats'] as List).firstWhere(
          (s) => s['ref'] == corps['ref'],
        );
        s['sent'] = corps['email'] == null
            ? null
            : {'to': 'e•••@essai.test', 'canTakeBack': true};
        return _repond(_etat(c));
      case 'review':
        if (r.method == 'PUT') c['review'] = corps;
        return _repond({
          'state': 'open',
          'until': DateTime.now()
              .add(const Duration(days: 60))
              .toUtc()
              .toIso8601String(),
          'review': c['review'],
        });
      case 'instalments' when chemin.length == 4:
        final plan = c['plan'] as Map<String, dynamic>;
        plan['postponed'] = false;
        if (chemin.last == 'quit') {
          plan['closedAs'] = 'quit';
          c['status'] = 'refund';
          c['refund'] = {'amountXof': plan['quitXof'], 'done': false};
        }
        return _repond(c);
      case 'instalments':
        c['attend'] = corps['amountXof'];
        return _repond({'url': _page('$site/commande/${chemin[1]}/ESSAI')});
      case 'confirm'
          when corps['reference'] == 'ESSAI-OUI' && c['attend'] != null:
        _verser(c);
      case 'pay' when c['totalXof'] == 0:
        _payer(c);
        return _repond({'url': null});
      case 'pay':
        return _repond({'url': _page('$site/commande/${chemin[1]}/ESSAI')});
      case 'confirm' when corps['reference'] == 'ESSAI-OUI':
        _payer(c);
      case 'confirm' when corps['reference'] == 'ESSAI-NON':
        return _repond({...c, 'failed': true});
    }
    return _repond(c);
  }

  Map<String, Object?> _etat(Map<String, dynamic> c) => {
    'secured': renforce,
    'device': c['device'],
    'tickets': [
      for (final s in c['seats'] as List)
        {'ref': s['ref'], 'sent': s['sent'], 'usedAt': null},
    ],
  };

  /// Aucun e-mail ne part : tout code de six chiffres est bon. Sans achat, un billet est inventé.
  Future<http.StreamedResponse> _rechercher(
    List<String> chemin,
    http.BaseRequest r,
  ) async {
    if (chemin.length == 1) {
      return _repond({
        'id': 'essai',
        'sentTo': ['e•••@essai.test'],
        'sure': true,
      });
    }
    if (!_commandes.values.any((c) => c['status'] == 'paid')) {
      await _lireEvenements();
      final e = _evenements!.first;
      _payer(
        await _creer({
          'event': e.slug,
          'seats': [for (final p in e.salle().meilleures(0, 2)!) p.id],
        }),
      );
    }
    return _repond({
      'orders': [
        for (final c in _commandes.values)
          if (c['status'] == 'paid') {'token': c['token'], 'event': c['event']},
      ],
    });
  }

  Future<Map<String, dynamic>> _creer(Map<String, dynamic> corps) async {
    await _lireEvenements();
    final e = _evenements!.firstWhere((e) => e.slug == corps['event']);
    final places = {for (final p in e.salle().places) p.id: p.cat};
    final sieges = [
      for (final id in corps['seats'] as List)
        {
          'id': id,
          'category': e.categories[places[id]!].nom,
          'priceXof': e.categories[places[id]!].prix,
          'entrance': 'Entrée Nord, sortie Parking',
        },
    ];
    final jeton = 'essai-${_n++}';
    final total = sieges.fold(0, (n, s) => n + (s['priceXof']! as int));
    return _commandes[jeton] = {
      if (tranches && total > 0) 'offer': _regles(total),
      'token': jeton,
      'event': e.slug,
      'status': 'pending',
      'expiresIn': 600,
      'feeXof': 0,
      'emailRequired': true,
      'secured': renforce,
      'totalXof': total,
      'seats': sieges,
    };
  }

  Map<String, dynamic> _regles(int total) => {
    'mode': 'free',
    'firstXof': (total * .3 / 5).ceil() * 5,
    'deadline': DateTime.now()
        .add(const Duration(days: 12))
        .toUtc()
        .toIso8601String(),
    'maxPayments': 4,
    'minPaymentXof': 1000,
    'feePercent': 2.5,
    'refunds': {
      for (final (r, frais) in const [
        ('cancelled', false),
        ('postponed', false),
        ('soldout', false),
        ('late', true),
        ('quit', true),
      ])
        r: {'percent': 100, 'minusFees': frais},
    },
  };

  void _verser(Map<String, dynamic> c) {
    final somme = c.remove('attend') as int, total = c['totalXof'] as int;
    final avant = c['plan'] as Map<String, dynamic>?;
    final verse = (avant?['paidXof'] as int? ?? 0) + somme;
    final encore = (avant?['paymentsLeft'] as int? ?? 4) - 1;
    c['plan'] = {
      ...?c.remove('offer') as Map<String, dynamic>? ?? avant,
      'paidXof': verse,
      'leftXof': total - verse,
      'paymentsLeft': encore,
      'leastXof': encore == 1 || total - verse < 1000 ? total - verse : 1000,
      'quitXof': (verse * .975).round(),
      'postponed': false,
      'stock': [
        {
          'category': (c['seats'] as List).first['category'],
          'left': 42,
          'percent': 14,
        },
      ],
      'payments': [
        ...?avant?['payments'] as List?,
        {
          'at': DateTime.now().toUtc().toIso8601String(),
          'method': 'orange',
          'amountXof': somme,
        },
      ],
    };
    verse < total ? c['status'] = 'plan' : _payer(c);
  }

  Future<void> _lireEvenements() async {
    if (_evenements != null) return;
    final r = await _vrai.get(Uri.parse('$site/api/events'));
    _evenements = [
      for (final e in jsonDecode(utf8.decode(r.bodyBytes)) as List)
        Evenement.lire(e as Map<String, dynamic>),
    ];
  }

  void _payer(Map<String, dynamic> c) {
    c['status'] = 'paid';
    for (final (i, s) in (c['seats'] as List).indexed) {
      if (renforce) {
        (s as Map)['ref'] = (_n * 16 + i).toRadixString(16).padLeft(16, '0');
        continue;
      }
      (s as Map)
        ..['code'] = '8TESSAIESSAIESSAIESSAESS${i + 1}'
        ..['qr'] = [
          for (final (y, ligne) in _qr.indexed)
            for (var x = 0; x < 25; x++)
              if (ligne >> x & 1 == 1) 'M$x ${y}h1v1h-1Z',
        ].join();
    }
  }

  String _page(String retour) => Uri.dataFromString(
    '<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">'
    '<style>body{font:17px -apple-system,Roboto,sans-serif;padding:32px 24px;color:#2a060c}'
    'a{display:block;padding:17px;margin-top:12px;border-radius:16px;text-align:center;'
    'text-decoration:none;font-weight:700;background:#e31837;color:#fff}'
    'a+a{background:#fce8eb;color:#e31837}</style>'
    '<h2>Page de paiement d’essai</h2><p>Aucun argent ne circule. Que se passe-t-il ?</p>'
    '<a href="$retour?reference=ESSAI-OUI">Le paiement réussit</a>'
    '<a href="$retour?reference=ESSAI-NON">Le paiement échoue</a>',
    mimeType: 'text/html',
    encoding: utf8,
  ).toString();

  http.StreamedResponse _repond(Object? corps, [int code = 200]) =>
      http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(corps))), code);
}

/// QR code « 8TESSAIESSAIESSAIESSAIESSA », une ligne de 25 points par nombre.
/// Il ne correspond à aucun billet : la porte le refuse.
const _qr = [
  0x1fc357f,
  0x1049541,
  0x174ab5d,
  0x174425d,
  0x174ed5d,
  0x105fc41,
  0x1fd557f, //
  0x15e00, 0x1d2eff9, 0x7d4dbe, 0x183daf2, 0x1524137, 0x11cee69, 0x1eb9221,
  0x1d9c6db, 0x103718d, 0x9f9bd1, 0x1118d00, 0x1d5f17f, 0x1f12f41, 0xffab5d,
  0x16c335d, 0x191aa5d, 0xc73a41, 0x1e8bd7f,
];
