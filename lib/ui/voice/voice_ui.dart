import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../logic/voice.dart';
import '../../logic/voice_files.dart';
import '../common.dart';
import '../kit.dart';
import '../motion/motion.dart';
import '../../app/lang.dart';
import 'voice_sound.dart';

class AudioBlock extends StatefulWidget {
  const AudioBlock(this.ref, {super.key});
  final VoiceRef ref;

  static AudioBlock? fromCode(String code) {
    final r = VoiceRef.parse(code);
    return r == null ? null : AudioBlock(r);
  }

  @override
  State<AudioBlock> createState() => _AudioBlockState();
}

class _AudioBlockState extends State<AudioBlock> with TickerProviderStateMixin {
  static _AudioBlockState? _playing;

  VoiceSound? _p;
  VoiceFiles? _files;
  VoiceTrack? _track;
  bool _busy = false;
  String? _trouble;
  Duration _pos = Duration.zero;
  late Duration _len = Duration(seconds: widget.ref.seconds);
  bool _on = false;
  bool _missing = false;
  bool _hover = false;
  bool _drag = false;
  double _rate = 1;

  DateTime _anchorAt = DateTime.now();

  late final _amp = AnimationController.unbounded(vsync: this, value: 0);
  late final _icon = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  late final Ticker _clock;
  double _phase = 0;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _clock = createTicker(_tick);
  }

  void _tick(Duration d) {
    final dt = (d - _last).inMicroseconds / 1e6;
    _last = d;
    setState(() => _phase += dt * 5.5 * _rate);
    if (!_on && _amp.value.abs() < .01 && !_amp.isAnimating) {
      _clock.stop();
      _last = Duration.zero;
    }
  }

  void _setOn(bool on) {
    setState(() => _on = on);
    _anchorAt = DateTime.now();
    springTo(_amp, on ? 1 : 0, on ? Springs.glide : Springs.calm);
    _icon.animateTo(on ? 1 : 0, curve: Mo.settle);
    if (on && !reduceMotion && !_clock.isActive) {
      _last = Duration.zero;
      _clock.start();
    }
  }

  Duration get _shown {
    if (!_on || _drag) return _pos;
    final ahead = DateTime.now().difference(_anchorAt) * _rate;
    final p = _pos + ahead;
    return p > _len ? _len : p;
  }

  List<double> get _levels {
    if (widget.ref.levels.isNotEmpty) return widget.ref.levels;
    final r = math.Random(widget.ref.key.hashCode);
    return [for (var i = 0; i < 48; i++) .25 + r.nextDouble() * .6];
  }

  Future<VoiceSound?> _ready() async {
    if (_files == null) {
      final bytes = voiceBytes(widget.ref.key);
      if (bytes == null) {
        setState(() => _missing = true);
        return null;
      }
      _files = VoiceFiles(bytes);
    }
    final t = await _files!.at(_rate);
    if (!mounted) return null;
    final p = _p ??= VoiceSound.make()
      ..onAt = (d) {
        if (!mounted || _drag || _busy) return;
        _pos = d * (_track?.baked ?? 1);
        _anchorAt = DateTime.now();
        if (!_clock.isActive) setState(() {});
      }
      ..onLength = (d) {
        if (mounted && !_busy && d > Duration.zero) setState(() => _len = d * (_track?.baked ?? 1));
      }
      ..onEnd = () {
        if (!mounted || _busy) return;
        _pos = Duration.zero;
        _setOn(false);
      }
      ..onError = (e) => mounted && _on ? _fail(e) : null;
    if (_track?.path != t.path) {
      await p.load(t);
      _track = t;
      if (_pos > Duration.zero) await p.seek(_pos * (1 / t.baked));
    }
    return p;
  }

  Future<void> _fail(Object e) async {
    debugPrint('nota de voz: $e');
    final why = e is VoiceTrouble ? e.message : await _files?.why();
    final p = _p;
    _p = null;
    _track = null;
    unawaited(p?.dispose());
    if (!mounted) return;
    setState(() => _trouble = why ?? tr('Couldn\'t play this recording.', 'No se ha podido reproducir.'));
    if (_on) _setOn(false);
  }

  Future<void> _play() async {
    if (_busy) return;
    _busy = true;
    try {
      final p = await _ready();
      if (p == null || !mounted) return;
      if (_playing != null && _playing != this) await _playing!._pauseFromOther();
      _playing = this;
      await p.play();
      if (_track!.baked != _rate || _rated) {
        _rated = true;
        await p.rate(_rate / _track!.baked);
      }
      if (!mounted) return;
      _trouble = null;
      _setOn(true);
    } catch (e) {
      await _fail(e);
    } finally {
      _busy = false;
    }
  }

  bool _rated = false;

  Future<void> _stop() async {
    _pos = _shown;
    _setOn(false);
    try {
      await _p?.pause();
    } catch (e) {
      await _fail(e);
    }
  }

  Future<void> _toggle() async {
    haptic();
    if (_busy) return;
    await (_on ? _stop() : _play());
  }

  Future<void> _pauseFromOther() => mounted && _on ? _stop() : Future.value();

  void _aim(double f) => setState(() {
    _pos = _len * f.clamp(0.0, 1.0);
    _anchorAt = DateTime.now();
  });

  Future<void> _seek() async {
    final p = _p, t = _track;
    if (p == null || t == null) return;
    try {
      await p.seek(_pos * (1 / t.baked));
    } catch (e) {
      await _fail(e);
    }
  }

  Future<void> _cycleRate() async {
    haptic();
    if (_busy) return;
    _pos = _shown;
    _anchorAt = DateTime.now();
    setState(() => _rate = _rate >= 3 ? 1 : _rate + 1);
    if (_on) await _play();
  }

  @override
  void dispose() {
    if (_playing == this) _playing = null;
    _clock.dispose();
    _amp.dispose();
    _icon.dispose();
    final p = _p, f = _files;
    unawaited(Future(() async {
      await p?.dispose();
      await f?.close();
    }));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Tq.of(context).accent;
    final shown = _shown;
    final frac = _len.inMilliseconds == 0 ? 0.0 : (shown.inMilliseconds / _len.inMilliseconds).clamp(0.0, 1.0);
    final started = _on || _pos > Duration.zero;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: AnimatedContainer(
          duration: Mo.slow,
          curve: Mo.ease,
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
          decoration: sqBox(color: _on ? Color.alphaBlend(accent.withValues(alpha: .08), C.s3) : C.s3, r: R.lg, border: _on ? accent.withValues(alpha: .3) : C.line),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Semantics(
                button: true,
                label: _on ? tr('Pause voice note', 'Pausar nota de voz') : tr('Play voice note', 'Escuchar nota de voz'),
                child: Pressable(
                  onTap: _missing ? null : _toggle,
                  scale: .88,
                  child: AnimatedContainer(
                    duration: Mo.base,
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _missing ? C.s6 : accent,
                    ),
                    child: Center(
                      child: _missing ? Icon(Ic.x, size: 16, color: C.faint) : AnimatedIcon(icon: AnimatedIcons.play_pause, progress: _icon, size: 20, color: onAccent(accent)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _missing
                    ? Text(
                        tr('Can\'t find this audio in your vault.', 'No encuentro este audio en tu bóveda.'),
                        style: TextStyle(fontSize: Fs.sm, color: C.faint),
                      )
                    : MouseRegion(
                        cursor: SystemMouseCursors.click,
                        onEnter: (_) => setState(() => _hover = true),
                        onExit: (_) => setState(() => _hover = false),
                        child: LayoutBuilder(
                          builder: (context, c) => GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (d) {
                              _aim(d.localPosition.dx / c.maxWidth);
                              _seek();
                            },
                            onHorizontalDragStart: (_) => setState(() => _drag = true),
                            onHorizontalDragUpdate: (d) => _aim(d.localPosition.dx / c.maxWidth),
                            onHorizontalDragEnd: (_) {
                              setState(() => _drag = false);
                              _seek();
                            },
                            onHorizontalDragCancel: () => setState(() => _drag = false),
                            child: SizedBox(
                              height: 32,
                              child: AnimatedBuilder(
                                animation: _amp,
                                builder: (_, _) => CustomPaint(
                                  painter: _Wave(_levels, frac, accent, hover: _hover, amp: _amp.value, phase: _phase, head: started || _hover || _drag ? (_drag ? 1.0 : .7) : 0),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              ClockFlow(
                started ? shown : _len,
                style: TextStyle(fontSize: Fs.xs, color: _on ? C.text2 : C.muted),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: tr('Speed', 'Velocidad'),
                child: Hover(
                  onTap: _cycleRate,
                  r: 999,
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  builder: (h) => AnimatedSwitcher(
                    duration: Mo.base,
                    transitionBuilder: (c, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, .5), end: Offset.zero).animate(a),
                        child: c,
                      ),
                    ),
                    child: Text(
                      '${_rate.toInt()}×',
                      key: ValueKey(_rate),
                      style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: _rate != 1 ? accent : (h ? C.text : C.faint)),
                    ),
                  ),
                ),
              ),
            ]),
            if (_trouble case final t?)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, Sp.sm, 0, 2),
                child: Text(t, style: TextStyle(fontSize: Fs.xs, color: C.muted, height: 1.4)),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Wave extends CustomPainter {
  _Wave(this.levels, this.progress, this.accent, {this.hover = false, this.live = false, this.amp = 0, this.phase = 0, this.head = 0});
  final List<double> levels;
  final double progress;
  final Color accent;
  final bool hover;

  final bool live;

  final double amp;
  final double phase;

  final double head;

  @override
  void paint(Canvas canvas, Size size) {
    if (levels.isEmpty) return;
    const gap = 2.0;
    final n = live ? (size.width / 5).floor() : levels.length;
    final w = ((size.width - gap * (n - 1)) / n).clamp(1.5, 4.0);
    final step = (size.width - w) / math.max(1, n - 1);
    final p = Paint()..strokeCap = StrokeCap.round;
    final px = progress * size.width;
    for (var i = 0; i < n; i++) {
      final double v;
      if (live) {
        final j = levels.length - n + i;
        v = j < 0 ? 0 : levels[j];
      } else {
        v = levels[i];
      }
      final x = i * step + w / 2;
      final done = live || x <= px;
      var k = .18 + .82 * v;
      if (done && amp > 0) {
        final near = math.exp(-math.pow((px - x) / (size.width * .28), 2));
        k *= 1 + amp * (.18 + .32 * near) * math.sin(i * .55 - phase);
      }
      final h = math.max(3.0, size.height * k.clamp(.08, 1.0));
      p
        ..color = done ? accent : (hover ? C.faint : C.ghost)
        ..strokeWidth = w;
      canvas.drawLine(Offset(x, (size.height - h) / 2), Offset(x, (size.height + h) / 2), p);
    }
    if (!live && head > 0) {
      final hw = 2.0 + 1.5 * head;
      final hh = size.height * (.7 + .3 * head);
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(px.clamp(hw, size.width - hw), size.height / 2), width: hw, height: hh), Radius.circular(hw));
      canvas.drawRRect(r, Paint()..color = C.text.withValues(alpha: (.55 + .45 * head) * head.clamp(0, 1)));
    }
  }

  @override
  bool shouldRepaint(_Wave o) => o.progress != progress || o.hover != hover || o.levels.length != levels.length || o.accent != accent || o.amp != amp || o.phase != phase || o.head != head || live;
}

class VoiceResult {
  const VoiceResult(this.clip, this.transcript);
  final VoiceClip clip;
  final String? transcript;
}

Future<VoiceResult?> recordVoice(BuildContext context, {String? title, bool transcribeFirst = false}) => showSqDialog<VoiceResult>(
  context,
  width: 420,
  builder: (_) => _Recorder(title: (title ?? tr('Voice note', 'Nota de voz')), transcribeFirst: transcribeFirst),
);

class _Recorder extends StatefulWidget {
  const _Recorder({required this.title, required this.transcribeFirst});
  final String title;
  final bool transcribeFirst;

  @override
  State<_Recorder> createState() => _RecorderState();
}

class _RecorderState extends State<_Recorder> with SingleTickerProviderStateMixin {
  final _rec = VoiceRecorder();
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  Timer? _tick;
  String? _error;
  bool _busy = false;
  String? _heard;
  late bool _transcribe = widget.transcribeFirst && sttReady(AppState.instance);

  @override
  void initState() {
    super.initState();
    _rec.onLevel = (_) {
      if (mounted) setState(() {});
    };
    _start();
  }

  Future<void> _start() async {
    final err = await _rec.start();
    if (!mounted) return;
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    if (!reduceMotion) _pulse.repeat();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => mounted ? setState(() {}) : null);
    setState(() {});
  }

  Future<void> _done() async {
    if (_busy) return;
    haptic(true);
    _tick?.cancel();
    _pulse.stop();
    final clip = await _rec.stop();
    if (!mounted) return;
    if (clip == null || clip.length < const Duration(milliseconds: 600)) {
      setState(() => _error = tr('That was too short. Hold a little longer.', 'Ha sido demasiado corto. Mantén un poco más.'));
      return;
    }
    String? text;
    if (_transcribe) {
      setState(() => _busy = true);
      final (t, err) = await transcribe(clip.bytes);
      if (!mounted) return;
      if (err != null) toast(context, err);
      text = t;
      if (text != null && text.trim().isNotEmpty) {
        setState(() => _heard = text!.trim());
        await Future<void>.delayed(Duration(milliseconds: reduceMotion ? 500 : 1300));
        if (!mounted) return;
      }
    }
    if (mounted) Navigator.pop(context, VoiceResult(clip, text));
  }

  @override
  void dispose() {
    _tick?.cancel();
    _pulse.dispose();
    if (_rec.recording) _rec.cancel();
    _rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Tq.of(context).accent;
    final s = context.watch<AppState>();
    final canStt = sttReady(s);
    return Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text),
                ),
              ),
              if (_rec.recording)
                ClockFlow(
                  _rec.elapsed,
                  style: TextStyle(fontSize: Fs.md, color: C.red),
                ),
            ],
          ),
          const SizedBox(height: Sp.lg),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Sp.md),
              child: Text(
                _error!,
                style: TextStyle(fontSize: Fs.sm, color: C.muted, height: 1.4),
              ),
            )
          else
            Container(
              height: 76,
              padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: 6),
              decoration: sqBox(color: C.s2, r: R.lg, border: C.line),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                switchInCurve: Mo.settle,
                transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
                child: _heard != null
                    ? Align(
                        key: const ValueKey('heard'),
                        alignment: Alignment.centerLeft,
                        child: BlurIn(
                          '«$_heard»',
                          maxLines: 3,
                          style: TextStyle(fontSize: Fs.sm, color: C.text, height: 1.4),
                        ),
                      )
                    : _busy
                    ? _Listening(color: accent, key: const ValueKey('busy'))
                    : CustomPaint(key: const ValueKey('rec'), size: Size.infinite, painter: _Wave(_rec.levels, 1, C.red, live: true)),
              ),
            ),
          const SizedBox(height: Sp.lg),
          Center(
            child: _busy
                ? SizedBox(
                    height: 72,
                    child: Center(
                      child: _heard != null
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(IcF.check, size: 16, color: accent),
                                const SizedBox(width: 6),
                                Text(
                                  tr('Got it', 'Te he entendido'),
                                  style: TextStyle(color: C.text2, fontSize: Fs.sm),
                                ),
                              ],
                            )
                          : Shimmer(
                              child: Text(
                                tr('Transcribing…', 'Pasando a texto…'),
                                style: TextStyle(color: C.muted, fontSize: Fs.sm, fontWeight: FontWeight.w500),
                              ),
                            ),
                    ),
                  )
                : Semantics(
                    button: true,
                    label: tr('Stop recording', 'Terminar de grabar'),
                    child: Pressable(
                      onTap: _error == null && _rec.recording ? _done : null,
                      scale: .92,
                      child: AnimatedBuilder(
                        animation: _pulse,
                        builder: (_, child) {
                          final t = _pulse.value;
                          return Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _error == null ? C.red : C.s6,
                              boxShadow: [
                                if (_rec.recording)
                                  BoxShadow(
                                    color: C.red.withValues(alpha: .45 * (1 - t)),
                                    blurRadius: 0,
                                    spreadRadius: 14 * t,
                                  ),
                              ],
                            ),
                            child: child,
                          );
                        },
                        child: const Icon(SolarIconsBold.stop, color: Colors.white, size: 26),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: Sp.lg),
          Row(
            children: [
              Expanded(
                child: canStt
                    ? Hover(
                        onTap: _busy ? null : () => setState(() => _transcribe = !_transcribe),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        builder: (h) => Row(
                          children: [
                            Icon(_transcribe ? IcF.check : SolarIconsOutline.soundwave, size: 15, color: _transcribe ? accent : C.faint),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                tr('Transcribe with ${sttProvider(s).name.split(' ').first}', 'Pasar a texto con ${sttProvider(s).name.split(' ').first}'),
                                style: TextStyle(fontSize: Fs.xs, color: _transcribe ? C.text2 : C.faint),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Text(
                        tr('Only saved on your device.', 'Se guarda solo en tu dispositivo.'),
                        style: TextStyle(fontSize: Fs.xs, color: C.faint),
                      ),
              ),
              Btn(tr('Cancel', 'Cancelar'), ghost: true, onTap: () => Navigator.pop(context)),
              if (_error == null && !_busy) ...[const SizedBox(width: Sp.sm), Btn(tr('Done', 'Listo'), primary: true, onTap: _rec.recording ? _done : null)],
            ],
          ),
        ],
      ),
    );
  }
}

