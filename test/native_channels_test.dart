import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

String _read(String path) => File(path).readAsStringSync();

Set<String> _all(String text, String pattern) => {for (final m in RegExp(pattern).allMatches(text)) m[1]!};

Set<String> _asks(String path) => _all(_read(path), r"(?:invoke(?:Map)?Method(?:<[^(]*>)?|_call|_send)\(\s*'(\w+)'");

Set<String> _cpp(String path) => _all(_read(path), r'method == "(\w+)"');
Set<String> _gtk(String path) => _all(_read(path), r'strcmp\(method, "(\w+)"\)');
Set<String> _kotlin(String path) => _all(_read(path), r'"(\w+)" ->');
Set<String> _swift(String path) => _all(_read(path), r'case "(\w+)":');

Map<String, String> _plist(String path) {
  final dict = XmlDocument.parse(_read(path)).rootElement.childElements.single;
  final kids = dict.childElements.toList();
  return {for (var i = 0; i + 1 < kids.length; i += 2) kids[i].innerText: kids[i + 1].name.local == 'string' ? kids[i + 1].innerText : ''};
}

void main() {
  const kt = 'android/app/src/main/kotlin/app/inlitx/tiqo';

  test('cada canal tiene al otro lado lo que Dart le pide', () {
    final window = {..._asks('lib/app/native/drag_zone.dart'), 'autostart'};
    expect(window, containsAll(['drag', 'look', 'labels', 'notify', 'unnotify', 'zones']));
    expect(_cpp('windows/runner/flutter_window.cpp'), containsAll({...window}..removeAll(['still', 'corners'])), reason: 'still y corners no se mandan en Windows');
    expect(_gtk('linux/runner/my_application.cc'), containsAll({...window, 'flash'}));

    final island = _asks('lib/app/desk/host.dart');
    expect(island, containsAll(['open', 'close', 'shape', 'keyboard', 'app']));
    expect(_cpp('windows/runner/flutter_window.cpp'), containsAll(island));
    expect(_gtk('linux/runner/my_application.cc'), containsAll(island));
    expect(_swift('macos/Runner/IslandPanel.swift'), containsAll(island));

    final voice = _asks('lib/ui/voice/speech.dart');
    expect(voice, containsAll(['can', 'speak', 'hush', 'listen', 'finish', 'drop']));
    expect(_kotlin('$kt/TiqoVoice.kt'), containsAll(voice));
    for (final os in ['ios', 'macos']) {
      expect(_swift('$os/Runner/TiqoVoice.swift'), containsAll(voice), reason: os);
    }

    final live = _asks('lib/logic/live_cards.dart');
    expect(live, {'take', 'focus', 'classes'});
    expect(_kotlin('$kt/TiqoLive.kt'), containsAll(live));
    expect(_swift('ios/Runner/TiqoLive.swift'), containsAll(live));

    expect(_asks('lib/app/look.dart'), {'set'});
    expect(_read('$kt/MainActivity.kt'), contains('call.method == "set"'));
  });

  test('la voz es la misma en iPhone y en Mac', () {
    expect(_read('ios/Runner/TiqoVoice.swift'), _read('macos/Runner/TiqoVoice.swift'));
  });

  test('cada permiso de Apple se explica en inglés y en castellano', () {
    for (final os in ['ios', 'macos']) {
      final info = _plist('$os/Runner/Info.plist');
      expect(info['CFBundleDisplayName'], 'Tiqotiqo');
      final keys = info.keys.where((k) => k.endsWith('UsageDescription')).toSet();
      expect(keys, contains('NSMicrophoneUsageDescription'));
      for (final lang in ['en', 'es']) {
        final text = _read('$os/Runner/$lang.lproj/InfoPlist.strings');
        expect(_all(text, r'(?:^|\n)(\w+) = "[^"]+";'), keys, reason: '$os $lang');
      }
    }
  });

  test('los proyectos de Xcode compilan todos sus archivos', () {
    for (final os in ['ios', 'macos']) {
      final p = _read('$os/Runner.xcodeproj/project.pbxproj');
      final defined = _all(p, r'\n\t\t([0-9A-F]{24})(?: /\*[^\n]*?\*/)? = \{');
      expect(_all(p, r'\b([0-9A-F]{24})\b').difference(defined), isEmpty, reason: os);
      for (final f in Directory('$os/Runner').listSync().whereType<File>().where((f) => f.path.endsWith('.swift'))) {
        expect(p, contains('${f.uri.pathSegments.last} in Sources */,'), reason: f.path);
      }
      expect(p, contains('CODE_SIGN_ENTITLEMENTS = Runner/'));
    }
    final ios = _read('ios/Runner.xcodeproj/project.pbxproj');
    expect(ios, contains('TiqoLiveActivity.swift in Sources */,'));
    expect(ios, contains('PrivacyInfo.xcprivacy in Resources */,'));
  });

  test('el mismo identificador en todas partes', () {
    const id = 'app.inlitx.tiqo';
    expect(_read('android/app/build.gradle.kts'), contains('applicationId = "$id"'));
    expect(_read('linux/CMakeLists.txt'), contains('set(APPLICATION_ID "$id")'));
    expect(_read('ios/Runner.xcodeproj/project.pbxproj'), contains('PRODUCT_BUNDLE_IDENTIFIER = $id;'));
    expect(_read('macos/Runner/Configs/AppInfo.xcconfig'), contains('PRODUCT_BUNDLE_IDENTIFIER = $id'));
    for (final f in ['ios/Runner/Runner.entitlements', 'ios/TiqoWidgets/TiqoWidgets.entitlements', 'lib/mobile/m_widgets.dart']) {
      expect(_read(f), contains('group.$id'), reason: f);
    }
  });
}
