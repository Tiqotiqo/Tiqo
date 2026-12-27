import 'package:flutter/widgets.dart';

final floatRoom = ValueNotifier<double>(0);

class TopRoom extends InheritedWidget {
  const TopRoom({super.key, required this.height, required super.child});
  final double height;

  static double of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TopRoom>()?.height ?? 0;

  @override
  bool updateShouldNotify(TopRoom old) => old.height != height;
}
