import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../app/lang.dart';
import 'net/net.dart';

class BookHit {
  const BookHit({required this.title, this.author = '', this.pages = 0, this.year = 0, this.cover = 0});
  final String title;
  final String author;
  final int pages;
  final int year;
  final int cover;
}

abstract final class BookLookup {
  static const home = 'https://openlibrary.org';
  static const _fields = 'key,title,author_name,author_alternative_name,first_publish_year,number_of_pages_median,cover_i,'
      'editions,editions.key,editions.title,editions.language,editions.number_of_pages,editions.cover_i';

  static Future<(int, String)> Function(String url) fetchText = getText;
  static Future<(int, Uint8List?)> Function(String url) fetchBytes = (url) => davRequest('GET', url);

  static DateTime _last = DateTime(2000);
  static final _covers = <String, Uint8List>{};

  static String? isbn(String q) {
    final s = q.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    return RegExp(r'^(\d{13}|\d{9}[\dX])$').hasMatch(s) ? s : null;
  }

  static const languages = [
    ('', ''),
    ('es', 'Español'),
    ('en', 'English'),
    ('ca', 'Català'),
    ('gl', 'Galego'),
    ('eu', 'Euskara'),
    ('fr', 'Français'),
    ('de', 'Deutsch'),
    ('it', 'Italiano'),
    ('pt', 'Português'),
    ('nl', 'Nederlands'),
    ('pl', 'Polski'),
    ('sv', 'Svenska'),
    ('tr', 'Türkçe'),
    ('ru', 'Русский'),
    ('uk', 'Українська'),
    ('ar', 'العربية'),
    ('hi', 'हिन्दी'),
    ('ja', '日本語'),
    ('ko', '한국어'),
    ('zh', '中文'),
  ];

  /// Empty: the edition follows the language the search is written in.
  static String language = '';

  static Uri searchUrl(String q, [String lang = '']) {
    final code = isbn(q);
    return Uri.parse('$home/search.json').replace(queryParameters: {
      'q': code == null ? q.trim() : 'isbn:$code',
      if (lang.isNotEmpty) 'lang': lang,
      'limit': '8',
      'fields': _fields,
    });
  }

  /// Open Library allows one request per second to clients without an account.
  static Duration wait() {
    final left = const Duration(milliseconds: 1050) - DateTime.now().difference(_last);
    return left.isNegative ? Duration.zero : left;
  }

  static Future<(List<BookHit>, String?)> search(String q) async {
    _last = DateTime.now();
    final (code, body) = await fetchText('${searchUrl(q, language)}').timeout(const Duration(seconds: 25), onTimeout: () => (0, tr('The server is taking too long to respond.', 'El servidor tarda demasiado en responder.')));
    if (code == 0) return (const <BookHit>[], body);
    if (code == 429 || code == 403) return (const <BookHit>[], tr('Too many searches in a row. Try again in a minute.', 'Demasiadas búsquedas seguidas. Prueba en un minuto.'));
    if (code != 200) return (const <BookHit>[], tr('The book catalog isn\'t answering right now.', 'El catálogo de libros no responde ahora mismo.'));
    try {
      return (parse(body, q: language.isEmpty && isbn(q) == null ? q : ''), null);
    } catch (_) {
      return (const <BookHit>[], tr('The book catalog isn\'t answering right now.', 'El catálogo de libros no responde ahora mismo.'));
    }
  }

  static Future<Uint8List?> cover(int id, {bool large = false}) async {
    if (id <= 0) return null;
    final key = '$id-${large ? 'L' : 'M'}';
    final hit = _covers[key];
    if (hit != null) return hit;
    try {
      final (code, bytes) = await fetchBytes('https://covers.openlibrary.org/b/id/$key.jpg?default=false').timeout(const Duration(seconds: 25));
      if (code != 200 || bytes == null || bytes.length < 400) return null;
      if (_covers.length > 60) _covers.remove(_covers.keys.first);
      return _covers[key] = bytes;
    } catch (_) {
      return null;
    }
  }

  static final _latin = RegExp(r'[A-Za-zÀ-ÿ]');

  static String _clean(String s) {
    final t = s.replaceAll(RegExp(r'\s+'), ' ').replaceAll(' : ', ': ').trim();
    if (t.length < 5 || t != t.toUpperCase() || t == t.toLowerCase()) return t;
    return t[0] + t.substring(1).toLowerCase();
  }

  static int _int(Object? v) => v is num ? v.toInt() : 0;

  static int _match(String title, Set<String> words) => _words(title).intersection(words).length;

  static Set<String> _words(String s) => s.toLowerCase().split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((w) => w.isNotEmpty).toSet();

  static List<BookHit> parse(String body, {String q = ''}) {
    final typed = _words(q);
    final docs = (jsonDecode(body) as Map)['docs'] as List? ?? const [];
    final out = <BookHit>[];
    final seen = <String>{};
    for (final d in docs.whereType<Map>()) {
      final eds = ((d['editions'] as Map?)?['docs'] as List? ?? const []).whereType<Map>();
      final ed = eds.isEmpty ? const {} : eds.first;
      final stray = ed['title'] != null && d['title'] != null && _match('${ed['title']}', typed) < _match('${d['title']}', typed);
      final title = _clean('${stray ? d['title'] : ed['title'] ?? d['title'] ?? ''}');
      if (title.isEmpty) continue;
      var author = '${(d['author_name'] as List?)?.firstOrNull ?? ''}'.trim();
      if (author.isNotEmpty && _latin.hasMatch(title) && !_latin.hasMatch(author)) {
        final alt = (d['author_alternative_name'] as List? ?? const []).map((a) => '$a').where((a) => _latin.hasMatch(a) && !a.contains(';'));
        author = alt.firstOrNull ?? author;
      }
      if (!seen.add('$title|$author'.toLowerCase())) continue;
      final pages = stray ? 0 : _int(ed['number_of_pages']);
      final cover = stray ? 0 : _int(ed['cover_i']);
      out.add(BookHit(
        title: title,
        author: author,
        pages: pages > 0 ? pages : _int(d['number_of_pages_median']),
        year: _int(d['first_publish_year']),
        cover: cover > 0 ? cover : _int(d['cover_i']),
      ));
    }
    return out;
  }
}
