import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../api/models.dart';
import '../l10n/app_localizations.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'common.dart';
import 'network_image.dart';
import 'theme.dart';

/// An emoji someone picked: a Unicode one or the organization's own.
class EmojiChoice {
  const EmojiChoice({required this.reactionType, required this.code, required this.name});

  /// `unicode_emoji` or `realm_emoji`.
  final String reactionType;

  /// The codepoints in hex joined by `-`, or the custom emoji's ID.
  final String code;
  final String name;

  bool get isUnicode => reactionType == 'unicode_emoji';

  /// The emoji as characters, for a Unicode one.
  String? get characters => isUnicode ? emojiCharacters(code) : null;

  /// What to put in a message: the characters, or `:name:` for a custom one.
  String get text => characters ?? ':$name:';

  Reaction toReaction(int userId) =>
      Reaction(emojiName: name, emojiCode: code, reactionType: reactionType, userId: userId);

  String get _key => '$reactionType:$code:$name';

  static EmojiChoice? _fromKey(String key) {
    final parts = key.split(':');
    if (parts.length != 3) return null;
    return EmojiChoice(reactionType: parts[0], code: parts[1], name: parts[2]);
  }
}

/// The characters for a Unicode emoji's code, like `1f44d` or `1f468-200d-1f4bb`.
String? emojiCharacters(String code) {
  final points = code.split('-').map((h) => int.tryParse(h, radix: 16)).toList();
  if (points.any((p) => p == null)) return null;
  return String.fromCharCodes(points.cast<int>());
}

class _Emoji {
  const _Emoji(this.code, this.names);
  final String code;

  /// The main name first, then the aliases.
  final List<String> names;
}

class _Category {
  const _Category(this.name, this.emoji);
  final String name;
  final List<_Emoji> emoji;
}

/// The emoji Zulip knows, by category, from assets/emoji.json.
Future<List<_Category>>? _catalog;

Future<List<_Category>> _loadCatalog() => _catalog ??= () async {
      final json = jsonDecode(await rootBundle.loadString('assets/emoji.json')) as Map<String, dynamic>;
      return [
        for (final c in json['categories'] as List)
          _Category(c[0] as String, [
            for (final e in c[1] as List) _Emoji(e[0] as String, (e as List).skip(1).cast<String>().toList()),
          ]),
      ];
    }();

/// Recently picked emoji, newest first, kept between runs.
class _Recent {
  static const _max = 32;
  static List<EmojiChoice>? _list;

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/emoji_recent.json');

  static Future<List<EmojiChoice>> load() async {
    if (_list != null) return _list!;
    try {
      final keys = (jsonDecode(await (await _file()).readAsString()) as List).cast<String>();
      _list = [for (final k in keys) ?EmojiChoice._fromKey(k)];
    } on Object {
      _list = [];
    }
    return _list!;
  }

  static Future<void> add(EmojiChoice choice) async {
    final list = await load();
    list
      ..removeWhere((e) => e._key == choice._key)
      ..insert(0, choice);
    if (list.length > _max) list.removeRange(_max, list.length);
    try {
      await (await _file()).writeAsString(jsonEncode([for (final e in list) e._key]));
    } on Object {
      // Only the recent list is lost.
    }
  }
}

/// Lets the user pick any emoji: Unicode ones by category or by name, and
/// the organization's custom ones.  Null if they close it.
Future<EmojiChoice?> showEmojiPicker(BuildContext context) async {
  final catalog = await _loadCatalog();
  final recent = List.of(await _Recent.load());
  if (!context.mounted) return null;
  final choice = await showSheet<EmojiChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EmojiPicker(catalog: catalog, recent: recent),
  );
  if (choice != null) await _Recent.add(choice);
  return choice;
}

class _EmojiPicker extends StatefulWidget {
  const _EmojiPicker({required this.catalog, required this.recent});

  final List<_Category> catalog;
  final List<EmojiChoice> recent;

  @override
  State<_EmojiPicker> createState() => _EmojiPickerState();
}

