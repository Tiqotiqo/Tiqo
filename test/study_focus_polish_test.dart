import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/flashcards.dart';
import 'package:tiqo/logic/mock_exam.dart';
import 'package:tiqo/ui/stats/brush.dart';

void main() {
  test('las pinceladas se dan una vez y se guardan', () {
    void paint() {
      final c = Canvas(ui.PictureRecorder());
      paintDab(c, const Rect.fromLTWH(10, 20, 30, 40), const Color(0xFF6688AA), 7);
      paintDab(c, const Rect.fromLTWH(90, 5, 30, 40), const Color(0xFF6688AA), 7);
      paintStrokes(c, const Size(120, 60), const Color(0xFF6688AA), 1, 3);
    }

    final before = brushKept;
    paint();
    final once = brushKept;
    expect(once, (before.$1 + 1, before.$2 + 1), reason: 'la misma en otro sitio no se vuelve a calcular');
    paint();
    expect(brushKept, once);
  });

  test('lo guardado tiene tope', () {
    final c = Canvas(ui.PictureRecorder());
    for (var i = 0; i < 700; i++) {
      paintDab(c, const Rect.fromLTWH(0, 0, 10, 10), const Color(0xFF6688AA), 10000 + i);
    }
    expect(brushKept.$1, lessThanOrEqualTo(600));
  });

  test('el resultado manda empezar por el tema que peor ha ido', () {
    final a = Topic(id: 'a', name: 'Células'), b = Topic(id: 'b', name: 'Energía');
    final sub = Subject(id: 's', name: 'Biología', color: 0xFF6688AA)..topics.addAll([a, b]);
    MockQuestion q(String id, Topic? t, {required bool ok}) {
      final n = Note(id: id, title: id, body: '$id :: r$id', created: DateTime(2026), updated: DateTime(2026));
      return MockQuestion(DeckCard(card: parseCards(id, n.body).single, note: n, subject: sub, topicId: t?.id), const ['x', 'y'], 0)..picked = ok ? 0 : 1;
    }

    final r = MockRun(subjectId: 's', start: DateTime(2026), questions: [q('1', a, ok: true), q('2', a, ok: false), q('3', b, ok: false), q('4', b, ok: false), q('5', a, ok: true)]);
    expect([for (final x in r.toReview) x.card.card.question], ['3', '4', '2']);
    expect((r.weakest!.$1.name, r.weakest!.$2, r.weakest!.$3), ('Energía', 2, 2));
    final clean = MockRun(subjectId: 's', start: DateTime(2026), questions: [q('1', a, ok: true)]);
    expect(clean.weakest, isNull);
    expect(clean.toReview, isEmpty);
  });
}
