import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../data/app_state.dart';
import '../../logic/sync.dart';
import '../common.dart';
import '../kit.dart';
import '../../app/lang.dart';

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
    final d = await FilePicker.platform.getDirectoryPath(dialogTitle: tr('Shared folder (OneDrive, Google Drive, Dropbox, Syncthing…)', 'Carpeta compartida (OneDrive, Google Drive, Dropbox, Syncthing…)'));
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
    toast(context, err ?? tr('Synced', 'Sincronizado'));
  }

  @override
  Widget build(BuildContext context) {
    if (!Sync.supported) return Text(tr('Sync isn\'t available here.', 'La sincronización no está disponible aquí.'), style: TextStyle(fontSize: Fs.sm, color: C.faint));
    final dir = _s.setting<String>('syncDir', '');
    final last = DateTime.tryParse(_s.setting<String>('syncLast', ''));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SegTabs<String>(
        items: [('', tr('Off', 'Apagada'), null), if (_desktop) ('folder', tr('Folder', 'Carpeta'), null), ('webdav', tr('Your cloud', 'Tu nube'), null)],
        value: _mode == 'folder' && !_desktop ? '' : _mode,
        onChanged: _setMode,
      ),
      const SizedBox(height: Sp.md),
      if (_mode == '')
        Text(
          tr('Right now everything stays on this device. With ${_desktop ? 'a synced folder or ' : ''}your own cloud (Nextcloud, Koofr, any with WebDAV) ', 'Ahora todo se queda en este dispositivo. Con ${_desktop ? 'una carpeta sincronizada o ' : ''}tu propia nube (Nextcloud, Koofr, cualquiera con WebDAV) ') +
          tr('you have the same on all of them, with no Tiqotiqo servers.', 'lo tienes igual en todos, sin servidores de Tiqotiqo.'),
          style: TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.45),
        ),
      if (_mode == 'folder') ...[
        Row(children: [
          Expanded(
            child: Text(dir.isEmpty ? tr('Choose the shared folder', 'Elige la carpeta compartida') : dir,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: dir.isEmpty ? C.faint : C.text2, fontWeight: FontWeight.w500)),
          ),
          const SizedBox(width: Sp.sm),
          Btn(dir.isEmpty ? tr('Choose folder', 'Elegir carpeta') : tr('Change', 'Cambiar'), icon: Ic.folder, dense: true, onTap: _pickFolder),
        ]),
        const SizedBox(height: Sp.sm),
        Text(tr('On your phone, use "Your cloud" (or Syncthing with the same folder).', 'En el móvil usa «Tu nube» (o Syncthing con la misma carpeta).'), style: TextStyle(fontSize: Fs.xs, color: C.faint)),
      ],
      if (_mode == 'webdav') ...[
        Field(controller: _url, hint: 'https://tu-servidor/remote.php/dav/files/usuario/', icon: Ic.link, mono: true, onChanged: (t) => _s.setSetting('syncUrl', t.trim())),
        const SizedBox(height: Sp.sm),
        Row(children: [
          Expanded(child: Field(controller: _user, hint: tr('Username', 'Usuario'), icon: SolarIconsOutline.user, onChanged: (t) => _s.setSetting('syncUser', t.trim()))),
          const SizedBox(width: Sp.sm),
          Expanded(child: Field(controller: _pass, hint: tr('App password', 'Contraseña de aplicación'), icon: Ic.lock, obscure: true, onChanged: (t) => _s.setSetting('syncPass', t))),
        ]),
        const SizedBox(height: Sp.sm),
        Text(tr('Use an app password, not your account password. It\'s only saved on this device.', 'Usa una contraseña de aplicación, no la de tu cuenta. Se guarda solo en este dispositivo.'), style: TextStyle(fontSize: Fs.xs, color: C.faint)),
      ],
      if (_mode.isNotEmpty) ...[
        const SizedBox(height: Sp.md),
        Row(children: [
          Btn(_busy ? tr('Syncing…', 'Sincronizando…') : tr('Sync now', 'Sincronizar ahora'), icon: Ic.refreshCw, dense: true, primary: true, onTap: _busy ? null : _now),
          const SizedBox(width: Sp.md),
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: Sync.status,
              builder: (_, st, _) => Text(
                st.isNotEmpty ? st : (last == null ? tr('Not synced yet', 'Aún sin sincronizar') : tr('Last time: ${fmtDay(last, DateTime.now())} ${fmtTime(last)}', 'Última vez: ${fmtDay(last, DateTime.now())} ${fmtTime(last)}')),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fs.xs, color: st.isNotEmpty && Sync.failed ? C.red : C.faint, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ]),
        const SizedBox(height: Sp.sm),
        Text(tr('It syncs on its own when you open the app, every few minutes and after each change. If two devices change the same thing, the newest change wins.', 'Se sincroniza solo al abrir, cada pocos minutos y tras cada cambio. Si dos dispositivos cambian lo mismo, gana el cambio más reciente.'),
            style: TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.4)),
      ],
    ]);
  }
}