class _EmojiPickerState extends State<_EmojiPicker> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static const _icons = {
    'Smileys & Emotion': Icons.emoji_emotions_outlined,
    'People & Body': Icons.emoji_people_outlined,
    'Animals & Nature': Icons.emoji_nature_outlined,
    'Food & Drink': Icons.emoji_food_beverage_outlined,
    'Activities': Icons.emoji_events_outlined,
    'Travel & Places': Icons.emoji_transportation_outlined,
    'Objects': Icons.emoji_objects_outlined,
    'Symbols': Icons.emoji_symbols_outlined,
    'Flags': Icons.emoji_flags_outlined,
  };

  String _label(AppLocalizations l10n, String category) => switch (category) {
        'Smileys & Emotion' => l10n.emojiSmileys,
        'People & Body' => l10n.emojiPeople,
        'Animals & Nature' => l10n.emojiAnimals,
        'Food & Drink' => l10n.emojiFood,
        'Activities' => l10n.emojiActivities,
        'Travel & Places' => l10n.emojiTravel,
        'Objects' => l10n.emojiObjects,
        'Symbols' => l10n.emojiSymbols,
        'Flags' => l10n.emojiFlags,
        _ => category,
      };

  static List<EmojiChoice> _unicode(List<_Emoji> emoji) => [
        for (final e in emoji) EmojiChoice(reactionType: 'unicode_emoji', code: e.code, name: e.names.first),
      ];

  /// Emoji whose names match [query]: names that start with it first.
  List<EmojiChoice> _results(ZulipStore store, String query) {
    final q = query.toLowerCase().trim().replaceAll(RegExp(r'[\s-]+'), '_');
    final starts = <EmojiChoice>[];
    final contains = <EmojiChoice>[];
    void consider(EmojiChoice choice, List<String> names) {
      if (names.any((n) => n.startsWith(q) || n.contains('_$q'))) {
        starts.add(choice);
      } else if (names.any((n) => n.contains(q))) {
        contains.add(choice);
      }
    }

    for (final e in store.customEmoji) {
      consider(EmojiChoice(reactionType: 'realm_emoji', code: e.id, name: e.name), [e.name]);
    }
    for (final c in widget.catalog) {
      for (final e in c.emoji) {
        consider(EmojiChoice(reactionType: 'unicode_emoji', code: e.code, name: e.names.first), e.names);
      }
    }
    return [...starts, ...contains];
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final l10n = context.l10n;
    final media = MediaQuery.of(context);
    final custom = [
      for (final e in store.customEmoji) EmojiChoice(reactionType: 'realm_emoji', code: e.id, name: e.name),
    ];
    final tabs = <(IconData, String, List<EmojiChoice>)>[
      if (widget.recent.isNotEmpty) (Icons.schedule_rounded, l10n.emojiRecent, widget.recent),
      if (custom.isNotEmpty) (Icons.star_outline_rounded, l10n.emojiCustom, custom),
      for (final c in widget.catalog) (_icons[c.name] ?? Icons.emoji_emotions_outlined, _label(l10n, c.name), _unicode(c.emoji)),
    ];

    final searchField = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: TextField(
        controller: _search,
        onChanged: (v) => setState(() => _query = v),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: l10n.emojiSearchHint,
          prefixIcon: const Icon(Icons.search_rounded),
          isDense: true,
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() {
                    _search.clear();
                    _query = '';
                  }),
                ),
        ),
      ),
    );

    final Widget body;
    if (_query.trim().isNotEmpty) {
      final results = _results(store, _query);
      body = results.isEmpty
          ? EmptyState(icon: Icons.search_off_rounded, mascot: Mascot.puzzled, text: l10n.noSearchResults)
          : _EmojiGrid(emoji: results);
    } else {
      body = DefaultTabController(
        length: tabs.length,
        child: Column(children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: colors.divider,
            labelPadding: const EdgeInsets.symmetric(horizontal: 10),
            tabs: [
              for (final (icon, label, _) in tabs) Tab(height: 40, child: Tooltip(message: label, child: Icon(icon, size: 22))),
            ],
          ),
          Expanded(
            child: TabBarView(children: [
              for (final (_, label, emoji) in tabs) _EmojiGrid(emoji: emoji, title: label),
            ]),
          ),
        ]),
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: (media.size.height * 0.62).clamp(320, 640),
        child: Column(children: [searchField, Expanded(child: body)]),
      ),
    );
  }
}

class _EmojiGrid extends StatelessWidget {
  const _EmojiGrid({required this.emoji, this.title});

  final List<EmojiChoice> emoji;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return CustomScrollView(slivers: [
      if (title != null)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
            child: Text(title!,
                style: TextStyle(
                    fontFamily: fontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: colors.textSecondary)),
          ),
        ),
      SliverPadding(
        // Room for the system navigation bar, which the sheet goes under.
        padding: EdgeInsets.fromLTRB(10, 4, 10, 16 + MediaQuery.paddingOf(context).bottom),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 50),
          itemCount: emoji.length,
          itemBuilder: (context, i) => _EmojiCell(choice: emoji[i]),
        ),
      ),
    ]);
  }
}

class _EmojiCell extends StatelessWidget {
  const _EmojiCell({required this.choice});

  final EmojiChoice choice;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final chars = choice.characters;
    return Tooltip(
      message: ':${choice.name}:',
      triggerMode: TooltipTriggerMode.longPress,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.pop(context, choice),
        child: Center(
          child: chars != null
              ? Text(chars, style: const TextStyle(fontSize: 28, height: 1.15))
              : networkImage(
                  store.resolveUrl(store.realmEmoji[choice.code] ?? '').toString(),
                  width: 30,
                  height: 30,
                  errorBuilder: (_, _, _) => Text(':${choice.name}:', style: const TextStyle(fontSize: 10)),
                ),
        ),
      ),
    );
  }
}
