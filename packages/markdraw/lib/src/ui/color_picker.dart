library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'color_utils.dart';
import 'style_icon_painters.dart';
import 'excalidraw_look.dart';

/// A small square color swatch.
class ColorSwatch extends StatelessWidget {
  final String color;
  final bool isSelected;
  final VoidCallback onTap;

  const ColorSwatch({
    super.key,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (ExCompact.of(context)) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 40,
          height: 40,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: isSelected ? const Color(0xFFD1D1D6) : Colors.transparent, width: 2)),
          child: ClipOval(child: exSwatchFill(color)),
        ),
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 24,
          height: 24,
          padding: const EdgeInsets.all(1),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: isSelected ? ExColors.onSurface : Colors.transparent, width: isSelected ? 1.5 : 1),
          ),
          child: ClipRRect(borderRadius: BorderRadius.circular(4), child: exSwatchFill(color)),
        ),
      ),
    );
  }
}

/// Relleno de una muestra: el color (con el filtro oscuro) o el tablero de transparencia.
Widget exSwatchFill(String color) {
  if (color == 'transparent') return CustomPaint(painter: _Checker(), size: Size.infinite);
  return exFiltered(ColoredBox(color: parseColor(color), child: const SizedBox.expand()));
}

class _Checker extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final light = Paint()..color = ExTheme.dark ? const Color(0xFF2B2B30) : const Color(0xFFEBEBEB);
    final dark = Paint()..color = ExTheme.dark ? const Color(0xFF1E1E22) : const Color(0xFFFFFFFF);
    const c = 5.0;
    for (var y = 0.0; y < size.height; y += c) {
      for (var x = 0.0; x < size.width; x += c) {
        canvas.drawRect(Rect.fromLTWH(x, y, c, c), ((x + y) / c).round().isEven ? light : dark);
      }
    }
  }

  @override
  bool shouldRepaint(_Checker o) => false;
}

/// The 6th swatch that shows the active color and opens a full palette popup.
class ColorPickerButton extends StatefulWidget {
  final String color;
  final bool isActive;
  final ValueChanged<String> onColorSelected;

  /// Callback for eyedropper pixel sampling; null hides the eyedropper button.
  final Future<ui.Image?> Function(Size canvasSize)? onRenderScene;

  /// Callback to sample a color from a pre-rendered image.
  final Future<String?> Function(ui.Image image, Offset position)?
  onSampleColor;

  /// Canvas size for eyedropper rendering.
  final Size? canvasSize;

  /// When true, the palette popup opens automatically on build.
  final bool autoOpen;

  /// Called when the auto-opened popup is shown (to clear the trigger flag).
  final VoidCallback? onAutoOpened;

  const ColorPickerButton({
    super.key,
    required this.color,
    required this.isActive,
    required this.onColorSelected,
    this.onRenderScene,
    this.onSampleColor,
    this.canvasSize,
    this.autoOpen = false,
    this.onAutoOpened,
  });

  static const paletteColors = [
    ['#f8f9fa', '#e9ecef', '#ced4da', '#868e96', '#343a40'],
    ['#fff5f5', '#ffc9c9', '#ff8787', '#fa5252', '#e03131'],
    ['#fff0f6', '#fcc2d7', '#f783ac', '#e64980', '#c2255c'],
    ['#f8f0fc', '#eebefa', '#da77f2', '#be4bdb', '#9c36b5'],
    ['#f3f0ff', '#d0bfff', '#9775fa', '#7950f2', '#6741d9'],
    ['#e7f5ff', '#a5d8ff', '#4dabf7', '#228be6', '#1971c2'],
    ['#e3fafc', '#99e9f2', '#3bc9db', '#15aabf', '#0c8599'],
    ['#e6fcf5', '#96f2d7', '#38d9a9', '#12b886', '#099268'],
    ['#ebfbee', '#b2f2bb', '#69db7c', '#40c057', '#2f9e44'],
    ['#fff9db', '#ffec99', '#ffd43b', '#fab005', '#f08c00'],
    ['#fff4e6', '#ffd8a8', '#ffa94d', '#fd7e14', '#e8590c'],
    ['#f8f1ee', '#eaddd7', '#d2bab0', '#a18072', '#846358'],
  ];

  @override
  State<ColorPickerButton> createState() => _ColorPickerButtonState();
}

class _ColorPickerButtonState extends State<ColorPickerButton> {
  OverlayEntry? _overlayEntry;

