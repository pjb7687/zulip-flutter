// Makes assets/emoji.json, the emoji picker's data, from a Zulip server's
// emoji catalog, so the picker offers the emoji (and names) Zulip knows.
//
//   dart run tool/emoji_data.dart https://chat.example.com
//
// The output: {"categories": [[name, [[code, name, alias...], ...]], ...]}
// in the order Zulip's own picker shows them, with each emoji's main name
// first.  Codes are like 1f44d or 1f468-200d-1f4bb.

import 'dart:convert';
import 'dart:io';

const order = [
  'Smileys & Emotion',
  'People & Body',
  'Animals & Nature',
  'Food & Drink',
  'Activities',
  'Travel & Places',
  'Objects',
  'Symbols',
  'Flags',
];

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('usage: dart run tool/emoji_data.dart <server URL>');
    exit(1);
  }
  final url = Uri.parse(args.single).resolve('/static/generated/emoji/emoji_codes.json');
  final client = HttpClient();
  final response = await (await client.getUrl(url)).close();
  if (response.statusCode != 200) {
    stderr.writeln('$url: HTTP ${response.statusCode}');
    exit(1);
  }
  final json = jsonDecode(await response.transform(utf8.decoder).join()) as Map<String, dynamic>;
  client.close();

  final catalog = json['emoji_catalog'] as Map<String, dynamic>;
  final codeToName = json['codepoint_to_name'] as Map<String, dynamic>;
  final aliases = <String, List<String>>{};
  (json['name_to_codepoint'] as Map<String, dynamic>).forEach((name, code) {
    if (codeToName[code] != name) (aliases[code as String] ??= []).add(name);
  });
  if (!order.every(catalog.containsKey) || catalog.length != order.length) {
    stderr.writeln('unexpected categories: ${catalog.keys.join(', ')}');
    exit(1);
  }
  final categories = [
    for (final category in order)
      [
        category,
        [
          for (final code in (catalog[category] as List).cast<String>())
            if (codeToName[code] case final String name) [code, name, ...?aliases[code]],
        ],
      ],
  ];
  File('assets/emoji.json').writeAsStringSync(jsonEncode({'categories': categories}));
  final count = categories.fold<int>(0, (n, c) => n + (c[1] as List).length);
  stdout.writeln('wrote assets/emoji.json: $count emoji');
}
