import 'dart:math';
import 'langue.dart';

/// Une place d'une commande. Le QR code n'existe qu'une fois payée.
class Siege {
  Siege.lire(Map<String, dynamic> j)
    : id = j['id'] as String,
      categorie = j['category'] as String,
      prix = (j['priceXof'] as num?)?.toInt() ?? 0,
      plein = ((j['fullXof'] ?? j['priceXof']) as num?)?.toInt() ?? 0,
      code = j['code'] as String?,
      qr = j['qr'] as String?,
      ref = j['ref'] as String?,
      porte = j['entrance'] as String?,
      envoye = Envoi.lire(j['sent']),
      revente = Revente.lire(j['resale']),
      assurance = Assurance.lire(j['insurance']),
      entree = DateTime.tryParse(j['usedAt'] as String? ?? '')?.toUtc();
  final String id, categorie;
  final int prix;

  /// Prix sans la remise du code promo.
  final int plein;
  final String? code, qr;

  /// Référence d'un billet renforcé : le téléphone la signe.
  final String? ref;

  /// Par où passer : « Entrée Business et First ».
  final String? porte;

  /// Envoyé à quelqu'un d'autre : il n'est plus ici.
  final Envoi? envoye;

  /// Remise en vente : possible, en cours ou faite. Vide quand elle ne l'est pas.
  final Revente? revente;

  /// Assurée par celui qui l'a payée. Vide quand elle ne l'est pas.
  final Assurance? assurance;

  /// Une demande de remboursement attend sa réponse.
  bool get enDemande => assurance?.etat == EtatAssurance.demandee;

  /// Heure du scan à la porte.
  final DateTime? entree;

  static final _numerote = RegExp(
    r'^([A-Z]{1,2}(?: \p{L}+)?)(\d+)-(\d+)$',
    unicode: true,
  );

  /// Titre et valeur, comme sur le billet : « Bloc B », « rang 3 · siège 4 ».
  (String, String) get ou {
    final n = _numerote.firstMatch(id);
    if (n != null) {
      return (tr('Bloc {0}', [n[1]]), tr('rang {0} · siège {1}', [n[2], n[3]]));
    }
    final zone = id.split('/').first;
    return zone.startsWith('Libre ')
        ? (tr('Catégorie'), tr('Placement libre'))
        : (zone, tr('Debout'));
  }

  /// Numéro court à lire au téléphone ou à l'accueil.
  String get numero {
    if (ref case final r? when code == null) {
      final x = r.toUpperCase();
      return '8T-${x.substring(0, 3)}-${x.substring(3, 7)}';
    }
    final c = code;
    if (c == null || c.length < 9) return c ?? '';
    final fin = c.substring(c.length - 7);
    return '8T-${fin.substring(0, 3)}-${fin.substring(3)}';
  }
}

/// À qui un billet a été envoyé.
class Envoi {
  const Envoi._(this.a, this.reprenable);

  /// Adresse masquée.
  final String a;

  /// L'autre personne ne l'a pas encore mis sur son téléphone.
  final bool reprenable;
  static Envoi? lire(Object? j) => j is Map
      ? Envoi._(j['to'] as String? ?? '', j['canTakeBack'] == true)
      : null;
}

enum EtatRevente { possible, demandee, enVente, enAchat, vendue }

/// La revente d'une place par celui qui l'a payée.
class Revente {
  Revente._(Map j, this.etat)
    : ref = j['ref'] as String,
      prix = (j['priceXof'] as num).toInt(),
      frais = (j['feeXof'] as num).toInt(),
      rend = (j['backXof'] as num).toInt(),
      total = (j['totalXof'] as num).toInt(),
      fin = DateTime.parse(j['closesAt'] as String).toUtc(),
      depuis = DateTime.tryParse(j['at'] as String? ?? '')?.toUtc(),
      motif = j['reason'] as String?,
      rendu = j['refundedAt'] != null,
      accord = j['manual'] == true;
  final String ref;
  final EtatRevente etat;

  /// Payé par le client ; frais de l'opérateur retirés ; ce qu'il récupère ;
  /// ce que paie l'acheteur.
  final int prix, frais, rend, total;

  /// Heure limite pour trouver un acheteur, et dernier changement.
  final DateTime fin;
  final DateTime? depuis;

