import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'briques.dart';
import 'langue.dart';
import 'theme.dart';

const _canal = MethodChannel('8tickets/verrou');

/// Protège les billets par le visage, l'empreinte ou le code du téléphone. Éteint au départ.
/// C'est le téléphone qui vérifie, même sans réseau : l'app ne reçoit que la réponse.
class Verrou extends ChangeNotifier {
  Verrou({DateTime Function()? heure}) : _heure = heure ?? DateTime.now {
    pret = _lire();
  }
  final DateTime Function() _heure;
  static const _cle = 'verrou', _clePropose = 'verrou-propose';

  /// Le temps d'aller payer ou de lire un message, sans tout redemander au retour.
  static const delai = Duration(minutes: 2);

  late final Future<void> pret;
  bool lu = false, actif = false, ouvert = false;

  /// Nombre de fermetures : un billet montré librement ne l'est que jusqu'à la suivante.
  int tour = 0;
  DateTime? _parti;
  Future<String>? _demande;

  Future<void> _lire() async {
    try {
      actif = (await SharedPreferences.getInstance()).getBool(_cle) ?? false;
    } catch (_) {
      // Sans mémoire, rien n'est protégé.
    }
    lu = true;
    notifyListeners();
  }

  /// Le téléphone a un code, une empreinte ou un visage. Rien : il ne sait pas répondre.
  Future<bool?> possible() async {
    try {
      return await _canal.invokeMethod<bool>('possible');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Une seule question à la fois, même si deux écrans la posent.
  Future<String> _poser() => _demande ??= () async {
    try {
      final mots = tr('Ouvrir vos billets');
      return await _canal.invokeMethod<String>('demander', mots) ?? 'non';
    } on PlatformException {
      return 'non';
    } on MissingPluginException {
      return 'sans';
    } finally {
      _demande = null;
      _parti = null;
    }
  }();

  /// Un téléphone qui n'a plus de code ne peut rien vérifier : on laisse passer.
  Future<bool> ouvrir() async {
    await pret;
    if (!actif || ouvert) return true;
    ouvert = await _poser() != 'non';
    notifyListeners();
    return ouvert;
  }

  /// Avant un geste sans retour, comme donner un billet : demandé à chaque fois.
  Future<bool> confirmer() async {
    await pret;
    return !actif || await _poser() != 'non';
  }

  /// Protège, ou ne protège plus : dans les deux sens, le téléphone vérifie d'abord.
  Future<bool> basculer() async {
    await pret;
    final r = await _poser();
    if (r == 'non' || (!actif && r != 'ok')) return false;
    actif = !actif;
    ouvert = actif;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_cle, actif);
    return true;
  }

  /// L'app n'est plus devant ; la question du téléphone elle-même ne compte pas.
  void partir() {
    if (_demande == null) _parti = _heure();
  }

  void revenir() {
    final p = _parti;
    _parti = null;
    if (p == null || !actif) return;
    final ecart = _heure().difference(p);
    if (!ecart.isNegative && ecart < delai) return;
    ouvert = false;
    tour++;
    notifyListeners();
  }

  /// Proposé une seule fois. Le réglage reste ensuite dans les réglages.
  Future<void> proposer(BuildContext context, bool Function() libre) async {
    await pret;
    final g = await SharedPreferences.getInstance();
    if (actif || g.getBool(_clePropose) == true) return;
    if (await possible() != true) return;
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!context.mounted || !libre()) return;
    await g.setBool(_clePropose, true);
    if (!context.mounted) return;
    final oui = await question(
      context,
      icone: Icone.cadenas,
      nom: tr('Protéger vos billets ?'),
      detail: tr(
        'Votre visage, votre empreinte ou le code du téléphone sera demandé pour les ouvrir. Cela marche sans connexion.',
      ),
      oui: tr('Protéger mes billets'),
    );
    if (oui == true) await basculer();
  }
}

/// Une question, deux réponses, dans une feuille.
Future<bool?> question(
  BuildContext context, {
  required Icone icone,
  required String nom,
  required String detail,
  required String oui,
  String? non,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: C.carte,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      26,
      20,
      MediaQuery.paddingOf(context).bottom + 24,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Dessin(icone, taille: 30, couleur: C.accent),
        ),
        const SizedBox(height: 14),
        Text(nom, style: titre(26)),
        const SizedBox(height: 8),
        Text(detail, style: texte(15, couleur: C.doux)),
        const SizedBox(height: 22),
        Bouton(oui, onTap: () => Navigator.of(context).pop(true)),
        const SizedBox(height: 10),
        Bouton(
          non ?? tr('Non merci'),
          clair: true,
          onTap: () => Navigator.of(context).pop(false),
        ),
      ],
    ),
  ),
);

/// Cache des billets tant que le téléphone n'a pas reconnu son propriétaire.
class Protege extends StatefulWidget {
  const Protege(
    this.verrou, {
    super.key,
    required this.child,
    this.libre = false,
    this.page = true,
    this.devant = true,
  });
  final Verrou verrou;
  final Widget child;

  /// Le billet vient d'être payé : il se montre sans rien demander.
  final bool libre;

  /// Une page entière, qui se ferme ; sinon, un onglet.
  final bool page;

  /// L'onglet est choisi : la question peut se poser seule.
  final bool devant;

  @override
  State<Protege> createState() => _ProtegeState();
}

