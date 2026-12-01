library;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'excalidraw_icons.dart';

/// Modo oscuro de Excalidraw: el lienzo es claro y se le aplica `invert(93%) hue-rotate(180deg)`.
/// Matriz equivalente (invertir con 0,93 y girar el tono 180°): el blanco queda en #121212.
const exDarkFilter = ColorFilter.matrix(<double>[
  0.49364, -1.2298, -0.12384, 0, 237.15, //
  -0.36636, -0.3698, -0.12384, 0, 237.15, //
  -0.36636, -1.2298, 0.73616, 0, 237.15, //
  0, 0, 0, 1, 0,
]);

/// Si el editor está en modo oscuro (lo fija quien monta el editor).
abstract final class ExTheme {
  static bool dark = false;
}

/// Aplica el filtro oscuro de Excalidraw cuando toca.
Widget exFiltered(Widget child) => ExTheme.dark ? ColorFiltered(colorFilter: exDarkFilter, child: child) : child;

/// Colores del tema oscuro de Excalidraw (packages/excalidraw/css/theme.scss).
class ExCompact extends InheritedWidget {
  const ExCompact({super.key, required super.child});
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ExCompact>() != null;
  @override
  bool updateShouldNotify(ExCompact oldWidget) => false;
}

abstract final class ExColors {
  static bool get _d => ExTheme.dark;
  static Color get canvas => _d ? const Color(0xFF121212) : const Color(0xFFFFFFFF);
  static Color get island => _d ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
  static Color get onSurface => _d ? const Color(0xFFF2F2F4) : const Color(0xFF1B1B1F);
  static Color get surfaceHigh => _d ? const Color(0xFF2C2C2F) : const Color(0xFFF1F0FF);
  static Color get surfaceLow => _d ? const Color(0xFF232325) : const Color(0xFFECECF4);
  static Color get surfaceMid => _d ? const Color(0xFF161617) : const Color(0xFFF6F6F9);
  static Color get primary => _d ? const Color(0xFFE8E8EC) : const Color(0xFF6965DB);
  static Color get primaryContainer => _d ? const Color(0xFF3A3A3F) : const Color(0xFFE0DFFF);
  static Color get onPrimaryContainer => _d ? const Color(0xFFFFFFFF) : const Color(0xFF030064);
  static Color get outline => _d ? const Color(0xFF8E8E95) : const Color(0xFF767680);
  static Color get outlineVariant => _d ? const Color(0xFF3A3A3F) : const Color(0xFFC5C5D0);
  static Color get keybinding => _d ? const Color(0xFF7A7A7A) : const Color(0xFF9B9BA6);
  static Color get danger => _d ? const Color(0xFFFFA8A5) : const Color(0xFFDB6965);
  static Color get input => _d ? const Color(0xFF161617) : const Color(0xFFFFFFFF);
  static Color get inputBorder => _d ? const Color(0xFF2C2C2F) : const Color(0xFFD6D6DE);
  static Color get disabled => _d ? const Color(0xFF5C5C5C) : const Color(0xFFB8B8C2);
  static Color get tooltip => _d ? const Color(0xFF1B1B1F) : const Color(0xFF1B1B1F);
  static Color get sliderTrack => _d ? const Color(0xFF3A3A3F) : const Color(0xFFD9D8FF);

  static List<BoxShadow> get islandShadow => _d
      ? const [
          BoxShadow(color: Color(0x14FFFFFF), spreadRadius: .5),
          BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -4),
        ]
      : const [
          BoxShadow(color: Color(0x1A000000), blurRadius: 1),
          BoxShadow(color: Color(0x0F000000), blurRadius: 4, offset: Offset(0, 1)),
          BoxShadow(color: Color(0x0D000000), blurRadius: 14, offset: Offset(0, 7)),
        ];
}

