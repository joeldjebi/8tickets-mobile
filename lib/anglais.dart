/// L'anglais de l'app. À gauche, le texte français exact du code ou du site.
/// Un texte absent d'ici reste en français ; `flutter test test/langue_test.dart`
/// donne la liste de ce qui manque.
const anglais = <String, String>{
  // Accueil et « Mes billets »
  'Agenda': 'What’s on',
  'Mes billets': 'My tickets',
  'Vous êtes entré. Bonne soirée !': 'You’re in. Enjoy the show!',
  'Aucune sortie à venir.': 'Nothing coming up.',
  '1 place prête, même sans connexion': '1 ticket ready, even offline',
  '{0} places prêtes, même sans connexion': '{0} tickets ready, even offline',
  'À venir': 'Upcoming',
  'Envoyés': 'Sent',
  'Passés': 'Past',
  'Demain': 'Tomorrow',
  'Dans {0} jours': 'In {0} days',
  'Voir mon billet': 'See my ticket',
  'Il manque un billet ?': 'Missing a ticket?',
  'Reçu de {0}': 'From {0}',
  'Reçu d’un ami': 'From a friend',
  'Envoyé à {0}': 'Sent to {0}',
  'Envoyé à une autre personne': 'Sent to someone else',
  '{0} billets envoyés': '{0} tickets sent',
  'Paiement arrivé trop tard : nous allons vous rembourser.':
      'Your payment arrived too late: we will refund you.',
  'à rembourser': 'to refund',
  'remboursé': 'refunded',
  'Annulé': 'Cancelled',
  'Événement annulé.': 'Event cancelled.',
  'Événement annulé': 'Event cancelled',
  'Cet événement est annulé.': 'This event is cancelled.',
  'Nous vous avons remboursé {0}.': 'We have refunded you {0}.',
  'Nous vous remboursons {0}. Suivez-le dans « Mes billets ».':
      'We will refund you {0}. Follow it in “My tickets”.',
  'Entré': 'Used',
  'places': 'seats',
  'place': 'seat',
  'Pas encore de billet': 'No tickets yet',
  'Vos places achetées apparaîtront ici.':
      'The tickets you buy will appear here.',
  'Voir l’agenda': 'See what’s on',
  'J’ai déjà un billet': 'I already have a ticket',

  // Réglages
  'Réglages': 'Settings',
  'Automatique': 'Automatic',
  'Clair': 'Light',
  'Sombre': 'Dark',
  'Apparence': 'Appearance',
  'Langue': 'Language',
  'Automatique suit votre téléphone. Les textes des organisateurs restent dans leur langue.':
      'Automatic follows your phone. Text written by organisers stays in their language.',

  // Agenda
  'Rien ce jour-là. Voici la prochaine sortie.':
      'Nothing that day. Here is the next event.',
  'Pas de connexion': 'No connection',
  'Vérifiez votre réseau, puis réessayez.': 'Check your network and try again.',
  'Réessayer': 'Try again',
  'Rien de prévu pour l’instant': 'Nothing planned for now',
  'Les prochaines sorties arriveront ici.': 'Upcoming events will appear here.',
  'Rechercher': 'Search',
  'Que faire ces\nprochains jours ?': 'What’s on in\nthe coming days?',
  'Tout': 'All',
  'Sans connexion : voici la liste de votre dernière visite.':
      'Offline: this is the list from your last visit.',
  'Rien pendant {0} jours, sortie suivante':
      'Nothing for {0} days, go to next event',
  'Rien pendant 1 jour, sortie suivante': 'Nothing for 1 day, go to next event',
  'Aujourd’hui': 'Today',
  'AUJ.': 'TODAY',
  'Chargement des sorties': 'Loading events',
  'Mes favoris': 'My favourites',
  'Ce week-end': 'This weekend',
  'Ce mois-ci': 'This month',
  'À la une': 'Featured',
  'Découvrir': 'Discover',
  'dès ': 'from ',
  'dès': 'from',
  'Gratuit': 'Free',
  'Complet': 'Sold out',
  'Vente fermée': 'Sales closed',
  'Vente le {0} {1}': 'On sale {0} {1}',
  'Vente le {0} {1} à {2}': 'On sale {0} {1} at {2}',
  'Bientôt complet': 'Almost sold out',
  'Nouveau': 'New',

  // Genres d'événements
  'Concert': 'Concert',
  'Festival': 'Festival',
  'Humour': 'Comedy',
  'Théâtre': 'Theatre',
  'Danse': 'Dance',
  'Football': 'Football',
  'Sport': 'Sport',
  'Conférence': 'Talk',
  'Autre': 'Other',

  // Favoris et notifications du téléphone
  'Gardé. Pour être prévenu, autorisez les notifications.':
      'Saved. Allow notifications to get a reminder.',
  'Gardé. Rappel à l’ouverture de la vente.':
      'Saved. We’ll remind you when sales open.',
  'Gardé. Rappel la veille à {0} h.':
      'Saved. Reminder the day before at {0}:00.',
  'Gardé dans vos favoris.': 'Saved to your favourites.',
  'Retirer {0} des favoris': 'Remove {0} from favourites',
  'Garder {0}': 'Save {0}',
  'La vente est ouverte': 'Tickets are on sale',
  '{0} : choisissez vos places.': '{0}: choose your seats.',
  'C’est demain : {0}': 'It’s tomorrow: {0}',
  'Début à {0}, {1}.': 'Starts at {0}, {1}.',
  'Vos billets': 'Your tickets',
  'Billets prêts, QR code arrivé, date ou lieu changés.':
      'Tickets ready, QR code available, date or venue changed.',
  'Billet prêt, QR code arrivé, date ou lieu changés.':
      'Ticket ready, QR code available, date or venue changed.',
  'Nouveautés': 'News',
  'Nouvelles sorties et offres, si vous les avez demandées.':
      'New events and offers, if you asked for them.',
  'Rappels de vos sorties': 'Event reminders',
  'Autorisez les notifications dans les réglages du téléphone.':
      'Allow notifications in your phone settings.',
  'Recevoir les nouveautés': 'Get the latest news',
  'Nouvelles sorties et offres.': 'New events and offers.',
  'Activez les notifications': 'Turn on notifications',
  'Vos sorties préférées': 'Your favourite events',
  'Un rappel avant celles que vous avez mises en favori.':
      'A reminder before the ones you saved.',
  'Être prévenu des nouveaux événements ?': 'Hear about new events?',
  'Un message quand une nouvelle sortie arrive sur 8Tickets. Vous pouvez le couper dans les réglages de « Mes billets ».':
      'A message when a new event comes to 8Tickets. You can turn it off in the “My tickets” settings.',
  'Oui, me prévenir': 'Yes, notify me',
  'Non merci': 'No thanks',

  // Mise à jour
  'Nouvelle version': 'New version',
  'Mettre à jour': 'Update',
  'Mettez l’app à jour': 'Update the app',
  'Vos billets restent disponibles dans « Mes billets ».':
      'Your tickets are still available in “My tickets”.',
  'Ouvrez l’App Store ou le Play Store et cherchez 8Tickets.':
      'Open the App Store or Play Store and search for 8Tickets.',

  // Protection des billets
  'Ouvrir vos billets': 'Open your tickets',
  'Ouvrir mes billets': 'Open my tickets',
  'Vos billets sont protégés': 'Your tickets are protected',
  'Ouvrez-les avec votre visage, votre empreinte ou le code du téléphone.':
      'Open them with your face, your fingerprint or your phone passcode.',
  'Protéger vos billets ?': 'Protect your tickets?',
  'Votre visage, votre empreinte ou le code du téléphone sera demandé pour les ouvrir. Cela marche sans connexion.':
      'Your face, fingerprint or phone passcode will be needed to open them. It works offline.',
  'Protéger mes billets': 'Protect my tickets',
  'Visage, empreinte ou code du téléphone.':
      'Face, fingerprint or phone passcode.',
  'Ajoutez d’abord un code dans les réglages du téléphone.':
      'First add a passcode in your phone settings.',

  'Ouvrir les réglages': 'Open settings',
  'Continuer': 'Continue',
  'Plus tard': 'Later',

  // Recherche
  'Fermer la recherche': 'Close search',
  'Rechercher une sortie': 'Search for an event',
  'Artiste, salle, commune…': 'Artist, venue, district…',
  'Aucune sortie trouvée': 'No events found',
  'Essayez un autre mot, une commune ou un mois.':
      'Try another word, a district or a month.',

  // Fiche d'un événement
  'Affiche de {0}': 'Poster for {0}',
  'Retour à l’agenda': 'Back to events',
  'Organisé par {0}': 'Organised by {0}',
  'Les places': 'Tickets',
  'Places non numérotées : vous vous installez librement dans votre catégorie.':
      'Unnumbered seats: sit anywhere in your category.',
  'Début à {0}': 'Starts at {0}',
  'Portes à {0}': 'Doors at {0}',
  'jours': 'days',
  'jour': 'day',
  'La salle en relief': '3D view of the venue',
  'S’asseoir pour voir': 'See the view',
  'Quitter cette vue': 'Leave this view',
  'Prendre mes places': 'Get tickets',

  // Choix des places
  'Bloc {0}': 'Block {0}',
  'rang {0} · siège {1}': 'row {0} · seat {1}',
  'Catégorie': 'Category',
  'Placement libre': 'Free seating',
  'Debout': 'Standing',
  '{0}, debout': '{0}, standing',
  'Bloc {0}, rang {1}': 'Block {0}, row {1}',
  '{0}, siège {1}': '{0}, seat {1}',
  '{0}, sièges {1} et {2}': '{0}, seats {1} and {2}',
  'Huit places maximum par commande': 'Eight seats at most per order',
  '{0} places': '{0} seats',
  '{0} place': '{0} seat',
  'Pas de connexion : des places ont pu être prises.':
      'No connection: some seats may have been taken.',
  'Des places que vous aviez choisies viennent d’être prises.':
      'Some of the seats you chose have just been taken.',
  'Une de vos places vient d’être prise. Choisissez-en une autre.':
      'One of your seats has just been taken. Choose another one.',
  'Plus de place libre dans cette catégorie': 'No seats left in this category',
  '{0} : plus de place libre': '{0}: no seats left',
  'Cette place n’est pas en vente': 'This seat is not for sale',
  'Cette place est déjà prise': 'This seat is already taken',
  'Catégorie changée : {0}': 'Category changed: {0}',
  'Pas assez de places côte à côte ici. Essayez une autre catégorie.':
      'Not enough seats side by side here. Try another category.',
  '{0} : complet': '{0}: sold out',
  'Le temps est écoulé : vos places ne sont plus gardées.':
      'Time is up: your seats are no longer held.',
  'Combien de places ?': 'How many tickets?',
  'Pas de numéro : vous vous installez librement dans votre catégorie.':
      'No seat numbers: sit anywhere in your category.',
  'Plus que {0}': 'Only {0} left',
  'place {0}': '{0} seat',
  'Vue de la salle, indicative': 'View of the venue, for guidance only',
  'Plan de la salle en relief. Le bouton Choisir pour moi place automatiquement.':
      '3D seating plan. The Choose for me button picks seats automatically.',
  'Vue indicative depuis {0}': 'Approximate view from {0}',
  'Vue depuis {0}, debout': 'View from {0}, standing',
  'Bloc {0}, rang {1}, siège {2}': 'Block {0}, row {1}, seat {2}',
  'Vue indicative. Glissez pour tourner.': 'Approximate view. Drag to turn.',
  'Bloc {0} · rien de libre en {1}': 'Block {0} · nothing left in {1}',
  'Bloc {0} · {1} libres en {2}': 'Block {0} · {1} left in {2}',
  'Bloc {0} · 1 libre en {1}': 'Block {0} · 1 left in {1}',
  'Touchez un bloc, puis vos sièges': 'Tap a block, then your seats',
  'Vos places sont choisies': 'Your seats are chosen',
  'Votre place est choisie': 'Your seat is chosen',
  'Choisir pour moi': 'Choose for me',
  'Ma vue': 'My view',
  ' + {0} de frais': ' + {0} fee',
  'Choisissez une place': 'Choose a seat',
  'Un instant…': 'One moment…',
  'Retirer une {0}': 'Remove one {0}',
  'Ajouter une {0}': 'Add one {0}',
  'Aucune place choisie': 'No seat chosen',
  'Total': 'Total',
  'Places': 'Seats',
  'Paiement': 'Payment',
  'Billet': 'Ticket',

  // Paiement
  'Entrez votre adresse e-mail.': 'Enter your email address.',
  'Le numéro commence par 01, 05 ou 07.':
      'The number starts with 01, 05 or 07.',
  'Ouverture du paiement': 'Opening payment',
  'Vous allez payer avec {0}.': 'You will pay with {0}.',
  'Le temps est écoulé': 'Time is up',
  'Vérification du paiement': 'Checking your payment',
  'Cela prend quelques secondes. Gardez cette page ouverte.':
      'This takes a few seconds. Keep this page open.',
  'Pas encore de paiement reçu': 'No payment received yet',
  'Si vous venez de valider, patientez : votre billet s’affichera tout seul.':
      'If you have just confirmed, please wait: your ticket will appear by itself.',
  'C’est plus long que prévu. Vous pouvez quitter cette page : votre billet arrivera dans « Mes billets ».':
      'This is taking longer than expected. You can leave this page: your ticket will arrive in “My tickets”.',
  'Votre paiement est arrivé après la fin de la réservation. Nous avons bien reçu l’argent et nous allons vous rembourser.':
      'Your payment arrived after the booking expired. We received the money and will refund you.',
  'Ces places ne sont plus libres': 'These seats are no longer available',
  'Le paiement n’a pas abouti. Vous pouvez réessayer.':
      'The payment did not go through. You can try again.',
  'Vos places ont été remises en vente.': 'Your seats are back on sale.',
  'C’est confirmé': 'It’s confirmed',
  'Paiement reçu': 'Payment received',
  'Vos billets sont en cours d’impression.': 'Your tickets are printing.',
  'Votre billet est en cours d’impression.': 'Your ticket is printing.',
  'En continuant, vous acceptez les conditions de vente.':
      'By continuing, you accept the terms of sale.',
  'Où envoyer vos billets ?': 'Where should we send your tickets?',
  'Où envoyer votre billet ?': 'Where should we send your ticket?',
  'Adresse e-mail': 'Email address',
  'Votre e-mail': 'Your email',
  'Votre e-mail (facultatif)': 'Your email (optional)',
  'Il sert aussi à les retrouver si vous changez de téléphone.':
      'It also helps you find them if you change phones.',
  'Vos places sont gratuites': 'Your tickets are free',
  'Comment voulez-vous payer ?': 'How would you like to pay?',
  'Vos places sont gardées encore ': 'Your seats are held for ',
  'Votre place est gardée encore ': 'Your seat is held for ',
  'Recevoir mes billets': 'Get my tickets',
  'Recevoir mon billet': 'Get my ticket',
  'Pas de connexion.': 'No connection.',
  'Le paiement est momentanément indisponible. Réessayez dans quelques minutes.':
      'Payment is temporarily unavailable. Try again in a few minutes.',
  'Paiement d’essai : aucun argent ne circule.':
      'Test payment: no money changes hands.',
  'Votre commande': 'Your order',
  '{0} fois': '{0} times',
  '{0} la place': '{0} each',
  'Frais de commande': 'Order fee',
  'Total à payer': 'Total to pay',
  'Sur une page sécurisée': 'On a secure page',
  'Fermer': 'Close',
  'Vous entrerez votre carte sur la page sécurisée de {0}. 8Tickets ne voit jamais son numéro.':
      'You will enter your card on {0}’s secure page. 8Tickets never sees its number.',
  'Vous validerez sur la page sécurisée de {0}.':
      'You will confirm on {0}’s secure page.',
  'Payer {0}': 'Pay {0}',
  'Numéro Mobile Money : {0}': 'Mobile Money number: {0}',
  'vide': 'empty',
  'Effacer': 'Delete',
  'Effacer l’e-mail': 'Clear email',
  'Effacer le numéro': 'Clear number',
  'Choisir d’autres places': 'Choose other seats',
  'Aller à Mes billets': 'Go to My tickets',
  'Reprendre le paiement': 'Resume payment',
  'Choisir un autre moyen': 'Choose another method',
  'Carte bancaire': 'Bank card',
  'Cette app de paiement n’est pas installée sur ce téléphone.':
      'This payment app is not installed on this phone.',
  'Paiement avec {0}': 'Payment with {0}',
  'Fermer la page de paiement': 'Close the payment page',
  'Nous vérifions votre paiement': 'We are checking your payment',
  'Si vous avez validé, ne payez pas une deuxième fois : votre billet s’affichera tout seul.':
      'If you have confirmed, do not pay again: your ticket will appear by itself.',
  'La page de paiement ne s’ouvre pas.': 'The payment page won’t open.',
  'Vérifiez votre connexion. Vos places restent gardées.':
      'Check your connection. Your seats are still held.',

  // Billet
  'Entrez le code': 'Enter the code',
  'Nous l’avons envoyé à {0}. Regardez aussi dans les indésirables.':
      'We sent it to {0}. Check your spam folder too.',
  'Code à 6 chiffres': '6-digit code',
  'Mettre sur ce téléphone': 'Move to this phone',
  'Envoyer à un ami': 'Send to a friend',
  '{0}, {1} quittera ce téléphone et n’ouvrira l’entrée que sur celui de votre ami.':
      '{0}, {1} will leave this phone and will only work on your friend’s.',
  'E-mail de votre ami': 'Your friend’s email',
  'Envoyer le billet': 'Send the ticket',
  'Fermer le billet': 'Close the ticket',
  'Mon billet': 'My ticket',
  'BILLET {0}/{1}': 'TICKET {0}/{1}',
  '{0} à {1}': '{0} at {1}',
  'Place': 'Seat',
  'Votre porte': 'Your entrance',
  'Salle': 'Venue',
  'Dans': 'In',
  '{0} jours': '{0} days',
  '1 jour': '1 day',
  'Date': 'Date',
  'Passé': 'Past',
  'QR code du billet {0} sur {1}': 'QR code for ticket {0} of {1}',
  'Billet envoyé': 'Ticket sent',
  'Il est à une autre personne.': 'It belongs to someone else.',
  'Il est maintenant à {0}.': 'It now belongs to {0}.',
  'Le reprendre': 'Take it back',
  'Téléphone non compatible': 'Phone not supported',
  'Présentez-vous au guichet avec le numéro et l’e-mail de l’achat.':
      'Go to the ticket desk with the phone number and email used to buy it.',
  'Un instant': 'One moment',
  'Nous préparons votre billet.': 'We are preparing your ticket.',
  'Billet lié à un autre appareil': 'Ticket linked to another device',
  'Pas encore sur ce téléphone': 'Not on this phone yet',
  'C’est normal si vous avez réinstallé l’app ou ouvert le billet dans votre navigateur. Demandez un code par e-mail.':
      'This is normal if you reinstalled the app or opened the ticket in your browser. Request a code by email.',
  'Il faut du réseau une fois, pour le préparer.':
      'You need a connection once, to prepare it.',
  'Utiliser ce téléphone': 'Use this phone',
  'Le QR code arrive': 'QR code coming soon',
  'Il apparaîtra ici le {0} à {1}, même sans réseau.':
      'It will appear here on {0} at {1}, even offline.',
  'Écran filmé': 'Screen being recorded',
  'Arrêtez l’enregistrement ou le partage d’écran pour voir le QR code.':
      'Stop screen recording or sharing to see the QR code.',
  'OFFERT': 'FREE',
  'PAYÉ': 'PAID',
  'Bienvenue !': 'Welcome!',
  'Entré à {0}': 'Entered at {0}',
  'Envoyer ce billet à un ami': 'Send this ticket to a friend',
  'Luminosité au maximum': 'Full brightness',
  'Marche sans connexion': 'Works offline',
  'Conditions de vente': 'Terms of sale',
  'Données personnelles': 'Privacy',

  // Portes, telles que le site les écrit : les plus précises d'abord
  'Entrée {0}, sortie {1}': '{0} entrance, {1} exit',
  'Entrée et sortie {0}': '{0} entrance and exit',
  'Entrée {0}': '{0} entrance',
  'Sortie {0}': '{0} exit',
  'Porte {0}': 'Door {0}',
  'Entrée et sortie': 'Entrance and exit',
  'Entrée': 'Entrance',
  'Sortie': 'Exit',
  'Porte': 'Door',
  'Nord': 'North',
  'Sud': 'South',
  'Est': 'East',
  'Ouest': 'West',

  // Retrouver ses billets
  'Entrez votre e-mail ou votre numéro.': 'Enter your email or phone number.',
  'Entrez les 6 chiffres du code.': 'Enter the 6 digits of the code.',
  'Cette adresse n’est pas complète.': 'This address is not complete.',
  'Retour': 'Back',
  'Mettre un billet sur ce téléphone': 'Put a ticket on this phone',
  'Entrez l’e-mail ou le numéro de l’achat. Un ami vous a envoyé un billet ? Entrez l’e-mail où vous l’avez reçu.':
      'Enter the email or phone number used to buy it. Did a friend send you a ticket? Enter the email that received it.',
  'Un billet que vous avez envoyé ne revient pas ici.':
      'A ticket you sent to someone does not come back here.',
  'E-mail ou numéro de téléphone': 'Email or phone number',
  'E-mail ou numéro': 'Email or number',
  'Recevoir le code': 'Get the code',
  ' et ': ' and ',
  'Si des billets à venir sont liés à {0}, le code vient d’y être envoyé. Regardez aussi dans les indésirables.':
      'If upcoming tickets are linked to {0}, the code has just been sent there. Check your spam folder too.',
  'Voir mes billets': 'See my tickets',
  'Renvoyer un code': 'Send a new code',

  // Avis
  'Donner mon avis': 'Leave a review',
  'Votre note : {0} sur 5': 'Your rating: {0} out of 5',
  'Vous pourrez donner votre avis après l’événement.':
      'You can leave a review after the event.',
  'Il est trop tard pour donner ou changer cet avis.':
      'It is too late to leave or change this review.',
  'Seules les personnes venues peuvent donner leur avis.':
      'Only people who attended can leave a review.',
  'Choisissez une note de 1 à 5 étoiles.': 'Choose a rating from 1 to 5 stars.',
  'Merci ! Votre avis est enregistré.': 'Thank you! Your review is saved.',
  'Décevant': 'Disappointing',
  'Moyen': 'Average',
  'Bien': 'Good',
  'Très bien': 'Very good',
  'Inoubliable': 'Unforgettable',
  'Comment était {0} ?': 'How was {0}?',
  '1 étoile, {0}': '1 star, {0}',
  '{0} étoiles, {1}': '{0} stars, {1}',
  'Un mot de plus (facultatif)': 'A few words (optional)',
  'Changer mon avis': 'Change my review',
  'Envoyer mon avis': 'Send my review',
  'L’organisateur lit votre avis sans voir votre nom.':
      'The organiser reads your review without seeing your name.',
  'Écrivez un commentaire de 1 000 caractères au plus.':
      'Write a comment of 1,000 characters at most.',

  // Messages du site (apps/api)
  'Pas de connexion. Réessayez dans un instant.':
      'No connection. Try again in a moment.',
  'Le site ne répond pas.': 'The site is not responding.',
  'Trop d’essais. Attendez une minute.': 'Too many attempts. Wait a minute.',
  'Trop d’essais. Patientez un moment avant de recommencer.':
      'Too many attempts. Please wait a moment before trying again.',
  'Entrez une adresse e-mail valide.': 'Enter a valid email address.',
  'Entrez une adresse e-mail, ou un numéro à 10 chiffres qui commence par 01, 05 ou 07.':
      'Enter an email address, or a 10-digit number starting with 01, 05 or 07.',
  'Aucun billet à venir avec ce numéro. Essayez avec votre adresse e-mail.':
      'No upcoming tickets with this number. Try your email address.',
  'Ces billets ont été achetés sans adresse e-mail : nous ne pouvons pas vous les envoyer. Ouvrez-les sur le téléphone utilisé pour l’achat.':
      'These tickets were bought without an email address, so we cannot send them. Open them on the phone used to buy them.',
  'Clé de téléphone refusée.': 'Phone key rejected.',
  'Ce code n’est pas le bon, ou il n’est plus valable. Vérifiez-le, ou demandez-en un nouveau.':
      'This code is wrong or has expired. Check it, or ask for a new one.',
  'Choisissez au moins une place.': 'Choose at least one seat.',
  'Huit places maximum par commande.': 'Eight seats at most per order.',
  'Choisissez un moyen de paiement.': 'Choose a payment method.',
  'Entrez un numéro à 10 chiffres qui commence par 01, 05 ou 07.':
      'Enter a 10-digit number starting with 01, 05 or 07.',
  'Un paiement est déjà en cours pour vos places. Terminez-le, ou attendez la fin de la réservation.':
      'A payment is already in progress for your seats. Finish it, or wait until the booking expires.',
  'Entrez votre adresse e-mail : vos billets y seront envoyés.':
      'Enter your email address: your tickets will be sent there.',
  'Commande introuvable.': 'Order not found.',
  'Le temps est écoulé. Choisissez à nouveau vos places.':
      'Time is up. Choose your seats again.',
  'Événement introuvable.': 'Event not found.',
  'La vente est terminée pour cet événement.':
      'Sales have ended for this event.',
  'La vente n’est pas ouverte pour cet événement.':
      'Sales are not open for this event.',
  'Une de ces places vient d’être prise. Choisissez-en une autre.':
      'One of these seats has just been taken. Choose another one.',
  'Ces billets sont déjà sur un autre téléphone. Demandez un code pour les déplacer.':
      'These tickets are already on another phone. Ask for a code to move them.',
  'Ce code n’est pas pour ces billets.': 'This code is not for these tickets.',
  'Ces billets viennent de changer de téléphone. Rechargez la page.':
      'These tickets have just moved to another phone. Refresh the page.',
  'Ces billets ont été achetés sans adresse e-mail. Présentez-vous au guichet de l’événement.':
      'These tickets were bought without an email address. Go to the ticket desk at the event.',
  'C’est votre propre adresse e-mail.': 'This is your own email address.',
  'Ce billet a déjà été envoyé trop de fois.':
      'This ticket has already been sent too many times.',
  'Ce billet n’est plus à reprendre.':
      'This ticket can no longer be taken back.',
  'Trop tard : ce billet est déjà sur le téléphone de l’autre personne.':
      'Too late: this ticket is already on the other person’s phone.',
  'Billet introuvable.': 'Ticket not found.',
  'Ce billet a déjà été envoyé.': 'This ticket has already been sent.',
  'Ce billet a déjà servi à l’entrée.':
      'This ticket has already been used at the door.',
  'L’heure de ce téléphone n’est pas juste. Rechargez la page.':
      'This phone’s clock is wrong. Refresh the page.',
  'Faites-le depuis le téléphone qui porte ces billets.':
      'Do this from the phone that holds these tickets.',
  'Cette commande n’est pas encore payée.':
      'This order has not been paid for yet.',
  'Les billets de cet événement s’ouvrent sur tous les téléphones.':
      'Tickets for this event open on any phone.',
  'Vous avez envoyé ces billets.': 'You have sent these tickets.',
  'Prestataire inconnu.': 'Unknown provider.',
  'Moyen de paiement inconnu.': 'Unknown payment method.',
  'Ce moyen de paiement n’est pas disponible pour le moment.':
      'This payment method is not available right now.',
  'Entrez votre numéro Mobile Money.': 'Enter your Mobile Money number.',
  '{0} ne répond pas. Réessayez, ou choisissez un autre moyen de paiement.':
      '{0} is not responding. Try again, or choose another payment method.',
  'Paiement introuvable.': 'Payment not found.',

  // Partage, liste d'attente et code promo
  'Lien copié.': 'Link copied.',
  '{0}, Côte d’Ivoire': '{0}, Côte d’Ivoire',
  'Ajouter à mon agenda': 'Add to my calendar',
  'Itinéraire': 'Directions',
  'Itinéraire vers la salle': 'Directions to the venue',
  'Impossible à ouvrir ici.': 'Can’t be opened here.',
  'Ouverture des portes à {0}.': 'Doors open at {0}.',
  'C’est noté': 'You’re on the list',
  'C’est complet pour l’instant': 'Sold out for now',
  'La vente n’est pas ouverte': 'Sales are not open',
  'Vous recevrez un seul message, dès qu’on peut acheter. Rien n’est réservé : les premiers arrivés sont les premiers servis.':
      'You will get a single message as soon as tickets are on sale. Nothing is reserved: first come, first served.',
  'Les notifications sont éteintes. Laissez votre e-mail pour être prévenu.':
      'Notifications are off. Leave your email to be notified.',
  'Nous vous prévenons si des places se libèrent.':
      'We will let you know if seats become available.',
  'Nous vous prévenons quand elle ouvre.':
      'We will let you know when they open.',
  'Prévenez-moi': 'Notify me',
  'Entrez votre code.': 'Enter your code.',
  'Retirer le code': 'Remove the code',
  'Code promo': 'Promo code',
  'Code {0}': 'Code {0}',
  'Appliquer le code': 'Apply the code',
  'Un paiement est déjà lancé : le prix ne peut plus changer.':
      'A payment has already started: the price can no longer change.',
  'Ce code vaut seulement pour : {0}.': 'This code is only valid for: {0}.',
  'Ces places sont déjà gratuites.': 'These seats are already free.',
  'Ce code a déjà servi à tout son monde.': 'This code has reached its limit.',
  'Il ne reste que {0} places avec ce code. Prenez-en moins pour en profiter.':
      'Only {0} seats are left with this code. Take fewer to use it.',
  'Il ne reste que {0} place avec ce code. Prenez-en moins pour en profiter.':
      'Only {0} seat is left with this code. Take fewer to use it.',
  'Ce code n’est plus valable.': 'This code is no longer valid.',
  'Il y a des places en ce moment : vous pouvez les choisir tout de suite.':
      'Seats are available right now: you can choose them.',
  'Le prix vient de changer. Vérifiez-le, puis réessayez.':
      'The price has just changed. Check it, then try again.',

  // Paiement en plusieurs fois
  'Rien n’est rendu.': 'Nothing is refunded.',
  'Tout est rendu, moins {0} de frais de paiement.':
      'Everything is refunded, minus {0} in payment fees.',
  'Tout est rendu.': 'Everything is refunded.',
  '{0} rendus, moins {1} de frais de paiement.':
      '{0} is refunded, minus {1} in payment fees.',
  '{0} rendus.': '{0} is refunded.',
  'En une fois': 'Pay in full',
  'En plusieurs fois': 'Pay in instalments',
  'Continuer le paiement': 'Continue paying',
  'Choisissez votre place': 'Choose your seat',
  'Touchez un prix, ses places s’allument.':
      'Tap a price to light up its seats.',
  'À propos': 'About',
  'Lire la suite': 'Read more',
  'Réduire': 'Show less',
  'Bon à savoir': 'Good to know',
  'Venez en avance, l’entrée est plus rapide.': 'Come early to get in faster.',
  'Billet sur votre téléphone': 'Ticket on your phone',
  'Il est dans « Mes billets », même sans réseau.':
      'Find it in “My tickets”, even offline.',
  'Partager': 'Share',
  'Voir l’affiche de {0} en grand': 'View the {0} poster full size',
  'Retour à l’accueil': 'Back to home',
  'Payable en plusieurs fois': 'Can be paid in instalments',
  '{0} maintenant': '{0} now',
  'Date limite': 'Deadline',
  'Payez tout avant le {0}.': 'Pay everything before {0}.',
  'Versements': 'Instalments',
  '{0} au plus, quand vous voulez, au moins {1} chacun.':
      '{0} at most, whenever you like, at least {1} each.',
  'Votre place': 'Your seat',
  'Elle est gardée pour vous jusqu’à la date limite.':
      'It is held for you until the deadline.',
  'Elle n’est pas réservée. Les autres peuvent acheter pendant que vous payez. Nous vous prévenons quand les billets s’épuisent.':
      'It is not held. Others can buy while you are paying. We will let you know when tickets run low.',
  'Si vous arrêtez': 'If you stop',
  'Date dépassée': 'Deadline missed',
  'Plus de billets': 'Sold out',
  'Événement reporté': 'Event postponed',
  'Vous gardez vos versements, ou vous êtes remboursé.':
      'You keep what you have paid, or you are refunded.',
  'J’ai lu ces conditions et je les accepte.':
      'I have read and accept these terms.',
  'Vos places sont gardées quelques minutes.':
      'Your seats are held for a few minutes.',
  'Payez le reste maintenant.': 'Pay the rest now.',
  'Votre place est gardée jusqu’à la date limite.':
      'Your seat is held until the deadline.',
  'Votre place n’est pas réservée.': 'Your seat is not held.',
  'Il reste {0} billets « {1} ».': '{0} “{1}” tickets left.',
  'Il reste {0} billet « {1} ».': '{0} “{1}” ticket left.',
  'Reste à payer': 'Left to pay',
  'avant le {0}': 'before {0}',
  'Payé {0} sur {1}': 'Paid {0} of {1}',
  '{0} versements possibles': '{0} payments left',
  '{0} versement possible': '{0} payment left',
  'Appuyez encore pour confirmer': 'Tap again to confirm',
  'Me rembourser': 'Refund me',
  'Arrêter mon paiement': 'Stop paying',
  'L’événement est reporté.': 'The event is postponed.',
  'Gardez vos versements pour la nouvelle date, ou soyez remboursé de {0}.':
      'Keep what you have paid for the new date, or get {0} back.',
  'Je garde': 'Keep it',
  'Mes versements': 'My payments',
  'Les conditions': 'The terms',
  'Si vous arrêtez, vous récupérez {0} sur les {1} versés, et votre commande est annulée.':
      'If you stop, you get back {0} of the {1} paid, and your order is cancelled.',
  'Il n’y a plus assez de billets.': 'There are not enough tickets left.',
  'La date limite est passée.': 'The deadline has passed.',
  'L’événement a été reporté.': 'The event was postponed.',
  'Votre paiement est arrêté.': 'Your payment has been stopped.',
  'Entrez une somme de {0} à {1}.': 'Enter an amount from {0} to {1}.',
  'Si vous venez de valider, patientez : votre versement s’affichera tout seul.':
      'If you have just approved it, hold on: your payment will show up by itself.',
  'C’est plus long que prévu. Vous pouvez quitter cette page : votre versement s’affichera dans « Mes billets ».':
      'This is taking longer than expected. You can leave this page: your payment will show in “My tickets”.',
  'Vous y recevrez aussi le suivi de vos versements.':
      'We will also send updates on your payments there.',
  'Combien versez-vous maintenant ?': 'How much will you pay now?',
  'C’est votre dernier versement : il solde tout.':
      'This is your last payment: it settles everything.',
  'De {0} à {1}.': 'From {0} to {1}.',
  'Versement reçu. Merci !': 'Payment received. Thank you!',
  'Selon les conditions acceptées, il n’y a rien à vous rendre.':
      'Under the terms you accepted, there is nothing to refund.',
  'Verser {0}': 'Pay {0}',
  'Payez le reste avant le {0}': 'Pay the rest before {0}',
  'Arrêté': 'Stopped',
  'à payer': 'to pay',
  'Quel billet revendre ?': 'Which ticket do you want to resell?',
  'Revendre mon billet': 'Resell my ticket',
  'Votre dernière demande n’a pas abouti : {0}':
      'Your last request was not accepted: {0}',
  'Vous l’avez payé': 'You paid',
  'Frais de l’opérateur': 'Payment operator fee',
  'Vous récupérez': 'You get back',
  '8Tickets confirme, puis propose votre place':
      '8Tickets confirms, then offers your place',
  'Votre place est proposée': 'Your place is offered',
  'Rendus par des spectateurs qui ne peuvent plus venir. Un nouveau billet est créé pour vous.':
      'Returned by people who can no longer come. A new ticket is created for you.',
  'Les acheteurs la voient à {0}, frais de revente compris.':
      'Buyers see it at {0}, resale fee included.',
  'Si elle est achetée': 'If it is bought',
  'Votre billet s’arrête et nous vous remboursons.':
      'Your ticket stops working and we refund you.',
  'Si elle ne part pas': 'If it does not sell',
  'Après le {0}, votre billet reste à vous et marche à l’entrée.':
      'After {0}, your ticket stays yours and works at the entrance.',
  'Demander la revente': 'Request the resale',
  'Mettre en vente': 'Put on sale',
  'Garder mon billet': 'Keep my ticket',
  'Demande envoyée': 'Request sent',
  'Mise en vente': 'Put on sale',
  'Proposée aux acheteurs': 'Offered to buyers',
  'Nous vérifions votre demande': 'We are checking your request',
  'à {0}, frais de revente compris': 'at {0}, resale fee included',
  'Un acheteur est en train de payer': 'A buyer is paying right now',
  'Achetée : vous récupérez {0}': 'Bought: you get back {0}',
  'Fin des reventes : {0}': 'Resale ends: {0}',
  'Tant qu’il n’est pas acheté, votre billet reste valable.':
      'Until it is bought, your ticket stays valid.',
  'Retirer de la vente': 'Take off sale',
  'Un empêchement ?': 'Can’t make it?',
  'Revendez votre billet ici.': 'Resell your ticket here.',
  'Revendez votre billet ici, ou envoyez-le à un ami.':
      'Resell your ticket here, or send it to a friend.',
  'Revendre': 'Resell',
  'Envoyer': 'Send',
  'Le temps est écoulé : la place n’est plus gardée.':
      'Time is up: the place is no longer held.',
  '{0} en revente, dès {1}': '{0} on resale, from {1}',
  '{0} en revente': '{0} on resale',
  'Billet en revente': 'Resale ticket',
  'Rendu par un spectateur qui ne peut plus venir. Un nouveau billet est créé pour vous.':
      'Returned by someone who can no longer come. A new ticket is created for you.',
  'Cette place est gardée pour vous.': 'This place is held for you.',
  'Billet {0} + frais de revente {1}': 'Ticket {0} + resale fee {1}',
  'Au prix de départ': 'At the original price',
  'Prendre cette place': 'Take this place',
  'Voir les {0} billets': 'See all {0} tickets',
  '{0} billets': '{0} tickets',
  '1 billet': '1 ticket',
  'Revente demandée': 'Resale requested',
  'Billet revendu': 'Ticket resold',
  'En revente': 'On resale',
  'Un acheteur paie': 'A buyer is paying',
  'Vendu': 'Sold',
  '{0} sur {1} en vente': '{0} of {1} on sale',
  'pour vous': 'for you',
  'Touchez un billet pour suivre la vente ou le retirer. Tant qu’il n’est pas acheté, il reste à vous.':
      'Tap a ticket to follow the sale or take it back. Until someone buys it, it is still yours.',
  'Chercher un billet en revente': 'Search resale tickets',
  'Événement, artiste ou bloc': 'Event, artist or block',
  'Effacer la recherche': 'Clear the search',
  'Moins cher d’abord': 'Cheapest first',
  'Plus cher d’abord': 'Most expensive first',
  'Date la plus proche': 'Soonest date',
  'Trier les billets': 'Sort tickets',
  'tout compris': 'all included',
  'Plus aucun billet en revente': 'No more resale tickets',
  'Aucun billet trouvé': 'No ticket found',
  'Revenez plus tard : il en arrive de nouveaux.':
      'Come back later: new ones keep arriving.',
  'Essayez un autre mot ou un autre bloc.': 'Try another word or block.',
  'En vente': 'On sale',
  '{0} billets revendus': '{0} tickets resold',
  'Frais de revente': 'Resale fee',
  'Billet en revente, confirmé par 8Tickets. Il sera à votre nom et ne pourra pas être revendu.':
      'Resale ticket, confirmed by 8Tickets. It will be yours and cannot be resold.',
  'Nous vous remboursons {0}. Un e-mail vous préviendra quand l’argent est parti.':
      'We are refunding you {0}. An email will tell you when the money has been sent.',
  '{0} : vous récupérez {1}': '{0}: you get back {1}',
  'Revendus': 'Resold',
  'Partis': 'Sent / resold',
  // Assurance
  'Assurer mes {0} billets': 'Insure my {0} tickets',
  'Assurer mon billet': 'Insure my ticket',
  'Un empêchement ? Vous récupérez ': 'Can’t make it? You get back ',
  '100 % du prix des billets': '100% of the ticket price',
  '100 % du prix du billet': '100% of the ticket price',
  ', soit {0}.': ', that is {0}.',
  '{0}, avec un justificatif. Proposé par {1}.':
      '{0}, with proof. Provided by {1}.',
  'Voir ce qui est couvert': 'See what is covered',
  'Ce qui est couvert': 'What is covered',
  'Demandez avant le {0}.': 'Ask before {0}.',
  'Les {0} d’assurance ne sont pas rendus.':
      'The {0} insurance is not refunded.',
  'Si vous envoyez ou revendez un billet, il n’est plus assuré.':
      'If you send or resell a ticket, it is no longer insured.',
  'Événement annulé : vous êtes remboursé même sans assurance.':
      'Event cancelled: you are refunded even without insurance.',
  'J’ai compris': 'Got it',
  'Quel billet rembourser ?': 'Which ticket should be refunded?',
  'Votre justificatif': 'Your proof',
  'Prendre une photo': 'Take a photo',
  'Choisir une photo': 'Choose a photo',
  'Choisir un PDF': 'Choose a PDF',
  'Ce fichier ne s’ouvre pas. Choisissez-en un autre.':
      'This file cannot be opened. Choose another one.',
  'L’app n’a pas accès à vos photos. Autorisez-la dans les réglages du téléphone, ou choisissez un PDF.':
      'The app cannot access your photos. Allow it in your phone settings, or choose a PDF.',
  'Ce fichier est trop lourd : 8 Mo au maximum.':
      'This file is too large: 8 MB maximum.',
  'Entrez votre nom et votre prénom.': 'Enter your full name.',
  'Dites ce qui se passe.': 'Tell us what happened.',
  'Ajoutez votre justificatif.': 'Add your proof.',
  'Que se passe-t-il ?': 'What happened?',
  'Une photo ou un PDF': 'A photo or a PDF',
  'Seule l’assurance le voit': 'Only the insurer sees it',
  'Ajouter': 'Add',
  'Changer': 'Change',
  'Votre nom et prénom': 'Your full name',
  'Un détail à ajouter (facultatif)': 'Anything to add (optional)',
  'Si c’est accepté': 'If accepted',
  'si c’est accepté': 'if accepted',
  'Votre billet s’arrêtera. Les {0} d’assurance ne sont pas rendus.':
      'Your ticket will stop working. The {0} insurance is not refunded.',
  'Envoi en cours…': 'Sending…',
  'Envoyer ma demande': 'Send my request',
  'Réponse de l’assurance': 'Insurer’s answer',
  'Avant le {0}': 'Before {0}',
  'Remboursement': 'Refund',
  '{0} sur le numéro qui a payé': '{0} to the number that paid',
  'En attendant la réponse, votre billet reste valable.':
      'Until you get an answer, your ticket stays valid.',
  'Annuler ma demande': 'Cancel my request',
  'Votre demande': 'Your request',
  'Demande acceptée': 'Request accepted',
  'Nous vous avons remboursé {0} sur le numéro qui a payé.':
      'We refunded you {0} to the number that paid.',
  'Vous récupérez {0} sur le numéro qui a payé.':
      'You get back {0} to the number that paid.',
  'Vos billets ne marchent plus.': 'Your tickets no longer work.',
  'Votre billet ne marche plus.': 'Your ticket no longer works.',
  'Un e-mail vous préviendra quand l’argent est parti.':
      'An email will tell you when the money has been sent.',
  'Vos billets sont assurés. Si votre cas est couvert, vous récupérez leur prix.':
      'Your tickets are insured. If your case is covered, you get their price back.',
  'Votre billet est assuré. Si votre cas est couvert, vous récupérez {0}.':
      'Your ticket is insured. If your case is covered, you get back {0}.',
  'Demander le remboursement': 'Ask for a refund',
  'Je suis malade ou blessé': 'I am ill or injured',
  'J’ai eu un accident': 'I had an accident',
  'J’ai perdu un proche': 'I lost a loved one',
  'Mon vol est annulé': 'My flight is cancelled',
  '{0} billets remboursés': '{0} tickets refunded',
  'Billet remboursé': 'Ticket refunded',
  'Assurance': 'Insurance',
  'Vous récupérez {0} sur le numéro qui a payé. Un e-mail vous préviendra quand l’argent est parti.':
      'You get back {0} to the number that paid. An email will tell you when the money has been sent.',
  'Demande envoyée : suivre': 'Request sent: follow it',
  '{0} demandes en cours': '{0} requests in progress',
  '1 demande en cours': '1 request in progress',
  'Remboursés': 'Refunded',
  'Assuré': 'Insured',
  'Maladie ou blessure': 'Illness or injury',
  'Accident': 'Accident',
  'Décès d’un proche': 'Death of a loved one',
  'Vol annulé': 'Cancelled flight',
  'Certificat médical': 'Medical certificate',
  'Constat ou certificat': 'Report or certificate',
  'Acte de décès': 'Death certificate',
  'Attestation de la compagnie aérienne': 'Statement from the airline',
  'L’assurance n’est pas proposée pour ces places.':
      'Insurance is not available for these places.',
  'Seule la personne qui a payé ce billet peut demander son remboursement.':
      'Only the person who paid for this ticket can ask for its refund.',
  'Ce billet n’est pas assuré.': 'This ticket is not insured.',
  'Il est trop tard pour demander un remboursement pour cet événement.':
      'It is too late to ask for a refund for this event.',
  'Ce billet est en revente. Retirez-le de la vente pour demander un remboursement.':
      'This ticket is on resale. Take it off sale to ask for a refund.',
  'Ce cas n’est pas couvert par votre assurance.':
      'This case is not covered by your insurance.',
  'Vous avez déjà fait plusieurs demandes pour ce billet. Écrivez à 8Tickets.':
      'You have already made several requests for this ticket. Contact 8Tickets.',
  'Votre demande est déjà envoyée.': 'Your request has already been sent.',
  'Aucune demande en cours.': 'No request in progress.',
  'Envoyez une photo (JPG, PNG ou WebP) ou un PDF.':
      'Send a photo (JPG, PNG or WebP) or a PDF.',
};
