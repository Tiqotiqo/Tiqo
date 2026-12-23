import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/library/library_view.dart';

void main() {
  final v = Vault.instance;
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_links');
    await AppState.load(path: dir.path);
    await v.load();
  });

  testWidgets('la barra de lectura llena solo lo leído aunque el ancho sea libre', (t) async {
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark, const Color(0xFF7C6CF2), AppStyle.values.first),
      home: const Center(
        child: SizedBox(
          width: 200,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [BookProgress(.25)]),
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(BookProgress)).width, 200);
    final fill = find.descendant(of: find.descendant(of: find.byType(BookProgress), matching: find.byType(FractionallySizedBox)), matching: find.byType(DecoratedBox));
    expect(t.getSize(fill).width, 50);
    expect(t.getTopLeft(fill).dx, t.getTopLeft(find.byType(BookProgress)).dx);
  });
}