ThemeData excalidrawTheme(ThemeData base) {
  final d = ExTheme.dark;
  final cs = (d ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
    primary: ExColors.primary,
    onPrimary: d ? const Color(0xFF121212) : Colors.white,
    primaryContainer: ExColors.primaryContainer,
    onPrimaryContainer: ExColors.onPrimaryContainer,
    secondary: ExColors.primary,
    secondaryContainer: ExColors.primaryContainer,
    onSecondaryContainer: ExColors.onPrimaryContainer,
    surface: ExColors.island,
    onSurface: ExColors.onSurface,
    onSurfaceVariant: ExColors.onSurface,
    surfaceContainerLowest: ExColors.canvas,
    surfaceContainerLow: ExColors.surfaceMid,
    surfaceContainer: ExColors.island,
    surfaceContainerHigh: ExColors.surfaceHigh,
    surfaceContainerHighest: ExColors.surfaceHigh,
    outline: ExColors.outline,
    outlineVariant: ExColors.outlineVariant,
    error: ExColors.danger,
  );
  const font = 'packages/markdraw/Assistant';
  return base.copyWith(
    brightness: d ? Brightness.dark : Brightness.light,
    textTheme: base.textTheme.apply(fontFamily: font, bodyColor: ExColors.onSurface, displayColor: ExColors.onSurface),
    colorScheme: cs,
    scaffoldBackgroundColor: ExColors.canvas,
    canvasColor: ExColors.island,
    cardColor: ExColors.island,
    dividerColor: ExColors.surfaceHigh,
    hoverColor: ExColors.surfaceHigh,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    iconTheme: IconThemeData(color: ExColors.onSurface, size: 16),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: ExColors.tooltip, borderRadius: const BorderRadius.all(Radius.circular(6))),
      textStyle: const TextStyle(color: Color(0xFFE3E3E8), fontSize: 12, fontFamily: 'packages/markdraw/Assistant'),
      waitDuration: const Duration(milliseconds: 400),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: ExColors.island,
      elevation: 8,
      textStyle: TextStyle(color: ExColors.onSurface, fontSize: 13.5, fontFamily: 'packages/markdraw/Assistant'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: ExColors.surfaceHigh)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: ExColors.island,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ExColors.input,
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: ExColors.inputBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: ExColors.inputBorder)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: ExColors.primary)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: ExColors.primary,
      inactiveTrackColor: ExColors.sliderTrack,
      thumbColor: ExColors.primary,
      trackHeight: 4,
    ),
  );
}

ThemeData excalidrawDarkTheme(ThemeData base) => excalidrawTheme(base);

/// Icono de Excalidraw por nombre (ver excalidraw_icons.dart).
class ExIcon extends StatelessWidget {
  const ExIcon(this.name, {super.key, this.size = 20, this.color, this.filled = false});
  final String name;
  final double size;
  final Color? color;

  /// Como `.fillable` en Excalidraw: la forma se rellena con el color del icono.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    var svg = excalidrawIcons[name];
    if (svg != null && filled) {
      final end = svg.indexOf('>');
      svg = svg.substring(0, end).replaceFirst('fill="none"', 'fill="currentColor"') + svg.substring(end);
    }
    final c = color ?? IconTheme.of(context).color ?? ExColors.onSurface;
    if (svg == null) return SizedBox(width: size, height: size);
    return SizedBox(
      width: size,
      height: size,
      child: SvgPicture.string(svg, width: size, height: size, theme: SvgTheme(currentColor: c)),
    );
  }
}

/// Isla flotante de Excalidraw: fondo, esquinas de 8 y su sombra (barra y panel).
/// Con [flat], el estilo de las islas de abajo y los botones sueltos: borde de 1 px del color del fondo.
class ExIsland extends StatelessWidget {
  const ExIsland({super.key, required this.child, this.padding = EdgeInsets.zero, this.flat = false});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool flat;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: ExColors.island,
          borderRadius: BorderRadius.circular(8),
          boxShadow: flat ? [BoxShadow(color: ExColors.canvas, spreadRadius: 1)] : ExColors.islandShadow,
        ),
        child: child,
      );
}

/// Zona pulsable con el fondo de hover de Excalidraw.
class ExHover extends StatefulWidget {
  const ExHover({super.key, required this.child, required this.onTap, this.radius = const BorderRadius.all(Radius.circular(8)), this.active = false});
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius radius;
  final bool active;

