import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/theme.dart';
import '../../logic/neural/natural.dart';
import '../common.dart';
import '../kit.dart';
import 'speech.dart';

String _mb(int bytes) => '${(bytes / 1e6).round()} MB';

class VoiceSettings extends StatefulWidget {
  const VoiceSettings({super.key});
  @override
  State<VoiceSettings> createState() => _VoiceSettingsState();
}

class _VoiceSettingsState extends State<VoiceSettings> {
  final _v = NaturalVoices.instance;

  String? _hearing;

  @override
  void initState() {
    super.initState();
    unawaited(TiqoVoice.check().then((_) => mounted ? setState(() {}) : null));
  }

  @override
  void dispose() {
    if (_hearing != null) unawaited(TiqoVoice.hush());
    super.dispose();
  }

  Future<void> _hear(String key, Future<bool> Function() say) async {
    if (_hearing == key) {
      setState(() => _hearing = null);
      return TiqoVoice.hush();
    }
    setState(() => _hearing = key);
    final ok = await say();
    if (!mounted || _hearing != key) return;
    setState(() => _hearing = null);
    if (!ok) toast(context, tr('This voice couldn\'t speak.', 'Esta voz no ha podido hablar.'));
  }

  Future<void> _download(VoiceOffer o) async {
    final ok = await _v.download(o);
    if (!mounted) return;
    if (ok) {
      _v.choose(o.lang, '${o.id}#${o.speakers.first.id}');
    } else if (_v.problem case final p?) {
      toast(context, p);
    }
  }

  Future<void> _addOwn() async {
    final r = await FilePicker.platform.pickFiles(allowMultiple: true, dialogTitle: tr('Choose the .onnx and its .onnx.json', 'Elige el .onnx y su .onnx.json'));
    final paths = [for (final f in r?.files ?? const <PlatformFile>[]) if (f.path case final p?) p];
    if (paths.isEmpty || !mounted) return;
    final model = paths.where((p) => p.toLowerCase().endsWith('.onnx')).firstOrNull;
    final config = paths.where((p) => p.toLowerCase().endsWith('.json')).firstOrNull ?? (model == null ? null : _v.besides(model));
    if (model == null || config == null) {
      return toast(context, tr('Choose both files together: the .onnx and its .onnx.json.', 'Elige los dos archivos a la vez: el .onnx y su .onnx.json.'));
    }
    final name = model.split(RegExp(r'[/\\]')).last.replaceFirst(RegExp(r'\.onnx$', caseSensitive: false), '');
    final v = await _v.addOwn(model, config, name: name);
    if (!mounted) return;
    if (v != null) {
      _v.choose(v.lang, '${v.id}#${v.speakers.first.id}');
      toast(context, tr('Voice added', 'Voz añadida'));
    } else if (_v.problem case final p?) {
      toast(context, p);
    }
  }

  Future<void> _remove(InstalledVoice v) async {
    final sure = await confirmSq(context, tr('Remove this voice?', '¿Quitar esta voz?'), v.own ? tr('Tiqotiqo deletes its copy; your original file stays where it is.', 'Tiqotiqo borra su copia; tu archivo original se queda donde está.') : tr('It frees ${_mb(v.bytes)}. You can download it again.', 'Libera ${_mb(v.bytes)}. Puedes volver a bajarla.'), ok: tr('Remove', 'Quitar'));
    if (!sure) return;
    if (_hearing != null) await TiqoVoice.hush();
    await _v.remove(v.id);
  }

