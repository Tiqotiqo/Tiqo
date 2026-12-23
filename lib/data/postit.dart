class PostIt {
  PostIt({required this.id, this.text = '', this.tone = 0, this.on, required this.at, DateTime? moved}) : moved = moved ?? at;
  final String id;
  String text;

  int tone;

  String? on;
  final DateTime at;
  DateTime moved;

  static const tones = 5;

  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'tone': tone, if (on != null) 'on': on, 'at': at.toIso8601String(), 'moved': moved.toIso8601String()};

  factory PostIt.fromJson(Map m) {
    final at = DateTime.tryParse('${m['at']}') ?? DateTime(2026);
    final tone = m['tone'], on = m['on'];
    return PostIt(
      id: m['id'] as String,
      text: '${m['text'] ?? ''}',
      tone: tone is num ? tone.toInt().clamp(0, tones - 1) : 0,
      on: on is String && on.length > 2 ? on : null,
      at: at,
      moved: DateTime.tryParse('${m['moved']}') ?? at,
    );
  }
}