  /// Pourquoi la demande précédente a été refusée.
  final String? motif;

  /// L'argent est parti.
  final bool rendu;

  /// 8Tickets doit confirmer avant de publier.
  final bool accord;

  bool get active => etat != EtatRevente.possible && etat != EtatRevente.vendue;
  String get mot => switch (etat) {
    EtatRevente.demandee => tr('Revente demandée'),
    EtatRevente.vendue => tr('Billet revendu'),
    _ => tr('En vente'),
  };

  /// L'étiquette posée sur le billet, avec un acheteur en train de payer.
  String get court => switch (etat) {
    EtatRevente.demandee => tr('Demande envoyée'),
    EtatRevente.enAchat => tr('Un acheteur paie'),
    EtatRevente.vendue => tr('Vendu'),
    _ => tr('En vente'),
  };

  /// À suivre : en vente, ou vendue sans que l'argent soit parti.
  bool get suivie => active || (etat == EtatRevente.vendue && !rendu);

  static const _etats = {
    'possible': EtatRevente.possible,
    'requested': EtatRevente.demandee,
    'listed': EtatRevente.enVente,
    'buying': EtatRevente.enAchat,
    'sold': EtatRevente.vendue,
  };
  static Revente? lire(Object? j) {
    final etat = j is Map ? _etats[j['state']] : null;
    return etat == null ? null : Revente._(j as Map, etat);
  }
}

/// Un cas remboursé, et le justificatif demandé.
class Cas {
  Cas.lire(Map j)
    : code = j['code'] as String,
      nom = trSite(j['label'] as String),
      preuve = trSite(j['proof'] as String);
  final String code, nom, preuve;

  /// Le même cas, dit par le client.
  String get dit => switch (code) {
    'maladie' => tr('Je suis malade ou blessé'),
    'accident' => tr('J’ai eu un accident'),
    'deces' => tr('J’ai perdu un proche'),
    'vol' => tr('Mon vol est annulé'),
    _ => nom,
  };
  static List<Cas> liste(Object? l) => [
    for (final c in l as List? ?? const []) Cas.lire(c as Map),
  ];
}

/// L'assurance proposée avant de payer.
class Couverture {
  Couverture.lire(Map j)
    : oui = j['on'] == true,
      assureur = j['insurer'] as String,
      prime = (j['premiumXof'] as num).toInt(),
      montant = (j['coverXof'] as num).toInt(),
      places = (j['seats'] as num).toInt(),
      cas = Cas.liste(j['cases']),
      fin = DateTime.parse(j['lastAt'] as String).toUtc();

  /// Le client l'a choisie.
  final bool oui;
  final String assureur;

  /// Ce qu'elle coûte, et ce qu'elle rend.
  final int prime, montant;
  final int places;
  final List<Cas> cas;

  /// Dernier moment pour demander un remboursement.
  final DateTime fin;
}

enum EtatAssurance { assuree, demandee, acceptee }

/// L'assurance d'une place payée.
class Assurance {
  Assurance._(Map j, this.etat)
    : ref = j['ref'] as String,
      montant = (j['amountXof'] as num).toInt(),
      prime = (j['premiumXof'] as num).toInt(),
      cas = Cas.liste(j['cases']),
      fin = DateTime.parse(j['lastAt'] as String).toUtc(),
      _ouverte = j['canAsk'] == true,
      depuis = DateTime.tryParse(j['at'] as String? ?? '')?.toUtc(),
      reponse = DateTime.tryParse(j['dueAt'] as String? ?? '')?.toUtc(),
      motif = j['reason'] as String?,
      rendu = j['refundedAt'] != null;
  final String ref;
  final EtatAssurance etat;

  /// Ce que le client récupère ; ce que l'assurance a coûté.
  final int montant, prime;
  final List<Cas> cas;
  final DateTime fin;
  final bool _ouverte;

  /// Dernier changement, et dernier moment pour la réponse.
  final DateTime? depuis, reponse;

  /// Pourquoi la demande précédente a été refusée.
  final String? motif;

  /// L'argent est parti.
  final bool rendu;

  bool get demandable => _ouverte && fin.isAfter(DateTime.now());