  @override
  void initState() {
    super.initState();
    if (widget.autoOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showPalettePopup();
      });
    }
  }

  @override
  void didUpdateWidget(ColorPickerButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoOpen && !oldWidget.autoOpen && _overlayEntry == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showPalettePopup();
      });
    }
  }

  @override
  void dispose() {
    _overlayEntry?.remove();
    _overlayEntry = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _showPalettePopup,
        child: Tooltip(
          message: 'Más colores',
          child: Container(
            width: ExCompact.of(context) ? 40 : 26,
            height: ExCompact.of(context) ? 40 : 26,
            padding: EdgeInsets.all(widget.isActive ? 3 : 0),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(colors: [Color(0xFFFF5A4E), Color(0xFFFFCF33), Color(0xFF30D158), Color(0xFF2ED3C6), Color(0xFF3D8BFF), Color(0xFFA48BFF), Color(0xFFF472D0), Color(0xFFFF5A4E)]),
            ),
            child: widget.isActive
                ? Container(
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ExColors.island, width: 1.5)),
                    child: ClipOval(child: exSwatchFill(widget.color)),
                  )
                : null,
          ),
        ),
      ),
    );
  }

  void _showPalettePopup() {
    if (_overlayEntry != null) return;
    final renderBox = context.findRenderObject() as RenderBox;
    final offset = renderBox.localToGlobal(Offset.zero);
    final overlay = Overlay.of(context);

    _overlayEntry = OverlayEntry(
      builder: (ctx) => ColorPaletteOverlay(
        anchor: offset,
        currentColor: widget.color,
        onSelect: (c) {
          _removeOverlay();
          widget.onColorSelected(c);
        },
        onDismiss: _removeOverlay,
        onRenderScene: widget.onRenderScene,
        onSampleColor: widget.onSampleColor,
        canvasSize: widget.canvasSize,
      ),
    );
    overlay.insert(_overlayEntry!);
    widget.onAutoOpened?.call();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }
}

/// Full-palette popup overlay with grid + transparent + hex input.
class ColorPaletteOverlay extends StatefulWidget {
  final Offset anchor;
  final String currentColor;
  final ValueChanged<String> onSelect;
  final VoidCallback onDismiss;

  /// Callback to render scene to an image for eyedropper; null hides button.
  final Future<ui.Image?> Function(Size canvasSize)? onRenderScene;

  /// Callback to sample a color from a pre-rendered image.
  final Future<String?> Function(ui.Image image, Offset position)?
  onSampleColor;

  /// Canvas size for eyedropper rendering.
  final Size? canvasSize;

  const ColorPaletteOverlay({
    super.key,
    required this.anchor,
    required this.currentColor,
    required this.onSelect,
    required this.onDismiss,
    this.onRenderScene,
    this.onSampleColor,
    this.canvasSize,
  });

  @override
  State<ColorPaletteOverlay> createState() => _ColorPaletteOverlayState();
}

class _ColorPaletteOverlayState extends State<ColorPaletteOverlay> {
  late final TextEditingController _hexController;

  // Eyedropper mode state
  bool _eyedropperActive = false;
  Offset? _cursorPosition;
  String? _previewColor;
  ui.Image? _cachedImage;

  @override
  void initState() {
    super.initState();
    _hexController = TextEditingController(
      text: widget.currentColor == 'transparent' ? '' : widget.currentColor,
    );
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _hexController.dispose();
    _cachedImage?.dispose();
    super.dispose();
  }

  bool get _hasEyedropper =>
      widget.onRenderScene != null &&
      widget.onSampleColor != null &&
      widget.canvasSize != null;

  Future<void> _activateEyedropper() async {
    if (!_hasEyedropper) return;
    final image = await widget.onRenderScene!(widget.canvasSize!);
    if (image == null || !mounted) return;
    setState(() {
      _cachedImage = image;
      _eyedropperActive = true;
      _previewColor = null;
      _cursorPosition = null;
    });
  }

  void _deactivateEyedropper() {
    _cachedImage?.dispose();
    setState(() {
      _cachedImage = null;
      _eyedropperActive = false;
      _previewColor = null;
      _cursorPosition = null;
    });
  }

  Future<void> _onPointerMove(Offset position) async {
    if (!_eyedropperActive || _cachedImage == null) return;
    setState(() => _cursorPosition = position);

    final color = await widget.onSampleColor!(_cachedImage!, position);
    if (!mounted || !_eyedropperActive) return;
    setState(() {
      _previewColor = color;
      if (color != null) {
        _hexController.text = color;
      }
    });
  }

  void _onPointerUp(Offset position) {
    if (!_eyedropperActive) return;
    final color = _previewColor;
    if (color != null) {
      _deactivateEyedropper();
      widget.onSelect(color);
    }
  }

