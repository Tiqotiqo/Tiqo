import 'package:flutter/widgets.dart';

import 'nav.dart';

class PageSpot extends StatefulWidget {
  const PageSpot({super.key, required this.dest, required this.child});
  final Dest dest;
  final Widget child;

  @override
  State<PageSpot> createState() => _PageSpotState();
}

class _PageSpotState extends State<PageSpot> {
  double? _read() => _main()?.position.pixels;

  @override
  void initState() {
    super.initState();
    Nav.instance.scrollNow = _read;
    final to = Nav.instance.cameBack(widget.dest)?.scroll;
    if (to != null && to > 0) _return(to, 4);
  }

  void _return(double to, int tries) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final p = _main()?.position;
        if (p != null) p.jumpTo(to.clamp(p.minScrollExtent, p.maxScrollExtent));
        if (tries > 0 && (p == null || (p.pixels - to).abs() > 1)) {
          _return(to, tries - 1);
          WidgetsBinding.instance.scheduleFrame();
        }
      });

  ScrollableState? _main() {
    if (!mounted) return null;
    ScrollableState? best;
    var area = 0.0;
    void visit(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final s = e.state as ScrollableState;
        final box = e.renderObject;
        if (s.widget.axis == Axis.vertical && box is RenderBox && box.hasSize && s.position.hasPixels && s.position.hasContentDimensions && s.position.maxScrollExtent > 0) {
          final a = box.size.width * box.size.height;
          if (a > area) (best, area) = (s, a);
        }
      }
      e.visitChildElements(visit);
    }

    (context as Element).visitChildElements(visit);
    return best;
  }

  @override
  void dispose() {
    if (Nav.instance.scrollNow == _read) Nav.instance.scrollNow = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

mixin KeepsPlace<W extends StatefulWidget> on State<W> {
  Dest get section;
  bool get keeps => true;
  Object? readPlace();
  void restorePlace(Object place);

  @override
  void initState() {
    super.initState();
    final nav = Nav.instance;
    if (!keeps || nav.dest != section) return;
    if (nav.cameBack(section)?.place case final Object p) restorePlace(p);
    nav.keepPlace(section, readPlace);
  }

  @override
  void dispose() {
    Nav.instance.dropPlace(section, readPlace);
    super.dispose();
  }
}

mixin OpensInside<W extends StatefulWidget> on State<W> {
  Dest get section;

  String? takeAsked();

  String? get insideTab => null;
  void restoreTab(String? tab) {}

  String? inside;
  bool _jumped = false;
  bool _here = true;
  Object? _read() => (inside, _jumped, insideTab);

  @override
  void initState() {
    super.initState();
    final nav = Nav.instance;
    _here = nav.dest == section;
    final asked = takeAsked();
    if (asked != null) {
      inside = asked;
      _jumped = _here && nav.canBack;
    } else if (nav.cameBack(section)?.place case (final String? id, final bool jumped, final String? tab)) {
      inside = id;
      _jumped = jumped;
      if (id != null) restoreTab(tab);
    }
    if (_here) nav.keepPlace(section, _read);
    nav.addListener(_onNav);
  }

  void _onNav() {
    _here = _here && Nav.instance.dest == section;
    if (!_here || !mounted) return;
    final asked = takeAsked();
    if (asked != null) openInside(asked);
  }

  void openInside(String? id) => setState(() {
        inside = id;
        _jumped = false;
      });

  void closeInside() {
    if (_jumped && _here && Nav.instance.canBack) return Nav.instance.back();
    openInside(null);
  }

  Dest? get leavesTo => _jumped && _here ? Nav.instance.backTo : null;

  @override
  void dispose() {
    Nav.instance
      ..removeListener(_onNav)
      ..dropPlace(section, _read);
    super.dispose();
  }
}
