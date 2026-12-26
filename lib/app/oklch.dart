import 'dart:math';
import 'dart:ui';

double _lin(double v) => v <= .04045 ? v / 12.92 : pow((v + .055) / 1.055, 2.4).toDouble();
double _gam(double v) => v <= .0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - .055;
double _root(double v) => pow(max(v, 0), 1 / 3).toDouble();

typedef Lch = ({double l, double c, double h});

Lch toLch(Color k) {
  final r = _lin(k.r), g = _lin(k.g), b = _lin(k.b);
  final l = _root(.4122214708 * r + .5363325363 * g + .0514459929 * b);
  final m = _root(.2119034982 * r + .6806995451 * g + .1073969566 * b);
  final s = _root(.0883024619 * r + .2817188376 * g + .6299787005 * b);
  final x = 1.9779984951 * l - 2.4285922050 * m + .4505937099 * s, y = .0259040371 * l + .7827717662 * m - .8086757660 * s;
  return (l: .2104542553 * l + .7936177850 * m - .0040720468 * s, c: sqrt(x * x + y * y), h: (atan2(y, x) * 180 / pi + 360) % 360);
}

Color lch(double l, double c, double h) {
  List<double> rgb(double c) {
    final x = c * cos(h * pi / 180), y = c * sin(h * pi / 180);
    final a = pow(l + .3963377774 * x + .2158037573 * y, 3), b = pow(l - .1055613458 * x - .0638541728 * y, 3), d = pow(l - .0894841775 * x - 1.2914855480 * y, 3);
    return [4.0767416621 * a - 3.3077115913 * b + .2309699292 * d, -1.2684380046 * a + 2.6097574011 * b - .3413193965 * d, -.0041960863 * a - .7034186147 * b + 1.7076147010 * d];
  }

  bool fits(List<double> v) => v.every((x) => x >= -.0005 && x <= 1.0005);
  var v = rgb(c);
  if (!fits(v)) {
    var lo = 0.0, hi = c;
    for (var i = 0; i < 12; i++) {
      final m = (lo + hi) / 2;
      fits(rgb(m)) ? lo = m : hi = m;
    }
    v = rgb(lo);
  }
  int at(double x) => (_gam(x.clamp(0.0, 1.0)) * 255).round().clamp(0, 255);
  return Color.fromARGB(255, at(v[0]), at(v[1]), at(v[2]));
}

Color? accentOf(List<int> px) {
  const bins = 48;
  final raw = <Lch>[for (var i = 0; i + 3 < px.length; i += 4) if (px[i + 3] > 127) toLch(Color.fromARGB(255, px[i], px[i + 1], px[i + 2]))];
  if (raw.isEmpty) return null;
  var x = 0.0, y = 0.0;
  for (final k in raw) {
    x += k.c * cos(k.h * pi / 180) / raw.length;
    y += k.c * sin(k.h * pi / 180) / raw.length;
  }
  final haze = sqrt(x * x + y * y), cut = haze == 0 ? 0.0 : min(.75, .03 / haze);
  final all = <Lch>[
    for (final k in raw)
      if ((k.c * cos(k.h * pi / 180) - x * cut, k.c * sin(k.h * pi / 180) - y * cut) case (final a, final b)) (l: k.l, c: sqrt(a * a + b * b), h: (atan2(b, a) * 180 / pi + 360) % 360),
  ];
  final weight = List.filled(bins, 0.0), many = List.filled(bins, 0);
  double worth(Lch k) => k.c < .025 || k.l < .16 || k.l > .985 ? 0 : pow(k.c, 1.7) * (k.l < .35 ? k.l / .35 : 1);
  int bin(Lch k) => (k.h / 360 * bins).floor() % bins;
  for (final k in all) {
    final w = worth(k);
    if (w == 0) continue;
    weight[bin(k)] += w;
    many[bin(k)]++;
  }
  double near(List<num> v, int i) => v[i] + .8 * (v[(i + 1) % bins] + v[(i - 1 + bins) % bins]) + .4 * (v[(i + 2) % bins] + v[(i - 2 + bins) % bins]);
  int? best;
  for (var i = 0; i < bins; i++) {
    if (near(many, i) < all.length * .006) continue;
    if (best == null || near(weight, i) > near(weight, best)) best = i;
  }
  if (best == null) return null;
  final mid = (best + .5) * 360 / bins;
  double off(double h) => (h - mid + 540) % 360 - 180;
  final own = [for (final k in all) if (worth(k) > 0 && off(k.h).abs() <= 20) k]..sort((a, b) => b.c.compareTo(a.c));
  if (own.isEmpty) return null;
  final top = own.take(max(8, own.length ~/ 4));
  var l = 0.0, c = 0.0, h = 0.0, n = 0;
  for (final k in top) {
    l += k.l;
    c += k.c;
    h += off(k.h);
    n++;
  }
  final hue = (mid + h / n + 360) % 360;
  final least = hue > 75 && hue < 120 ? .78 : .7;
  return lch((l / n).clamp(least, .82), (c / n * 1.25).clamp(.105, .17), hue);
}
