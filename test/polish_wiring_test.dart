import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/board/live_data.dart';
import 'package:tiqo/ui/kit.dart';

class _Counter extends StatefulWidget {
  const _Counter(this.made);
  final List<int> made;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  void initState() {
    super.initState();
    widget.made.add(1);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_wiring')).path);
  });

  testWidgets('lo que se abre creciendo no se crea dos veces', (t) async {
    final made = <int>[];
    await t.pumpWidget(MaterialApp(home: OpenZoom(child: _Counter(made))));
    await t.pump(const Duration(milliseconds: 200));
    await t.pump(const Duration(seconds: 1));
    expect(made.length, 1);
  });

  test('una tarjeta viva se guarda como texto y vuelve igual', () {
    for (final r in [const LiveRef(LiveKind.week), const LiveRef(LiveKind.tasks, 'smart:today'), const LiveRef(LiveKind.db, 'abc', 'v1'), const LiveRef(LiveKind.count, 'exam:')]) {
      final n = jsonDecode(jsonEncode(r.node(id: 'x'))) as Map;
      final back = LiveRef.of(n);
      expect(n['type'], 'text');
      expect((back?.kind, back?.ref, back?.view), (r.kind, r.ref, r.view));
    }
    expect(LiveRef.parse('hola'), null);
    expect(LiveRef.parse('```python\nx\n```'), null);
  });

  test('las bases con calendario y archivo sobreviven a guardarse', () {
    final d = dbFromTemplate('readings');
    final date = d.props.firstWhere((p) => p.type == PropType.date), file = d.props.firstWhere((p) => p.type == PropType.file);
    d.rows.first.cells
      ..[date.id] = '2026-12-22'
      ..[file.id] = fileCell('a.pdf', path: '/x/a.pdf', size: 3);
    final c = Database.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map);
    final v = c.views.firstWhere((v) => v.kind == ViewKind.calendar);
    expect(v.dateProp, date.id);
    expect(rowsByDay(c.prop(v.dateProp)!, c.rows)['2026-12-22']!.length, 1);
    expect(cellText(c.prop(file.id)!, c.rows.first.cells[file.id]), 'a.pdf');
    c.removeProp(c.prop(date.id)!);
    expect(v.dateProp, null);
  });
}
