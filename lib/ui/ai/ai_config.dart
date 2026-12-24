import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../../data/app_state.dart';
import '../../logic/assistant.dart';
import '../../logic/chatgpt_auth.dart';
import '../../logic/net/net.dart';
import '../common.dart';
import '../kit.dart';
import '../voice/voice_ui.dart' show SttSettings;
import 'ai_cover.dart';
import 'mcp_panel.dart';

class AiConfig extends StatefulWidget {
  const AiConfig({super.key, this.side = 0});
  final double side;
  @override
  State<AiConfig> createState() => _AiConfigState();
}

class _AiConfigState extends State<AiConfig> {
  static bool _apps = false;
  bool _testing = false, _ok = false, _adv = false;
  String? _status;
  List<String> _models = const [];

  final _key = TextEditingController(), _model = TextEditingController(), _base = TextEditingController();

  void _syncCtrls(AppState s, AiProvider p) {
    void set(TextEditingController c, String v) {
      if (c.text != v) {
        c.value = TextEditingValue(
          text: v,
          selection: TextSelection.collapsed(offset: v.length),
        );
      }
    }

    set(_key, s.setting<String>('aiKey:${p.id}', ''));
    set(_base, s.setting<String>('aiBase:${p.id}', p.base));
    set(_model, s.setting<String>('aiModel:${p.id}', p.model));
  }

  @override
  void dispose() {
    _asking?.cancel();
    _key.dispose();
    _model.dispose();
    _base.dispose();
    super.dispose();
  }

  bool _signing = false;

