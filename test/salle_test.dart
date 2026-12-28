import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_tickets/salle.dart';

/// Le témoin vient du moteur du site : les deux salles doivent être les mêmes.
void main() {
  final temoins =
      jsonDecode(File('test/temoins/salles.json').readAsStringSync()) as Map;

  void memes(Object? vu, Object? voulu, String ou) {
    if (voulu is num) {
      expect(vu, closeTo(voulu, .002 + voulu.abs() * 1e-8), reason: ou);
    } else if (voulu is List) {
      expect((vu! as List).length, voulu.length, reason: ou);
      for (final (i, v) in voulu.indexed) {
        memes((vu as List)[i], v, '$ou/$i');
      }
    } else {
      expect(vu, voulu, reason: ou);
    }
  }

  List<double> cam(Camera c) => [
    c.e.$1, c.e.$2, c.e.$3, c.t.$1, c.t.$2, c.t.$3, c.f, //
  ];

  for (final MapEntry(key: nom, value: t) in temoins.entries) {
    test('même salle que le site : $nom', () {
      final j = t as Map<String, dynamic>;
      final s = Salle(Plan.lire(j['plan'] as Map<String, dynamic>), {
        for (final z in (j['zones'] as Map).entries)
          z.key as String: (z.value as List).cast<int>(),
      }, graine: 3);
      memes(s.u, j['u'], 'recul');
      memes(s.mx, j['mx'], 'milieu');
      memes(
        [
          for (final p in s.portes) [p.x, p.y, p.z, p.o],
        ],
        j['portes'],
        'portes',
      );
      expect(s.places.length, j['nombre']);
      expect(s.places.where((p) => p.prise).length, j['pris']);
      final p = Projection(Camera.vue(358, 352, s, .4, 1.2), 179, 190);
      memes(
        [
          for (final (i, q) in s.places.indexed)
            if (i % 113 == 0)
              () {
                final v = p.voir(q.x, q.y, q.z);
                return [
                  q.id, q.rang, q.num, q.x, q.y, q.z, q.o, q.cat, q.prise, //
                  [v.x, v.y, v.k, v.p],
                ];
              }(),
        ],
        j['places'],
        'places',
      );
      double somme(num Function(Place) f) =>
          s.places.indexed.fold(0, (a, e) => a + f(e.$2) * (e.$1 % 97 + 1));
      memes(
        [
          somme((q) => q.x),
          somme((q) => q.y),
          somme((q) => q.z),
          somme((q) => q.o),
          somme((q) => q.ph),
          somme((q) => q.cat),
        ],
        j['sommes'],
        'sommes',
      );
      memes(
        [
          for (final b in s.blocs)
            [
              b.id, b.c.$1, b.c.$2, b.c.$3, b.prof, b.libres, //
              cam(Camera.bloc(b, 358, 352)),
              cam(Camera.place(b.places.first, 358, 352)),
            ],
        ],
        j['blocs'],
        'blocs',
      );
      final a = s.arene;
      memes(
        a == null
            ? null
            : [
                a.toit,
                a.y,
                [
                  for (final q in a.arcs)
                    [q.centre, q.span, q.r0, q.r1, q.y, q.base, q.vide],
                ],
              ],
        j['arene'] == null
            ? null
            : [j['arene']['toit'], j['arene']['y'], j['arene']['arcs']],
        'arène',
      );
    });
  }
}
