import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/icons.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/motion/motion.dart';
import 'package:tiqo/ui/notes/md_blocks.dart';
import 'package:tiqo/ui/tasks/task_says.dart';
import 'package:tiqo/ui/today/day_sentence.dart';

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_scale');
    await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  const style = TextStyle(fontSize: 20, height: 1.2);

  Widget page(Widget child, double scale) => MaterialApp(
        home: Builder(
          builder: (c) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
            child: Material(child: Align(alignment: Alignment.topLeft, child: child)),
          ),
        ),
      );
  Widget inside(Widget child) => Text.rich(TextSpan(style: style, children: [
        const TextSpan(text: 'a '),
        WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: child),
      ]));

  Future<double> tall(WidgetTester t, Finder f, Widget child, double scale) async {
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(page(child, scale));
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 2));
    return t.getRect(f).height;
  }

  Future<void> grows(WidgetTester t, Finder f, Widget child) async {
    final one = await tall(t, f, child, 1), big = await tall(t, f, child, 1.3);
    expect(one, greaterThan(0));
    expect(big / one, closeTo(1.3, .06));
  }

  testWidgets('un dato de la frase del día crece una sola vez', (t) async {
    await grows(t, find.text('3 tasks'), inside(const SentenceFact(icon: Ic.check, text: '3 tasks', tint: Colors.white)));
  });

  testWidgets('una palabra que entra desenfocada crece una sola vez', (t) async {
    await grows(t, find.text('Hola'), const BlurIn('Hola', style: style));
  });

  testWidgets('un dato de la frase de una tarea crece una sola vez', (t) async {
    final now = DateTime.now();
    final task = Task(id: 'x', title: 'x', createdAt: now, updatedAt: now);
    AppState.instance.addTask(task);
    await grows(t, find.text('Por hacer'), TaskSays(task: task));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('una fórmula crece como su frase', (t) async {
    await grows(t, find.byType(InlineMath), inside(const InlineMath('E = mc', style: style, fallback: 'x')));
  });

  testWidgets('una fórmula se deja medir antes de colocarse', (t) async {
    await t.pumpWidget(page(IntrinsicWidth(child: inside(const InlineMath(r'\frac{a}{b}', style: style, fallback: 'x'))), 1.3));
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(InlineMath)).width, greaterThan(0));
  });
}
