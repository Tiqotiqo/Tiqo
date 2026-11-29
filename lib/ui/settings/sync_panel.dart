import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../logic/sync.dart';
import '../common.dart';
import '../kit.dart';

class SyncPanel extends StatefulWidget {
  const SyncPanel({super.key});

  @override
  State<SyncPanel> createState() => _SyncPanelState();
}

class _SyncPanelState extends State<SyncPanel> {
  final _s = AppState.instance;
  late final _url = TextEditingController(text: _s.setting<String>('syncUrl', ''));
  late final _user = TextEditingController(text: _s.setting<String>('syncUser', ''));
  late final _pass = TextEditingController(text: _s.setting<String>('syncPass', ''));
  late String _mode = _s.setting<String>('syncMode', '');
  bool _busy = false;

  bool get _desktop => !kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.linux);

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  void _setMode(String m) {
    setState(() => _mode = m);
    _s.setSetting('syncMode', m);
    Sync.start();
  }

  Future<void> _pickFolder() async {
    final d = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Carpeta compartida (OneDrive, Google Drive, Dropbox, Syncthing…)');
    if (d == null) return;
    _s.setSetting('syncDir', d);
    setState(() {});
    Sync.start();
  }

  Future<void> _now() async {
    setState(() => _busy = true);
    final err = await Sync.run();
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, err ?? 'Sincronizado');
  }

  @override
  Widget build(BuildContext context) {
    if (!Sync.supported) return const Text('La sincronización no está disponible aquí.', style: TextStyle(fontSize: Fs.sm, color: C.faint));
    final dir = _s.setting<String>('syncDir', '');
    final last = DateTime.tryParse(_s.setting<String>('syncLast', ''));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SegTabs<String>(
        items: [('', 'Apagada', null), if (_desktop) ('folder', 'Carpeta', null), ('webdav', 'WebDAV', null)],
        value: _mode == 'folder' && !_desktop ? '' : _mode,
        onChanged: _setMode,
      ),
      const SizedBox(height: Sp.md),
      if (_mode == '')
        const Text(
          'Tus datos se quedan solo en este dispositivo. Para tener lo mismo en el móvil, la tablet y el ordenador, '
          'elige una carpeta que ya se sincronice (OneDrive, Google Drive, Dropbox, Syncthing) o un servidor WebDAV '
          '(Nextcloud, Koofr gratis, tu NAS). Tiqo no tiene servidores: todo va por tu nube.',
          style: TextStyle(fontSize: Fs.sm, color: C.muted, height: 1.45),
        ),
      if (_mode == 'folder') ...[
        Row(children: [
          Expanded(
            child: Text(dir.isEmpty ? 'Elige la carpeta compartida' : dir,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: dir.isEmpty ? C.faint : C.text2, fontWeight: FontWeight.w500)),
          ),
          const SizedBox(width: Sp.sm),
          Btn(dir.isEmpty ? 'Elegir carpeta' : 'Cambiar', icon: Ic.folder, dense: true, onTap: _pickFolder),
        ]),
        const SizedBox(height: Sp.sm),
        const Text('En el móvil usa WebDAV (o Syncthing con la misma carpeta).', style: TextStyle(fontSize: Fs.xs, color: C.faint)),
      ],
      if (_mode == 'webdav') ...[
        Field(controller: _url, hint: 'https://tu-servidor/remote.php/dav/files/usuario/', icon: Ic.link, mono: true, onChanged: (t) => _s.setSetting('syncUrl', t.trim())),
        const SizedBox(height: Sp.sm),
        Row(children: [
          Expanded(child: Field(controller: _user, hint: 'Usuario', icon: SolarIconsOutline.user, onChanged: (t) => _s.setSetting('syncUser', t.trim()))),
          const SizedBox(width: Sp.sm),
          Expanded(child: Field(controller: _pass, hint: 'Contraseña de aplicación', icon: Ic.lock, obscure: true, onChanged: (t) => _s.setSetting('syncPass', t))),
        ]),
        const SizedBox(height: Sp.sm),
        const Text('Usa una contraseña de aplicación, no la de tu cuenta. Se guarda solo en este dispositivo.', style: TextStyle(fontSize: Fs.xs, color: C.faint)),
      ],
      if (_mode.isNotEmpty) ...[
        const SizedBox(height: Sp.md),
        Row(children: [
          Btn(_busy ? 'Sincronizando…' : 'Sincronizar ahora', icon: Ic.refreshCw, dense: true, primary: true, onTap: _busy ? null : _now),
          const SizedBox(width: Sp.md),
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: Sync.status,
              builder: (_, st, _) => Text(
                st.isNotEmpty ? st : (last == null ? 'Aún sin sincronizar' : 'Última vez: ${fmtDay(last, DateTime.now())} ${fmtTime(last)}'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fs.xs, color: st.startsWith('Error') || st.startsWith('Sin conexión') || st.startsWith('No ') ? C.red : C.faint, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ]),
        const SizedBox(height: Sp.sm),
        const Text('Se sincroniza solo al abrir, cada pocos minutos y tras cada cambio. Si dos dispositivos cambian lo mismo, gana el cambio más reciente.',
            style: TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.4)),
      ],
    ]);
  }
}