  static const _etats = {
    'insured': EtatAssurance.assuree,
    'sent': EtatAssurance.demandee,
    'accepted': EtatAssurance.acceptee,
  };
  static Assurance? lire(Object? j) {
    final etat = j is Map ? _etats[j['state']] : null;
    return etat == null ? null : Assurance._(j as Map, etat);
  }
}

/// Les places d'une même catégorie : « 2 × Catégorie 1 ».
class Lot {
  Lot(this.sieges);
  final List<Siege> sieges;
  int get nombre => sieges.length;
  String get categorie => sieges.first.categorie;
  int get prix => sieges.first.prix;
  int get plein => sieges.first.plein;
  int get total => sieges.fold(0, (n, s) => n + s.plein);

  /// « Bloc I, rang 5, sièges 7 et 8 », une ligne par rang.
  String get ou {
    final rangs = <String, List<String>>{};
    for (final s in sieges) {
      final n = Siege._numerote.firstMatch(s.id);
      final (zone, place) = s.ou;
      n == null
          ? rangs.putIfAbsent(
              place == tr('Debout') ? tr('{0}, debout', [zone]) : place,
              () => [],
            )
          : rangs
                .putIfAbsent(tr('Bloc {0}, rang {1}', [n[1], n[2]]), () => [])
                .add(n[3]!);
    }
    return [
      for (final MapEntry(key: rang, value: l) in rangs.entries)
        switch (l..sort((a, b) => int.parse(a) - int.parse(b))) {
          [] => rang,
          [final un] => tr('{0}, siège {1}', [rang, un]),
          [...final debut, final fin] => tr('{0}, sièges {1} et {2}', [
            rang,
            debut.join(', '),
            fin,
          ]),
        },
    ].join('\n');
  }
}

/// Ce qui est rendu au client, selon la raison.
class Rendu {
  const Rendu(this.part, this.moinsFrais);

  /// De 0 à 100.
  final num part;
  final bool moinsFrais;
}

/// Les règles d'un paiement en plusieurs fois, choisies par 8Tickets.
class Conditions {
  Conditions.lire(Map<String, dynamic> j)
    : gardee = j['mode'] == 'reserved',
      premier = (j['firstXof'] as num?)?.toInt() ?? 0,
      minimum = (j['minPaymentXof'] as num).toInt(),
      fois = (j['maxPayments'] as num).toInt(),
      frais = j['feePercent'] as num? ?? 0,
      fin = DateTime.parse(j['deadline'] as String).toUtc(),
      _rendus = j['refunds'] as Map? ?? const {};

  /// La place est gardée jusqu'à la date limite.
  final bool gardee;
  final int premier, minimum, fois;
  final num frais;
  final DateTime fin;
  final Map _rendus;

  Rendu rendu(String cause) {
    final r = _rendus[cause] as Map?;
    return Rendu(r?['percent'] as num? ?? 100, r?['minusFees'] == true);
  }
}

class Versement {
  Versement.lire(Map<String, dynamic> j)
    : date = DateTime.parse(j['at'] as String).toUtc(),
      somme = (j['amountXof'] as num).toInt(),
      moyen =
          _moyens[j['method']] ??
          (j['method'] == 'card' ? trSite('Carte bancaire') : '${j['method']}');
  static const _moyens = {
    'orange': 'Orange Money',
    'mtn': 'MTN MoMo',
    'moov': 'Moov Money',
    'wave': 'Wave',
  };
  final DateTime date;
  final int somme;
  final String moyen;
}

/// Un paiement en plusieurs fois commencé.
class Plan {
  Plan.lire(Map<String, dynamic> j)
    : conditions = Conditions.lire(j),
      verse = (j['paidXof'] as num).toInt(),
      reste = (j['leftXof'] as num).toInt(),
      encore = (j['paymentsLeft'] as num).toInt(),
      auMoins = (j['leastXof'] as num).toInt(),
      rendrait = (j['quitXof'] as num?)?.toInt() ?? 0,
      reporte = j['postponed'] == true,
      arret = j['closedAs'] as String?,
      tenueJusqua = DateTime.tryParse(j['holdUntil'] as String? ?? ''),
      versements = [
        for (final v in j['payments'] as List? ?? const [])
          Versement.lire(v as Map<String, dynamic>),
      ],
      stock = [
        for (final s in j['stock'] as List? ?? const [])
          ((s as Map)['category'] as String, (s['left'] as num).toInt()),
      ];
  final Conditions conditions;

