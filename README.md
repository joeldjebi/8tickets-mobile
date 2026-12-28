# 8Tickets, l'app mobile

App Flutter des acheteurs de billets, d'après la maquette B « Le Billet » (`8TICKETS/maquettes/mobile/b`).

- `flutter run` : lance l'app sur le téléphone branché ou le simulateur. Les événements viennent de https://8tickets.com.
- `flutter run --dart-define=ESSAI=true` : vrais événements, faux paiement. Rien n'est réservé ni débité ; les billets d'essai sont refusés à la porte.
- `flutter run --dart-define=SITE=http://localhost:3100` : avec le site de l'ordinateur (l'adresse doit être celle de `WEB_ORIGIN`, sinon l'API refuse les commandes).
- `flutter test` et `flutter analyze` : vérifications.

Fait : agenda, fiche, places, paiement, billet et « Mes billets ». Reste : la publication.

Agenda (`lib/agenda.dart`) : tout défile sauf le ruban des jours, qui s'affine en haut. Les jours vides y sont de simples traits. Sous le ruban, des filtres (`lib/filtres.dart`), montrés seulement s'ils servent. L'événement à la une est choisi par le super admin ; sans choix, c'est la prochaine vente ouverte. Recherche dans `lib/recherche.dart`, cartes et étiquettes dans `lib/sortie.dart`.

Favoris (`lib/favoris.dart`) : gardés sur le téléphone, sans compte ni serveur. Le téléphone programme lui-même un rappel la veille à 17 h, et un autre à l'ouverture de la vente si sa date est fixée. Ils sont refaits à chaque lecture de l'agenda.

Fiche (`lib/fiche.dart`) : l'affiche sur scène (`lib/scene.dart`), la salle en relief, puis les prix, qui allument leur catégorie. Le menu et la barre d'achat flottent.

Billets perdus (`lib/retrouver.dart`) : l'acheteur donne son e-mail ou son numéro, un code part à l'e-mail de l'achat, et le code ramène ses billets sur ce téléphone. En essai, aucun e-mail ne part et tout code de six chiffres est bon.

Paiement (`lib/paiement.dart`) : l'app garde les places dix minutes (`POST /orders`), enregistre la commande sur le téléphone, puis ouvre la page du prestataire dans l'app (`lib/prestataire.dart`). Elle se referme quand le prestataire renvoie vers `/commande/<jeton>/…`. Seul le site dit si une commande est payée ; l'app l'interroge aussi à chaque ouverture, pour retrouver un billet payé pendant qu'elle était fermée (`lib/portefeuille.dart`).

Billet (`lib/billet.dart`) : luminosité au maximum et écran allumé tant qu'il est montré (`lib/ecran.dart`, avec sa partie iPhone dans `AppDelegate.swift` et Android dans `MainActivity.kt`), réglage rendu ensuite. Toutes les six secondes, l'app demande au site si l'agent l'a scanné.

La salle (`lib/salle.dart`) est portée du moteur du site, `8TICKETS/apps/web/src/site/hall.js`. Si l'un change, l'autre doit suivre : `node test/temoins/temoin.mjs test/temoins/salles.json` refait le témoin, et `flutter test` compare.