  void _pick(AppState s, String id) {
    _asking?.cancel();
    _asking = null;
    s.setSetting('aiProvider', id);
    setState(() {
      _testing = false;
      _status = null;
      _models = const [];
    });
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _status = null;
    });
    _asking?.cancel();
    final mine = _asking = NetCancel();
    final r = await checkAi(cancel: mine);
    if (!mounted || mine != _asking) return;
    final secs = NumberFormat('0.0', Lang.code).format(r.took.inMilliseconds / 1000);
    setState(() {
      _testing = false;
      _ok = r.ok;
      if (r.models.isNotEmpty) _models = r.models;
      final e = r.error ?? '';
      _status = r.ok ? tr('It works: ${modelName(r.model)} answered in $secs s.', 'Funciona: ${modelName(r.model)} ha contestado en $secs s.') : (e.isEmpty ? e : '${e[0].toUpperCase()}${e.substring(1)}');
    });
  }

  NetCancel? _asking;

  void _forget() {
    _asking?.cancel();
    _asking = null;
    if (_status == null && !_testing) return;
    setState(() {
      _status = null;
      _testing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = providerById(s.setting('aiProvider', 'anthropic'));
    _syncCtrls(s, p);
    final desktop = netSupported && !kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.linux);
    Widget label(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(0, Sp.md, 0, Sp.sm),
      child: Text(
        t,
        style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint),
      ),
    );
    final phone = MediaQuery.sizeOf(context).width < 600;
    final ready = p.needsKey ? s.setting<String>('aiKey:${p.id}', '').isNotEmpty : (p.kind != 'chatgpt' || ChatgptAuth.signedIn);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (desktop)
        Padding(
          padding: EdgeInsets.fromLTRB(widget.side, 0, widget.side, Sp.sm),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SegTabs<bool>(items: [(false, tr('Your AI', 'Tu IA'), null), (true, tr('Other apps', 'Otras apps'), null)], value: _apps, onChanged: (v) => setState(() => _apps = v)),
          ),
        ),
      Expanded(
        child: EdgeFade(
        top: 12,
        bottom: 32,
        child: _apps && desktop ? McpPanel(side: widget.side) : ListView(
          padding: EdgeInsets.fromLTRB(widget.side, 0, widget.side, phone ? 130 + MediaQuery.viewPaddingOf(context).bottom : Sp.xl),
          children: [
            _cfgCard(tr('Choose your AI', 'Elige tu IA'), [
              if (ChatgptAuth.supported) ...[
                label(tr('With your plan · no keys', 'Con tu plan · sin claves')),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final x in availableProviders.where((x) => x.kind == 'chatgpt')) Pill(label: x.name, selected: x.id == p.id, onTap: () => _pick(s, x.id))],
                ),
              ],
              label(tr('On the internet · with a key', 'En internet · con una clave')),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final x in availableProviders.where((x) => !x.local && x.kind != 'chatgpt')) Pill(label: x.name, selected: x.id == p.id, onTap: () => _pick(s, x.id))],
              ),
              label(tr('On your computer · free and offline', 'En tu equipo · gratis y sin internet')),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final x in availableProviders.where((x) => x.local)) Pill(label: x.name, selected: x.id == p.id, onTap: () => _pick(s, x.id))],
              ),
              const SizedBox(height: Sp.md),
              Padding(
                padding: EdgeInsets.zero,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(p.local ? Ic.lock : Ic.info, size: 14, color: C.faint),
                    const SizedBox(width: Sp.sm),
                    Expanded(
                      child: Text(
                        p.kind == 'chatgpt'
                            ? tr('Sign in with your ChatGPT account on OpenAI\'s site and Tiqo uses your plan. It doesn\'t see your chats.', 'Entras con tu cuenta de ChatGPT en la web de OpenAI y Tiqo usa tu plan. No ve tus chats.')
                            : p.id == 'custom'
                            ? tr('For any service that works like OpenAI\'s. Put its address in Advanced.', 'Para cualquier servicio que funcione como el de OpenAI. Pon su dirección en Avanzado.')
                            : p.local
                            ? phone
                                  ? tr('${p.name} runs on your computer. From the phone, put your computer\'s address in Advanced, on the same Wi-Fi.', '${p.name} corre en tu ordenador. Desde el móvil, pon la dirección de tu ordenador en Avanzado, en la misma wifi.')
                                  : tr('${p.name} runs on your computer: nothing leaves it. Install it, download a model there and press "Test".', '${p.name} corre en tu ordenador: nada sale de él. Instálalo, descarga ahí un modelo y pulsa «Probar».')
                            : p.id == 'anthropic' || p.id == 'openai'
                            ? tr('It works with a key: a password ${p.name} gives you so Tiqo can talk to its AI. It\'s paid separately from your ${p.id == 'openai' ? 'ChatGPT' : 'Claude'} subscription.', 'Va con una clave: una contraseña que te da ${p.name} para que Tiqo hable con su IA. Se paga aparte de tu suscripción de ${p.id == 'openai' ? 'ChatGPT' : 'Claude'}.')
                            : tr('It works with a key: a password ${p.name} gives you so Tiqo can talk to its AI.', 'Va con una clave: una contraseña que te da ${p.name} para que Tiqo hable con su IA.'),
                        style: TextStyle(fontSize: Fs.xs, color: C.muted, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
            ]),
            _cfgCard(tr('Connect it', 'Conéctala'), [
              if (p.kind == 'chatgpt') ...[
                const SizedBox(height: Sp.md),
                if (ChatgptAuth.signedIn)
                  Row(
                    children: [
                      Icon(Ic.check, size: 15, color: C.green),
                      const SizedBox(width: Sp.sm),
                      Expanded(
                        child: Text(
                          tr('Signed in as ${ChatgptAuth.email ?? 'your account'}', 'Dentro como ${ChatgptAuth.email ?? 'tu cuenta'}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: Fs.sm, color: C.text2, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Btn(
                        tr('Exit', 'Salir'),
                        dense: true,
                        ghost: true,
                        onTap: () {
                          ChatgptAuth.signOut();
                          setState(() {
                            _status = null;
                            _models = const [];
                          });
                        },
                      ),
                    ],
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: Btn(
                      _signing ? tr('Waiting for the browser…', 'Esperando al navegador…') : tr('Continue with ChatGPT', 'Continuar con ChatGPT'),
                      pill: true,
                      primary: true,
                      onTap: _signing
                          ? null
                          : () async {
                              setState(() => _signing = true);
                              final err = await ChatgptAuth.signIn();
                              if (!mounted) return;
                              setState(() => _signing = false);
                              if (context.mounted) toast(context, err ?? tr('Done: you can now talk with your ChatGPT plan', 'Listo: ya puedes hablar con tu plan de ChatGPT'));
                              if (err == null) _test();
                            },
                    ),
                  ),
              ],
              if (p.needsKey || p.id == 'custom') ...[
                label(p.keyUrl == null ? tr('Key, if it asks for one', 'Clave, si la pide') : tr('1. Get the key  2. Paste it here  3. Test', '1. Consigue la clave  2. Pégala aquí  3. Prueba')),
                if (p.keyUrl != null) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Btn(tr('Get the key', 'Conseguir la clave'), icon: Ic.link, dense: true, onTap: () => openExternal(p.keyUrl!)),
                  ),
                  const SizedBox(height: Sp.sm),
                ],
                Field(
                  key: ValueKey('k${p.id}'),
                  controller: _key,
                  hint: tr('Only saved on this device', 'Se guarda solo en este dispositivo'),
                  icon: Ic.lock,
                  obscure: true,
                  mono: true,
                  onChanged: (t) {
                    s.setSetting('aiKey:${p.id}', t.trim());
                    _forget();
                  },
                ),
              ],
              const SizedBox(height: Sp.md),
              Wrap(spacing: Sp.xs + 2, runSpacing: Sp.xs + 2, children: [
                if (p.keyUrl != null && !p.needsKey)
                  Btn(
                    p.kind == 'chatgpt' ? tr('See my usage', 'Ver mi uso') : (p.local ? tr('Download ${p.name}', 'Descargar ${p.name}') : tr('Get the key', 'Conseguir la clave')),
                    icon: Ic.link,
                    dense: true,
                    onTap: () => openExternal(p.keyUrl!),
                  ),
                Btn(_testing ? tr('Asking…', 'Preguntando…') : tr('Test', 'Probar'), dense: true, primary: ready, onTap: _testing ? null : _test),
              ]),
              if (_status != null)
                Padding(
                  padding: const EdgeInsets.only(top: Sp.sm),
                  child: Text(_status!, maxLines: 6, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.4, color: _ok ? C.green : C.late, fontWeight: FontWeight.w500)),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: Sp.sm),
                  child: Text(p.needsKey ? tr('Testing asks one tiny question. It costs next to nothing.', 'Probar hace una pregunta mínima. No cuesta casi nada.') : tr('Testing asks one tiny question.', 'Probar hace una pregunta mínima.'), style: TextStyle(fontSize: Fs.xs, height: 1.45, color: C.faint)),
                ),
            ]),
            _cfgCard(tr('Model', 'Modelo'), [
              Builder(
                builder: (bc) {
                  final cur = s.setting<String>('aiModel:${p.id}', p.model);
                  final options = <String>{if (cur.isNotEmpty) cur, ...?knownModels[p.id], ..._models}.toList();
                  return Row(
                    children: [
                      Expanded(
                        child: Container(
                          foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
                          child: Hover(
                          onTap: () async {
                            final box = bc.findRenderObject() as RenderBox;
                            final r = await menuAt<String>(bc, box.localToGlobal(Offset(0, box.size.height + 4)), [
                              for (final m in options.take(60)) MenuOpt(m, modelName(m), icon: Ic.sparkle, selected: m == cur),
                              MenuOpt('', tr('Type another…', 'Escribir otro…'), icon: Ic.pencil, divider: true),
                            ], title: options.isEmpty ? tr('Press "Test" to see the models', 'Pulsa «Probar» para ver los modelos') : null);
                            if (r == null || !mounted) return;
                            if (r.isEmpty) {
                              final t = await askText(this.context, tr('Model', 'Modelo'), initial: cur, hint: tr('The exact name ${p.name} uses', 'El nombre exacto que da ${p.name}'), ok: tr('Use', 'Usar'));
                              if (t != null && t.trim().isNotEmpty) s.setSetting('aiModel:${p.id}', t.trim());
                              if (mounted) _forget();
                            } else {
                              s.setSetting('aiModel:${p.id}', r);
                              _forget();
                            }
                          },
                          r: R.md,
                          color: C.s4,
                          padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                          builder: (h) => SizedBox(
                            height: 36,
                            child: Row(
                              children: [
                                Icon(Ic.sparkle, size: 15, color: C.faint),
                                const SizedBox(width: Sp.sm),
                                Expanded(
                                  child: Text(
                                    modelName(cur),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: Fs.sm, color: C.text, fontWeight: FontWeight.w500),
                                  ),
                                ),
                                const SizedBox(width: Sp.xs),
                                Icon(Ic.mExpandMoreRounded, size: 16, color: h ? C.text : C.faint),
                              ],
                            ),
                          ),
                        )),
                      ),
                    ],
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.only(top: Sp.sm),
                child: Text(costText(p, s.setting<String>('aiModel:${p.id}', p.model)), style: TextStyle(fontSize: Fs.sm, height: 1.45, fontWeight: FontWeight.w500, color: C.muted)),
              ),
              if (_models.isEmpty && (knownModels[p.id] == null))
                Padding(
                  padding: EdgeInsets.only(top: Sp.sm),
                  child: Text(
                    tr('Press "Test" and the models you actually have will show up here.', 'Pulsa «Probar» y aquí saldrán los modelos que tienes de verdad.'),
                    style: TextStyle(fontSize: Fs.xs, color: C.faint),
                  ),
                ),
            ]),
            _cfgCard(tr('Speech to text', 'Voz a texto'), const [SttSettings()]),
            _cfgCard(tr('Saved accounts', 'Cuentas guardadas'), [
              for (final a in aiAccounts(s))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Hover(
                    onTap: () => useAiAccount(s, a),
                    on: activeAiAccount(s) == a.name,
                    r: R.sm,
                    padding: const EdgeInsets.only(left: Sp.md, right: 2),
                    builder: (h) => SizedBox(
                      height: 36,
                      child: Row(
                        children: [
                          Icon(activeAiAccount(s) == a.name ? Ic.check : Ic.sparkle, size: 14, color: activeAiAccount(s) == a.name ? C.text : C.faint),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              a.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text),
                            ),
                          ),
                          Text(
                            providerById(a.provider).name,
                            style: TextStyle(fontSize: Fs.xs, color: C.faint),
                          ),
                          IconBtn(Ic.trash2, tip: tr('Remove account', 'Quitar cuenta'), size: 28, iconSize: 13, onTap: () => saveAiAccounts(s, aiAccounts(s)..removeWhere((x) => x.name == a.name))),
                        ],
                      ),
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: Btn(
                  tr('Save this setup', 'Guardar esta configuración'),
                  icon: Ic.plus,
                  dense: true,
                  onTap: () async {
                    final name = await _askName(context, '${p.name} ${aiAccounts(s).length + 1}');
                    if (name == null || name.isEmpty) return;
                    saveAiAccounts(s, [...aiAccounts(s)..removeWhere((x) => x.name == name), currentAiAccount(s, name)]);
                    s.setSetting('aiAccount', name);
                  },
                ),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: Sp.md),
              child: Hover(
                onTap: () => setState(() => _adv = !_adv),
                r: R.sm,
                hoverColor: Colors.transparent,
                padding: const EdgeInsets.symmetric(vertical: Sp.sm),
                builder: (h) => Row(
                  children: [
                    Text(
                      tr('Advanced', 'Avanzado'),
                      style: TextStyle(fontSize: Fs.sm, color: h ? C.text : C.text2, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _adv ? .5 : 0,
                      duration: Mo.fast,
                      child: Icon(Ic.mExpandMoreRounded, size: 16, color: h ? C.text : C.faint),
                    ),
                  ],
                ),
              ),
            ),
            if (_adv)
              _cfgCard(null, [
                label(tr('How much it can read at once', 'Cuánto puede leer de una vez')),
                _Room(p, key: ValueKey('r${p.id}${s.setting<String>('aiModel:${p.id}', p.model)}')),
                if (p.kind != 'chatgpt') label(tr('Address', 'Dirección')),
                if (p.kind != 'chatgpt')
                Field(key: ValueKey('b${p.id}'), controller: _base, mono: true, icon: Ic.link, onChanged: (t) {
                  s.setSetting('aiBase:${p.id}', t.trim().isEmpty || t.trim() == p.base ? null : t.trim());
                  _forget();
                }),
              ]),
          ],
        ),
      )),
    ]);
  }

  Widget _cfgCard(String? title, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(top: Sp.md, bottom: Sp.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null) Padding(padding: const EdgeInsets.only(bottom: Sp.xs), child: Text(title, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2))),
          ...children,
        ]),
      );
}

