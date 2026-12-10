library;

import 'package:flutter/material.dart' hide Element;

import 'package:markdraw/markdraw.dart' as core show TextAlign;
import 'package:markdraw/markdraw.dart' hide TextAlign;

import 'color_picker.dart' as cp;
import 'excalidraw_look.dart';

/// Shared property panel content used by both desktop and compact panels.
class PropertyPanelContent extends StatelessWidget {
  final MarkdrawController controller;
  final ElementStyle style;
  final List<Element> elements;
  final bool isLocked;
  final bool showFullTextProps;
  final bool isEditingText;
  final bool textOnly;
  final Size? canvasSize;

  const PropertyPanelContent({
    super.key,
    required this.controller,
    required this.style,
    required this.elements,
    required this.isLocked,
    required this.showFullTextProps,
    required this.isEditingText,
    this.textOnly = false,
    this.canvasSize,
  });

  @override
  Widget build(BuildContext context) {
    if (isEditingText) {
      return _buildTextEditingPanel(context);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IgnorePointer(
          ignoring: isLocked,
          child: Opacity(
            opacity: isLocked ? 0.4 : 1.0,
            child: _buildStylePanel(context),
          ),
        ),
        const SizedBox(height: 11),
        _buildSectionLabel(context, 'Capas'),
        _buildLayerButtons(context),
        if (elements.length > 1) ...[
          const SizedBox(height: 11),
          _buildSectionLabel(context, 'Alinear'),
          _buildAlignmentButtons(context, elements.length),
        ],
        if (elements.isNotEmpty) ...[
          const SizedBox(height: 11),
          _buildSectionLabel(context, 'Acciones'),
          _buildActionsRow(context),
        ],
      ],
    );
  }

  Widget _buildTextEditingPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionLabel(context, 'Color de línea'),
        _buildColorPickerRow(
          context,
          selected: style.strokeColor,
          onSelect: (c) =>
              controller.applyStyleChange(ElementStyle(strokeColor: c)),
          quickPicks: strokeQuickPicks,
          target: ColorPickerTarget.stroke,
        ),
        const SizedBox(height: 11),
        if (showFullTextProps) ...[
          _buildSectionLabel(context, 'Tipo de fuente'),
          _buildFontPicker(context, style.fontFamily),
          const SizedBox(height: 11),
        ],
        if (style.hasText) ...[
          _buildSectionLabel(context, 'Tamaño de la fuente'),
          _buildFontSizeRow(context, style.fontSize),
          const SizedBox(height: 11),
        ],
        if (showFullTextProps) ...[
          _buildSectionLabel(context, 'Alineación del texto'),
          _buildTextAlignCombinedRow(
            context,
            style.textAlign,
            style.verticalAlign,
          ),
          const SizedBox(height: 11),
        ],
        _buildSectionLabel(context, 'Opacidad', gap: 4),
        _buildOpacitySlider(context, style.opacity),
      ],
    );
  }

  Widget _buildStylePanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionLabel(context, 'Color de línea'),
        _buildColorPickerRow(
          context,
          selected: style.strokeColor,
          onSelect: (c) =>
              controller.applyStyleChange(ElementStyle(strokeColor: c)),
          quickPicks: strokeQuickPicks,
          target: ColorPickerTarget.stroke,
        ),
        if (!textOnly) ...[
          const SizedBox(height: 11),
          _buildSectionLabel(context, 'Fondo'),
          _buildColorPickerRow(
            context,
            selected: style.backgroundColor,
            onSelect: (c) =>
                controller.applyStyleChange(ElementStyle(backgroundColor: c)),
            quickPicks: backgroundQuickPicks,
            target: ColorPickerTarget.background,
          ),
          if (style.backgroundColor != null && style.backgroundColor != 'transparent') ...[
            const SizedBox(height: 11),
            _buildSectionLabel(context, 'Textura del fondo'),
            _buildFillStyleRow(context, style.fillStyle),
          ],
          const SizedBox(height: 11),
          _buildSectionLabel(context, 'Grosor del trazo'),
          _buildStrokeWidthRow(context, style.strokeWidth),
          const SizedBox(height: 11),
          _buildSectionLabel(context, 'Tipo de línea'),
          _buildStrokeStyleRow(context, style.strokeStyle),
          const SizedBox(height: 11),
          _buildSectionLabel(context, 'Trazo a mano'),
          _buildRoughnessRow(context, style.roughness),
          if (style.hasRoundness || style.canBreakPolygon) ...[
            const SizedBox(height: 11),
            _buildSectionLabel(context, 'Bordes'),
            _buildEdgesRow(context, style),
          ],
        ],
        if (style.hasArrows) ...[
          const SizedBox(height: 11),
          _buildSectionLabel(context, 'Tipo de flecha'),
          _buildArrowTypeRow(context, style.arrowType),
        ],
        if (showFullTextProps) ...[
          const SizedBox(height: 11),
          _buildSectionLabel(context, 'Tipo de fuente'),
          _buildFontPicker(context, style.fontFamily),
        ],
        if (style.hasText) ...[
          const SizedBox(height: 11),
          _buildSectionLabel(context, 'Tamaño de la fuente'),
          _buildFontSizeRow(context, style.fontSize),
        ],
        if (showFullTextProps) ...[
          const SizedBox(height: 11),
          _buildSectionLabel(context, 'Alineación del texto'),
          _buildTextAlignCombinedRow(
            context,
            style.textAlign,
            style.verticalAlign,
          ),
        ],
        if (style.hasArrows) ...[
          const SizedBox(height: 11),
          _buildArrowheadRow(
            context,
            label: 'Inicio de flecha',
            current: style.startArrowhead,
            isNone: style.startArrowheadNone,
            onSelect: (a) {
              if (a == null) {
                controller.applyStyleChange(
                  const ElementStyle(hasLines: true, startArrowheadNone: true),
                );
              } else {
                controller.applyStyleChange(
                  ElementStyle(hasLines: true, startArrowhead: a),
                );
              }
            },
          ),
          const SizedBox(height: 4),
          _buildArrowheadRow(
            context,
            label: 'Final de flecha',
            current: style.endArrowhead,
            isNone: style.endArrowheadNone,
            onSelect: (a) {
              if (a == null) {
                controller.applyStyleChange(
                  const ElementStyle(hasLines: true, endArrowheadNone: true),
                );
              } else {
                controller.applyStyleChange(
                  ElementStyle(hasLines: true, endArrowhead: a),
                );
              }
            },
          ),
        ],
        const SizedBox(height: 11),
        _buildSectionLabel(context, 'Opacidad', gap: 4),
        _buildOpacitySlider(context, style.opacity),
      ],
    );
  }

  // --- Helper builders ---

  Widget _buildSectionLabel(BuildContext context, String text, {double gap = 8}) {
    if (ExCompact.of(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 10),
        child: Text(text, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFFA1A1A8))),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: Text(text, style: TextStyle(fontSize: 11.5, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: .2, color: ExColors.outline)),
    );
  }

  Widget _buildColorPickerRow(
    BuildContext context, {
    required String? selected,
    required ValueChanged<String> onSelect,
    required List<String> quickPicks,
    ColorPickerTarget? target,
  }) {
    selected ??= target == ColorPickerTarget.background ? 'transparent' : quickPicks.first;
    final isQuickPick = quickPicks.contains(selected);
    final shouldAutoOpen =
        target != null && controller.pendingColorPicker == target;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in quickPicks)
          Padding(
            padding: EdgeInsets.only(right: c == quickPicks.last ? 0 : (ExCompact.of(context) ? 8 : 3)),
            child: cp.ColorSwatch(
              color: c,
              isSelected: selected == c,
              onTap: () => onSelect(c),
            ),
          ),
        if (ExCompact.of(context))
          const SizedBox(width: 8)
        else
          Container(
            width: 1,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: ExColors.surfaceHigh,
          ),
        cp.ColorPickerButton(
          color: selected ?? '#000000',
          isActive: !isQuickPick,
          onColorSelected: onSelect,
          onRenderScene: canvasSize != null
              ? controller.renderSceneImage
              : null,
          onSampleColor: controller.sampleColorFromImage,
          canvasSize: canvasSize,
          autoOpen: shouldAutoOpen,
          onAutoOpened: controller.clearPendingColorPicker,
        ),
      ],
    );
  }

  Widget _buildStrokeWidthRow(BuildContext context, double? current) {
    const widths = [1.0, 2.0, 4.0];
    const icons = ['StrokeWidthBaseIcon', 'StrokeWidthBoldIcon', 'StrokeWidthExtraBoldIcon'];
    const tooltips = ['Fino', 'Grueso', 'Extra grueso'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < widths.length; i++)
          IconToggleChip(
            isSelected: current == widths[i],
            onTap: () => controller.applyStyleChange(
              ElementStyle(strokeWidth: widths[i]),
            ),
            tooltip: tooltips[i],
            child: ExIcon(icons[i], size: 16),
          ),
      ],
    );
  }

  Widget _buildStrokeStyleRow(BuildContext context, StrokeStyle? current) {
    const styles = StrokeStyle.values;
    const icons = ['StrokeWidthBaseIcon', 'StrokeStyleDashedIcon', 'StrokeStyleDottedIcon'];
    const tips = ['Continuo', 'Discontinuo', 'Punteado'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < styles.length; i++)
          IconToggleChip(
            isSelected: current == styles[i],
            onTap: () => controller.applyStyleChange(
              ElementStyle(strokeStyle: styles[i]),
            ),
            tooltip: tips[i],
            child: ExIcon(icons[i], size: 16),
          ),
      ],
    );
  }

  Widget _buildFillStyleRow(BuildContext context, FillStyle? current) {
    const styles = FillStyle.values;
    const icons = ['FillSolidIcon', 'FillHachureIcon', 'FillCrossHatchIcon', 'FillZigZagIcon'];
    const tips = ['Sólido', 'Trama', 'Trama cruzada', 'Zigzag'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < styles.length; i++)
          IconToggleChip(
            isSelected: current == styles[i],
            onTap: () =>
                controller.applyStyleChange(ElementStyle(fillStyle: styles[i])),
            tooltip: tips[i],
            child: ExIcon(icons[i], size: 16),
          ),
      ],
    );
  }

  Widget _buildRoughnessRow(BuildContext context, double? current) {
    const values = [0.0, 1.0, 3.0];
    const tooltips = ['Arquitecto', 'Artista', 'Caricaturista'];
    const icons = ['SloppinessArchitectIcon', 'SloppinessArtistIcon', 'SloppinessCartoonistIcon'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < values.length; i++)
          IconToggleChip(
            isSelected: current == values[i],
            onTap: () =>
                controller.applyStyleChange(ElementStyle(roughness: values[i])),
            tooltip: tooltips[i],
            child: ExIcon(icons[i], size: 16),
          ),
      ],
    );
  }

  Widget _buildOpacitySlider(BuildContext context, double? current) {
    return ExRange(
      value: current ?? 1.0,
      onChanged: (v) => controller.applyStyleChange(ElementStyle(opacity: (v * 20).round() / 20)),
    );
  }

  Widget _buildEdgesRow(BuildContext context, ElementStyle style) {
    final current = style.roundness;
    final isRound = current != null;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (style.hasRoundness) ...[
          IconToggleChip(
            isSelected: !isRound,
            onTap: () {
              controller.applyStyleChange(
                const ElementStyle(hasRoundness: true),
              );
            },
            tooltip: 'Esquinas rectas',
            child: const ExIcon('EdgeSharpIcon', size: 16),
          ),
          IconToggleChip(
            isSelected: isRound,
            onTap: () {
              final elems = controller.selectedElements;
              if (elems.isNotEmpty) {
                controller.pushHistory();
                final results = <ToolResult>[];
                for (final e in elems) {
                  final r = e is DiamondElement
                      ? const Roundness.proportional(value: 0)
                      : e is LineElement
                      ? const Roundness.proportional(value: 0)
                      : const Roundness.adaptive(value: 0);
                  results.add(UpdateElementResult(e.copyWith(roundness: r)));
                }
                controller.applyResult(
                  results.length == 1 ? results.first : CompoundResult(results),
                );
              } else {
                controller.applyStyleChange(
                  const ElementStyle(
                    roundness: Roundness.adaptive(value: 0),
                    hasRoundness: true,
                  ),
                );
              }
            },
            tooltip: 'Esquinas redondeadas',
            child: const ExIcon('EdgeRoundIcon', size: 16),
          ),
        ],
        if (style.canBreakPolygon)
          IconToggleChip(
            isSelected: true,
            onTap: () {
              final elems = controller.selectedElements;
              if (elems.isEmpty) return;
              controller.pushHistory();
              final result = PropertyPanelState.applyStyle(
                elems,
                const ElementStyle(canBreakPolygon: true),
              );
              controller.applyResult(result);
            },
            tooltip: 'Break polygon',
            child: const XIcon(Icons.hexagon_outlined, size: 20),
          ),
      ],
    );
  }

  Widget _buildArrowTypeRow(BuildContext context, ArrowType? current) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final type in ArrowType.values)
          IconToggleChip(
            isSelected: current == type,
            onTap: () {
              controller.pushHistory();
              controller.applyStyleChange(
                ElementStyle(hasArrows: true, arrowType: type),
              );
            },
            tooltip: switch (type) {
              ArrowType.sharp => 'Recta',
              ArrowType.round => 'Curva',
              ArrowType.sharpElbow => 'En codo',
              ArrowType.roundElbow => 'En codo redondeada',
            },
            child: ExIcon(switch (type) {
                ArrowType.sharp => 'sharpArrowIcon',
                ArrowType.round => 'roundArrowIcon',
                ArrowType.sharpElbow => 'elbowArrowIcon',
                ArrowType.roundElbow => 'elbowArrowIcon',
              }, size: 16),
          ),
      ],
    );
  }

  Widget _buildArrowheadRow(
    BuildContext context, {
    required String label,
    required Arrowhead? current,
    required bool isNone,
    required void Function(Arrowhead?) onSelect,
  }) {
    final isStart = label.toLowerCase().contains('start');
    const arrowheads = Arrowhead.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionLabel(context, label),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            IconToggleChip(
              isSelected: isNone,
              onTap: () => onSelect(null),
              tooltip: 'None',
              child: CustomPaint(
                size: const Size(20, 20),
                painter: ArrowheadIcon(
                  null,
                  isStart: isStart,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            for (final ah in arrowheads)
              IconToggleChip(
                isSelected: current == ah,
                onTap: () => onSelect(ah),
                tooltip: ah.name[0].toUpperCase() + ah.name.substring(1),
                child: CustomPaint(
                  size: const Size(20, 20),
                  painter: ArrowheadIcon(
                    ah,
                    isStart: isStart,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildLayerButtons(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        IconToggleChip(
          isSelected: false,
          onTap: () {
            controller.pushHistory();
            final ids = controller.editorState.selectedIds;
            final updated = LayerUtils.sendToBack(
              controller.editorState.scene,
              ids,
            );
            if (updated.isEmpty) return;
            controller.applyResult(
              CompoundResult([for (final e in updated) UpdateElementResult(e)]),
            );
          },
          tooltip: 'Enviar al fondo — Ctrl Shift [',
          child: const RotatedBox(quarterTurns: 2, child: ExIcon('BringToFrontIcon', size: 16)),
        ),
        IconToggleChip(
          isSelected: false,
          onTap: () {
            controller.pushHistory();
            final ids = controller.editorState.selectedIds;
            final updated = LayerUtils.sendBackward(
              controller.editorState.scene,
              ids,
            );
            if (updated.isEmpty) return;
            controller.applyResult(
              CompoundResult([for (final e in updated) UpdateElementResult(e)]),
            );
          },
          tooltip: 'Enviar hacia atrás — Ctrl [',
          child: const RotatedBox(quarterTurns: 2, child: ExIcon('BringForwardIcon', size: 16)),
        ),
        IconToggleChip(
          isSelected: false,
          onTap: () {
            controller.pushHistory();
            final ids = controller.editorState.selectedIds;
            final updated = LayerUtils.bringForward(
              controller.editorState.scene,
              ids,
            );
            if (updated.isEmpty) return;
            controller.applyResult(
              CompoundResult([for (final e in updated) UpdateElementResult(e)]),
            );
          },
          tooltip: 'Traer hacia delante — Ctrl ]',
          child: const ExIcon('BringForwardIcon', size: 16),
        ),
        IconToggleChip(
          isSelected: false,
          onTap: () {
            controller.pushHistory();
            final ids = controller.editorState.selectedIds;
            final updated = LayerUtils.bringToFront(
              controller.editorState.scene,
              ids,
            );
            if (updated.isEmpty) return;
            controller.applyResult(
              CompoundResult([for (final e in updated) UpdateElementResult(e)]),
            );
          },
          tooltip: 'Traer al frente — Ctrl Shift ]',
          child: const ExIcon('BringToFrontIcon', size: 16),
        ),
      ],
    );
  }

  Widget _buildAlignmentButtons(BuildContext context, int selectedCount) {
    if (selectedCount < 2) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionLabel(context, 'Align'),
        Wrap(
          spacing: 4,
          children: [
            _alignButton(
              context,
              Icons.align_horizontal_left,
              'Align left',
              AlignmentUtils.alignLeft,
            ),
            _alignButton(
              context,
              Icons.align_horizontal_center,
              'Align center H',
              AlignmentUtils.alignCenterH,
            ),
            _alignButton(
              context,
              Icons.align_horizontal_right,
              'Align right',
              AlignmentUtils.alignRight,
            ),
            _alignButton(
              context,
              Icons.align_vertical_top,
              'Align top',
              AlignmentUtils.alignTop,
            ),
            _alignButton(
              context,
              Icons.align_vertical_center,
              'Align center V',
              AlignmentUtils.alignCenterV,
            ),
            _alignButton(
              context,
              Icons.align_vertical_bottom,
              'Align bottom',
              AlignmentUtils.alignBottom,
            ),
          ],
        ),
        if (selectedCount >= 3) ...[
          const SizedBox(height: 4),
          _buildSectionLabel(context, 'Distribute'),
          Wrap(
            spacing: 4,
            children: [
              _alignButton(
                context,
                Icons.horizontal_distribute,
                'Distribute H',
                AlignmentUtils.distributeH,
              ),
              _alignButton(
                context,
                Icons.vertical_distribute,
                'Distribute V',
                AlignmentUtils.distributeV,
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _alignButton(
    BuildContext context,
    IconData icon,
    String tooltip,
    List<Element> Function(List<Element>) operation,
  ) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        icon: XIcon(icon, size: 18),
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        padding: EdgeInsets.zero,
        onPressed: () {
          final elems = controller.selectedElements;
          if (elems.isEmpty) return;
          controller.pushHistory();
          final updated = operation(elems);
          if (updated.isEmpty) return;
          controller.applyResult(
            CompoundResult([for (final e in updated) UpdateElementResult(e)]),
          );
        },
      ),
    );
  }

  Widget _buildActionsRow(BuildContext context) {
    final hasGroup = elements.any((e) => e.groupIds.isNotEmpty);
    final isSingle = elements.length == 1;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        IconToggleChip(
          isSelected: false,
          onTap: () => controller.dispatchKey('d', ctrl: true),
          tooltip: 'Duplicate',
          child: const XIcon(Icons.copy, size: 18),
        ),
        if (elements.length >= 2)
          IconToggleChip(
            isSelected: false,
            onTap: () => controller.dispatchKey('g', ctrl: true),
            tooltip: 'Group',
            child: const XIcon(Icons.group_work, size: 18),
          ),
        if (hasGroup)
          IconToggleChip(
            isSelected: false,
            onTap: () => controller.dispatchKey('g', ctrl: true, shift: true),
            tooltip: 'Ungroup',
            child: const XIcon(Icons.group_work_outlined, size: 18),
          ),
        if (isSingle)
          IconToggleChip(
            isSelected: elements.first.link != null,
            onTap: () => controller.openLinkEditor(),
            tooltip: 'Link (Ctrl+K)',
            child: const XIcon(Icons.link, size: 18),
          ),
        if (isSingle &&
            elements.first is LineElement &&
            !(elements.first is ArrowElement &&
                (elements.first as ArrowElement).elbowed))
          IconToggleChip(
            isSelected: controller.isEditingLinear,
            onTap: () {
              controller.isEditingLinear = !controller.isEditingLinear;
            },
            tooltip: elements.first is ArrowElement
                ? 'Edit arrow'
                : 'Edit line',
            child: const XIcon(Icons.timeline, size: 18),
          ),
        IconToggleChip(
          isSelected: false,
          onTap: () => controller.dispatchKey('Delete'),
          tooltip: 'Delete',
          child: const XIcon(Icons.delete_outline, size: 18),
        ),
        _buildLockToggle(context, style.locked),
      ],
    );
  }

  Widget _buildLockToggle(BuildContext context, bool? current) {
    final isLocked = current ?? false;
    return IconToggleChip(
      isSelected: isLocked,
      onTap: () {
        controller.pushHistory();
        final elems = controller.selectedElements;
        if (elems.isEmpty) return;
        final on = !isLocked;
        final results = <ToolResult>[
          for (final e in elems) UpdateElementResult(e.copyWith(locked: on)),
        ];
        controller.applyResult(
          results.length == 1 ? results.first : CompoundResult(results),
        );
      },
      tooltip: isLocked ? 'Unlock' : 'Lock',
      child: XIcon(isLocked ? Icons.lock : Icons.lock_open, size: 18),
    );
  }

  Widget _buildFontSizeRow(BuildContext context, double? current) {
    const sizes = [16.0, 20.0, 28.0, 36.0];
    const labels = ['S', 'M', 'L', 'XL'];
    final displaySize = current != null ? current.round().toString() : '—';
    final isPreset = current != null && sizes.contains(current);
    return Row(
      children: [
        Flexible(
          child: _buildToggleRow(
            count: 4,
            labels: labels,
            isSelected: (i) => current == sizes[i],
            onTap: (i) => controller.applyStyleChange(
              ElementStyle(hasText: true, fontSize: sizes[i]),
            ),
          ),
        ),
        Container(
          width: 1,
          height: 24,
          color: Theme.of(context).dividerColor,
          margin: const EdgeInsets.symmetric(horizontal: 6),
        ),
        ToggleChip(
          label: displaySize,
          isSelected: !isPreset && current != null,
          onTap: () => _showFontSizeDialog(context, current),
        ),
      ],
    );
  }

  void _showFontSizeDialog(BuildContext context, double? current) {
    final wasEditing = controller.editingTextElementId != null;
    final savedSelection = wasEditing
        ? controller.editableTextKey.currentState?.textEditingValue.selection
        : null;
    if (wasEditing) controller.suppressFocusCommit = true;

    final sizeController = TextEditingController(
      text: current != null ? current.round().toString() : '',
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom font size'),
        content: TextField(
          controller: sizeController,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Font size',
            hintText: '4–200',
            isDense: true,
          ),
          onSubmitted: (value) {
            final parsed = double.tryParse(value);
            if (parsed != null) {
              controller.applyStyleChange(
                ElementStyle(hasText: true, fontSize: parsed.clamp(4.0, 200.0)),
              );
            }
            Navigator.of(ctx).pop();
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final parsed = double.tryParse(sizeController.text);
              if (parsed != null) {
                controller.applyStyleChange(
                  ElementStyle(
                    hasText: true,
                    fontSize: parsed.clamp(4.0, 200.0),
                  ),
                );
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    ).then((_) {
      controller.restoreTextFocus(wasEditing, savedSelection);
    });
  }

  Widget _buildFontPicker(BuildContext context, String? current) {
    final currentCategory = FontResolver.categoryOf(
      current ?? FontResolver.defaultFontFamily,
    );
    final isCompact = controller.isCompact;
    if (isCompact) {
      return _AutoOpenFontPicker(
        controller: controller,
        current: current,
        child: Row(
          children: [
            _buildFontCategoryButtons(context, current, currentCategory),
            Container(
              width: 1,
              height: 24,
              color: Theme.of(context).dividerColor,
              margin: const EdgeInsets.symmetric(horizontal: 6),
            ),
            IconToggleChip(
              isSelected: controller.fontPickerOpen,
              onTap: () => _showCompactFontPicker(context, current),
              tooltip: 'More fonts',
              child: const XIcon(Icons.more_horiz, size: 18),
            ),
          ],
        ),
        onAutoOpen: () => _showCompactFontPicker(context, current),
      );
    }
    return Builder(
      builder: (innerContext) => _AutoOpenFontPicker(
        controller: controller,
        current: current,
        onAutoOpen: () => _showFontPickerOverlay(innerContext, current),
        child: Row(
          children: [
            _buildFontCategoryButtons(context, current, currentCategory),
            Container(
              width: 1,
              height: 24,
              color: Theme.of(context).dividerColor,
              margin: const EdgeInsets.symmetric(horizontal: 6),
            ),
            IconToggleChip(
              isSelected: controller.fontPickerOpen,
              onTap: () => _showFontPickerOverlay(innerContext, current),
              tooltip: 'More fonts',
              child: const XIcon(Icons.more_horiz, size: 18),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFontCategoryButtons(
    BuildContext context,
    String? current,
    FontCategory category,
  ) {
    return Wrap(
      spacing: 4,
      children: [
        IconToggleChip(
          isSelected:
              category == FontCategory.handDrawn && !controller.fontPickerOpen,
          onTap: () => controller.applyStyleChange(
            ElementStyle(
              hasText: true,
              fontFamily:
                  FontResolver.defaultForCategory[FontCategory.handDrawn],
            ),
          ),
          tooltip: 'Hand-drawn',
          child: Text(
            'A',
            style: FontResolver.resolve(
              'Excalifont',
              baseStyle: const TextStyle(fontSize: 16),
            ),
          ),
        ),
        IconToggleChip(
          isSelected:
              category == FontCategory.normal && !controller.fontPickerOpen,
          onTap: () => controller.applyStyleChange(
            ElementStyle(
              hasText: true,
              fontFamily: FontResolver.defaultForCategory[FontCategory.normal],
            ),
          ),
          tooltip: 'Normal',
          child: const Text('Aa', style: TextStyle(fontSize: 13)),
        ),
        IconToggleChip(
          isSelected:
              category == FontCategory.code && !controller.fontPickerOpen,
          onTap: () => controller.applyStyleChange(
            ElementStyle(
              hasText: true,
              fontFamily: FontResolver.defaultForCategory[FontCategory.code],
            ),
          ),
          tooltip: 'Code',
          child: const Text(
            '{}',
            style: TextStyle(fontSize: 13, fontFamily: 'monospace'),
          ),
        ),
      ],
    );
  }

  void _showFontPickerOverlay(BuildContext context, String? current) {
    final renderBox = context.findRenderObject() as RenderBox;
    final offset = renderBox.localToGlobal(Offset.zero);
    final overlay = Overlay.of(context);

    final wasEditing = controller.editingTextElementId != null;
    final savedSelection = wasEditing
        ? controller.editableTextKey.currentState?.textEditingValue.selection
        : null;
    if (wasEditing) controller.suppressFocusCommit = true;

    controller.fontPickerOpen = true;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => FontPickerOverlay(
        anchor: offset,
        currentFont: current ?? FontResolver.defaultFontFamily,
        sceneFonts: controller.getSceneFontFamilies(),
        onSelect: (font) {
          entry.remove();
          controller.fontPickerOpen = false;
          controller.applyStyleChange(
            ElementStyle(hasText: true, fontFamily: font),
          );
          controller.restoreTextFocus(wasEditing, savedSelection);
        },
        onDismiss: () {
          entry.remove();
          controller.fontPickerOpen = false;
          controller.restoreTextFocus(wasEditing, savedSelection);
        },
      ),
    );
    overlay.insert(entry);
  }

  void _showCompactFontPicker(BuildContext context, String? current) {
    final wasEditing = controller.editingTextElementId != null;
    final savedSelection = wasEditing
        ? controller.editableTextKey.currentState?.textEditingValue.selection
        : null;
    if (wasEditing) controller.suppressFocusCommit = true;

    controller.fontPickerOpen = true;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => TextFieldTapRegion(
        child: DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.3,
          maxChildSize: 0.9,
          expand: false,
          builder: (ctx, scrollController) => FontListContent(
            currentFont: current ?? FontResolver.defaultFontFamily,
            sceneFonts: controller.getSceneFontFamilies(),
            scrollController: scrollController,
            onSelect: (font) {
              Navigator.of(ctx).pop();
              controller.applyStyleChange(
                ElementStyle(hasText: true, fontFamily: font),
              );
            },
          ),
        ),
      ),
    ).whenComplete(() {
      controller.fontPickerOpen = false;
      controller.restoreTextFocus(wasEditing, savedSelection);
    });
  }

  Widget _buildTextAlignCombinedRow(
    BuildContext context,
    core.TextAlign? hCurrent,
    VerticalAlign? vCurrent,
  ) {
    const hAligns = core.TextAlign.values;
    const hIcons = [
      Icons.format_align_left,
      Icons.format_align_center,
      Icons.format_align_right,
    ];
    const hTooltips = ['Align left', 'Align center', 'Align right'];
    const vAligns = VerticalAlign.values;
    const vIcons = [
      Icons.vertical_align_top,
      Icons.vertical_align_center,
      Icons.vertical_align_bottom,
    ];
    const vTooltips = ['Align top', 'Align middle', 'Align bottom'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 4,
          children: [
            for (var i = 0; i < hAligns.length; i++)
              IconToggleChip(
                isSelected: hCurrent == hAligns[i],
                onTap: () => controller.applyStyleChange(
                  ElementStyle(hasText: true, textAlign: hAligns[i]),
                ),
                tooltip: hTooltips[i],
                child: XIcon(hIcons[i], size: 18),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 4,
          children: [
            for (var i = 0; i < vAligns.length; i++)
              IconToggleChip(
                isSelected: vCurrent == vAligns[i],
                onTap: () => controller.applyStyleChange(
                  ElementStyle(hasText: true, verticalAlign: vAligns[i]),
                ),
                tooltip: vTooltips[i],
                child: XIcon(vIcons[i], size: 18),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildToggleRow({
    required int count,
    required List<String> labels,
    required bool Function(int) isSelected,
    required ValueChanged<int> onTap,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < count; i++)
          ToggleChip(
            label: labels[i],
            isSelected: isSelected(i),
            onTap: () => onTap(i),
          ),
      ],
    );
  }
}

/// Auto-opens the font picker when [controller.pendingColorPicker] is [ColorPickerTarget.font].
class _AutoOpenFontPicker extends StatefulWidget {
  final MarkdrawController controller;
  final String? current;
  final Widget child;
  final VoidCallback onAutoOpen;

  const _AutoOpenFontPicker({
    required this.controller,
    required this.current,
    required this.child,
    required this.onAutoOpen,
  });

  @override
  State<_AutoOpenFontPicker> createState() => _AutoOpenFontPickerState();
}

class _AutoOpenFontPickerState extends State<_AutoOpenFontPicker> {
  @override
  void initState() {
    super.initState();
    _maybeAutoOpen();
  }

  @override
  void didUpdateWidget(_AutoOpenFontPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeAutoOpen();
  }

  void _maybeAutoOpen() {
    if (widget.controller.pendingColorPicker == ColorPickerTarget.font &&
        !widget.controller.fontPickerOpen) {
      widget.controller.clearPendingColorPicker();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onAutoOpen();
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
