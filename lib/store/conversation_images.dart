import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../api/models.dart';
import '../api/zulip_api.dart';

/// A picture in a message, as the image viewer pages through them.
@immutable
class ConversationImage {
  const ConversationImage({
    required this.messageId,
    required this.thumb,
    required this.full,
    required this.time,
    required this.sender,
  });

  final int messageId;

  /// The preview the message shows, likely cached already.
  final Uri thumb;

  /// The picture itself.
  final Uri full;
  final DateTime time;
  final String sender;
}

/// The full picture of [img], whose original is [original]: for a format
/// few can show (HEIC), the server's web copy beside its thumbnail
/// (`data-transcoded-image`), as Zulip's web app shows it.
String? fullImageSrc(dom.Element img, String? original) {
  final transcoded = img.attributes['data-transcoded-image'];
  final src = img.attributes['src'];
  if (transcoded == null || transcoded.isEmpty || src == null || !src.contains('/')) return original;
  return src.replaceFirst(RegExp(r'/[^/]+$'), '/$transcoded');
}

/// The pictures in a message's HTML, in order: Zulip's inline previews
/// (not YouTube's), and the pictures written into the text with
/// `![...](...)` (`img.inline-image`, the original at
/// `data-original-src`), as a pasted screenshot is.
List<ConversationImage> imagesOf(Message message, Uri Function(String) resolve) {
  final fragment = html_parser.parseFragment(message.content);
  ConversationImage image(String src, String? full) => ConversationImage(
        messageId: message.id,
        thumb: resolve(src),
        full: resolve(full ?? src),
        time: message.time,
        sender: message.senderName,
      );
  final out = <ConversationImage>[];
  for (final el in fragment.querySelectorAll('.message_inline_image, img.inline-image')) {
    final inText = el.localName == 'img';
    if (!inText && el.classes.contains('youtube-video')) continue;
    final img = inText ? el : el.querySelector('img');
    final src = img?.attributes['src'];
    if (img == null || src == null || img.classes.contains('image-loading-placeholder')) continue;
    out.add(image(src, fullImageSrc(img, inText ? img.attributes['data-original-src'] : el.querySelector('a')?.attributes['href'])));
  }
  return out;
}

/// The pictures of a conversation, oldest first, fetched a page at a
/// time as the viewer or the list reaches either end: never all at once.
///
/// The messages the chat has loaded ([loaded]) count too, within the
/// stretch fetched: a server may not mark every message with a picture as
/// having one (`has:image` then leaves it out), and the chat's copy is the
/// one whose picture was tapped.
class ConversationImages extends ChangeNotifier {
  ConversationImages(this._api, Narrow narrow, this._resolve, {List<Message> loaded = const []})
      : _narrow = [
          ...narrow.toApi(),
          {'operator': 'has', 'operand': 'image'},
        ],
        _loaded = {for (final m in loaded) m.id: m};

  final ZulipApi _api;
  final List<Map<String, Object>> _narrow;
  final Uri Function(String) _resolve;
  final Map<int, Message> _loaded;

  static const _page = 30;
  static const _end = 1 << 62;

  final List<ConversationImage> images = [];
  bool foundOldest = false;
  bool foundNewest = false;
  bool get loaded => _oldestId != null;

  /// The range of messages fetched so far, images or not.
  int? _oldestId;
  int? _newestId;
  bool _busyOlder = false;
  bool _busyNewer = false;
  bool _disposed = false;

  /// Starts around [messageId], whose pictures the viewer opened on.
  Future<void> around(int messageId) async {
    final result = await _api.getMessages(
      narrow: _narrow,
      anchor: '$messageId',
      includeAnchor: true,
      numBefore: _page ~/ 2,
      numAfter: _page ~/ 2,
    );
    _reset(result.messages, oldest: result.foundOldest, newest: result.foundNewest, around: messageId);
  }

  /// Starts at the newest pictures, for the list of them all.
  Future<void> newest() async {
    final result = await _api.getMessages(narrow: _narrow, numBefore: _page);
    _reset(result.messages, oldest: result.foundOldest, newest: true);
  }

  void _reset(List<Message> messages, {required bool oldest, required bool newest, int? around}) {
    images
      ..clear()
      ..addAll(_imagesIn(messages));
    foundOldest = oldest;
    foundNewest = newest;
    final ids = messages.map((m) => m.id);
    _oldestId = ids.isEmpty ? around ?? 0 : ids.reduce((a, b) => a < b ? a : b);
    _newestId = ids.isEmpty ? around ?? 0 : ids.reduce((a, b) => a > b ? a : b);
    _withLoaded(oldest ? 0 : _oldestId!, newest ? _end : _newestId!);
    _notify();
  }

  /// Fetches the page before the oldest; returns how many pictures came
  /// before those already there.
  Future<int> older() async {
    if (foundOldest || _busyOlder || _oldestId == null) return 0;
    _busyOlder = true;
    try {
      final result = await _api.getMessages(narrow: _narrow, anchor: '$_oldestId', numBefore: _page);
      final first = images.firstOrNull;
      final before = _oldestId!;
      images.insertAll(0, _imagesIn(result.messages));
      foundOldest = result.foundOldest || result.messages.isEmpty;
      for (final m in result.messages) {
        if (m.id < _oldestId!) _oldestId = m.id;
      }
      _withLoaded(foundOldest ? 0 : _oldestId!, before - 1);
      _notify();
      return first == null ? images.length : images.indexOf(first);
    } finally {
      _busyOlder = false;
    }
  }

  /// Fetches the page after the newest.
  Future<void> newer() async {
    if (foundNewest || _busyNewer || _newestId == null) return;
    _busyNewer = true;
    try {
      final result = await _api.getMessages(narrow: _narrow, anchor: '$_newestId', numBefore: 0, numAfter: _page);
      final after = _newestId!;
      images.addAll(_imagesIn(result.messages));
      foundNewest = result.foundNewest || result.messages.isEmpty;
      for (final m in result.messages) {
        if (m.id > _newestId!) _newestId = m.id;
      }
      _withLoaded(after + 1, foundNewest ? _end : _newestId!);
      _notify();
    } finally {
      _busyNewer = false;
    }
  }

  /// The loaded messages from [lo] to [hi] (message ids) with their
  /// pictures as the chat has them, in place of the server's copies.
  void _withLoaded(int lo, int hi) {
    final mine = [
      for (final m in _loaded.values)
        if (m.id >= lo && m.id <= hi) m,
    ];
    if (mine.isEmpty) return;
    final ids = {for (final m in mine) m.id};
    final merged = [
      for (final i in images)
        if (!ids.contains(i.messageId)) i,
      ..._imagesIn(mine),
    ];
    // By message, each message's pictures in their order (a stable sort).
    final order = {for (final (n, i) in merged.indexed) i: n};
    merged.sort((a, b) => a.messageId != b.messageId ? a.messageId.compareTo(b.messageId) : order[a]!.compareTo(order[b]!));
    images
      ..clear()
      ..addAll(merged);
  }

  List<ConversationImage> _imagesIn(List<Message> messages) => [
        for (final m in [...messages]..sort((a, b) => a.id.compareTo(b.id))) ...imagesOf(m, _resolve),
      ];

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
