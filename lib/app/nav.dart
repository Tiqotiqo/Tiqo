import 'lang.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../data/app_state.dart';

enum Dest { home, today, upcoming, tasks, calendar, matrix, habits, focus, countdowns, stats, settings, personalize, notes, canvas, study, files, ai, board, library, data }

final optionalDests = <Dest, String>{
  Dest.home: tr('Your day, habits and shortcuts', 'Panel con tu día, hábitos y accesos'),
  Dest.upcoming: tr('The next days in columns', 'Los próximos días en columnas'),
  Dest.calendar: tr('Month, week, day and external calendars', 'Mes, semana, día y calendarios externos'),
  Dest.habits: tr('Streaks, reminders and daily tracking', 'Rachas, avisos y seguimiento diario'),
  Dest.focus: tr('Pomodoro timer', 'Temporizador Pomodoro'),
  Dest.matrix: tr('Where to start', 'Por dónde empezar'),
  Dest.countdowns: tr('Days to go or days since', 'Días que faltan o que llevas'),
  Dest.stats: tr('Charts of your activity', 'Gráficos de tu actividad'),
  Dest.notes: tr('Markdown notes with links and a graph', 'Notas en Markdown con enlaces y grafo'),
  Dest.canvas: tr('Freehand drawings and diagrams', 'Dibujos y esquemas a mano alzada'),
  Dest.board: tr('Infinite board with cards', 'Tablero infinito con tarjetas'),
  Dest.library: tr('Books you read, with progress and notes', 'Libros que lees, con progreso y apuntes'),
  Dest.data: tr('Tables of anything, with your own columns and views', 'Tablas de lo que quieras, con tus columnas y vistas'),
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

  final _back = <NavSpot>[];
  final _forward = <NavSpot>[];
  NavSpot? _left;
}

class NavSpot {
  NavSpot(this.dest, this.sel, this.place, this.scroll);
  final Dest dest;
  final Sel sel;
  final Object? place;
  final double? scroll;
}

Map<String, Object?> selJson(Sel s) => {'sm': s.smart?.name, 'l': s.listId, 't': s.tag, 'f': s.filter};

Sel? selFrom(Object? o) {
  if (o is! Map) return null;
  final sm = SmartList.values.where((x) => x.name == o['sm']).firstOrNull;
  if (sm != null) return Sel.smart(sm);
  if (o['l'] is String) return Sel.list(o['l'] as String);
  if (o['t'] is String) return Sel.tag(o['t'] as String);
  if (o['f'] is String) return Sel.filter(o['f'] as String);
  return null;
}

class SplitLayout {
  const SplitLayout({required this.id, required this.name, required this.left, required this.right, required this.ratio, this.sel});
  final String id;
  final String name;
  final Dest left;
  final Dest right;
  final double ratio;
  final Sel? sel;

  SplitLayout named(String n) => SplitLayout(id: id, name: n, left: left, right: right, ratio: ratio, sel: sel);

  bool get usable => left != right && destOn(left) && destOn(right) && !Nav.noSplit.contains(right);

  Map<String, Object?> toJson() => {'id': id, 'n': name, 'a': left.name, 'b': right.name, 'r': ratio, if (sel != null) 's': selJson(sel!)};

  static SplitLayout? from(Object? o) {
    if (o is! Map) return null;
    Dest? d(Object? v) => Dest.values.where((x) => x.name == v).firstOrNull;
    final a = d(o['a']), b = d(o['b']);
    if (a == null || b == null || o['id'] is! String) return null;
    return SplitLayout(
      id: o['id'] as String,
      name: o['n'] is String ? o['n'] as String : '',
      left: a,
      right: b,
      ratio: ((o['r'] as num?)?.toDouble() ?? .5).clamp(Nav.minRatio, 1 - Nav.minRatio),
      sel: selFrom(o['s']),
    );
  }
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

