library;

import 'package:flutter/material.dart';

import 'help_dialog.dart';
import 'excalidraw_look.dart';

/// Botón de ayuda (abajo a la derecha), como en Excalidraw.
class HelpButton extends StatelessWidget {
  const HelpButton({super.key});

  @override
  Widget build(BuildContext context) => ExIsland(
        flat: true,
        child: ExIconButton(icon: 'HelpIcon', iconSize: 16, tooltip: 'Ayuda — ?', onTap: () => showHelpDialog(context)),
      );
}
