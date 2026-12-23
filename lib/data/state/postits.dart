part of '../app_state.dart';

extension PostItOps on AppState {
  List<PostIt> get loosePostIts => [for (final p in postIts.values) if (placeName(p.on) == null) p]..sort((a, b) => b.moved.compareTo(a.moved));

  List<PostIt> postItsOn(String place) => postIts.isEmpty ? const [] : ([for (final p in postIts.values) if (p.on == place) p]..sort((a, b) => a.moved.compareTo(b.moved)));

  String? placeName(String? place) {
    if (place == null || place.length < 3) return null;
    final id = place.substring(2);
    final v = Vault.instance;
    String or(String t) => t.trim().isEmpty ? tr('Untitled', 'Sin título') : t;
    switch (place[0]) {
      case 't':
        final t = tasks[id];
        return t == null || t.deletedAt != null ? null : or(t.title);
      case 's':
        final s = v.subjects[id];
        return s == null ? null : or(s.name);
      case 'n':
        final n = v.notes[id];
        return n == null ? null : or(n.title);
      case 'e':
        for (final s in v.subjects.values) {
          for (final e in s.exams) {
            if (e.id == id) return or(e.title);
          }
        }
    }
    return null;
  }

  void _savePostIt(PostIt p) {
    postIts[p.id] = p;
    _store('postits', p.id, p.toJson());
  }

  PostIt addPostIt(String text, {int tone = 0, String? on}) {
    final p = PostIt(id: newId(), text: text, tone: tone, on: on, at: DateTime.now());
    _action(tr('New sticky note', 'Post-it nuevo'), () => _savePostIt(p));
    return p;
  }

  void editPostIt(PostIt p, {String? text, int? tone}) {
    final was = postIts[p.id];
    if (was == null) return;
    _action(tr('Edit sticky note', 'Editar post-it'), () => _savePostIt(was..text = text ?? was.text..tone = tone ?? was.tone));
  }

  void stickPostIt(PostIt p, String? place) {
    final was = postIts[p.id];
    if (was == null || was.on == place) return;
    _action(place == null ? tr('Unstick', 'Despegar post-it') : tr('Stick', 'Pegar post-it'), () => _savePostIt(was..on = place..moved = DateTime.now()));
  }

  void deletePostIt(PostIt p) => _action(tr('Delete sticky note', 'Borrar post-it'), () {
        postIts.remove(p.id);
        _drop('postits', p.id);
      });
}
