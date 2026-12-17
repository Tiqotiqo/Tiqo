import 'lang.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../data/app_state.dart';

enum Dest { home, today, upcoming, tasks, calendar, matrix, habits, focus, countdowns, stats, settings, personalize, notes, canvas, study, files, ai, board, library }

final optionalDests = <Dest, String>{
  Dest.home: tr('Your day, habits and shortcuts', 'Panel con tu día, hábitos y accesos'),
  Dest.upcoming: tr('The next days in columns', 'Los próximos días en columnas'),
  Dest.calendar: tr('Month, week, day and external calendars', 'Mes, semana, día y calendarios externos'),
  Dest.habits: tr('Streaks, reminders and daily tracking', 'Rachas, avisos y seguimiento diario'),
  Dest.focus: tr('Pomodoro timer', 'Temporizador Pomodoro'),
  Dest.matrix: tr('Urgent and important', 'Urgente e importante'),
  Dest.countdowns: tr('Days to go or days since', 'Días que faltan o que llevas'),
  Dest.stats: tr('Charts of your activity', 'Gráficos de tu actividad'),
  Dest.notes: tr('Markdown notes with links and a graph', 'Notas en Markdown con enlaces y grafo'),
  Dest.canvas: tr('Freehand drawings and diagrams', 'Dibujos y esquemas a mano alzada'),
  Dest.board: tr('Infinite board with cards', 'Tablero infinito con tarjetas'),
  Dest.library: tr('Books you read, with progress and notes', 'Libros que lees, con progreso y apuntes'),
  Dest.study: tr('Subjects, topics and exams', 'Asignaturas, temas y exámenes'),
  Dest.files: tr('PDF, image and text viewer', 'Visor de PDF, imágenes y texto'),
  Dest.ai: tr('AI chat that acts on your data', 'Chat con IA que actúa sobre tus datos'),
};

bool destOn(Dest d) {
  if (!optionalDests.containsKey(d)) return true;
  return !AppState.instance.setting<String>('offDests', '').split(',').contains(d.name);
}

void setDestOn(Dest d, bool on) {
  final s = AppState.instance;
  final off = s.setting<String>('offDests', '').split(',').where((x) => x.isNotEmpty).toSet();
  on ? off.remove(d.name) : off.add(d.name);
  s.setSetting('offDests', off.join(','));
  if (!on && Nav.instance.dest == d) Nav.instance.go(Dest.today);
}

class NavTab {
  NavTab(this.dest, this.sel);
  Dest dest;
  Sel sel;
}

class BackEntry {
  BackEntry(this.onBack, this.hideDock);
  final VoidCallback onBack;
  final bool hideDock;
}

class FabEntry {
  FabEntry(this.onTap);
  VoidCallback onTap;
}

class Nav extends ChangeNotifier {
  Nav._();
  static final instance = Nav._();

  final List<FabEntry> fabs = [];
  VoidCallback? get fab => fabs.isEmpty ? null : fabs.last.onTap;

  void addFab(FabEntry e) {
    fabs.add(e);
    _notifyLater();
  }

  void removeFab(FabEntry e) {
    fabs.remove(e);
    _notifyLater();
  }

  final List<BackEntry> layers = [];
  bool get dockHidden => layers.any((l) => l.hideDock);

  void addLayer(BackEntry e) {
    layers.add(e);
    _notifyLater();
  }

  void removeLayer(BackEntry e) {
    layers.remove(e);
    _notifyLater();
  }

  bool popLayer() {
    if (layers.isEmpty) return false;
    layers.last.onBack();
    return true;
  }