  /// `encore` : versements encore possibles. `auMoins` : le plus petit accepté maintenant.
  final int verse, reste, encore, auMoins;

  /// Ce qui serait rendu en arrêtant maintenant.
  final int rendrait;

  /// Le client doit dire s'il garde ses versements pour la nouvelle date.
  final bool reporte;

  /// soldout, late, quit, cancelled ou postponed ; vide, il continue.
  final String? arret;

  /// Places retenues le temps du dernier versement.
  final DateTime? tenueJusqua;
  final List<Versement> versements;

  /// Catégories choisies, et ce qu'il en reste à vendre.
  final List<(String, int)> stock;
}

/// La commande telle que le site la voit.
class Commande {
  Commande.lire(this.json)
    : jeton = json['token'] as String,
      statut = json['status'] as String,
      frais = (json['feeXof'] as num).toInt(),
      total = (json['totalXof'] as num).toInt(),
      annulation = json['cancelled'] as String?,
      rendu = (json['refund'] as Map?)?['done'] == true,
      aRendre =
          ((json['refund'] as Map?)?['amountXof'] as num?)?.toInt() ??
          (json['totalXof'] as num).toInt(),
      echec = json['failed'] == true,
      promo = json['promo'] as String?,
      remise = (json['discountXof'] as num?)?.toInt() ?? 0,
      aDesCodes = json['promos'] == true,
      emailExige = json['emailRequired'] == true,
      couverture = json['insurance'] == null
          ? null
          : Couverture.lire(json['insurance'] as Map),
      offre = json['offer'] == null
          ? null
          : Conditions.lire(json['offer'] as Map<String, dynamic>),
      plan = json['plan'] == null
          ? null
          : Plan.lire(json['plan'] as Map<String, dynamic>),
      revente = json['resale'] == true,
      renforce = json['secured'] == true,
      apparition = DateTime.tryParse(
        json['revealAt'] as String? ?? '',
      )?.toUtc(),
      porteur = json['device'] as String?,
      recu =
          // Après un paiement, un ancien serveur dit aussi `received` : paiement reçu, pas billet reçu.
          json.containsKey('receivedFrom')
          ? json['receivedFrom'] as String?
          : json['received'] == true
          ? ''
          : null,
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

  /// pending, plan (payée en partie), paid, expired, cancelled ou refund (payée trop tard, à rembourser).
  final String statut;
  final int frais, total;

  /// Pourquoi l'événement est annulé ; vide, il a lieu.
  final String? annulation;

  /// Le remboursement est parti, et son montant.
  final bool rendu;
  final int aRendre;
  final bool echec;

  /// Code promo appliqué, et ce qu'il enlève.
  final String? promo;
  final int remise;

  /// L'événement a des codes promo : on propose d'en écrire un.
  final bool aDesCodes;

  /// Le super admin demande l'e-mail pour cet achat.
  final bool emailExige;

  /// L'assurance proposée, ou déjà choisie.
  final Couverture? couverture;

  /// Le paiement en plusieurs fois est proposé, à ces conditions.
  final Conditions? offre;

  /// Il est commencé.
  final Plan? plan;
  final DateTime fin;
  final List<Siege> sieges;

  /// Achat d'un billet en revente : `frais` sont les frais de revente.
  final bool revente;

  /// Billets renforcés : un seul téléphone, et un QR code qui change sans arrêt.
  final bool renforce;

  /// Moment où le QR code s'affiche.
  final DateTime? apparition;

  /// Nom du téléphone qui porte les billets ; vide tant qu'aucun ne l'a fait.
  final String? porteur;

  /// Billet reçu : l'adresse masquée de qui l'a envoyé, vide si elle est inconnue.
  /// `null` : acheté ici.
  final String? recu;

  /// Du plus cher au moins cher.
  List<Lot> get lots {
    final l = <(String, int, int), List<Siege>>{};
    for (final s in sieges) {
      l.putIfAbsent((s.categorie, s.prix, s.plein), () => []).add(s);
    }
    return [for (final x in l.values) Lot(x)]
      ..sort((a, b) => b.prix.compareTo(a.prix));
  }

  bool get payee => statut == 'paid';
  bool get enPlan => statut == 'plan' && plan != null;

  /// Paiement en plusieurs fois arrêté avant la fin.
  bool get arretee => plan?.arret != null && !payee;

