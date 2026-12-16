import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/notes/notes_view.dart';

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_note_mode');
    await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  test('en el móvil una nota con texto se abre para leer', () {
    final nn = NoteNav.instance;
    final full = Vault.instance.newNote(title: 'Llena', body: 'Hola **mundo**', silent: true);
    final empty = Vault.instance.newNote(title: 'Vacía', silent: true);

    Nav.instance.wide = false;
    nn.openNote(full.id);
    expect(nn.mode, 'read');
    nn.openNote(empty.id);
    expect(nn.mode, 'edit', reason: 'una nota vacía se abre para escribir');
    nn.fresh = full.id;
    nn.openNote(full.id);
    expect(nn.mode, 'edit', reason: 'una nota recién creada se abre para escribir');

    nn.fresh = null;
    Nav.instance.wide = true;
    nn.setMode('split');
    nn.openNote(full.id);
    expect(nn.mode, 'split', reason: 'en escritorio se respeta el modo elegido');
  });
}
