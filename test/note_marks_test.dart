import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/flashcards.dart';
import 'package:tiqo/ui/ai/ai_parts.dart';
import 'package:tiqo/ui/study/cards_session.dart';

String _seen(WidgetTester t) => [for (final r in t.widgetList<RichText>(find.byType(RichText))) r.text.toPlainText(includePlaceholders: false)].join(' ');

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_marks');
    await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  Future<void> show(WidgetTester t, Widget w) => t.pumpWidget(ChangeNotifierProvider.value(
      value: AppState.instance, child: MaterialApp(theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style), home: Material(child: w))));

  for (final (name, line) in [
    ('lisa', 'El {{agua}} hierve a 100 grados'),
    ('con marcas', 'El {{agua}} ==hierve== a **100** grados, \$x = 1\$'),
    ('dentro del rotulador', '==El {{agua}} hierve== a 100'),
    ('repetida', 'El {{agua}} fría y el {{agua}} caliente'),
    ('repetida con marcas', 'El **{{Agua}}** fría y el {{agua}} caliente'),
  ]) {
    testWidgets('un hueco sin destapar no chiva la respuesta: $name', (t) async {
      final semantics = t.ensureSemantics();
      final c = parseCards('n', line).first;
      await show(t, CardText.of(c));
      expect(_seen(t).toLowerCase(), isNot(contains('agua')));
      expect(find.bySemanticsLabel(RegExp('agua', caseSensitive: false)), findsNothing);
      expect(_seen(t), isNot(contains('==')));
      expect(_seen(t), isNot(contains('\uE000')));
      expect(cardQuestion(c).toLowerCase(), isNot(contains('agua')));
      await show(t, CardText.of(c, open: true));
      expect(_seen(t).toLowerCase(), contains('agua'));
      expect(_seen(t), isNot(contains('\uE000')));
      semantics.dispose();
    });
  }

  testWidgets('la última tarjeta se va sin fallar y se puede deshacer', (t) async {
    final note = Vault.instance.newNote(title: 'Ronda', body: 'Hielo :: Agua sólida', silent: true);
    final card = DeckCard(card: parseCards(note.id, note.body).single, note: note);
    await show(t, CardsSession(round: CardRound([card], title: 'Ronda'), onClose: () {}));
    await t.pump(const Duration(seconds: 1));
    final s = t.state<CardsSessionState>(find.byType(CardsSession));
    s.debugAnswer(Grade.good);
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 40));
      expect(t.takeException(), isNull);
    }
    expect(s.finished, isTrue);
    s.undo();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Hielo').hitTestable(), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('en el chat las marcas se dibujan y no se leen', (t) async {
    await show(t, const ChatMarkdown('Hierve a {{100 °C}} y ==esto **cae**== siempre'));
    expect(_seen(t), allOf(contains('100 °C'), contains('esto cae'), isNot(contains('{{')), isNot(contains('=='))));
  });
}
