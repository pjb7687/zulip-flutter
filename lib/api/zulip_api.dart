import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cronet_http/cronet_http.dart' show NetworkException;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';

import 'http_client.dart';
import 'models.dart';

class ZulipApiException implements Exception {
  ZulipApiException(this.httpStatus, this.code, this.message);

  final int httpStatus;
  final String code;
  final String message;

  @override
  String toString() => message;
}

/// A small client for the Zulip REST API: https://zulip.com/api/
class ZulipApi {
  ZulipApi({required this.realmUrl, this.email, this.apiKey, http.Client? client})
      : _client = client ?? sharedHttpClient;

  final Uri realmUrl;
  final String? email;
  final String? apiKey;
  final http.Client _client;

  /// Fires to abandon the event poll in flight; see [abortPoll].
  Completer<void>? _pollAbort;

  /// Headers for fetching the organization's own files, like uploaded images.
  Map<String, String> get authHeaders => {
        if (email != null && apiKey != null)
          'Authorization': 'Basic ${base64Encode(utf8.encode('$email:$apiKey'))}',
      };

  Map<String, String> get _headers => {
        'User-Agent': userAgent,
        if (email != null && apiKey != null)
          'Authorization': 'Basic ${base64Encode(utf8.encode('$email:$apiKey'))}',
      };

  Uri _url(String route, [Map<String, Object?>? params]) => realmUrl.replace(
        path: '/api/v1/$route',
        queryParameters: params == null ? null : _encode(params),
      );

  /// The API takes strings as they are and anything else as JSON.
  static Map<String, String> _encode(Map<String, Object?> params) => {
        for (final MapEntry(:key, :value) in params.entries)
          if (value != null) key: value is String ? value : jsonEncode(value),
      };