  static String _langName(String l) => switch (l) { 'es' => tr('Spanish', 'Español'), 'en' => tr('English', 'Inglés'), 'fr' => tr('French', 'Francés'), 'de' => tr('German', 'Alemán'), 'it' => tr('Italian', 'Italiano'), 'pt' => tr('Portuguese', 'Portugués'), _ => l.toUpperCase() };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _v,
        builder: (context, _) {
          const langs = ['es', 'en'];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final l in langs) ...[
              Padding(padding: const EdgeInsets.fromLTRB(2, Sp.md, 0, Sp.xs), child: Text(_langName(l), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2))),
              ..._of(l),
            ],
            if (NaturalVoices.supported) ...[
              const SizedBox(height: Sp.md),
              Text(
                tr('Natural voices are Piper models. They are downloaded only if you ask, from huggingface.co (rhasspy/piper-voices) and github.com (k2-fsa), and then work offline.',
                    'Las voces naturales son modelos de Piper. Se bajan solo si lo pides, de huggingface.co (rhasspy/piper-voices) y github.com (k2-fsa), y después funcionan sin conexión.'),
                style: TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.45),
              ),
              const SizedBox(height: Sp.md),
              Align(alignment: Alignment.centerLeft, child: Btn(tr('Add my own voice', 'Añadir mi propia voz'), icon: Ic.plus, dense: true, onTap: _v.busy == null ? _addOwn : null)),
              const SizedBox(height: Sp.xs),
              Text(
                tr('A Piper voice in Spanish or English: the .onnx and its .onnx.json. You are responsible for having the right to use it.', 'Una voz de Piper en español o inglés: el .onnx y su .onnx.json. Tú respondes de tener derecho a usarla.'),
                style: TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.45),
              ),
            ],
          ]);
        },
      );

  List<Widget> _of(String l) {
    final now = _v.pick(l), system = TiqoVoice.systemCan;
    return [
      _VoiceRow(
        title: tr('System voice', 'Voz del sistema'),
        sub: system ? tr('The one your device already has.', 'La que ya trae tu equipo.') : tr('Your system has none installed.', 'Tu sistema no tiene ninguna instalada.'),
        on: now == null && system,
        onTap: system ? () => _v.choose(l, NaturalVoices.system) : null,
        hearing: _hearing == 'system:$l',
        onHear: system ? () => _hear('system:$l', () => TiqoVoice.sampleSystem(l)) : null,
      ),
      if (NaturalVoices.supported)
        for (final o in voiceOffers.where((o) => o.lang == l && !_v.installed.containsKey(o.id)))
          _VoiceRow(
            title: '${o.speakers.map((s) => s.label).join(tr(' and ', ' y '))}, ${o.place}',
            sub: 'Natural · ${o.credit} · ${o.licence}',
            progress: _v.busy == o.id ? _v.progress : null,
            action: _v.busy == o.id
                ? Btn(tr('Cancel', 'Cancelar'), dense: true, ghost: true, onTap: _v.cancel)
                : Btn(tr('Download ${_mb(_v.cost(o))}', 'Bajar ${_mb(_v.cost(o))}'), icon: Ic.download, dense: true, onTap: _v.busy == null ? () => _download(o) : null),
          ),
      for (final v in _v.installed.values.where((v) => v.lang == l))
        for (final (i, s) in v.speakers.indexed)
          _VoiceRow(
            title: v.own ? [v.name, if (s.label.isNotEmpty) s.label].join(', ') : '${s.label}, ${voiceOffers.firstWhere((o) => o.id == v.id).place}',
            sub: v.broken ? tr('The app closed while opening it. It isn\'t used.', 'La app se cerró al abrirla. No se usa.') : (v.own ? tr('Yours · ${_mb(v.bytes)}', 'Tuya · ${_mb(v.bytes)}') : voiceOffers.where((o) => o.id == v.id).map((o) => 'Natural · ${o.credit} · ${o.licence}').first),
            on: now != null && now.$1.id == v.id && now.$2 == s.id,
            onTap: v.broken ? null : () => _v.choose(l, '${v.id}#${s.id}'),
            hearing: _hearing == '${v.id}#${s.id}',
            onHear: v.broken ? null : () => _hear('${v.id}#${s.id}', () => TiqoVoice.sample(v, s.id)),
            onRemove: i == 0 ? () => _remove(v) : null,
          ),
    ];
  }
}

class _VoiceRow extends StatelessWidget {
  const _VoiceRow({required this.title, required this.sub, this.on = false, this.onTap, this.hearing = false, this.onHear, this.onRemove, this.action, this.progress});
  final String title, sub;
  final bool on, hearing;
  final VoidCallback? onTap, onHear, onRemove;
  final Widget? action;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final accent = Tq.of(context).accent;
    return Semantics(
      selected: on,
      button: onTap != null,
      child: Hover(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(Sp.sm, 6, 4, 6),
        builder: (h) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Row(children: [
            SizedBox(width: 18, child: on ? Icon(Ic.check, size: 16, color: accent) : null),
            const SizedBox(width: Sp.sm),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text)),
                const SizedBox(height: 1),
                if (progress case final p?)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, right: Sp.md),
                    child: ClipRRect(borderRadius: BorderRadius.circular(R.pill), child: LinearProgressIndicator(value: p, minHeight: 4, color: accent, backgroundColor: C.s5, semanticsLabel: tr('Downloading', 'Bajando'))),
                  )
                else
                  Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.35)),
              ]),
            ),
            const SizedBox(width: Sp.sm),
            ?action,
            if (onRemove != null) IconBtn(Ic.trash2, tip: tr('Remove voice', 'Quitar voz'), onTap: onRemove),
            if (onHear != null) IconBtn(hearing ? IcF.pause : IcF.play, tip: hearing ? tr('Stop', 'Parar') : tr('Listen to a sample', 'Escuchar una muestra'), onTap: onHear),
          ]),
        ),
      ),
    );
  }
}