  @override
  State<ExHover> createState() => _ExHoverState();
}

class _ExHoverState extends State<ExHover> {
  bool _h = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: widget.onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            decoration: BoxDecoration(
              color: widget.active ? ExColors.primaryContainer : (_h && widget.onTap != null ? ExColors.surfaceHigh : Colors.transparent),
              borderRadius: widget.radius,
            ),
            child: widget.child,
          ),
        ),
      );
}

/// Botón de icono de Excalidraw (36 × 36).
class ExIconButton extends StatelessWidget {
  const ExIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.size = 36,
    this.iconSize = 18,
    this.radius = const BorderRadius.all(Radius.circular(8)),
  });
  final String icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;
  final double size;
  final double iconSize;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: ExHover(
          onTap: onTap,
          radius: radius,
          active: active,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: ExIcon(icon, size: iconSize, color: active ? ExColors.onPrimaryContainer : (onTap == null ? const Color(0xFF5C5C5C) : ExColors.onSurface)),
            ),
          ),
        ),
      );
}

/// Equivalencias de iconos de Material a los de Excalidraw.
final Map<IconData, String> _materialToExcalidraw = {
  Icons.add: 'ZoomInIcon',
  Icons.remove: 'ZoomOutIcon',
  Icons.undo: 'UndoIcon',
  Icons.redo: 'RedoIcon',
  Icons.help_outline: 'HelpIcon',
  Icons.menu: 'HamburgerMenuIcon',
  Icons.close: 'CloseIcon',
  Icons.check: 'checkIcon',
  Icons.search: 'searchIcon',
  Icons.delete: 'TrashIcon',
  Icons.delete_outline: 'TrashIcon',
  Icons.delete_sweep: 'TrashIcon',
  Icons.copy: 'DuplicateIcon',
  Icons.link: 'LinkIcon',
  Icons.edit: 'pencilIcon',
  Icons.lock_open: 'UnlockedIcon',
  Icons.lock: 'LockedIcon',
  Icons.save: 'save',
  Icons.save_as: 'saveAs',
  Icons.folder_open: 'LoadIcon',
  Icons.image: 'ExportImageIcon',
  Icons.add_photo_alternate: 'ImageIcon',
  Icons.library_books: 'LibraryIcon',
  Icons.file_download: 'downloadIcon',
  Icons.file_upload: 'ExportIcon',
  Icons.code: 'codeIcon',
  Icons.dark_mode: 'MoonIcon',
  Icons.light_mode: 'SunIcon',
  Icons.grid_on: 'gridIcon',
  Icons.grid_off: 'gridIcon',
  Icons.crop_free: 'frameToolIcon',
  Icons.self_improvement: 'presentationIcon',
  Icons.visibility: 'eyeIcon',
  Icons.straighten: 'resizeIcon',
  Icons.drive_file_rename_outline: 'pencilIcon',
  Icons.colorize: 'paintIcon',
  Icons.tune: 'adjustmentsIcon',
  Icons.more_horiz: 'DotsHorizontalIcon',
  Icons.keyboard_arrow_down: 'chevronDownIcon',
  Icons.keyboard_arrow_up: 'upIcon',
  Icons.arrow_upward: 'BringForwardIcon',
  Icons.arrow_downward: 'SendBackwardIcon',
  Icons.vertical_align_top: 'BringToFrontIcon',
  Icons.vertical_align_bottom: 'SendToBackIcon',
  Icons.vertical_align_center: 'CenterVerticallyIcon',
  Icons.align_horizontal_left: 'AlignLeftIcon',
  Icons.align_horizontal_right: 'AlignRightIcon',
  Icons.align_horizontal_center: 'CenterHorizontallyIcon',
  Icons.align_vertical_top: 'AlignTopIcon',
  Icons.align_vertical_bottom: 'AlignBottomIcon',
  Icons.align_vertical_center: 'CenterVerticallyIcon',
  Icons.horizontal_distribute: 'DistributeHorizontallyIcon',
  Icons.vertical_distribute: 'DistributeVerticallyIcon',
  Icons.format_align_left: 'TextAlignLeftIcon',
  Icons.format_align_center: 'TextAlignCenterIcon',
  Icons.format_align_right: 'TextAlignRightIcon',
  Icons.timeline: 'lineEditorIcon',
  Icons.hexagon_outlined: 'polygonIcon',
  Icons.near_me: 'SelectionIcon',
  Icons.rectangle: 'RectangleIcon',
  Icons.rectangle_outlined: 'RectangleIcon',
  Icons.circle: 'EllipseIcon',
  Icons.circle_outlined: 'EllipseIcon',
  Icons.show_chart: 'LineIcon',
  Icons.arrow_forward: 'ArrowIcon',
  Icons.draw: 'FreedrawIcon',
  Icons.text_fields: 'TextIcon',
  Icons.pan_tool_outlined: 'handIcon',
  Icons.flashlight_on: 'laserPointerToolIcon',
  Symbols.ink_eraser: 'EraserIcon',
  Symbols.markdown: 'codeIcon',
};

