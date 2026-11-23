import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart' as wf;
import 'package:webview_windows/webview_windows.dart' as ww;

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../kit.dart';
import '../../app/native/win_native.dart' show openExternal;

class WebChatService {
  const WebChatService(this.id, this.name, this.url);
  final String id;
  final String name;
  final String url;
}

const webChats = [
  WebChatService('claude', 'Claude', 'https://claude.ai/new'),
  WebChatService('chatgpt', 'ChatGPT', 'https://chatgpt.com/'),
  WebChatService('gemini', 'Gemini', 'https://gemini.google.com/app'),
];

WebChatService? webChatById(String id) => webChats.where((w) => w.id == id).firstOrNull;

bool get _isWin => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

bool get webChatSupported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

String todayContext() {
  final s = AppState.instance;
  final now = DateTime.now();
  final today = s.tasksFor(const Sel.smart(SmartList.today)).where((t) => t.isOpen).toList();
  final week = s.tasksFor(const Sel.smart(SmartList.week)).where((t) => t.isOpen && !today.contains(t)).toList();
  String line(Task t) {
    final parts = <String>[t.title];
    if (t.due != null) parts.add(t.hasTime ? fmtDue(t, now) : fmtDay(t.due!, now));
    if (t.priority != Priority.none) parts.add('prioridad ${priorityNames[t.priority]}');
    final l = s.listOf(t);
    if (l != null) parts.add(l.name);
    return '- ${parts.join(' · ')}';
  }

  final b = StringBuffer('Mis tareas (de Tiqo), hoy ${fmtDay(now, now)}:\n');
  b.writeln(today.isEmpty ? '- Nada para hoy' : today.take(40).map(line).join('\n'));
  if (week.isNotEmpty) {
    b
      ..writeln('\nEsta semana:')
      ..writeln(week.take(40).map(line).join('\n'));
  }
  final habits = s.habits.values.where((h) => !h.archived && h.scheduledOn(now)).toList();
  if (habits.isNotEmpty) {
    b
      ..writeln('\nHábitos de hoy:')
      ..writeln(habits.map((h) => '- ${h.name}: ${h.doneOn(now) ? 'hecho' : 'pendiente'}').join('\n'));
  }
  return b.toString();
}

class WebChat extends StatefulWidget {
  const WebChat({super.key, required this.service, this.compact = false});
  final WebChatService service;
  final bool compact;

  @override
  State<WebChat> createState() => _WebChatState();
}

class _WebChatState extends State<WebChat> {
  static final _win = <String, ww.WebviewController>{};
  static final _mob = <String, wf.WebViewController>{};
  String? _error;
  bool _ready = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(WebChat old) {
    super.didUpdateWidget(old);
    if (old.service.id != widget.service.id) _open();
  }

  Future<void> _open() async {
    final sv = widget.service;
    setState(() {
      _ready = false;
      _error = null;
      _loading = true;
    });
    if (!webChatSupported) {
      setState(() => _error = 'Aquí no se puede abrir la web dentro de Tiqo. Ábrela en el navegador.');
      return;
    }
    try {
      if (_isWin) {
        var c = _win[sv.id];
        if (c == null) {
          final v = await ww.WebviewController.getWebViewVersion();
          if (v == null) {
            if (mounted) setState(() => _error = 'Falta Microsoft Edge WebView2. Instálalo desde la web de Microsoft y vuelve a abrir Tiqo.');
            return;
          }
          c = ww.WebviewController();
          await c.initialize();
          await c.setBackgroundColor(const Color(0xFF161616));
          await c.setPopupWindowPolicy(ww.WebviewPopupWindowPolicy.sameWindow);
          c.loadingState.listen((st) {
            if (mounted && widget.service.id == sv.id) setState(() => _loading = st == ww.LoadingState.loading);
          });
          await c.loadUrl(sv.url);
          _win[sv.id] = c;
        } else {
          _loading = false;
        }
      } else {
        var c = _mob[sv.id];
        if (c == null) {
          c = wf.WebViewController()
            ..setJavaScriptMode(wf.JavaScriptMode.unrestricted)
            ..setBackgroundColor(const Color(0xFF0E0E0E))
            ..setNavigationDelegate(wf.NavigationDelegate(
              onPageStarted: (_) {
                if (mounted && widget.service.id == sv.id) setState(() => _loading = true);
              },
              onPageFinished: (_) {
                if (mounted && widget.service.id == sv.id) setState(() => _loading = false);
              },
            ));
          await c.loadRequest(Uri.parse(sv.url));
          _mob[sv.id] = c;
        } else {
          _loading = false;
        }
      }
      if (mounted) setState(() => _ready = true);
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo abrir ${sv.name}: $e');
    }
  }

  Future<void> _reload() async {
    final id = widget.service.id;
    if (_isWin) {
      await _win[id]?.reload();
    } else {
      await _mob[id]?.reload();
    }
  }

  Future<void> _home() async {
    final sv = widget.service;
    if (_isWin) {
      await _win[sv.id]?.loadUrl(sv.url);
    } else {
      await _mob[sv.id]?.loadRequest(Uri.parse(sv.url));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sv = widget.service;
    final bar = Padding(
      padding: EdgeInsets.fromLTRB(widget.compact ? Sp.sm : Sp.lg, 0, widget.compact ? Sp.sm : Sp.lg, Sp.sm),
      child: Row(children: [
        Expanded(
          child: Text('Tu cuenta de ${sv.name}, en su web oficial. Tiqo no ve ni guarda tu sesión.',
              maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.35)),
        ),
        const SizedBox(width: Sp.sm),
        IconBtn(Ic.clipboard, tip: 'Copiar mis tareas para pegarlas en el chat', size: 30, iconSize: 15, onTap: () async {
          await Clipboard.setData(ClipboardData(text: todayContext()));
          if (context.mounted) toast(context, 'Tareas copiadas: pégalas en el chat');
        }),
        IconBtn(Ic.plus, tip: 'Chat nuevo', size: 30, iconSize: 15, onTap: _home),
        IconBtn(Ic.refreshCw, tip: 'Recargar', size: 30, iconSize: 15, onTap: _reload),
        IconBtn(Ic.link, tip: 'Abrir en el navegador', size: 30, iconSize: 15, onTap: () => openExternal(sv.url)),
      ]),
    );
    Widget body;
    if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontSize: Fs.sm, height: 1.45)),
            const SizedBox(height: Sp.lg),
            Btn('Abrir ${sv.name} en el navegador', icon: Ic.link, primary: true, onTap: () => openExternal(sv.url)),
          ]),
        ),
      );
    } else if (!_ready) {
      body = const Center(child: BlockLoader(color: C.faint));
    } else {
      final web = _isWin ? ww.Webview(_win[sv.id]!) : wf.WebViewWidget(controller: _mob[sv.id]!);
      body = Stack(children: [
        Positioned.fill(child: web),
        if (_loading) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2, color: C.text2, backgroundColor: Colors.transparent)),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      bar,
      Expanded(
        child: Padding(
          padding: EdgeInsets.fromLTRB(widget.compact ? Sp.sm : Sp.lg, 0, widget.compact ? Sp.sm : Sp.lg, widget.compact ? Sp.sm : Sp.lg),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(R.lg),
            child: ColoredBox(color: const Color(0xFF161616), child: body),
          ),
        ),
      ),
    ]);
  }
}
