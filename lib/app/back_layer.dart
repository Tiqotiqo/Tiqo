import 'package:flutter/widgets.dart';

import 'nav.dart';

class BackLayer extends StatefulWidget {
  const BackLayer({super.key, required this.onBack, this.hideDock = true, required this.child});
  final VoidCallback onBack;
  final bool hideDock;
  final Widget child;

  @override
  State<BackLayer> createState() => _BackLayerState();
}

class _BackLayerState extends State<BackLayer> {
  late final BackEntry _e = BackEntry(() => widget.onBack(), widget.hideDock);

  @override
  void initState() {
    super.initState();
    Nav.instance.addLayer(_e);
  }

  @override
  void dispose() {
    Nav.instance.removeLayer(_e);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class FabClaim extends StatefulWidget {
  const FabClaim({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  State<FabClaim> createState() => _FabClaimState();
}

class _FabClaimState extends State<FabClaim> {
  late final FabEntry _e = FabEntry(widget.onTap);

  @override
  void initState() {
    super.initState();
    Nav.instance.addFab(_e);
  }

  @override
  void didUpdateWidget(FabClaim old) {
    super.didUpdateWidget(old);
    _e.onTap = widget.onTap;
  }

  @override
  void dispose() {
    Nav.instance.removeFab(_e);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