  /// Plus rien à montrer à l'entrée.
  bool get toutEntre =>
      sieges.every((s) => s.entree != null || s.envoye != null);

  /// Les places encore ici.
  int get restantes => sieges.where((s) => s.envoye == null).length;

  /// « Reçu de… » : ce billet vient de quelqu'un d'autre.
  String? get provenance {
    if (recu case final r?) {
      return r.isEmpty ? tr('Reçu d’un ami') : tr('Reçu de {0}', [r]);
    }
    return null;
  }

  /// « Envoyé à… » : des places sont parties chez quelqu'un d'autre.
  String? get envois {
    final l = [
      for (final s in sieges)
        if (s.revente?.etat != EtatRevente.vendue &&
            s.assurance?.etat != EtatAssurance.acceptee)
          ?s.envoye,
    ];
    if (l.isEmpty) return null;
    final a = {for (final e in l) e.a};
    return a.length > 1
        ? tr('{0} billets envoyés', [l.length])
        : a.first.isEmpty
        ? tr('Envoyé à une autre personne')
        : tr('Envoyé à {0}', [a.first]);
  }

  /// Les places revendues dont l'argent est parti : avant, elles sont « En revente ».
  List<Revente> get revendues => [
    for (final s in sieges)
      if (s.revente case final r? when r.etat == EtatRevente.vendue && r.rendu)
        r,
  ];
  String? get revendu {
    final l = revendues;
    if (l.isEmpty) return null;
    return l.length > 1
        ? tr('{0} billets revendus', [l.length])
        : tr('Billet revendu');
  }

  /// Les places que l'assurance rembourse.
  List<Assurance> get rembourses => [
    for (final s in sieges)
      if (s.assurance?.etat == EtatAssurance.acceptee) s.assurance!,
  ];
  String? get rembourse {
    final n = rembourses.length;
    return n == 0
        ? null
        : n > 1
        ? tr('{0} billets remboursés', [n])
        : tr('Billet remboursé');
  }

  /// Une demande attend sa réponse, ou l'argent n'est pas encore parti.
  bool get suivie =>
      reventeSuivie ||
      sieges.any((s) => s.enDemande) ||
      rembourses.any((a) => !a.rendu);

  /// Une revente est en route, ou l'argent n'est pas encore parti.
  bool get reventeSuivie => sieges.any((s) => s.revente?.suivie ?? false);

  /// La même commande, avec ce que le site vient d'en dire : entrées, téléphone, envois.
  Commande avecEtat(Map<String, dynamic> etat) {
    final l = etat['tickets'] as List;
    return Commande.lire({
      ...json,
      for (final c in const ['revealAt', 'device', 'receivedFrom'])
        if (etat.containsKey(c)) c: etat[c],
      'seats': [
        for (final (i, s) in (json['seats'] as List).indexed)
          {
            ...s as Map<String, dynamic>,
            'usedAt': (l[i] as Map)['usedAt'],
            if (renforce || (l[i] as Map).containsKey('sent'))
              'sent': (l[i] as Map)['sent'],
            'resale': (l[i] as Map)['resale'],
            'insurance': (l[i] as Map)['insurance'],
            // L'organisateur peut changer les portes après l'achat.
            if ((l[i] as Map).containsKey('entrance'))
              'entrance': (l[i] as Map)['entrance'],
          },
      ],
    });
  }

  bool get aRembourser => statut == 'refund';

  /// Billets payés d'un événement qui n'aura pas lieu.
  bool get annulee =>
      annulation != null && (aRembourser || statut == 'cancelled');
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
      nom = trSite(j['name'] as String),
      prestataire = j['provider'] as String,
      essai = j['test'] == true,
      libelle = j['showLabel'] != false,
      logo = j['logoFile'] as String?;
  final String code, nom, prestataire;

  /// Le super admin peut n'afficher que l'emblème de l'opérateur.
  final bool libelle;

  /// Le logo envoyé par le super admin ; sans lui, l'emblème dessiné dans l'app.
  final String? logo;

  /// Aucun argent ne circule.
  final bool essai;
  bool get carte => code == 'card';
}

/// Les points noirs d'un QR code, lus dans le tracé du site (`M3 0h1v1h-1Z…`).
class Qr {
  Qr(this.points);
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
