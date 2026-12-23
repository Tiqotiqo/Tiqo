class KnowFile {
  KnowFile({required this.id, required this.name, this.mime = '', this.size = 0, this.chars = 0, this.noteId = '', this.info = '', this.pinned = false});
  final String id;
  final String name;
  final String mime;
  final int size;
  final int chars;
  final String noteId;

  final String info;
  bool pinned;

  bool get isImage => mime.startsWith('image/');
  bool get isNote => noteId.isNotEmpty;

  Map<String, dynamic> toJson() => {'id': id, 'n': name, if (mime.isNotEmpty) 'm': mime, 's': size, 'c': chars, if (isNote) 'note': noteId, if (info.isNotEmpty) 'o': info, if (pinned) 'p': true};
  factory KnowFile.fromJson(Map m) => KnowFile(
        id: m['id'] as String,
        name: '${m['n'] ?? ''}',
        mime: '${m['m'] ?? ''}',
        size: (m['s'] as num?)?.toInt() ?? 0,
        chars: (m['c'] as num?)?.toInt() ?? 0,
        noteId: '${m['note'] ?? ''}',
        info: '${m['o'] ?? ''}',
        pinned: m['p'] == true,
      );
}

class Project {
  Project({
    required this.id,
    required this.name,
    this.about = '',
    this.color = 0xFF4F90EC,
    this.icon = 'sol:folder2',
    this.category = '',
    this.subjectId = '',
    this.rules = '',
    this.memory = '',
    this.remembers = true,
    this.pinned = false,
    this.archived = false,
    List<KnowFile>? files,
    DateTime? created,
    DateTime? updated,
  })  : files = files ?? [],
        created = created ?? DateTime.now(),
        updated = updated ?? DateTime.now();

  final String id;
  String name;
  String about;
  int color;
  String icon;
  String category;

  String subjectId;

  String rules;

  String memory;
  bool remembers;
  bool pinned;
  bool archived;
  final List<KnowFile> files;
  final DateTime created;
  DateTime updated;

  List<String> get memories => [
        for (final l in memory.split('\n'))
          if (l.replaceFirst(RegExp(r'^\s*[-*•]\s*'), '').trim() case final String t when t.isNotEmpty) t,
      ];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (about.isNotEmpty) 'about': about,
        'color': color,
        'icon': icon,
        if (category.isNotEmpty) 'cat': category,
        if (subjectId.isNotEmpty) 'subject': subjectId,
        if (rules.isNotEmpty) 'rules': rules,
        if (memory.isNotEmpty) 'memory': memory,
        if (!remembers) 'remembers': false,
        if (pinned) 'pinned': true,
        if (archived) 'archived': true,
        if (files.isNotEmpty) 'files': [for (final f in files) f.toJson()],
        'created': created.toIso8601String(),
        'updated': updated.toIso8601String(),
      };

  factory Project.fromJson(Map m) => Project(
        id: m['id'] as String,
        name: '${m['name'] ?? ''}',
        about: '${m['about'] ?? ''}',
        color: (m['color'] as num?)?.toInt() ?? 0xFF4F90EC,
        icon: '${m['icon'] ?? 'sol:folder2'}',
        category: '${m['cat'] ?? ''}',
        subjectId: '${m['subject'] ?? ''}',
        rules: '${m['rules'] ?? ''}',
        memory: '${m['memory'] ?? ''}',
        remembers: m['remembers'] != false,
        pinned: m['pinned'] == true,
        archived: m['archived'] == true,
        files: [for (final f in (m['files'] as List? ?? const [])) if (f is Map && f['id'] is String) KnowFile.fromJson(f)],
        created: DateTime.tryParse('${m['created'] ?? ''}'),
        updated: DateTime.tryParse('${m['updated'] ?? ''}'),
      );
}
