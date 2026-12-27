import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../common.dart';
import '../mascot.dart' show TiqoMood;
import '../menu.dart';
import 'tiqo_mind.dart';

enum TiqoAside { away, hide, reading, back }

const awayMinutes = 60;
Timer? _back;

DateTime? get tiqoAway {
  final at = DateTime.tryParse(AppState.instance.setting('mascotAway', ''));
  final left = at?.difference(DateTime.now());
  if (left == null || left.isNegative) return null;
  _back ??= Timer(left + const Duration(seconds: 1), () {
    _back = null;
    AppState.instance.setSetting('mascotAway', null);
  });
  return at;
}

bool get tiqoOut => tiqoAway != null || !AppState.instance.setting('mascot', true) || (Nav.instance.wide && !AppState.instance.setting('mascotWalk', true));

String asideName(TiqoAside a) => switch (a) {
      TiqoAside.away => tr('Come back in a while', 'Vuelve en un rato'),
      TiqoAside.hide => tr('Hide', 'Ocultar'),
      TiqoAside.reading => tr('Hide while I read', 'Ocultar mientras leo'),
      TiqoAside.back => tr('Come back now', 'Vuelve ya'),
    };

String setAside(TiqoAside a) {
  final s = AppState.instance, wide = Nav.instance.wide;
  _back?.cancel();
  _back = null;
  switch (a) {
    case TiqoAside.away:
      final at = DateTime.now().add(const Duration(minutes: awayMinutes));
      s.setSetting('mascotAway', at.toIso8601String());
      final h = DateFormat.Hm(Lang.code).format(at);
      return wide ? tr('Tiqo is back at $h. Sooner, right-click the one at the top left.', 'Tiqo vuelve a las $h. Antes, con clic derecho en el de arriba a la izquierda.') : tr('Tiqo is back at $h. Sooner, tell him "come back now".', 'Tiqo vuelve a las $h. Antes, dile «vuelve ya» en su chat.');
    case TiqoAside.hide:
      s.setSetting('mascotAway', null);
      s.setSetting(wide ? 'mascotWalk' : 'mascot', false);
      return wide ? tr('Hidden. To bring him back, right-click the one at the top left.', 'Oculto. Para que vuelva, clic derecho en el de arriba a la izquierda.') : tr('Hidden. He comes back from Settings, Appearance, Mascot.', 'Oculto. Vuelve desde Ajustes, Apariencia, Mascota.');
    case TiqoAside.reading:
      final on = !s.setting('mascotReading', false);
      s.setSetting('mascotReading', on);
      return on ? tr('He steps out while you have a note or a file open.', 'Se quita mientras tengas una nota o un archivo abierto.') : tr('He stays while you read.', 'Se queda mientras lees.');
    case TiqoAside.back:
      s.setSetting('mascotAway', null);
      s.setSetting('mascot', true);
      s.setSetting('mascotWalk', true);
      return tr('Here I am again.', 'Aquí estoy otra vez.');
  }
}

String asideShort(TiqoAside a) {
  final wide = Nav.instance.wide, at = tiqoAway;
  return switch (a) {
    TiqoAside.away => at == null ? '' : tr('Tiqo is back at ${DateFormat.Hm(Lang.code).format(at)}', 'Tiqo vuelve a las ${DateFormat.Hm(Lang.code).format(at)}'),
    TiqoAside.hide => wide ? tr('Hidden. Right-click top left to return', 'Oculto. Clic derecho arriba y vuelve') : tr('Back from Settings, Appearance', 'Vuelve desde Ajustes, Apariencia'),
    TiqoAside.reading => AppState.instance.setting('mascotReading', false) ? tr('Away while you read', 'Se quita mientras lees') : tr('He stays while you read', 'Se queda mientras lees'),
    TiqoAside.back => tr('Here I am again', 'Aquí estoy otra vez'),
  };
}

const _keys = ['mascotAway', 'mascot', 'mascotWalk', 'mascotReading'];

VoidCallback asideUndo() {
  final s = AppState.instance, was = {for (final k in _keys) k: s.setting<Object?>(k, null)};
  return () {
    _back?.cancel();
    _back = null;
    for (final e in was.entries) {
      s.setSetting(e.key, e.value);
    }
  };
}

Future<void> tiqoAsideMenu(BuildContext context, Offset at) async {
  final out = tiqoOut;
  final a = await menuAt<TiqoAside>(Navigator.maybeOf(context)?.context ?? Nav.instance.navigatorKey.currentContext ?? context, at, [
    if (out) MenuOpt(TiqoAside.back, asideName(TiqoAside.back), icon: Ic.undo2),
    if (!out) ...[
      MenuOpt(TiqoAside.away, asideName(TiqoAside.away), icon: Ic.clock),
      MenuOpt(TiqoAside.hide, asideName(TiqoAside.hide), icon: Ic.eyeOff),
      if (Nav.instance.wide) MenuOpt(TiqoAside.reading, asideName(TiqoAside.reading), icon: Ic.notebook, selected: AppState.instance.setting('mascotReading', false)),
    ],
  ]);
  if (a == null) return;
  final undo = asideUndo();
  setAside(a);
  final said = asideShort(a);
  final c = Nav.instance.navigatorKey.currentContext;
  if (c != null && c.mounted) toast(c, said, onUndo: a == TiqoAside.back ? null : undo);
}

final _orders = <(RegExp, TiqoAside)>[
  (RegExp(r'^(vuelve (ya|ahora)|sal|aparece|come back( now)?|come out|show yourself)$'), TiqoAside.back),
  (RegExp(r'^(vuelve (en un rato|luego|mas tarde)|dejame (solo|sola|tranquil[oa]|un rato)|come back (in a while|later)|leave me alone|go away for a while)$'), TiqoAside.away),
  (RegExp(r'^(ocultate|escondete|ocultar|vete|quitate|hide|hide yourself|go away)$'), TiqoAside.hide),
  (RegExp(r'^(ocultar|ocultate|escondete|hide)( yourself)? (mientras leo|while i read|while i.m reading)$'), TiqoAside.reading),
];

TiqoAnswer? tiqoAsideOrder(String raw) {
  final q = foldSaid(raw);
  for (final (re, a) in _orders) {
    if (!re.hasMatch(q)) continue;
    final undo = asideUndo(), said = setAside(a);
    return TiqoAnswer(a == TiqoAside.back ? said : '', done: [if (a != TiqoAside.back) said], undo: a == TiqoAside.back ? null : undo, mood: TiqoMood.wave);
  }
  return null;
}

TiqoAnswer tiqoTired() => TiqoAnswer(tr('My head is spinning. Am I in your way?', 'Me da vueltas todo. ¿Te estorbo?'), tries: [asideName(TiqoAside.away), asideName(TiqoAside.hide), if (Nav.instance.wide) asideName(TiqoAside.reading)], mood: TiqoMood.dizzy);
