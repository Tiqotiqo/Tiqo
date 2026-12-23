import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/canvas_import.dart';
import 'package:tiqo/ui/board/board_view.dart' show canvasFiles;

List<int> _b(Object o) => utf8.encode(jsonEncode(o));
Map<String, dynamic> _n(String id, Map<String, dynamic> more) => {'id': id, 'x': 0, 'y': 0, 'width': 200, 'height': 100, ...more};

void main() {
  test('a normal Obsidian canvas comes in whole', () {
    final c = parseCanvas(_b({
      'nodes': [
        _n('a', {'type': 'text', 'text': '# Hi', 'color': '4'}),
        _n('b', {'type': 'file', 'file': 'Uni/Cell.md'}),
        _n('c', {'type': 'link', 'url': 'https://example.org/x'}),
        _n('d', {'type': 'group', 'label': 'G', 'color': '#aabbcc'}),
      ],
      'edges': [
        {'id': 'e', 'fromNode': 'a', 'fromSide': 'right', 'toNode': 'b', 'toSide': 'left', 'label': 'leads to'},
      ],
    }))!;
    expect([for (final n in c['nodes']) n['type']], ['text', 'file', 'link', 'group']);
    expect(c['nodes'][0]['color'], '4');
    expect(c['nodes'][1]['file'], 'Uni/Cell.md');
    expect(c['edges'].single, {'id': 'e', 'fromNode': 'a', 'toNode': 'b', 'fromSide': 'right', 'toSide': 'left', 'label': 'leads to'});
  });

  test('what is not a canvas is refused', () {
    expect(parseCanvas(utf8.encode('hello')), isNull);
    expect(parseCanvas([0xff, 0xfe, 0]), isNull);
    expect(parseCanvas(_b([])), isNull);
    expect(parseCanvas(_b({'a': 1})), isNull);
    expect(parseCanvas(List.filled(canvasMaxBytes + 1, 32)), isNull);
  });

  test('broken pieces are dropped without taking the rest', () {
    final c = parseCanvas(_b({
      'nodes': [
        _n('a', {'type': 'text', 'text': 'ok', 'color': 'javascript', 'x': 1e300, 'width': -5}),
        _n('a', {'type': 'text', 'text': 'twice'}),
        _n('z', {'type': 'weird'}),
        {'id': 'q', 'type': 'text', 'x': 'no', 'y': 0},
        7,
        null,
      ],
      'edges': [
        {'id': '1', 'fromNode': 'a', 'toNode': 'gone'},
        {'id': '2', 'fromNode': 'a', 'toNode': 'a'},
        'x',
      ],
    }))!;
    final n = (c['nodes'] as List).single as Map;
    expect(n['text'], 'ok');
    expect(n.containsKey('color'), isFalse);
    expect(n['x'], 200000);
    expect(n['width'], 60);
    expect(c['edges'], isEmpty);
  });

  test('nothing outside is opened or called', () {
    final asked = <String>[];
    final c = parseCanvas(
        _b({
          'nodes': [
            _n('1', {'type': 'file', 'file': '/etc/passwd.png'}),
            _n('2', {'type': 'file', 'file': '../../secret.pdf'}),
            _n('3', {'type': 'file', 'file': '.ssh/key.txt'}),
            _n('4', {'type': 'file', 'file': 'run.sh'}),
            _n('5', {'type': 'link', 'url': 'file:///etc/passwd'}),
            _n('6', {'type': 'text', 'text': '![x](https://track.example/p.png) and ![[Note]]'}),
            _n('7', {'type': 'file', 'file': 'img/a.png'}),
          ],
        }),
        resolve: (f) {
          asked.add(f);
          return '/vault/$f';
        })!;
    expect(asked, ['img/a.png']);
    final nodes = c['nodes'] as List;
    expect([for (final n in nodes.take(6)) n['type']], everyElement('text'));
    expect(nodes[5]['text'], '[x](https://track.example/p.png) and ![[Note]]');
    expect(nodes[6]['file'], '/vault/img/a.png');
  });

  test('files are only looked up beside the canvas or in its vault, even through links', () {
    final d = Directory.systemTemp.createTempSync('canvas');
    addTearDown(() => d.deleteSync(recursive: true));
    final vault = Directory('${d.path}/vault/.obsidian')..createSync(recursive: true);
    final sub = Directory('${vault.parent.path}/boards')..createSync();
    File('${vault.parent.path}/a.png').writeAsStringSync('x');
    File('${d.path}/out.png').writeAsStringSync('x');
    Link('${vault.parent.path}/sly.png').createSync('${d.path}/out.png');
    final find = canvasFiles('${sub.path}/b.canvas');
    expect(find('a.png'), endsWith('/vault/a.png'));
    expect(find('out.png'), isNull);
    expect(find('sly.png'), isNull);
    expect(canvasFiles(null)('a.png'), isNull);
  });
}
