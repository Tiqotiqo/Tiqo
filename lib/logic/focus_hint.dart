import '../data/app_state.dart';
import '../data/models.dart';
import '../data/vault.dart';
import 'study_now.dart';

class FocusHint {
  const FocusHint({required this.title, required this.why, this.task, this.subject, this.topic});
  final String title, why;
  final Task? task;
  final Subject? subject;
  final Topic? topic;
}

FocusHint? focusHint(AppState s, Vault v, DateTime now) {
  final picks = [for (final p in studyPicks(v.subjects.values, const [], now)) if (p.subject != null) p];
  FocusHint study(StudyPick p) => FocusHint(title: p.topic?.name ?? p.subject!.name, why: p.why, subject: p.subject, topic: p.topic);
  if (picks.isNotEmpty && picks.first.score >= 90) return study(picks.first);
  final due = [for (final t in s.tasks.values) if (t.isOpen && !t.isNote && !t.template && t.deletedAt == null && t.due != null && calDays(now, t.due!) <= 0) t]
    ..sort((a, b) => a.priority != b.priority ? b.priority.index - a.priority.index : a.due!.compareTo(b.due!));
  if (due.isNotEmpty) return FocusHint(title: due.first.title, why: inDaysText(calDays(now, due.first.due!)), task: due.first);
  return picks.isEmpty ? null : study(picks.first);
}