class _Listening extends StatefulWidget {
  const _Listening({super.key, required this.color});
  final Color color;
  @override
  State<_Listening> createState() => _ListeningState();
}

class _ListeningState extends State<_Listening> with TickerProviderStateMixin {
  late final _amp = AnimationController.unbounded(vsync: this, value: 0);
  late final Ticker _t = createTicker((d) => setState(() => _phase = d.inMicroseconds / 1e6 * 6));
  double _phase = 0;

  @override
  void initState() {
    super.initState();
    springTo(_amp, 1, Springs.glide);
    if (!reduceMotion) _t.start();
  }

  @override
  void dispose() {
    _t.dispose();
    _amp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _amp,
    builder: (_, _) => CustomPaint(
      size: Size.infinite,
      painter: SquigglePainter(phase: -_phase, amp: _amp.value * .55, color: widget.color, wavelength: 34, width: 2.6),
    ),
  );
}

class SttSettings extends StatefulWidget {
  const SttSettings({super.key});
  @override
  State<SttSettings> createState() => _SttSettingsState();
}

class _SttSettingsState extends State<SttSettings> {
  final _key = TextEditingController();
  final _base = TextEditingController();
  String? _for;

  void _sync(AppState s, SttProvider p) {
    if (_for == p.id) return;
    _for = p.id;
    _key.text = p.keyOf == null ? s.setting<String>('sttKey:${p.id}', '') : s.setting<String>('aiKey:${p.keyOf}', '');
    _base.text = s.setting<String>('sttBase:${p.id}', p.base);
  }

