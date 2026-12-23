import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/native/glass.dart';
import 'package:tiqo/app/tokens.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/kit.dart';
import 'package:tiqo/ui/settings/glass_row.dart';

void main() {
  testWidgets('la ventana se aclara y vuelve a ser sólida', (t) async {
    late AppState s;
    await t.runAsync(() async => s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_glass')).path));
    final calls = <Object?>[];
    var able = false;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tiqo/window'), (c) async {
      if (c.method != 'glass') return null;
      calls.add(c.arguments);
      return able;
    });
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: GlassRow())));
    await WindowGlass.init();
    await t.pump();
    expect(find.byType(SegTabs<GlassMode>), findsNothing);

    able = true;
    await WindowGlass.init();
    await t.pumpAndSettle();
    expect(find.byType(SegTabs<GlassMode>), findsOneWidget);
    expect(kBackdrop.a, 1);

    final muted = C.muted;
    await WindowGlass.set(GlassMode.clear);
    await t.pumpAndSettle();
    expect(calls.last, true);
    expect(s.setting('windowGlass', ''), 'clear');
    expect(Wallpaper.instance.system, isTrue);
    expect(kBackdrop.a, lessThan(.6));
    expect(C.muted, isNot(muted));

    await WindowGlass.set(GlassMode.solid);
    await t.pumpAndSettle();
    expect(calls.last, false);
    expect(kBackdrop.a, 1);
    expect(C.muted, muted);
  }, skip: !Platform.isLinux);
}