  void _notifyLater() {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      notifyListeners();
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) => notifyListeners());
    }
  }

  final List<NavTab> tabs = [NavTab(Dest.home, const Sel.smart(SmartList.today))];
  int tab = 0;

  String? right = 'inbox';

  void showRight(String r) {
    right = r;
    sidePanel = true;
    openTask = null;
    notifyListeners();
  }

  /// La Bandeja solo acompaña a las pantallas de tareas. En las demás sale solo si se abre a mano.
  static const inboxDests = {Dest.home, Dest.today, Dest.upcoming, Dest.tasks, Dest.calendar, Dest.matrix};
  final _inboxAlso = <Dest>{};

  /// Si el panel derecho se ve en esta pantalla.
  bool get rightShown => right != null && (right != 'inbox' || inboxDests.contains(dest) || _inboxAlso.contains(dest));

  bool _inboxElsewhere() {
    if (inboxDests.contains(dest)) return false;
    if (rightShown) {
      _inboxAlso.remove(dest);
    } else {
      right = 'inbox';
      sidePanel = true;
      _inboxAlso.add(dest);
    }
    notifyListeners();
    return true;
  }

  void closeRight() {
    right = null;
    sidePanel = false;
    _inboxAlso.remove(dest);
    notifyListeners();
  }

  void setRight(String? r) {
    if (r == 'inbox' && (right == null || right == 'inbox') && _inboxElsewhere()) return;
    right = right == r ? null : r;
    sidePanel = right != null;
    notifyListeners();
  }

  void _syncTab() {
    if (tab < tabs.length) {
      tabs[tab].dest = dest;
      tabs[tab].sel = sel;
    }
  }

  void newTab([Dest d = Dest.home]) {
    _syncTab();
    tabs.add(NavTab(d, const Sel.smart(SmartList.today)));
    tab = tabs.length - 1;
    dest = d;
    sel = const Sel.smart(SmartList.today);
    openTask = null;
    notifyListeners();
  }

  void switchTab(int i) {
    if (i == tab || i >= tabs.length) return;
    _syncTab();
    tab = i;
    dest = tabs[i].dest;
    sel = tabs[i].sel;
    openTask = null;
    selected.clear();
    notifyListeners();
  }

  void closeTab(int i) {
    if (tabs.length == 1) return;
    _syncTab();
    tabs.removeAt(i);
    if (tab >= tabs.length) tab = tabs.length - 1;
    if (i < tab) tab--;
    dest = tabs[tab].dest;
    sel = tabs[tab].sel;
    openTask = null;
    notifyListeners();
  }

  Dest dest = Dest.home;
  bool sidePanel = true;
  bool sidebar = true;
  final List<(Dest, Sel)> _back = [];
  final List<(Dest, Sel)> _forward = [];
  Sel sel = const Sel.smart(SmartList.today);
  String? openTask;
  final Set<String> selected = {};
  bool wide = false;
  final quickAddFocus = FocusNode();
  final quickAddRequest = ValueNotifier<int>(0);

  void requestQuickAdd() => quickAddRequest.value++;
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey();

  bool get selecting => selected.isNotEmpty;

  @override
  void notifyListeners() {
    _syncTab();
    super.notifyListeners();
  }

  bool get canBack => _back.isNotEmpty;
  bool get canForward => _forward.isNotEmpty;

  void _push() {
    _back.add((dest, sel));
    if (_back.length > 50) _back.removeAt(0);
    _forward.clear();
  }

  void back() {
    if (_back.isEmpty) return;
    _forward.add((dest, sel));
    final (d, s) = _back.removeLast();
    dest = d;
    sel = s;
    selected.clear();
    notifyListeners();
  }

  void forward() {
    if (_forward.isEmpty) return;
    _back.add((dest, sel));
    final (d, s) = _forward.removeLast();
    dest = d;
    sel = s;
    selected.clear();
    notifyListeners();
  }

  Map<String, Object?> snapshot() {
    _syncTab();
    Map<String, Object?> sj(Sel s) => {'sm': s.smart?.name, 'l': s.listId, 't': s.tag, 'f': s.filter};
    return {
      'tab': tab,
      'tabs': [for (final t in tabs) {'d': t.dest.name, 's': sj(t.sel)}],
      'sb': sidebar,
      'r': right,
      if (split != null) 'sp': split!.name,
      'spr': splitRatio,
    };
  }

  void restore(Map<String, Object?> m) {
    Sel? sel0(Object? o) {
      if (o is! Map) return null;
      final sm = SmartList.values.where((x) => x.name == o['sm']).firstOrNull;
      if (sm != null) return Sel.smart(sm);
      if (o['l'] is String) return Sel.list(o['l'] as String);
      if (o['t'] is String) return Sel.tag(o['t'] as String);
      if (o['f'] is String) return Sel.filter(o['f'] as String);
      return null;
    }

    final list = <NavTab>[];
    for (final t in (m['tabs'] as List? ?? const [])) {
      if (t is! Map) continue;
      final d = Dest.values.where((x) => x.name == t['d']).firstOrNull;
      if (d == null || !destOn(d)) continue;
      list.add(NavTab(d, sel0(t['s']) ?? const Sel.smart(SmartList.today)));
    }
    if (list.isEmpty) return;
    tabs
      ..clear()
      ..addAll(list);
    tab = ((m['tab'] as num?)?.toInt() ?? 0).clamp(0, tabs.length - 1);
    dest = tabs[tab].dest;
    sel = tabs[tab].sel;
    if (m['sb'] is bool) sidebar = m['sb'] as bool;
    final sp = Dest.values.where((x) => x.name == m['sp']).firstOrNull;
    split = sp != null && sp != dest && destOn(sp) && !noSplit.contains(sp) ? sp : null;
    if (m['spr'] is num) splitRatio = (m['spr'] as num).toDouble().clamp(.25, .75);
    if (m.containsKey('r')) {
      right = m['r'] as String?;
      sidePanel = right != null;
    }
    notifyListeners();
  }

  void togglePanel() {
    if ((right == null || right == 'inbox') && _inboxElsewhere()) return;
    sidePanel = !sidePanel;
    right = sidePanel ? (right ?? 'inbox') : null;
    notifyListeners();
  }

  static const ownPanel = {Dest.focus, Dest.canvas, Dest.personalize, Dest.settings, Dest.ai, Dest.files, Dest.board, Dest.habits, Dest.countdowns, Dest.stats, Dest.study, Dest.library};
  bool get hasSidebar => !ownPanel.contains(dest);

  void toggleSidebar() {
    sidebar = !sidebar;
    notifyListeners();
  }

  /// Vista dividida (escritorio ancho): otra sección a la derecha de la principal. Nunca la misma dos veces.
  Dest? split;

  /// Qué parte del ancho se lleva la sección principal.
  double splitRatio = .5;

  /// Las que no tienen sentido al lado de otra.
  static const noSplit = {Dest.settings, Dest.personalize, Dest.home};

  void openSplit(Dest d) {
    if (!destOn(d) || noSplit.contains(d)) return;
    if (d == dest) return;
    split = d;
    notifyListeners();
  }

  void closeSplit() {
    if (split == null) return;
    split = null;
    notifyListeners();
  }

  /// Cambia de lado las dos secciones.
  void swapSplit() {
    final other = split;
    if (other == null) return;
    split = noSplit.contains(dest) ? null : dest;
    _push();
    dest = other;
    selected.clear();
    notifyListeners();
  }

  void setSplitRatio(double r) {
    splitRatio = r.clamp(.25, .75);
    notifyListeners();
  }

  void go(Dest d) {
    if (!destOn(d)) d = Dest.today;
    if (dest == d) return;
    // Ir a la que ya está a la derecha la trae a la izquierda, y la de la izquierda pasa a la derecha.
    if (split == d) return swapSplit();
    _push();
    dest = d;
    selected.clear();
    notifyListeners();
  }

  void goRoot(Dest d) {
    if (!destOn(d)) d = Dest.today;
    _back.clear();
    _forward.clear();
    if (dest == d) return;
    dest = d;
    selected.clear();
    notifyListeners();
  }

  void select(Sel s) {
    if (s.smart == SmartList.today) {
      go(Dest.today);
      return;
    }
    if (dest != Dest.tasks || sel != s) _push();
    sel = s;
    dest = Dest.tasks;
    openTask = null;
    selected.clear();
    notifyListeners();
  }

  void open(String? id) {
    openTask = id;
    notifyListeners();
  }

  void toggleSelected(String id) {
    selected.contains(id) ? selected.remove(id) : selected.add(id);
    notifyListeners();
  }

  void clearSelection() {
    selected.clear();
    notifyListeners();
  }
}