  @override
  void dispose() {
    _key.dispose();
    _base.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = sttProvider(s);
    _sync(s, p);
    final note = TextStyle(color: C.faint, fontSize: Fs.xs, height: 1.45);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Sp.sm),
        Text(
          tr('Voice notes are always saved on your computer. If you want them transcribed (and Tiqo to understand you when you talk), choose a service: the audio is only sent to it, and only when you record.', 'Las notas de voz se guardan siempre en tu equipo. Si quieres que se pasen a texto (y que Tiqo te entienda cuando le hablas), elige un servicio: el audio se envía solo a él y solo cuando grabas.'),
          style: note,
        ),
        const SizedBox(height: Sp.md),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final x in sttProviders) Pill(label: x.name, selected: x.id == p.id, onTap: () => s.setSetting('sttProvider', x.id))],
        ),
        if (p.id != 'off' && !p.local) ...[
          const SizedBox(height: Sp.md),
          Field(
            key: ValueKey('stt${p.id}'),
            controller: _key,
            hint: tr('${p.name.split(' ').first} key · only saved on this computer', 'Clave de ${p.name.split(' ').first} · se guarda solo en este equipo'),
            icon: Ic.lock,
            obscure: true,
            mono: true,
            onChanged: (t) => s.setSetting(p.keyOf == null ? 'sttKey:${p.id}' : 'aiKey:${p.keyOf}', t.trim()),
          ),
          const SizedBox(height: 6),
          Text(p.id == 'groq' ? tr('Groq is fast and has a generous free tier.', 'Groq es rápido y tiene un nivel gratuito generoso.') : tr('Billed per minute of audio on your account.', 'Se cobra por minuto de audio en tu cuenta.'), style: note),
        ],
        if (p.local) ...[
          const SizedBox(height: Sp.md),
          Field(key: const ValueKey('sttbase'), controller: _base, hint: 'http://localhost:8000/v1', icon: Ic.link, mono: true, onChanged: (t) => s.setSetting('sttBase:${p.id}', t.trim())),
          const SizedBox(height: 6),
          Text(tr('Any server compatible with the OpenAI API (faster-whisper-server, Speaches, LocalAI…). Nothing leaves your computer.', 'Cualquier servidor compatible con la API de OpenAI (faster-whisper-server, Speaches, LocalAI…). Nada sale de tu equipo.'), style: note),
        ],
      ],
    );
  }
}
