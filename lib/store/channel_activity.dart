import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/models.dart';
import '../api/zulip_api.dart';

/// When each channel we are in last had a message, for the channels tab,
/// which can hide channels quiet for three months.  The server sends no
/// such time, so the newest message of each channel is fetched once; new
/// messages keep it current.
class ChannelActivity extends ChangeNotifier {
  ChannelActivity(this._api);

  final ZulipApi _api;

  /// The time of each channel's newest message; null for a channel with
  /// none.  A channel not yet fetched has no entry.
  final _last = <int, DateTime?>{};
  final _fetching = <int>{};

  bool known(int streamId) => _last.containsKey(streamId);

  DateTime? lastPost(int streamId) => _last[streamId];

  /// A message just came, in [streamId].
  void note(int streamId, DateTime time) {
    final last = _last[streamId];
    if (last != null && !time.isAfter(last)) return;
    _last[streamId] = time;
    notifyListeners();
  }

  /// Fetches the channels not known yet, a few at a time.
  Future<void> load(Iterable<int> streamIds) async {
    final todo = [
      for (final id in streamIds)
        if (!_last.containsKey(id) && _fetching.add(id)) id,
    ];
    for (var i = 0; i < todo.length; i += 6) {
      await Future.wait([for (final id in todo.skip(i).take(6)) _fetch(id)]);
      notifyListeners();
    }
  }

  Future<void> _fetch(int streamId) async {
    try {
      final page = await _api.getMessages(narrow: ChannelNarrow(streamId).toApi(), numBefore: 1);
      if (!_last.containsKey(streamId)) _last[streamId] = page.messages.isEmpty ? null : page.messages.last.time;
    } on Object catch (e) {
      // Unknown, so not hidden; tried again the next time the tab shows.
      debugPrint('channel activity: #$streamId: $e');
    } finally {
      _fetching.remove(streamId);
    }
  }
}
