import '../app/lang.dart';
import '../data/vault.dart';

enum TermMode { tri, sem, none }

typedef Term = ({int year, int n});

TermMode termModeOf(String s) => TermMode.values.where((m) => m.name == s).firstOrNull ?? TermMode.tri;

/// El curso empieza en septiembre; el trimestre sale de la fecha salvo que se haya elegido a mano.
Term termOf(Exam e, TermMode mode) => termAt(e.date, mode, pick: e.term);

Term termAt(DateTime d, TermMode mode, {int? pick}) {
  final year = d.month >= 9 ? d.year : d.year - 1;
  final auto = switch (mode) {
    TermMode.tri => d.month >= 9 ? 1 : (d.month <= 3 ? 2 : 3),
    TermMode.sem => d.month >= 9 || d.month == 1 ? 1 : 2,
    TermMode.none => 0,
  };
  final top = mode == TermMode.tri ? 3 : 2;
  return (year: year, n: mode == TermMode.none ? 0 : (pick != null && pick >= 1 && pick <= top ? pick : auto));
}

String termName(int n, TermMode mode) => mode == TermMode.sem ? tr('Semester $n', '${n == 1 ? '1.er' : '$n.º'} cuatrimestre') : tr('Term $n', '${n == 2 ? '2.º' : '$n.er'} trimestre');

double? averageOf(Iterable<Exam> exams) {
  final g = [for (final e in exams) if (e.grade != null) e];
  if (g.isEmpty) return null;
  if (g.every((e) => (e.weight ?? 0) > 0)) {
    final w = g.fold<double>(0, (a, e) => a + e.weight!);
    return g.fold<double>(0, (a, e) => a + e.grade! * e.weight!) / w;
  }
  return g.fold<double>(0, (a, e) => a + e.grade!) / g.length;
}

/// La media después de cada nota, en orden de fecha.
List<(Exam, double)> runningAverage(Iterable<Exam> exams) {
  final g = [for (final e in exams) if (e.grade != null) e]..sort((a, b) => a.date.compareTo(b.date));
  return [for (var i = 0; i < g.length; i++) (g[i], averageOf(g.take(i + 1))!)];
}

/// Con pesos en todas se usan; sin ninguno, todas cuentan igual; a medias no se puede saber.
double? Function(Exam)? _weights(List<Exam> exams) {
  if (exams.every((e) => (e.weight ?? 0) > 0)) return (e) => e.weight;
  if (exams.every((e) => e.weight == null)) return (_) => 1;
  return null;
}

/// La nota que hace falta en [next] para acabar con [target], si el resto de lo pendiente sale como la media de ahora.
double? needInNext(List<Exam> exams, Exam next, double target) {
  final w = _weights(exams);
  if (w == null) return null;
  var total = 0.0, got = 0.0, other = 0.0;
  for (final e in exams) {
    total += w(e)!;
    if (e.grade != null) {
      got += e.grade! * w(e)!;
    } else if (e.id != next.id) {
      other += w(e)!;
    }
  }
  final avg = averageOf(exams);
  if (avg == null) return target;
  return (target * total - got - avg * other) / w(next)!;
}

/// La media que hace falta en todo lo que queda.
double? needInRest(List<Exam> exams, double target) {
  final w = _weights(exams);
  if (w == null) return null;
  var total = 0.0, got = 0.0, left = 0.0;
  for (final e in exams) {
    total += w(e)!;
    e.grade == null ? left += w(e)! : got += e.grade! * w(e)!;
  }
  return left == 0 ? null : (target * total - got) / left;
}

Exam? nextUngraded(List<Exam> exams) => ([for (final e in exams) if (e.grade == null) e]..sort((a, b) => a.date.compareTo(b.date))).firstOrNull;
