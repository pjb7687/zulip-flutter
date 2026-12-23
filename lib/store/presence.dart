import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/zulip_api.dart';

enum PresenceStatus { active, idle, offline }

/// Who is online, from the server's presence data, and our own presence:
/// while the app is in front, it tells the server we are active, as
/// Zulip's apps do, so that others see us online.
///
/// The server sends a `presence` event only when someone comes online; the
/// newer timestamps of those who stay online come back from each ping, as
/// the changes since [_lastUpdateId].  Without them everyone, ourselves
/// included, would look offline a few minutes after the app started.
class Presence extends ChangeNotifier {
  Presence(this._api);

  final ZulipApi _api;

  /// By user ID: when each was last active and last connected, in seconds
  /// since the epoch.
  final Map<int, ({int active, int idle})> _times = {};

  int _pingSeconds = 60;
  int _offlineSeconds = 140;
  bool _disabled = false;
  int? _lastUpdateId;

  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  bool _inFront = true;

  void applyInitial(Map<String, dynamic> json) {
    _pingSeconds = (json['server_presence_ping_interval_seconds'] as int?) ?? 60;
    _offlineSeconds = (json['server_presence_offline_threshold_seconds'] as int?) ?? 140;
    _disabled = (json['realm_presence_disabled'] as bool?) ?? false;
    _lastUpdateId = json['presence_last_update_id'] as int?;
    _times.clear();
    _apply(json['presences']);
  }

  /// A `presence` event (with `simplified_presence_events`).
  void handleEvent(Map<String, dynamic> event) {
    _apply(event['presences']);
    notifyListeners();
  }

  void _apply(Object? presences) {
    if (presences is! Map) return;
    for (final MapEntry(:key, :value) in presences.entries) {
      final id = int.tryParse('$key');
      if (id == null || value is! Map) continue;
      _times[id] = (
        active: (value['active_timestamp'] as int?) ?? 0,
        idle: (value['idle_timestamp'] as int?) ?? 0,
      );
    }
  }

  PresenceStatus status(int userId) {
    if (_disabled) return PresenceStatus.offline;
    final t = _times[userId];
    if (t == null) return PresenceStatus.offline;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (t.active + _offlineSeconds >= now) return PresenceStatus.active;
    if (t.idle + _offlineSeconds >= now) return PresenceStatus.idle;
    return PresenceStatus.offline;
  }

  /// Starts telling the server we are here, and stops while the app is
  /// in the background.
  void start() {
    _lifecycle = AppLifecycleListener(
      onShow: () {
        _inFront = true;
        _ping(newInput: true);
        _schedule();
      },
      onHide: () {
        _inFront = false;
        _timer?.cancel();
      },
    );
    _ping(newInput: true);
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: _pingSeconds), (_) {
      if (_inFront) _ping(newInput: false);
      // Statuses age even without events: someone quiet goes offline.
      notifyListeners();
    });
  }

  void _ping({required bool newInput}) {
    if (_disabled) return;
    _api.post('users/me/presence', {
      'status': 'active',
      'new_user_input': newInput,
      'slim_presence': true,
      if (_lastUpdateId != null) 'last_update_id': _lastUpdateId,
    }).then<void>((json) {
      if (json['presence_last_update_id'] case final int id) _lastUpdateId = id;
      _apply(json['presences']);
      notifyListeners();
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }
}