  bool _onHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_eyedropperActive) {
        _deactivateEyedropper();
        return true;
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.keyI) {
      if (_hasEyedropper) {
        if (_eyedropperActive) {
          _deactivateEyedropper();
        } else {
          _activateEyedropper();
        }
        return true;
      }
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    const swatchSize = 22.0;
    const spacing = 4.0;
    const cols = 12;
    const rows = 5;
    const popupWidth = cols * (swatchSize + spacing) - spacing + 28;
    const popupHeight = rows * (swatchSize + spacing) + 130;

    final screen = MediaQuery.of(context).size;
    var left = widget.anchor.dx - popupWidth / 2 + 14;
    var top = widget.anchor.dy + 34;
    if (left + popupWidth > screen.width - 8) {
      left = screen.width - popupWidth - 8;
    }
    if (left < 8) left = 8;
    if (top + popupHeight > screen.height - 8) {
      top = widget.anchor.dy - popupHeight - 4;
    }

    return Stack(
      children: [
        // Dismiss backdrop / eyedropper capture layer
        if (_eyedropperActive)
          Positioned.fill(
            child: MouseRegion(
              cursor: SystemMouseCursors.precise,
              onHover: (e) => _onPointerMove(e.position),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerMove: (e) => _onPointerMove(e.position),
                onPointerDown: (e) => _onPointerMove(e.position),
                onPointerUp: (e) => _onPointerUp(e.position),
                child: const SizedBox.expand(),
              ),
            ),
          )
        else
          Positioned.fill(
            child: GestureDetector(
              onTap: widget.onDismiss,
              behavior: HitTestBehavior.opaque,
              child: const SizedBox.expand(),
            ),
          ),

        // Palette popup
        Positioned(
          left: left,
          top: top,
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: popupWidth,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              decoration: BoxDecoration(color: ExColors.island, borderRadius: BorderRadius.circular(16), boxShadow: ExColors.islandShadow),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text('Colores', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ExColors.onSurface)),
                    const Spacer(),
                    Tooltip(
                      message: 'Sin color',
                      child: InkWell(
                        onTap: () => widget.onSelect('transparent'),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          width: swatchSize,
                          height: swatchSize,
                          decoration: BoxDecoration(
                            color: ExColors.island,
                            border: Border.all(color: widget.currentColor == 'transparent' ? ExColors.onSurface : ExColors.outlineVariant, width: widget.currentColor == 'transparent' ? 1.5 : 1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: CustomPaint(painter: DiagonalLinePainter()),
                        ),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  for (var shade = 0; shade < rows; shade++)
                    Padding(
                      padding: EdgeInsets.only(bottom: shade == rows - 1 ? 0 : spacing),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var hue = 0; hue < cols; hue++)
                            Padding(
                              padding: EdgeInsets.only(right: hue == cols - 1 ? 0 : spacing),
                              child: _buildGridSwatch(ColorPickerButton.paletteColors[hue][shade], swatchSize),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  _buildHexInputRow(),
                ],
              ),
            ),
          ),
        ),

        // Eyedropper color preview swatch following cursor
        if (_eyedropperActive &&
            _cursorPosition != null &&
            _previewColor != null)
          Positioned(
            left: _cursorPosition!.dx + 20,
            top: _cursorPosition!.dy + 20,
            child: IgnorePointer(
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: parseColor(_previewColor!),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x40000000),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildHexInputRow() {
    final cur = widget.currentColor;
    return Container(
      height: 38,
      padding: const EdgeInsets.only(left: 5, right: 3),
      decoration: BoxDecoration(color: ExColors.surfaceMid, borderRadius: BorderRadius.circular(10), border: Border.all(color: ExColors.inputBorder)),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), border: Border.all(color: ExColors.outlineVariant)),
            child: ClipRRect(borderRadius: BorderRadius.circular(6), child: exSwatchFill(cur)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _hexController,
              decoration: InputDecoration(
                hintText: '#rrggbb',
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintStyle: TextStyle(fontSize: 13, color: ExColors.outline),
              ),
              style: TextStyle(fontSize: 13, color: ExColors.onSurface, letterSpacing: .4, fontFeatures: const [FontFeature.tabularFigures()]),
              onSubmitted: (value) {
                final hex = value.trim();
                if (_isValidHex(hex)) {
                  widget.onSelect(hex);
                }
              },
            ),
          ),
          if (_hasEyedropper) _buildEyedropperButton(),
        ],
      ),
    );
  }

  Widget _buildEyedropperButton() {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () {
        if (_eyedropperActive) {
          _deactivateEyedropper();
        } else {
          _activateEyedropper();
        }
      },
      borderRadius: BorderRadius.circular(4),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: _eyedropperActive ? cs.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: XIcon(
          Icons.colorize,
          size: 16,
          color: _eyedropperActive ? cs.onPrimaryContainer : cs.onSurface,
        ),
      ),
    );
  }

  Widget _buildGridSwatch(String hex, double size) {
    final cs = Theme.of(context).colorScheme;
    final parsed = parseColor(hex);
    final isLight = (parsed.r + parsed.g + parsed.b) > 1.8;
    final isSelected = widget.currentColor.toLowerCase() == hex.toLowerCase();
    return InkWell(
      onTap: () => widget.onSelect(hex),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          border: Border.all(
            color: isSelected
                ? cs.onSurface
                : isLight
                ? cs.outlineVariant
                : Colors.transparent,
            width: isSelected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        padding: EdgeInsets.all(isSelected ? 2 : 0),
        child: ClipRRect(borderRadius: BorderRadius.circular(4), child: exSwatchFill(hex)),
      ),
    );
  }

  bool _isValidHex(String value) {
    final hex = value.startsWith('#') ? value.substring(1) : value;
    if (hex.length != 6) return false;
    return int.tryParse(hex, radix: 16) != null;
  }
}
