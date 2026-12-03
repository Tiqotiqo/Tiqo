library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'excalidraw_look.dart';

void showHelpDialog(BuildContext context) {
  final isMac = Theme.of(context).platform == TargetPlatform.macOS || kIsWeb;
  final mod = isMac ? 'Cmd' : 'Ctrl';
  final sections = <(String, List<(String, String)>)>[
    ('Herramientas', [
      ('Mano', 'H'),
      ('Seleccionar', '1 / V'),
      ('Rectángulo', '2 / R'),
      ('Rombo', '3 / D'),
      ('Elipse', '4 / O'),
      ('Flecha', '5 / A'),
      ('Línea', '6 / L'),
      ('Dibujo libre', '7 / P'),
      ('Texto', '8 / T'),
      ('Insertar imagen', '9'),
      ('Borrador', '0 / E'),
      ('Marco', 'F'),
      ('Puntero láser', 'K'),
      ('Fijar herramienta', 'Q'),
    ]),
    ('Vista', [
      ('Acercar', '$mod +'),
      ('Alejar', '$mod −'),
      ('Zoom al 100 %', '$mod 0'),
      ('Ver todo', 'Shift 1'),
      ('Ver la selección', 'Shift 2'),
      ('Página abajo / arriba', 'AvPág / RePág'),
      ('Cuadrícula', "$mod '"),
      ('Modo zen', 'Alt Z'),
      ('Modo lectura', 'Alt R'),
      ('Cambiar tema', 'Alt Shift D'),
      ('Buscar en el lienzo', '$mod F'),
    ]),
    ('Editar', [
      ('Deshacer', '$mod Z'),
      ('Rehacer', '$mod Shift Z'),
      ('Copiar', '$mod C'),
      ('Pegar', '$mod V'),
      ('Cortar', '$mod X'),
      ('Duplicar', '$mod D'),
      ('Seleccionar todo', '$mod A'),
      ('Borrar', 'Supr'),
      ('Agrupar', '$mod G'),
      ('Desagrupar', '$mod Shift G'),
      ('Bloquear', '$mod Shift L'),
      ('Traer adelante', '$mod ]'),
      ('Traer al frente', '$mod Shift ]'),
      ('Enviar atrás', '$mod ['),
      ('Enviar al fondo', '$mod Shift ['),
      ('Mover', 'Flechas'),
      ('Mover 10 px', 'Shift Flechas'),
      ('Quitar selección', 'Esc'),
    ]),
    ('Estilo', [
      ('Letra más grande', '$mod Shift >'),
      ('Letra más pequeña', '$mod Shift <'),
      ('Color del trazo', 'S'),
      ('Color de fondo', 'G'),
      ('Elegir letra', 'Shift F'),
      ('Voltear horizontal', 'Shift H'),
      ('Voltear vertical', 'Shift V'),
      ('Cambiar forma', 'Tab'),
      ('Copiar estilo', '$mod Alt C'),
      ('Pegar estilo', '$mod Alt V'),
      ('Copiar como PNG', 'Shift Alt C'),
      ('Pegar como texto', '$mod Shift V'),
      ('Editar enlace', '$mod K'),
      ('Terminar línea', 'Intro'),
      ('Crear diagrama', '$mod Flecha'),
      ('Moverse por el diagrama', 'Alt Flecha'),
    ]),
    ('Archivo', [
      ('Abrir', '$mod O'),
      ('Guardar', '$mod S'),
      ('Guardar como', '$mod Shift S'),
      ('Exportar PNG', '$mod Shift E'),
      ('Vaciar el lienzo', '$mod Supr'),
    ]),
  ];
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: ExColors.island,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: ExColors.surfaceHigh)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 820, maxHeight: MediaQuery.sizeOf(ctx).height * .86),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 12, 6),
            child: Row(children: [
              Expanded(child: Text('Atajos de teclado', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ExColors.onSurface))),
              ExIconButton(icon: 'CloseIcon', tooltip: 'Cerrar', iconSize: 14, onTap: () => Navigator.of(ctx).pop()),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 22),
              child: LayoutBuilder(builder: (context, c) {
                final two = c.maxWidth >= 560;
                if (!two) {
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final s in sections) _section(s.$1, s.$2)]);
                }
                final left = <Widget>[], right = <Widget>[];
                var l = 0, r = 0;
                for (final s in sections) {
                  if (l <= r) {
                    left.add(_section(s.$1, s.$2));
                    l += s.$2.length + 2;
                  } else {
                    right.add(_section(s.$1, s.$2));
                    r += s.$2.length + 2;
                  }
                }
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
                  const SizedBox(width: 28),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
                ]);
              }),
            ),
          ),
        ]),
      ),
    ),
  );
}

Widget _section(String title, List<(String, String)> rows) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ExColors.primary)),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(border: Border.all(color: ExColors.surfaceHigh), borderRadius: BorderRadius.circular(8)),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++)
              Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: ExColors.surfaceHigh))),
                child: Row(children: [
                  Expanded(child: Text(rows[i].$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: ExColors.onSurface))),
                  for (final k in rows[i].$2.split(' '))
                    Container(
                      margin: const EdgeInsets.only(left: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: ExColors.surfaceHigh, borderRadius: BorderRadius.circular(5)),
                      child: Text(k, style: TextStyle(fontSize: 11.5, color: ExColors.onSurface, fontWeight: FontWeight.w600)),
                    ),
                ]),
              ),
          ]),
        ),
      ]),
    );