  String? right;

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
    tabs[tab]._left = _spot();
    tabs.add(NavTab(d, const Sel.smart(SmartList.today)));
    tab = tabs.length - 1;
    dest = d;
    sel = const Sel.smart(SmartList.today);
    openTask = null;
    _arrived = null;
    notifyListeners();
  }

  void switchTab(int i) {
    if (i == tab || i >= tabs.length) return;
    _syncTab();
    tabs[tab]._left = _spot();
    tab = i;
    _showTab();
    notifyListeners();
  }

  void closeTab(int i) {
    if (tabs.length == 1 || i < 0 || i >= tabs.length) return;
    _syncTab();
    final active = i == tab;
    _closed.add((i, tabs.removeAt(i)));
    if (_closed.length > 20) _closed.removeAt(0);
    if (i < tab || tab >= tabs.length) tab--;
    if (active) _showTab();
    notifyListeners();
  }

  final List<(int, NavTab)> _closed = [];
  bool get canReopenTab => _closed.isNotEmpty;

  void _showTab() {
    dest = tabs[tab].dest;
    sel = tabs[tab].sel;
    openTask = null;
    selected.clear();
    _arrived = tabs[tab]._left;
  }

  void reopenTab() {
    if (_closed.isEmpty) return;
    _syncTab();
    final (i, t) = _closed.removeLast();
    if (!destOn(t.dest)) return reopenTab();
    tab = i.clamp(0, tabs.length);
    tabs.insert(tab, t);
    _showTab();
    notifyListeners();
  }

  void moveTab(int from, int to) {
    if (from == to || from < 0 || from >= tabs.length) return;
    _syncTab();
    final cur = tabs[tab];
    final t = tabs.removeAt(from);
    tabs.insert(to.clamp(0, tabs.length), t);
    tab = tabs.indexOf(cur);
    notifyListeners();
  }

  void duplicateTab(int i) {
    _syncTab();
    tabs.insert(i + 1, NavTab(tabs[i].dest, tabs[i].sel));
    tab = i + 1;
    _showTab();
    notifyListeners();
  }

  void closeTabsWhere(int keep, {bool rightOnly = false}) {
    _syncTab();
    final kept = tabs[keep], cur = tabs[tab];
    for (var i = tabs.length - 1; i > (rightOnly ? keep : -1); i--) {
      if (!identical(tabs[i], kept)) _closed.add((i, tabs.removeAt(i)));
    }
    final at = tabs.indexOf(cur);
    tab = at < 0 ? tabs.indexOf(kept) : at;
    if (at < 0) _showTab();
    notifyListeners();
  }

  Dest dest = Dest.home;
  bool sidePanel = false;
  bool sidebar = true;
  List<NavSpot> get _back => tabs[tab]._back;
  List<NavSpot> get _forward => tabs[tab]._forward;

  NavSpot? _arrived;
  final _places = <Dest, Object? Function()>{};
  double? Function()? scrollNow;

  void keepPlace(Dest d, Object? Function() read) => _places[d] = read;

  void dropPlace(Dest d, Object? Function() read) {
    if (_places[d] == read) _places.remove(d);
  }

  NavSpot? cameBack(Dest d) => _arrived?.dest == d ? _arrived : null;

  NavSpot _spot() => NavSpot(dest, sel, _places[dest]?.call(), scrollNow?.call());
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

  static bool _reachable(NavSpot x) => destOn(x.dest);
  bool get canBack => _back.any(_reachable);
  bool get canForward => _forward.any(_reachable);

  Dest? get backTo => _back.where(_reachable).lastOrNull?.dest;

  void _push() {
    _back.add(_spot());
    if (_back.length > 50) _back.removeAt(0);
    _forward.clear();
    _arrived = null;
  }

  void back() => _travel(_back, _forward);

  void forward() => _travel(_forward, _back);

  void _travel(List<NavSpot> from, List<NavSpot> to) {
    final i = from.lastIndexWhere(_reachable);
    if (i < 0) return;
    to.add(_spot());
    final x = from[i];
    from.removeRange(i, from.length);
    dest = x.dest;
    sel = x.sel;
    _arrived = x;
    if (split == dest) split = null;
    selected.clear();
    notifyListeners();
  }

  Map<String, Object?> snapshot() {
    _syncTab();
    return {
      'tab': tab,
      'tabs': [for (final t in tabs) {'d': t.dest.name, 's': selJson(t.sel)}],
      'sb': sidebar,
      'r': right,
      if (split != null) 'sp': split!.name,
      'spr': splitRatio,
    };
  }

  void restore(Map<String, Object?> m) {
    final list = <NavTab>[];
    for (final t in (m['tabs'] as List? ?? const [])) {
      if (t is! Map) continue;
      final d = Dest.values.where((x) => x.name == t['d']).firstOrNull;
      if (d == null || !destOn(d)) continue;
      list.add(NavTab(d, selFrom(t['s']) ?? const Sel.smart(SmartList.today)));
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
    if (m['spr'] is num) splitRatio = (m['spr'] as num).toDouble().clamp(minRatio, 1 - minRatio);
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

  static const ownPanel = {Dest.focus, Dest.canvas, Dest.personalize, Dest.settings, Dest.ai, Dest.files, Dest.board, Dest.habits, Dest.countdowns, Dest.stats, Dest.study, Dest.library, Dest.data};
  bool get hasSidebar => !ownPanel.contains(dest);

  void toggleSidebar() {
    sidebar = !sidebar;
    notifyListeners();
  }

  Dest? split;

  double splitRatio = .5;
  static const minRatio = .2;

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

  void swapSplit({bool keepRatio = false}) {
    final other = split;
    if (other == null) return;
    split = noSplit.contains(dest) ? null : dest;
    _push();
    dest = other;
    if (!keepRatio) splitRatio = 1 - splitRatio;
    selected.clear();
    notifyListeners();
  }

  void setSplitRatio(double r) {
    splitRatio = r.clamp(minRatio, 1 - minRatio);
    notifyListeners();
  }

  List<SplitLayout> get layouts => [for (final o in AppState.instance.setting<List>('splitLayouts', const [])) ?SplitLayout.from(o)];

  void _saveLayouts(List<SplitLayout> l) {
    AppState.instance.setSetting('splitLayouts', [for (final x in l) x.toJson()]);
    notifyListeners();
  }

  SplitLayout? get currentLayout =>
      split == null ? null : layouts.where((l) => l.left == dest && l.right == split && (l.left != Dest.tasks || l.sel == null || l.sel == sel)).firstOrNull;

  SplitLayout? saveLayout(String name) {
    final side = split;
    if (side == null) return null;
    final l = SplitLayout(id: newId(), name: name.trim(), left: dest, right: side, ratio: splitRatio, sel: dest == Dest.tasks ? sel : null);
    _saveLayouts([...layouts, l]);
    return l;
  }

  void renameLayout(String id, String name) => _saveLayouts([for (final l in layouts) l.id == id ? l.named(name.trim()) : l]);

  void removeLayout(String id) => _saveLayouts([for (final l in layouts) if (l.id != id) l]);

  void insertLayout(int at, SplitLayout l) {
    final list = layouts;
    _saveLayouts(list..insert(at.clamp(0, list.length), l));
  }

  void applyLayout(SplitLayout l) {
    if (!l.usable) return;
    if (dest != l.left || (l.sel != null && sel != l.sel)) _push();
    dest = l.left;
    if (l.sel != null) sel = l.sel!;
    split = l.right;
    splitRatio = l.ratio;
    openTask = null;
    selected.clear();
    notifyListeners();
  }

  void go(Dest d) {
    if (!destOn(d)) d = Dest.today;
    if (dest == d) return notifyListeners();
    if (split == d) return swapSplit(keepRatio: true);
    _push();
    dest = d;
    selected.clear();
    notifyListeners();
  }

  void goRoot(Dest d) {
    if (!destOn(d)) d = Dest.today;
    _back.clear();
    _forward.clear();
    _arrived = null;
    if (dest == d) return notifyListeners();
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