  Future<Map<String, dynamic>> _handle(Future<http.Response> request, Duration timeout) async {
    final response = await request.timeout(timeout);
    Map<String, dynamic>? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } on FormatException {
      json = null;
    }
    if (response.statusCode == 200 && json?['result'] == 'success') return json!;
    throw ZulipApiException(
      response.statusCode,
      (json?['code'] as String?) ?? 'BAD_REQUEST',
      (json?['msg'] as String?) ?? 'HTTP ${response.statusCode}',
    );
  }

  /// Whether the network dropped a request on its way, so that asking again
  /// at once may work: Android's ERR_NETWORK_CHANGED when a phone moves
  /// between Wi-Fi and mobile data, or a connection that broke.
  static bool isDropped(Object e) => switch (e) {
        NetworkException(:final immediatelyRetryable) => immediatelyRetryable,
        http.ClientException() || SocketException() || HttpException() => true,
        _ => false,
      };

  /// Sends a request, again (twice at most, a moment apart) if the network
  /// drops it and it is one that may be repeated.
  Future<Map<String, dynamic>> _request(
      Future<http.Response> Function() send, Duration timeout, {required bool retry}) async {
    for (var attempt = 0;; attempt++) {
      try {
        return await _handle(send(), timeout);
      } on Object catch (e) {
        if (!retry || attempt == 2 || !isDropped(e)) rethrow;
        await Future<void>.delayed(Duration(milliseconds: attempt == 0 ? 300 : 1500));
      }
    }
  }

  Future<Map<String, dynamic>> get(String route,
          [Map<String, Object?>? params, Duration timeout = const Duration(seconds: 30)]) =>
      _request(() => _client.get(_url(route, params), headers: _headers), timeout, retry: true);

  /// [retry]: the request does the same however often it is made (marking
  /// messages read, say), so it is sent again if the network drops it.
  Future<Map<String, dynamic>> post(String route, Map<String, Object?> params,
          {Duration timeout = const Duration(seconds: 30), bool retry = false}) =>
      _request(() => _client.post(_url(route), headers: _headers, body: _encode(params)), timeout,
          retry: retry);

  Future<Map<String, dynamic>> patch(String route, Map<String, Object?> params) => _request(
      () => _client.patch(_url(route), headers: _headers, body: _encode(params)),
      const Duration(seconds: 30),
      retry: false);

  Future<Map<String, dynamic>> delete(String route, Map<String, Object?> params) => _request(
      () => _client.delete(_url(route), headers: _headers, body: _encode(params)),
      const Duration(seconds: 30),
      retry: false);

  /// Ends the event poll in flight, if any, with an error.
  void abortPoll() {
    final abort = _pollAbort;
    _pollAbort = null;
    if (abort != null && !abort.isCompleted) abort.complete();
  }

  /// Ends this account's requests in flight.  The HTTP client itself is
  /// shared app-wide and stays open.
  void close() => abortPoll();

  // Routes.

  Future<ServerSettings> serverSettings() async =>
      ServerSettings.fromJson(await get('server_settings'));

  /// Returns the API key, email and user ID for a username and password.
  Future<({String apiKey, String email, int userId})> fetchApiKey(
      String username, String password) async {
    final json = await post('fetch_api_key', {'username': username, 'password': password});
    return (
      apiKey: json['api_key'] as String,
      email: json['email'] as String,
      userId: json['user_id'] as int,
    );
  }

  /// What the settings screens need from the register response, and the
  /// events that keep it current; see SettingsData.
  static const settingsFetchTypes = [
    'user_settings',
    'realm_user_settings_defaults',
    'realm_user_groups',
    'realm_bot',
    'realm_embedded_bots',
    'custom_profile_fields',
    'realm_linkifiers',
    'realm_playgrounds',
    'realm_domains',
    'channel_folders',
    'user_topic',
    'alert_words',
    'muted_users',
    'default_streams',
    'user_status',
  ];

  static const settingsEventTypes = [
    'user_settings',
    'realm_user_settings_defaults',
    'user_group',
    'realm_bot',
    'custom_profile_fields',
    'realm_linkifiers',
    'realm_playgrounds',
    'realm_domains',
    'channel_folder',
    'user_topic',
    'alert_words',
    'muted_users',
    'default_streams',
    'user_status',
    'invites_changed',
    'realm_export',
    'realm_export_consent',
    'attachment',
  ];

  Future<Map<String, dynamic>> register() => post('register', {
        'apply_markdown': true,
        'client_gravatar': false,
        'slim_presence': true,
        'include_subscribers': false,
        // Profile field values, for profiles and the settings screens.
        'include_custom_profile_fields': true,
        'event_types': [
          'message',
          'update_message',
          'delete_message',
          'reaction',
          'update_message_flags',
          'realm_user',
          'subscription',
          'realm_emoji',
          'stream',
          'typing',
          'submessage',
          'realm',
          'presence',
          'scheduled_messages',
          // For the settings screens.
          ...settingsEventTypes,
        ],
        'fetch_event_types': [
          'realm_user',
          'subscription',
          'recent_private_conversations',
          'message',
          'update_message_flags',
          'realm_emoji',
          // The organization's settings: its video call provider, for one.
          'realm',
          // Who is online.
          'presence',
          // This install's push notification registration; see PushRegistrar.
          'device',
          // Messages waiting to be sent later.
          'scheduled_messages',
          // For the settings screens.
          ...settingsFetchTypes,
        ],
        'client_capabilities': {
          'notification_settings_null': true,
          'bulk_message_deletion': true,
          'user_avatar_url_field_optional': false,
          'empty_topic_name': true,
          'simplified_presence_events': true,
          'linkifier_url_template': true,
          'user_settings_object': true,
          // Deactivated user groups too, for the groups page.
          'include_deactivated_groups': true,
        },
      }, timeout: const Duration(seconds: 60), retry: true);

  /// Long-polls for events.  The server answers within about a minute,
  /// with a heartbeat event if nothing else happened; with [dontBlock]
  /// it answers at once.
  Future<List<Map<String, dynamic>>> getEvents(String queueId, int lastEventId,
      {bool dontBlock = false}) async {
    abortPoll();
    final abort = _pollAbort = Completer<void>();
    final url = _url('events', {
      'queue_id': queueId,
      'last_event_id': '$lastEventId',
      if (dontBlock) 'dont_block': true,
    });
    final request = http.AbortableRequest('GET', url, abortTrigger: abort.future)
      ..headers.addAll(_headers);
    final Map<String, dynamic> json;
    try {
      json = await _handle(_client.send(request).then(http.Response.fromStream),
          dontBlock ? const Duration(seconds: 20) : const Duration(seconds: 75));
    } on TimeoutException {
      if (identical(_pollAbort, abort)) abortPoll();
      rethrow;
    } finally {
      if (identical(_pollAbort, abort)) _pollAbort = null;
    }
    return (json['events'] as List).cast<Map<String, dynamic>>();
  }

  Future<({List<Message> messages, bool foundOldest, bool foundNewest})> getMessages({
    required List<Map<String, Object>> narrow,
    String anchor = 'newest',
    int numBefore = 50,
    int numAfter = 0,
    bool includeAnchor = false,
    bool markdown = true,
  }) async {
    final json = await get('messages', {
      'narrow': narrow,
      'anchor': anchor,
      'include_anchor': anchor == 'newest' || includeAnchor ? null : false,
      'num_before': '$numBefore',
      'num_after': '$numAfter',
      'apply_markdown': markdown,
      'client_gravatar': false,
    });
    return (
      messages: [
        for (final m in json['messages'] as List) Message.fromJson(m as Map<String, dynamic>),
      ],
      foundOldest: (json['found_oldest'] as bool?) ?? false,
      foundNewest: (json['found_newest'] as bool?) ?? false,
    );
  }

  /// Sends to a DM conversation or a topic; a [ChannelNarrow] has no topic
  /// to send to, so pass the [TopicNarrow] instead.
  Future<void> sendMessage(Narrow narrow, String content) => post('messages', switch (narrow) {
        DmNarrow(:final userIds) => {'type': 'direct', 'to': userIds, 'content': content},
        TopicNarrow(:final streamId, :final topic) => {
            'type': 'stream',
            'to': streamId,
            'topic': topic,
            'content': content,
          },
        ChannelNarrow() => throw ArgumentError('A message to a channel needs a topic'),
        FilterNarrow() => throw ArgumentError('Nothing is sent to a filter'),
      });

  /// Has the server send [content] to [narrow] at [at]; returns the
  /// scheduled message's ID.
  Future<int> scheduleMessage(Narrow narrow, String content, DateTime at) async {
    final json = await post('scheduled_messages', {
      ...switch (narrow) {
        DmNarrow(:final userIds) => {'type': 'direct', 'to': userIds},
        TopicNarrow(:final streamId, :final topic) => {'type': 'stream', 'to': streamId, 'topic': topic},
        ChannelNarrow() => throw ArgumentError('A message to a channel needs a topic'),
        FilterNarrow() => throw ArgumentError('Nothing is sent to a filter'),
      },
      'content': content,
      'scheduled_delivery_timestamp': at.millisecondsSinceEpoch ~/ 1000,
    });
    return json['scheduled_message_id'] as int;
  }

  /// Changes a scheduled message's text or delivery time.
  Future<void> updateScheduledMessage(int id, {String? content, DateTime? at}) =>
      patch('scheduled_messages/$id', {
        'content': ?content,
        if (at != null) 'scheduled_delivery_timestamp': at.millisecondsSinceEpoch ~/ 1000,
      });

  Future<void> deleteScheduledMessage(int id) => delete('scheduled_messages/$id', const {});

  /// Tells the others in a DM or topic that we started or stopped typing.
  Future<void> setTypingStatus(String op, Narrow narrow) => post('typing', switch (narrow) {
        DmNarrow(:final userIds) => {'type': 'direct', 'op': op, 'to': userIds},
        TopicNarrow(:final streamId, :final topic) => {
            'type': 'stream',
            'op': op,
            'stream_id': streamId,
            'topic': topic,
          },
        ChannelNarrow() => throw ArgumentError('Typing in a channel needs a topic'),
        FilterNarrow() => throw ArgumentError('Nothing is typed in a filter'),
      });

  /// Uploads a file for a message to link to; returns its path on the
  /// server, like `/user_uploads/2/ab/photo.jpg`.
  Future<String> uploadFile(Stream<List<int>> bytes, int length, String filename) async {
    final request = http.MultipartRequest('POST', _url('user_uploads'))
      ..headers.addAll(_headers)
      ..files.add(http.MultipartFile('file', bytes, length, filename: filename, contentType: _typeOf(filename)));
    final json = await _handle(
      _client.send(request).then(http.Response.fromStream),
      const Duration(minutes: 10),
    );
    return (json['url'] ?? json['uri']) as String;
  }

  /// What a file is, by its name: the server keeps what it is told (and
  /// makes previews of pictures only when told they are pictures, HEIC
  /// ones included).
  static MediaType? _typeOf(String filename) {
    if (!filename.contains('.')) return null;
    final type = lookupMimeType(filename.toLowerCase()) ?? switch (filename.toLowerCase().split('.').last) {
      'heic' => 'image/heic',
      'heif' => 'image/heif',
      'avif' => 'image/avif',
      _ => null,
    };
    return type == null ? null : MediaType.parse(type);
  }

  /// Sends a file in a multipart form, as for avatars, the organization's
  /// icon and custom emoji.
  Future<Map<String, dynamic>> postFile(String route, Stream<List<int>> bytes, int length,
      String filename, {Map<String, String> fields = const {}, String method = 'POST'}) {
    final request = http.MultipartRequest(method, _url(route))
      ..headers.addAll(_headers)
      ..fields.addAll(fields)
      ..files.add(http.MultipartFile('file', bytes, length, filename: filename));
    return _handle(_client.send(request).then(http.Response.fromStream), const Duration(minutes: 5));
  }

  /// A message as its sender wrote it (Markdown), to edit.
  Future<String> getRawContent(int messageId) async {
    final json = await get('messages/$messageId', {'apply_markdown': false});
    return (json['message'] as Map<String, dynamic>)['content'] as String;
  }

  Future<void> editMessage(int messageId, String content) =>
      patch('messages/$messageId', {'content': content});

  /// Moves a message to [topic], and with [propagateMode] those around it:
  /// `change_one`, `change_later` or `change_all`.  Moving to a topic that
  /// exists merges the two.
  Future<void> moveMessages(int messageId,
          {required String topic, required String propagateMode, bool notify = true}) =>
      patch('messages/$messageId', {
        'topic': topic,
        'propagate_mode': propagateMode,
        if (!notify) 'send_notification_to_old_thread': false,
        if (!notify) 'send_notification_to_new_thread': false,
      });

  Future<void> deleteMessage(int messageId) => delete('messages/$messageId', const {});

  /// Deletes every message in a topic (administrators only).  The server
  /// works in batches and says when it stopped early, so ask until done.
  Future<void> deleteTopic(int streamId, String topic) async {
    while (true) {
      final json = await post('streams/$streamId/delete_topic', {'topic_name': topic});
      if (json['complete'] != false) return;
    }
  }

  /// Adds to a message's widget: a vote or a new option in a poll.
  Future<void> sendSubmessage(int messageId, Map<String, Object?> content) => post('submessage', {
        'message_id': messageId,
        'msg_type': 'widget',
        'content': jsonEncode(content),
      });

  Future<void> markRead(List<int> messageIds) =>
      post('messages/flags', {'messages': messageIds, 'op': 'add', 'flag': 'read'}, retry: true);

  /// Sets or clears a personal flag on messages: `starred`, `collapsed`, ...
  Future<void> setFlag(List<int> messageIds, String flag, {required bool on}) =>
      post('messages/flags', {'messages': messageIds, 'op': on ? 'add' : 'remove', 'flag': flag}, retry: true);

  /// Marks the messages of [narrow] from [anchor] on as unread, a batch at
  /// a time until the newest.
  Future<void> markUnreadFrom(List<Map<String, Object>> narrow, int anchor) async {
    var from = '$anchor';
    var include = true;
    for (var batch = 0; batch < 50; batch++) {
      final json = await post('messages/flags/narrow', {
        'anchor': from,
        'include_anchor': include,
        'num_before': 0,
        'num_after': 1000,
        'narrow': narrow,
        'op': 'remove',
        'flag': 'read',
      });
      final last = json['last_processed_id'];
      if (json['found_newest'] == true || last is! int) return;
      from = '$last';
      include = false;
    }
  }

  /// Who has read a message (when the organization shows it).
  Future<List<int>> readReceipts(int messageId) async =>
      ((await get('messages/$messageId/read_receipts'))['user_ids'] as List).cast<int>();

  /// Has the server remind us of a message at [at] (a message to ourselves).
  Future<void> remindAbout(int messageId, DateTime at) => post('reminders', {
        'message_id': messageId,
        'scheduled_delivery_timestamp': at.millisecondsSinceEpoch ~/ 1000,
      });

  Future<void> addReaction(int messageId, Reaction reaction) =>
      post('messages/$messageId/reactions', _reactionParams(reaction));

  Future<void> removeReaction(int messageId, Reaction reaction) =>
      delete('messages/$messageId/reactions', _reactionParams(reaction));

  static Map<String, Object?> _reactionParams(Reaction reaction) => {
        'emoji_name': reaction.emojiName,
        'emoji_code': reaction.emojiCode,
        'reaction_type': reaction.reactionType,
      };

  /// Creates a channel and subscribes us to it; [isDefault] makes it a
  /// default channel, which new users join (administrators only, public
  /// channels only).
  Future<void> createChannel(String name,
          {required String description, required bool inviteOnly, bool isDefault = false}) =>
      post('users/me/subscriptions', {
        'subscriptions': [
          {'name': name, 'description': description},
        ],
        'invite_only': inviteOnly,
        if (isDefault) 'is_default_stream': true,
      });

  /// The channels we are subscribed to, as the register's `subscriptions`.
  Future<List<Map<String, dynamic>>> getSubscriptions() async =>
      ((await get('users/me/subscriptions'))['subscriptions'] as List).cast<Map<String, dynamic>>();

  Future<void> subscribe(String channelName) => post('users/me/subscriptions', {
        'subscriptions': [
          {'name': channelName},
        ],
      });

  /// Adds other people to a channel.
  Future<void> addToChannel(String channelName, List<int> userIds) => post('users/me/subscriptions', {
        'subscriptions': [
          {'name': channelName},
        ],
        'principals': userIds,
      });

  /// The user IDs of a channel's members.
  Future<Set<int>> channelMembers(int streamId) async {
    final json = await get('streams/$streamId/members');
    return {for (final id in json['subscribers'] as List) id as int};
  }

  /// Removes someone else from a channel; false when they were not in it.
  Future<bool> removeFromChannel(String channelName, int userId) async {
    final json = await delete('users/me/subscriptions', {
      'subscriptions': [channelName],
      'principals': [userId],
    });
    final removed = json['removed'];
    return removed is List && removed.isNotEmpty;
  }

  Future<void> unsubscribe(String channelName) =>
      delete('users/me/subscriptions', {'subscriptions': [channelName]});

  /// Archives a channel: Zulip's way of deleting one.
  Future<void> archiveChannel(int streamId) => delete('streams/$streamId', const {});

  /// The channels we can see, joined or not; with [archived], the archived
  /// ones instead.
  Future<List<Channel>> getChannels({bool archived = false}) async {
    final json = await get('streams', archived ? {'exclude_archived': false} : null);
    return [
      for (final s in json['streams'] as List)
        if (((s as Map)['is_archived'] == true) == archived) Channel.fromJson(s as Map<String, dynamic>),
    ];
  }

  /// Renames a channel, changes its description, or archives or restores it.
  Future<void> updateChannel(int streamId, {String? name, String? description, bool? archived}) =>
      patch('streams/$streamId', {
        'new_name': ?name,
        'description': ?description,
        'is_archived': ?archived,
      });

  Future<List<Topic>> getTopics(int streamId) async {
    final json = await get('users/me/$streamId/topics');
    return [
      for (final t in json['topics'] as List)
        Topic(name: (t as Map)['name'] as String, maxId: t['max_id'] as int),
    ];
  }
}
