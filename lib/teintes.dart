import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'evenement.dart';
import 'service.dart';
import 'theme.dart';

/// Fond et accent tirés de l'affiche.
class Teintes {
  const Teintes(this.fond, this.accent);
  static const defaut = Teintes(Color(0xFF4A0A16), C.rouge);
  final Color fond, accent;
}

final _connues = <String, Teintes>{};

Teintes? teintesConnues(Evenement e) => _connues[e.affiche];

Future<Teintes> teintes(Evenement e) async {
  final deja = _connues[e.affiche];
  if (deja != null) return deja;
  final fini = Completer<ui.Image>();
  final flux = ResizeImage(
    imageAffiche(e),
    width: 48,
  ).resolve(ImageConfiguration.empty);
  final ecoute = ImageStreamListener(
    (i, _) => fini.isCompleted ? null : fini.complete(i.image),
    onError: (err, _) => fini.isCompleted ? null : fini.completeError(err),
  );
  flux.addListener(ecoute);
  try {
    final octets = await (await fini.future).toByteData();
    return _connues[e.affiche] = calculer(octets!.buffer.asUint8List());
  } catch (_) {
    return Teintes.defaut;
  } finally {
    flux.removeListener(ecoute);
  }
}

/// `rgba` : quatre octets par point.
@visibleForTesting
Teintes calculer(List<int> rgba) {
  // Douze familles de couleurs : la plus présente fait le fond, la plus vive l'accent.
  final poids = List.filled(12, 0.0), eclat = List.filled(12, 0.0);
  final vifs = List<HSVColor?>.filled(12, null);
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final c = HSVColor.fromColor(
      Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]),
    );
    final k = (c.hue / 30).floor() % 12;
    poids[k] += c.saturation * (1.2 - c.value);
    final e = c.saturation * c.value;
    eclat[k] += e * e;
    if (vifs[k] == null || e > vifs[k]!.saturation * vifs[k]!.value) {
      vifs[k] = c;
    }
  }
  int plusFort(List<double> l) {
    var m = 0;
    for (var i = 1; i < 12; i++) {
      if (l[i] > l[m]) m = i;
    }
    return m;
  }

  final f = plusFort(poids);
  if (poids[f] == 0) return Teintes.defaut;
  final h = vifs[f]!.hue;
  // Un jaune assombri tourne au kaki : on le tire vers le brun.
  final fond = HSVColor.fromAHSV(
    1,
    h > 30 && h < 75 ? 18 : h,
    .78,
    .36,
  ).toColor();
  final a = vifs[plusFort(eclat)]!;
  return Teintes(
    fond,
    HSVColor.fromAHSV(
      1,
      a.hue,
      a.saturation.clamp(.6, 1),
      a.value.clamp(.8, 1),
    ).toColor(),
  );
}