/// Sustituto de [Icon]: si el icono tiene equivalente en Excalidraw lo pinta con su SVG; si no, el de Material.
class XIcon extends StatelessWidget {
  const XIcon(this.icon, {super.key, this.size, this.color, this.semanticLabel});
  final IconData? icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final name = icon == null ? null : _materialToExcalidraw[icon];
    final s = size ?? IconTheme.of(context).size ?? 20;
    if (name == null) return Icon(icon, size: s, color: color, semanticLabel: semanticLabel);
    return ExIcon(name, size: s * .9, color: color);
  }
}

/// Barra deslizante de Excalidraw (Range): pista de 4 px, tirador de 16 px y etiquetas 0 y 100.
class ExRange extends StatelessWidget {
  const ExRange({super.key, required this.value, required this.onChanged});
  final double value;
  final ValueChanged<double> onChanged;

  static const _track = Color(0xFF534F7A);
  static const _thumb = Color(0xFF3D3D3D);

  Widget _compact(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        void set(double dx) => onChanged(((dx - 13) / (w - 26)).clamp(0.0, 1.0));
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => set(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => set(d.localPosition.dx),
          child: SizedBox(
            height: 44,
            child: Stack(alignment: Alignment.centerLeft, children: [
              Container(height: 44, decoration: BoxDecoration(color: const Color(0xFF232325), borderRadius: BorderRadius.circular(14))),
              Container(
                width: 26 + (w - 26) * value,
                height: 44,
                decoration: BoxDecoration(color: const Color(0xFF3A3A3F), borderRadius: BorderRadius.circular(14)),
              ),
              Positioned(
                left: 14,
                child: Text('${(value * 100).round()} %', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFFF2F2F4))),
              ),
              Positioned(
                left: (w - 26) * value + 9,
                child: Container(width: 4, height: 20, decoration: BoxDecoration(color: const Color(0xFFF2F2F4), borderRadius: BorderRadius.circular(2))),
              ),
            ]),
          ),
        );
      });

  @override
  Widget build(BuildContext context) {
    if (ExCompact.of(context)) return _compact(context);
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      void set(double dx) => onChanged(((dx - 8) / (w - 16)).clamp(0.0, 1.0));
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => set(d.localPosition.dx),
        onHorizontalDragUpdate: (d) => set(d.localPosition.dx),
        child: SizedBox(
          height: 36,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: 0,
              right: 0,
              top: 8,
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: LinearGradient(
                    colors: [_track, _track, ExColors.surfaceHigh, ExColors.surfaceHigh],
                    stops: [0, value, value, 1],
                  ),
                ),
              ),
            ),
            Positioned(
              left: (w - 16) * value,
              top: 2,
              child: Container(width: 16, height: 16, decoration: const BoxDecoration(color: _thumb, shape: BoxShape.circle)),
            ),
            Positioned(left: 4, top: 21, child: Text('0', style: TextStyle(fontSize: 12, color: ExColors.onSurface))),
            Positioned(
              right: 0,
              top: 21,
              child: Text('${(value * 100).round()}', style: TextStyle(fontSize: 12, color: ExColors.onSurface)),
            ),
          ]),
        ),
      );
    });
  }
}
