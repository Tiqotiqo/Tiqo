import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show connectClaudeDesktop;
import '../../data/app_state.dart';
import '../../logic/assistant.dart';
import '../../logic/mcp.dart';
import '../common.dart';
import '../kit.dart';

/// Otras apps de este ordenador que entran en Tiqotiqo: encender, conectar, permisos y qué han hecho.
class McpPanel extends StatefulWidget {
  const McpPanel({super.key, this.side = 0});
  final double side;

  @override
  State<McpPanel> createState() => _McpPanelState();
}

class _McpPanelState extends State<McpPanel> {
  bool _tools = false, _busy = false;

  Mcp get m => Mcp.instance;

  Future<bool> _turn(bool on) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final String? err;
    if (on) {
      err = await m.start();
    } else {
      await m.stop();
      err = null;
    }
    AppState.instance.setSetting('mcpOn', m.running);
    if (mounted) setState(() => _busy = false);
    return err == null;
  }

  void _copy(String text, String said) {
    Clipboard.setData(ClipboardData(text: text));
    toast(context, said);
  }

  Future<void> _claude() async {
    if (!m.running && !await _turn(true)) return;
    final err = await connectClaudeDesktop(m.port, token: m.token);
    if (mounted) toast(context, err ?? tr('Done: close and reopen Claude Desktop', 'Listo: cierra y vuelve a abrir Claude Desktop'));
  }

  static const _body = TextStyle(fontSize: Fs.sm, height: 1.45, color: C.muted);

  Widget _head(String t, {Widget? end}) => Padding(
        padding: const EdgeInsets.only(top: Sp.xl, bottom: Sp.xs),
        child: SizedBox(
          height: 32,
          child: Row(children: [
            Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2))),
            ?end,
          ]),
        ),
      );

  Widget _switch(String title, String sub, bool on, ValueChanged<bool>? set) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.xs + 2),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: Fs.md, height: 1.4, fontWeight: FontWeight.w500, color: C.text)),
              Text(sub, style: const TextStyle(fontSize: Fs.xs, height: 1.45, color: C.faint)),
            ]),
          ),
          const SizedBox(width: Sp.lg),
          Toggle(on, set),
        ]),
      );

  Widget _way(String title, String sub, String label, IconData icon, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.xs + 2),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: Fs.md, height: 1.4, fontWeight: FontWeight.w500, color: C.text)),
              Text(sub, style: const TextStyle(fontSize: Fs.xs, height: 1.45, color: C.faint)),
            ]),
          ),
          const SizedBox(width: Sp.lg),
          SizedBox(width: 108, child: Align(alignment: Alignment.centerRight, child: Btn(label, icon: icon, dense: true, onTap: onTap))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) {
        final reads = agentTools.where((t) => t.reads).toList(), writes = agentTools.where((t) => !t.reads).toList();
        return ListView(padding: EdgeInsets.fromLTRB(widget.side, Sp.xs, widget.side, Sp.xl), children: [
          _switch(
            tr('Let other apps use Tiqotiqo', 'Dejar que otras apps usen Tiqotiqo'),
            m.running ? tr('On · only from this computer, port ${m.port}', 'Encendido · solo desde este ordenador, puerto ${m.port}') : tr('Claude, Cursor and others can see your tasks, notes and studies', 'Claude, Cursor y otras podrán ver tus tareas, notas y estudios'),
            m.running,
            _busy ? null : _turn,
          ),
          if (m.error != null && !m.running) Text(m.error!, style: const TextStyle(fontSize: Fs.sm, height: 1.45, color: C.late)),
          _switch(
            tr('They can change things', 'Pueden cambiar cosas'),
            m.writes ? tr('Read and write · you can undo each change below', 'Leer y escribir · abajo puedes deshacer cada cambio') : tr('Read only', 'Solo leer'),
            m.writes,
            m.setWrites,
          ),
          if (m.openDoor && m.running) ...[
            const SizedBox(height: Sp.md),
            Text(
              tr('Connections from before still get in without a key, so nothing breaks. Copy the setup again in each app and then require it.', 'Las conexiones de antes siguen entrando sin clave para no romper nada. Copia otra vez la configuración en cada app y después exígela.'),
              style: _body,
            ),
            const SizedBox(height: Sp.sm),
            Align(alignment: Alignment.centerLeft, child: Btn(tr('Require the key', 'Exigir la clave'), icon: Ic.lock, dense: true, onTap: m.requireKey)),
          ],
          _head(tr('Connect', 'Conectar')),
          _way('Claude Desktop', tr('With your plan, no API key', 'Con tu plan, sin clave de API'), tr('Connect', 'Conectar'), Ic.link, _claude),
          _way('Claude Code', tr('A command for the terminal', 'Un comando para la terminal'), tr('Copy', 'Copiar'), Ic.copy, () => _copy(m.claudeCode, tr('Command copied: paste it in the terminal', 'Comando copiado: pégalo en la terminal'))),
          _way(tr('Cursor and others', 'Cursor y otras'), tr('JSON for its MCP settings', 'JSON para sus ajustes de MCP'), tr('Copy', 'Copiar'), Ic.copy, () => _copy(m.jsonConfig, tr('Setup copied', 'Configuración copiada'))),
          const SizedBox(height: Sp.xs),
          Text(tr('What you copy includes your key: treat it like a password.', 'Lo que copias lleva tu clave: trátala como una contraseña.'), style: const TextStyle(fontSize: Fs.xs, height: 1.45, color: C.faint)),
          const SizedBox(height: Sp.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: Btn(tr('Change the key', 'Cambiar la clave'), icon: Ic.refreshCw, dense: true, onTap: () async {
              if (!await confirmSq(context, tr('Change the key?', '¿Cambiar la clave?'), tr('Every connected app stops working until you copy the setup again.', 'Las apps conectadas dejarán de entrar hasta que copies otra vez la configuración.'), ok: tr('Change', 'Cambiar'))) return;
              m.newToken();
              if (context.mounted) toast(context, tr('New key ready', 'Clave nueva lista'));
            }),
          ),
          _head(tr('Latest', 'Lo último')),
          if (m.calls.isEmpty)
            Text(tr('Nothing yet. Here you\'ll see what each app asks for.', 'Nada todavía. Aquí verás qué pide cada app.'), style: _body)
          else
            for (final c in m.calls.take(12))
              SizedBox(
                height: 32,
                child: Row(children: [
                  Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: c.failed ? C.late : C.green)),
                  const SizedBox(width: Sp.sm + 2),
                  Expanded(child: Text(c.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2))),
                  if (c.undo?.ready ?? false) IconBtn(Ic.rotateCcw, size: 28, iconSize: 14, tip: tr('Undo', 'Deshacer'), onTap: () => m.undo(c)),
                  const SizedBox(width: Sp.sm),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Text([if (!c.keyed) tr('no key', 'sin clave'), if (c.client.isNotEmpty) c.client, DateFormat.Hm(Lang.code).format(c.at)].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                  ),
                ]),
              ),
          _head(
            tr('What they can do', 'Qué pueden hacer'),
            end: Btn(_tools ? tr('Hide', 'Ocultar') : tr('See all', 'Ver todo'), dense: true, onTap: () => setState(() => _tools = !_tools)),
          ),
          Text(m.writes ? tr('${reads.length} to look things up and ${writes.length} to change them', '${reads.length} para consultar y ${writes.length} para cambiar') : tr('${reads.length} to look things up. The ${writes.length} that change things are off.', '${reads.length} para consultar. Las ${writes.length} que cambian cosas están apagadas.'), style: _body),
          if (_tools)
            for (final (name, list, on) in [(tr('Read', 'Leer'), reads, true), (tr('Write', 'Escribir'), writes, m.writes)]) ...[
              Padding(padding: const EdgeInsets.only(top: Sp.lg, bottom: Sp.xs), child: Text(name, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
              LayoutBuilder(
                builder: (_, box) => Wrap(children: [
                  for (final t in list)
                    SizedBox(
                      width: box.maxWidth / (box.maxWidth > 480 ? 2 : 1),
                      child: Padding(
                        padding: const EdgeInsets.only(right: Sp.md, top: 3, bottom: 3),
                        child: Tooltip(
                          message: t.name,
                          child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w500, color: on ? C.text2 : C.dim)),
                        ),
                      ),
                    ),
                ]),
              ),
            ],
        ]);
      },
    );
  }
}