class _ProtegeState extends State<Protege> {
  late final _tour = widget.verrou.tour;
  bool _vu = false;

  @override
  void initState() {
    super.initState();
    _tour;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.verrou,
    builder: (context, _) {
      final v = widget.verrou;
      final visible =
          (widget.libre && v.tour == _tour) || (v.lu && (!v.actif || v.ouvert));
      if (visible) _vu = true;
      return Stack(
        fit: StackFit.expand,
        children: [
          // Refermé, l'écran garde sa place dessous, sans rien montrer.
          if (_vu)
            Offstage(
              offstage: !visible,
              child: TickerMode(enabled: visible, child: widget.child),
            ),
          if (!visible)
            v.lu
                ? _Ferme(v, page: widget.page, devant: widget.devant)
                : ColoredBox(color: C.fond),
        ],
      );
    },
  );
}

class _Ferme extends StatefulWidget {
  const _Ferme(this.verrou, {required this.page, required this.devant});
  final Verrou verrou;
  final bool page, devant;

  @override
  State<_Ferme> createState() => _FermeState();
}

class _FermeState extends State<_Ferme> {
  late final _reveil = AppLifecycleListener(onResume: _seul);
  bool _demande = false;

  @override
  void initState() {
    super.initState();
    _reveil;
    _seul();
  }

  @override
  void didUpdateWidget(_Ferme avant) {
    super.didUpdateWidget(avant);
    if (widget.devant && !avant.devant) {
      _demande = false;
      _seul();
    }
  }

  @override
  void dispose() {
    _reveil.dispose();
    super.dispose();
  }

  /// La question se pose d'elle-même une fois ; ensuite, il y a le bouton.
  void _seul() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final etat = WidgetsBinding.instance.lifecycleState;
    if (!mounted || _demande || !widget.devant) return;
    if (etat != null && etat != AppLifecycleState.resumed) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _demande = true;
    unawaited(widget.verrou.ouvrir());
  });

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: C.barres,
    child: Material(
      color: C.fond,
      child: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  28,
                  60,
                  28,
                  widget.page ? 60 : 110,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Dessin(
                          Icone.cadenas,
                          taille: 54,
                          couleur: C.accent,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        tr('Vos billets sont protégés'),
                        textAlign: TextAlign.center,
                        style: titre(28),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        tr(
                          'Ouvrez-les avec votre visage, votre empreinte ou le code du téléphone.',
                        ),
                        textAlign: TextAlign.center,
                        style: texte(15, couleur: C.doux),
                      ),
                      const SizedBox(height: 24),
                      Bouton(
                        tr('Ouvrir mes billets'),
                        onTap: () => unawaited(widget.verrou.ouvrir()),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (widget.page)
              Positioned(
                top: 6,
                left: 10,
                child: Appui(
                  label: tr('Fermer'),
                  onTap: () => Navigator.of(context).maybePop(),
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Dessin(Icone.croix, taille: 24),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// L'interrupteur, sous celui des nouveautés.
class ChoixVerrou extends StatefulWidget {
  const ChoixVerrou(this.verrou, {super.key});
  final Verrou verrou;

  @override
  State<ChoixVerrou> createState() => _ChoixVerrouState();
}

class _ChoixVerrouState extends State<ChoixVerrou> {
  bool _connu = false, _sansCode = false;

  @override
  void initState() {
    super.initState();
    unawaited(() async {
      final p = await widget.verrou.possible();
      if (mounted && p != null) setState(() => _connu = true);
    }());
  }

  Future<void> _toucher() async {
    final v = widget.verrou;
    final sans = !v.actif && await v.possible() == false;
    if (mounted) setState(() => _sansCode = sans);
    if (!sans) await v.basculer();
  }

  @override
  Widget build(BuildContext context) => _connu
      ? ListenableBuilder(
          listenable: widget.verrou,
          builder: (context, _) => LigneReglage(
            icone: Icone.cadenas,
            nom: tr('Protéger mes billets'),
            detail: tr('Visage, empreinte ou code du téléphone.'),
            souci: _sansCode
                ? tr('Ajoutez d’abord un code dans les réglages du téléphone.')
                : null,
            actif: widget.verrou.actif,
            onTap: () => unawaited(_toucher()),
          ),
        )
      : const SizedBox.shrink();
}

/// Un réglage qui s'allume ou s'éteint.
class LigneReglage extends StatelessWidget {
  const LigneReglage({
    super.key,
    required this.icone,
    required this.nom,
    required this.detail,
    this.souci,
    required this.actif,
    required this.onTap,
  });
  final Icone icone;
  final String nom, detail;

  /// Pourquoi il ne s'allume pas. Écrit ici : un message en bas serait caché par le panneau.
  final String? souci;
  final bool actif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      toggled: actif,
      child: Appui(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Dessin(icone, taille: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nom, style: texte(14, gras: true)),
                    Semantics(
                      liveRegion: souci != null,
                      child: Text(
                        souci ?? detail,
                        style: texte(
                          12,
                          couleur: souci == null ? C.doux : C.alerte,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ExcludeSemantics(
                child: IgnorePointer(
                  child: SizedBox(
                    width: 42,
                    height: 32,
                    child: FittedBox(
                      child: CupertinoSwitch(
                        value: actif,
                        activeTrackColor: C.rouge,
                        onChanged: (_) {},
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