Future<String?> _askName(BuildContext context, String initial) {
  final ctrl = TextEditingController(text: initial);
  return showSqDialog<String>(
    context,
    width: 380,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(Sp.lg + 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Account name', 'Nombre de la cuenta'),
            style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text),
          ),
          const SizedBox(height: Sp.xs),
          Text(
            tr('For example "Work" or "Personal". Saves provider, key and model.', 'Por ejemplo «Trabajo» o «Personal». Guarda proveedor, clave y modelo.'),
            style: TextStyle(fontSize: Fs.xs, color: C.faint),
          ),
          const SizedBox(height: Sp.md),
          Field(controller: ctrl, autofocus: true, onSubmit: (v) => Navigator.pop(ctx, v.trim())),
          const SizedBox(height: Sp.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Btn(tr('Cancel', 'Cancelar'), dense: true, onTap: () => Navigator.pop(ctx)),
              const SizedBox(width: Sp.sm),
              Btn(tr('Save', 'Guardar'), dense: true, primary: true, onTap: () => Navigator.pop(ctx, ctrl.text.trim())),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Room extends StatefulWidget {
  const _Room(this.p, {super.key});
  final AiProvider p;

  @override
  State<_Room> createState() => _RoomState();
}

class _RoomState extends State<_Room> {
  late final _c = TextEditingController(text: _mine > 0 ? '$_mine' : '');
  int get _mine => AppState.instance.setting<num>('aiContext:${widget.p.id}', 0).toInt();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance, p = widget.p, room = ModelRoom.now;
    final why = switch (room.from) {
      RoomFrom.user => tr('You set it', 'Lo has puesto tú'),
      RoomFrom.service => tr('${p.name} says so', 'Lo dice ${p.name}'),
      RoomFrom.guess => p.local ? tr('A guess. Set the context size you gave it in ${p.name}', 'A ojo. Pon el contexto que le has dado en ${p.name}') : tr('A cautious guess. "Test" may find out', 'A ojo y por lo bajo. «Probar» puede averiguarlo'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(
        controller: _c,
        hint: tr('${fmtCount(room.tokens)} tokens', '${fmtCount(room.tokens)} tokens'),
        keyboard: TextInputType.number,
        mono: true,
        onChanged: (t) {
          final n = int.tryParse(t.replaceAll(RegExp(r'\D'), '')) ?? 0;
          s.setSetting('aiContext:${p.id}', n >= 1000 ? n : null);
          setState(() {});
        },
      ),
      const SizedBox(height: Sp.sm),
      Text(
        '$why. ${tr('About ${fmtCount((room.chars / 1800).round())} pages between your files and the chat.', 'Unas ${fmtCount((room.chars / 1800).round())} páginas entre tus archivos y la conversación.')}',
        style: TextStyle(fontSize: Fs.xs, height: 1.45, color: C.faint, fontWeight: FontWeight.w500),
      ),
    ]);
  }
}
