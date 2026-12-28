import 'dart:math';

/// Une place d'une commande. Le QR code n'existe qu'une fois payée.
class Siege {
  Siege.lire(Map<String, dynamic> j)
    : id = j['id'] as String,
      categorie = j['category'] as String,
      prix = (j['priceXof'] as num?)?.toInt() ?? 0,
      code = j['code'] as String?,
      qr = j['qr'] as String?,
      entree = DateTime.tryParse(j['usedAt'] as String? ?? '')?.toUtc();
  final String id, categorie;
  final int prix;
  final String? code, qr;

  /// Heure du scan à la porte.
  final DateTime? entree;

  static final _numerote = RegExp(r'^([A-Z]{1,2})(\d+)-(\d+)$');

  /// Titre et valeur, comme sur le billet : « Bloc B », « rang 3 · siège 4 ».
  (String, String) get ou {
    final n = _numerote.firstMatch(id);
    if (n != null) return ('Bloc ${n[1]}', 'rang ${n[2]} · siège ${n[3]}');
    final zone = id.split('/').first;
    return zone.startsWith('Libre ')
        ? ('Catégorie', 'Placement libre')
        : (zone, 'Debout');
  }

  /// Numéro court à lire au téléphone ou à l'accueil.
  String get numero {
    final c = code;
    if (c == null || c.length < 9) return c ?? '';
    final fin = c.substring(c.length - 7);
    return '8T-${fin.substring(0, 3)}-${fin.substring(3)}';
  }
}

/// Les places d'une même catégorie : « 2 × Catégorie 1 ».
class Lot {
  Lot(this.sieges);
  final List<Siege> sieges;
  int get nombre => sieges.length;
  String get categorie => sieges.first.categorie;
  int get prix => sieges.first.prix;
  int get total => sieges.fold(0, (n, s) => n + s.prix);

  /// « Bloc I, rang 5, sièges 7 et 8 », une ligne par rang.
  String get ou {
    final rangs = <String, List<String>>{};
    for (final s in sieges) {
      final n = Siege._numerote.firstMatch(s.id);
      final (zone, place) = s.ou;
      n == null
          ? rangs.putIfAbsent(
              place == 'Debout' ? '$zone, debout' : place,
              () => [],
            )
          : rangs
                .putIfAbsent('Bloc ${n[1]}, rang ${n[2]}', () => [])
                .add(n[3]!);
    }
    return [
      for (final MapEntry(key: rang, value: l) in rangs.entries)
        switch (l..sort((a, b) => int.parse(a) - int.parse(b))) {
          [] => rang,
          [final un] => '$rang, siège $un',
          [...final debut, final fin] =>
            '$rang, sièges ${debut.join(', ')} et $fin',
        },
    ].join('\n');
  }
}

/// La commande telle que le site la voit.
class Commande {
  Commande.lire(this.json)
    : jeton = json['token'] as String,
      statut = json['status'] as String,
      frais = (json['feeXof'] as num).toInt(),
      total = (json['totalXof'] as num).toInt(),
      echec = json['failed'] == true,
      emailExige = json['emailRequired'] == true,
      fin = DateTime.now().add(
        Duration(seconds: (json['expiresIn'] as num?)?.toInt() ?? 0),
      ),
      sieges = [
        for (final s in json['seats'] as List)
          Siege.lire(s as Map<String, dynamic>),
      ];

  final Map<String, dynamic> json;

  /// Secret : il suffit pour voir les billets.
  final String jeton;

  /// pending, paid, expired, cancelled ou refund (payée trop tard, à rembourser).
  final String statut;
  final int frais, total;
  final bool echec;

  /// Le super admin demande l'e-mail pour cet achat.
  final bool emailExige;
  final DateTime fin;
  final List<Siege> sieges;

  /// Du plus cher au moins cher.
  List<Lot> get lots {
    final l = <(String, int), List<Siege>>{};
    for (final s in sieges) {
      l.putIfAbsent((s.categorie, s.prix), () => []).add(s);
    }
    return [for (final x in l.values) Lot(x)]
      ..sort((a, b) => b.prix.compareTo(a.prix));
  }

  bool get payee => statut == 'paid';
  bool get toutEntre => sieges.every((s) => s.entree != null);

  /// La même commande, avec les heures d'entrée données par le site.
  Commande avecEntrees(List<String?> heures) => Commande.lire({
    ...json,
    'seats': [
      for (final (i, s) in (json['seats'] as List).indexed)
        {...s as Map<String, dynamic>, 'usedAt': heures[i]},
    ],
  });
  bool get aRembourser => statut == 'refund';
  Duration get reste {
    final d = fin.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  /// Les places sont encore gardées pour cet acheteur.
  bool get tenue => statut == 'pending' && reste > Duration.zero;
}

/// Un moyen de paiement ouvert par le super admin.
class Moyen {
  Moyen.lire(Map<String, dynamic> j)
    : code = j['code'] as String,
      nom = j['name'] as String,
      prestataire = j['provider'] as String,
      essai = j['test'] == true,
      libelle = j['showLabel'] != false;
  final String code, nom, prestataire;

  /// Le super admin peut n'afficher que l'emblème de l'opérateur.
  final bool libelle;

  /// Aucun argent ne circule.
  final bool essai;
  bool get carte => code == 'card';
}

/// Les points noirs d'un QR code, lus dans le tracé du site (`M3 0h1v1h-1Z…`).
class Qr {
  Qr.lire(String trace)
    : points = [
        for (final m in _point.allMatches(trace))
          (int.parse(m[1]!), int.parse(m[2]!)),
      ];
  static final _point = RegExp(r'M(\d+) (\d+)');
  final List<(int, int)> points;

  /// Les repères touchent les bords : le point le plus loin donne la taille.
  late final int taille = points.fold(0, (n, p) => max(n, max(p.$1, p.$2))) + 1;
}
