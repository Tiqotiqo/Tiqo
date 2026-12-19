import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' show DebugCreator;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart';

AppState? _state;

Future<AppState> _load() async {
  AsciiMotion.enabled = false;
  if (_state != null) return _state!;
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  final spec = File('pubspec.yaml').readAsStringSync();
  final families = <String, List<String>>{};
  String? current;
  for (final line in spec.split('\n')) {
    final f = RegExp(r'- family: (\w+)').firstMatch(line);
    if (f != null) current = f.group(1);
    final a = RegExp(r'- asset: (fonts/\S+)').firstMatch(line);
    if (a != null && current != null) families.putIfAbsent(current, () => []).add(a.group(1)!);
  }
  for (final e in families.entries) {
    final loader = FontLoader(e.key);
    for (final path in e.value) {
      loader.addFont(File(path).readAsBytes().then((b) => ByteData.view(b.buffer)));
    }
    await loader.load();
  }
  final dir = await Directory.systemTemp.createTemp('tiqo_fit');
  _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  seedDemo(_state!);
  seedDemoNotes(Vault.instance);
  seedDemoStudy(Vault.instance);
  return _state!;
}

Future<AppState> _boot(WidgetTester tester, Size size) async {
  late AppState s;
  await tester.runAsync(() async {
    s = await _load();
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Nav.instance.dest = Dest.today;
  Nav.instance.sel = const Sel.smart(SmartList.today);
  Nav.instance.openTask = null;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: s),
        ChangeNotifierProvider.value(value: Nav.instance),
        ChangeNotifierProvider.value(value: FocusController.instance),
        ChangeNotifierProvider.value(value: Wallpaper.instance),
        ChangeNotifierProvider.value(value: Vault.instance),
        ChangeNotifierProvider.value(value: NoteNav.instance),
      ],
      child: const TiqoApp(),
    ),
  );
  return s;
}

const _framework = {'Text', 'RichText', 'Padding', 'Align', 'Center', 'SizedBox', 'Expanded', 'Flexible', 'Row', 'Column', 'Container', 'DefaultTextStyle', 'AnimatedDefaultTextStyle', 'ConstrainedBox', 'LayoutBuilder', 'Semantics', 'MouseRegion', 'GestureDetector', 'Listener', 'DecoratedBox', 'ClipRect', 'Opacity', 'Stack', 'Positioned', 'FittedBox', 'Builder', 'KeyedSubtree', 'RepaintBoundary', 'Transform', 'AnimatedContainer', 'AnimatedOpacity', 'IgnorePointer', 'Tooltip', 'FitText', 'MetaData', 'ColoredBox'};

bool _isLabel(String t) => t.length <= 22 && !t.contains('\n') && t.split(' ').length <= 3;

Set<String> _content() {
  final s = AppState.instance;
  final v = Vault.instance;
  return {
    for (final t in s.tasks.values) t.title.trim(),
    for (final l in s.lists.values) l.name.trim(),
    for (final h in s.habits.values) h.name.trim(),
    for (final c in s.countdowns.values) c.title.trim(),
    for (final e in s.events.values) e.title.trim(),
    for (final n in v.notes.values) n.title.trim(),
    for (final x in v.subjects.values) x.name.trim(),
  };
}

List<String> textProblems(WidgetTester tester) {
  final out = <String>{};
  final content = _content();
  void visit(RenderObject r) {
    if (r is RenderParagraph && r.attached && r.hasSize && r.size.width > 0) {
      final t = r.text.toPlainText().trim();
      if (t.isNotEmpty && _isLabel(t) && !content.contains(t) && !content.any((c) => c.length >= 4 && t.contains(c))) {
        final cut = r.didExceedMaxLines;
        final one = TextPainter(text: r.text, textDirection: r.textDirection, textScaler: r.textScaler, maxLines: 1)..layout();
        final wraps = !cut && r.size.height > one.height * 1.6;
        final tooNarrow = !cut && !wraps && one.width > r.size.width + 1 && r.overflow == TextOverflow.clip;
        if (cut || wraps || tooNarrow) {
          final why = cut ? 'se corta' : (wraps ? 'se parte en líneas' : 'no cabe');
          var where = '';
          final creator = r.debugCreator;
          if (creator is DebugCreator) {
            final names = <String>[];
            creator.element.visitAncestorElements((e) {
              final loc = e.widget.runtimeType.toString();
              if (!_framework.contains(loc)) names.add(loc);
              return names.length < 5;
            });
            where = ' en ${names.join(' < ')}';
          }
          out.add('«$t» $why (${r.size.width.toStringAsFixed(0)} px para ${one.width.toStringAsFixed(0)})$where');
        }
        one.dispose();
      }
    }
    r.visitChildren(visit);
  }

  for (final v in tester.binding.renderViews) {
    visit(v);
  }
  return out.toList();
}

class _Combo {
  const _Combo(this.name, this.size, [this.scale = 1.0]);
  final String name;
  final Size size;
  final double scale;
}

const _combos = [
  _Combo('360x640', Size(360, 640)),
  _Combo('412x915', Size(412, 915)),
  _Combo('360x640@1.3', Size(360, 640), 1.3),
  _Combo('1280x800', Size(1280, 800)),
  _Combo('1920x1080', Size(1920, 1080)),
  _Combo('1280x800@1.2', Size(1280, 800), 1.2),
];

Future<void> _settle(WidgetTester tester) async {
  try {
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
  } catch (_) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  tester.takeException();
}

void main() {
  for (final d in [Dest.home, Dest.today, Dest.calendar]) {
    testWidgets('textos de ${d.name} con el reloj de 12 horas', (tester) async {
      final s = await _boot(tester, const Size(360, 640));
      s.setSetting('use24h', false);
      addTearDown(() => s.setSetting('use24h', true));
      await _settle(tester);
      Nav.instance.go(d);
      await _settle(tester);
      expect(textProblems(tester), isEmpty);
    });
  }
  for (final c in _combos) {
    group(c.name, () {
      for (final d in Dest.values.where((d) => d != Dest.personalize)) {
        testWidgets('textos de ${d.name} a ${c.name}', (tester) async {
          final s = await _boot(tester, c.size);
          s.setSetting('textScale', c.scale);
          addTearDown(() => s.setSetting('textScale', 1.0));
          await _settle(tester);
          Nav.instance.go(d);
          await _settle(tester);
          final bad = textProblems(tester);
          for (final b in bad) {
            debugPrint('FIT|${d.name}|${c.name}|$b');
          }
          expect(bad, isEmpty, reason: '${d.name} a ${c.name}:\n${bad.join('\n')}');
        });
      }
    });
  }
}
