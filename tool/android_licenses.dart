// Makes assets/licenses/google_bundled.json: the open source notices that
// Google's Android libraries (Play services, Firebase, Data Transport) carry
// inside their AARs as third_party_licenses.json/.txt, for the app's license
// page.  Google's oss-licenses Gradle plugin shows the same notices.
//
//   dart run tool/select_app.dart zulip       (first, once)
//   dart run tool/android_licenses.dart
//
// It asks Gradle for the release build's libraries (android/gradlew, which
// `flutter build` or `flutter run` makes), then reads each one's AAR from
// the Gradle cache.  Run it again after changing a plugin or the Firebase
// version.  The other Android libraries the app ships, which carry no
// notices of their own, are in lib/licenses/extra_licenses.dart.
//
// The output: [{"packages": [name, ...], "text": notice}, ...], one entry
// per distinct notice, by name.

import 'dart:convert';
import 'dart:io';

final _coordinate = RegExp(r'([\w.-]+):([\w.-]+):([\w.-]+)(?: -> ([\w.-]+))?');

Never fail(String message) {
  stderr.writeln('android_licenses: $message');
  exit(1);
}

/// A text's lines, without their spacing.
Set<String> _lines(String text) => {
      for (final line in text.split('\n'))
        if (line.trim().isNotEmpty) line.replaceAll(RegExp(r'\s+'), ' ').trim(),
    };

Future<List<int>?> _unzip(String archive, String member) async {
  final result = await Process.run('unzip', ['-p', archive, member], stdoutEncoding: null);
  return result.exitCode == 0 ? result.stdout as List<int> : null;
}

Future<void> main() async {
  if (!File('android/gradlew').existsSync()) {
    fail('no android/gradlew: build or run the app once, or copy it from another checkout');
  }
  final gradle = await Process.run(
    './gradlew',
    ['-q', ':app:dependencies', '--configuration', 'releaseRuntimeClasspath'],
    workingDirectory: 'android',
  );
  if (gradle.exitCode != 0) fail('gradle failed:\n${gradle.stderr}');

  final artifacts = <String>{};
  for (final m in _coordinate.allMatches(gradle.stdout as String)) {
    artifacts.add('${m[1]}:${m[2]}:${m[4] ?? m[3]}');
  }
  final cache = Directory('${Platform.environment['HOME']}/.gradle/caches/modules-2/files-2.1');

  // Each notice's texts by name; an AAR may carry an older or shorter text
  // of a notice another one has in full.
  final notices = <String, List<String>>{};
  for (final artifact in artifacts.toList()..sort()) {
    final [group, name, version] = artifact.split(':');
    final dir = Directory('${cache.path}/$group/$name/$version');
    if (!dir.existsSync()) continue;
    final aar = dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('/$name-$version.aar'))
        .firstOrNull;
    if (aar == null) continue;
    final index = await _unzip(aar.path, 'third_party_licenses.json');
    final texts = await _unzip(aar.path, 'third_party_licenses.txt');
    if (index == null || texts == null) continue;
    final entries = jsonDecode(utf8.decode(index)) as Map<String, dynamic>;
    entries.forEach((key, value) {
      final start = value['start'] as int;
      final text = utf8.decode(texts.sublist(start, start + (value['length'] as int))).trim();
      // A notice named after its license, not its library, is the AAR's own.
      final label = key == 'Apache-2.0' ? name : key;
      (notices[label] ??= []).add(text);
    });
    if (entries.isNotEmpty) stdout.writeln('$artifact: ${entries.length} notices');
  }

  // Keep each distinct text once, dropping one whose every line another
  // text of the same name has.
  final byText = <String, List<String>>{};
  for (final MapEntry(key: name, value: texts) in notices.entries) {
    final unique = <String>[];
    for (final text in texts..sort((a, b) => b.length - a.length)) {
      final lines = _lines(text);
      if (unique.any((u) => _lines(u).containsAll(lines))) continue;
      unique.add(text);
    }
    for (final text in unique) {
      (byText[text] ??= []).add(name);
    }
  }
  final out = [
    for (final MapEntry(key: text, value: names) in byText.entries)
      {'packages': names..sort(), 'text': text},
  ]..sort((a, b) => (a['packages'] as List).first.compareTo((b['packages'] as List).first));
  File('assets/licenses/google_bundled.json')
    ..createSync(recursive: true)
    ..writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(out)}\n');
  stdout.writeln('wrote assets/licenses/google_bundled.json: ${notices.length} libraries, ${out.length} notices');
}
