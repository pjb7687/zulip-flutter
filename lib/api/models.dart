/// Data from the Zulip API, kept to the fields this app uses.
library;

class ExternalAuthMethod {
  const ExternalAuthMethod({
    required this.name,
    required this.displayName,
    required this.loginUrl,
  });

  final String name;
  final String displayName;
  final String loginUrl;

  factory ExternalAuthMethod.fromJson(Map<String, dynamic> json) =>
      ExternalAuthMethod(
        name: json['name'] as String,
        displayName: json['display_name'] as String,
        loginUrl: json['login_url'] as String,
      );
}

class ServerSettings {
  const ServerSettings({
    required this.realmUrl,
    required this.realmName,
    required this.passwordLogin,
    required this.emailUsernames,
    required this.externalMethods,
  });

  /// The organization's own address, which may differ from the one the
  /// user typed (as `http://` for `https://`, or another host it redirects
  /// to); null from a server too old to say.
  final Uri? realmUrl;

  final String realmName;

  /// Whether the server takes a username and password (email or LDAP).
  final bool passwordLogin;

  /// Whether that username is an email address.
  final bool emailUsernames;

  final List<ExternalAuthMethod> externalMethods;

  factory ServerSettings.fromJson(Map<String, dynamic> json) {
    final methods = (json['authentication_methods'] as Map?) ?? const {};
    final realmUrl = (json['realm_url'] ?? json['realm_uri']) as String?;
    return ServerSettings(
      realmUrl: realmUrl == null ? null : Uri.tryParse(realmUrl),
      realmName: (json['realm_name'] as String?) ?? '',
      passwordLogin: methods['password'] == true,
      emailUsernames: (json['require_email_format_usernames'] as bool?) ?? true,
      externalMethods: [
        for (final m in (json['external_authentication_methods'] as List?) ?? const [])
          ExternalAuthMethod.fromJson(m as Map<String, dynamic>),
      ],
    );
  }
}

/// Zulip's made-up addresses, for users whose real one we may not see.
final _madeUpEmail = RegExp(r'^user\d+@');

/// The address to show for a user: [deliveryEmail] if we may see it, else
/// [email] unless it is made up.
String? visibleEmailOf(String? deliveryEmail, String? email) {
  if (deliveryEmail != null && deliveryEmail.isNotEmpty) return deliveryEmail;
  if (email == null || email.isEmpty || _madeUpEmail.hasMatch(email)) return null;
  return email;
}

class User {
  const User({
    required this.userId,
    required this.email,
    required this.fullName,
    required this.avatarUrl,
    required this.isBot,
    required this.botOwnerId,
    required this.isActive,
    this.role = 400,
    this.deliveryEmail,
  });

  final int userId;

  /// The user's Zulip address.  Where the organization limits who sees
  /// email addresses, it is a made-up one, like `user12@chat.example.org`.
  final String email;

  /// The user's real address, if we may see it.
  final String? deliveryEmail;

  /// The address to show people: the real one, or none rather than a
  /// made-up one.
  String? get visibleEmail => visibleEmailOf(deliveryEmail, email);
  final String fullName;
  final String? avatarUrl;
  final bool isBot;

  /// For a bot, the user who owns it.
  final int? botOwnerId;
  final bool isActive;

  /// 100 owner, 200 administrator, 300 moderator, 400 member, 600 guest.
  final int role;

  bool get isAdmin => role <= 200;

  factory User.fromJson(Map<String, dynamic> json, {bool isActive = true}) => User(
        userId: json['user_id'] as int,
        email: json['email'] as String,
        fullName: json['full_name'] as String,
        avatarUrl: json['avatar_url'] as String?,
        isBot: (json['is_bot'] as bool?) ?? false,
        botOwnerId: json['bot_owner_id'] as int?,
        isActive: (json['is_active'] as bool?) ?? isActive,
        role: (json['role'] as int?) ?? 400,
        deliveryEmail: json['delivery_email'] as String?,
      );

  /// [deliveryEmail] is replaced, even with null, when [setDeliveryEmail].
  User copyWith({
    String? fullName,
    String? avatarUrl,
    String? email,
    bool? isActive,
    int? role,
    bool setDeliveryEmail = false,
    String? deliveryEmail,
  }) =>
      User(
        userId: userId,
        email: email ?? this.email,
        deliveryEmail: setDeliveryEmail ? deliveryEmail : this.deliveryEmail,
        fullName: fullName ?? this.fullName,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        isBot: isBot,
        botOwnerId: botOwnerId,
        isActive: isActive ?? this.isActive,
        role: role ?? this.role,
      );
}

class Subscription {
  const Subscription({
    required this.streamId,
    required this.name,
    required this.description,
    required this.renderedDescription,
    required this.color,
    required this.pinned,
    required this.muted,
    required this.inviteOnly,
    this.creatorId,
    this.administrators = const {},
    this.notifications = const {},
    this.topicsPolicy = 'inherit',
  });

  /// Whether messages here may go without a topic: `inherit` (the
  /// organization's `topics_policy`), `allow_empty_topic`,
  /// `disable_empty_topic`, or `empty_topic_only`.
  final String topicsPolicy;

  /// The channel's own notification settings, overriding the user's
  /// defaults; a null value (or a missing key) means the default.
  static const notificationKeys = [
    'desktop_notifications',
    'audible_notifications',
    'push_notifications',
    'email_notifications',
    'wildcard_mentions_notify',
  ];

  final Map<String, bool?> notifications;

  final int streamId;
  final String name;
  final String description;

  /// [description] as HTML.
  final String renderedDescription;
  final String color;
  final bool pinned;
  final bool muted;
  final bool inviteOnly;

  final int? creatorId;

  /// The users named directly in the channel's `can_administer_channel_group`.
  final Set<int> administrators;

  factory Subscription.fromJson(Map<String, dynamic> json) => Subscription(
        streamId: json['stream_id'] as int,
        name: json['name'] as String,
        description: (json['description'] as String?) ?? '',
        renderedDescription: (json['rendered_description'] as String?) ?? '',
        color: (json['color'] as String?) ?? '#c2c2c2',
        pinned: (json['pin_to_top'] as bool?) ?? false,
        muted: (json['is_muted'] as bool?) ?? false,
        inviteOnly: (json['invite_only'] as bool?) ?? false,
        creatorId: json['creator_id'] as int?,
        administrators: _directMembers(json['can_administer_channel_group']),
        notifications: {for (final k in notificationKeys) k: json[k] as bool?},
        topicsPolicy: (json['topics_policy'] as String?) ?? 'inherit',
      );

  static Set<int> _directMembers(Object? group) => group is Map
      ? {...((group['direct_members'] as List?)?.cast<int>() ?? const <int>[])}
      : const {};

  Subscription withProperty(String property, Object? value) => Subscription(
        streamId: streamId,
        name: property == 'name' && value is String ? value : name,
        description: property == 'description' && value is String ? value : description,
        renderedDescription: property == 'rendered_description' && value is String
            ? value
            : renderedDescription,
        color: property == 'color' && value is String ? value : color,
        pinned: property == 'pin_to_top' && value is bool ? value : pinned,
        muted: property == 'is_muted' && value is bool ? value : muted,
        inviteOnly: property == 'invite_only' && value is bool ? value : inviteOnly,
        creatorId: creatorId,
        administrators: property == 'can_administer_channel_group'
            ? _directMembers(value)
            : administrators,
        notifications: notificationKeys.contains(property)
            ? {...notifications, property: value as bool?}
            : notifications,
        topicsPolicy: property == 'topics_policy' && value is String ? value : topicsPolicy,
      );
}

class Message {
  Message({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.avatarUrl,
    required this.timestamp,
    required this.content,
    required this.streamId,
    required this.topic,
    required this.dmUserIds,
    required this.flags,
    required this.reactions,
    required this.edited,
    this.submessages = const [],
  });

  final int id;
  final int senderId;
  final String senderName;
  final String? avatarUrl;

  /// Seconds since the epoch.
  final int timestamp;

  /// The message as HTML (we fetch with `apply_markdown: true`).
  String content;

  /// For a channel message, the channel and topic; null for a DM.
  final int? streamId;
  final String? topic;

  /// For a DM, every participant's user ID, including the sender and us.
  final List<int>? dmUserIds;

  final Set<String> flags;
  final List<Reaction> reactions;
  bool edited;

  /// A widget's data, like a poll's: the first one says what the widget is,
  /// the rest are its events (votes, new options) in order.
  List<Submessage> submessages;

  bool get isDm => dmUserIds != null;
  bool get isRead => flags.contains('read');
  DateTime get time => DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);

  factory Message.fromJson(Map<String, dynamic> json, {List<String>? flags}) {
    final isDm = json['type'] == 'private';
    return Message(
      id: json['id'] as int,
      senderId: json['sender_id'] as int,
      senderName: json['sender_full_name'] as String,
      avatarUrl: json['avatar_url'] as String?,
      timestamp: json['timestamp'] as int,
      // In search results, the words found are marked (`<span class="highlight">`).
      content: (json['match_content'] ?? json['content']) as String,
      streamId: isDm ? null : json['stream_id'] as int?,
      topic: isDm ? null : json['subject'] as String?,
      dmUserIds: isDm
          ? [for (final r in json['display_recipient'] as List) (r as Map)['id'] as int]
          : null,
      flags: {...(flags ?? (json['flags'] as List?)?.cast<String>() ?? const <String>[])},
      reactions: [
        for (final r in (json['reactions'] as List?) ?? const [])
          Reaction.fromJson(r as Map<String, dynamic>),
      ],
      edited: json['last_edit_timestamp'] != null,
      submessages: [
        for (final s in (json['submessages'] as List?) ?? const [])
          Submessage.fromJson(s as Map<String, dynamic>),
      ],
    );
  }
}

/// One piece of a message's widget, like a poll's question or a vote.
class Submessage {
  const Submessage({required this.id, required this.senderId, required this.msgType, required this.content});

  final int id;
  final int senderId;

  /// `widget` for everything Zulip sends today.
  final String msgType;

  /// JSON, as a string.
  final String content;

  factory Submessage.fromJson(Map<String, dynamic> json) => Submessage(
        id: (json['id'] ?? json['submessage_id']) as int,
        senderId: json['sender_id'] as int,
        msgType: json['msg_type'] as String,
        content: json['content'] as String,
      );
}

/// One user's emoji reaction to a message.
class Reaction {
  const Reaction({
    required this.emojiName,
    required this.emojiCode,
    required this.reactionType,
    required this.userId,
  });

  final String emojiName;

  /// For `unicode_emoji`, the codepoints in hex joined by `-`;
  /// for `realm_emoji`, the custom emoji's ID.
  final String emojiCode;

  /// `unicode_emoji`, `realm_emoji` or `zulip_extra_emoji`.
  final String reactionType;
  final int userId;

  /// Reactions with the same key show as one chip.
  String get key => '$reactionType:$emojiCode';

  factory Reaction.fromJson(Map<String, dynamic> json) => Reaction(
        emojiName: json['emoji_name'] as String,
        emojiCode: json['emoji_code'] as String,
        reactionType: json['reaction_type'] as String,
        userId: (json['user_id'] as int?) ?? ((json['user'] as Map?)?['id'] as int),
      );
}

/// Which messages a chat screen shows.
sealed class Narrow {
  const Narrow();

  List<Map<String, Object>> toApi();
  bool contains(Message message, int selfUserId);
}

/// A one-on-one or group DM conversation.
class DmNarrow extends Narrow {
  /// [otherUserIds] leaves out our own user, except in a DM with ourselves.
  DmNarrow(Iterable<int> otherUserIds)
      : userIds = List.unmodifiable(otherUserIds.toSet().toList()..sort());

  final List<int> userIds;

  /// The conversation a DM [message] belongs to.
  factory DmNarrow.ofMessage(Message message, int selfUserId) =>
      DmNarrow.ofParticipants(message.dmUserIds!, selfUserId);

  /// The conversation among [userIds], which may include our own user.
  factory DmNarrow.ofParticipants(Iterable<int> userIds, int selfUserId) {
    final others = userIds.where((id) => id != selfUserId);
    return DmNarrow(others.isEmpty ? [selfUserId] : others);
  }

  String get key => userIds.join(',');

  @override
  List<Map<String, Object>> toApi() => [
        {'operator': 'dm', 'operand': userIds},
      ];

  @override
  bool contains(Message message, int selfUserId) =>
      message.isDm && DmNarrow.ofMessage(message, selfUserId).key == key;

  @override
  bool operator ==(Object other) => other is DmNarrow && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// Every topic in a channel.
class ChannelNarrow extends Narrow {
  const ChannelNarrow(this.streamId);

  final int streamId;

  @override
  List<Map<String, Object>> toApi() => [
        {'operator': 'channel', 'operand': streamId},
      ];

  @override
  bool contains(Message message, int selfUserId) => message.streamId == streamId;

  @override
  bool operator ==(Object other) => other is ChannelNarrow && other.streamId == streamId;

  @override
  int get hashCode => streamId.hashCode;
}

/// One topic in a channel.
class TopicNarrow extends Narrow {
  const TopicNarrow(this.streamId, this.topic);

  final int streamId;
  final String topic;

  @override
  List<Map<String, Object>> toApi() => [
        {'operator': 'channel', 'operand': streamId},
        {'operator': 'topic', 'operand': topic},
      ];

  @override
  bool contains(Message message, int selfUserId) =>
      message.streamId == streamId && message.topic?.toLowerCase() == topic.toLowerCase();

  @override
  bool operator ==(Object other) =>
      other is TopicNarrow && other.streamId == streamId && other.topic == topic;

  @override
  int get hashCode => Object.hash(streamId, topic);
}

/// Messages from anywhere picked by one filter: someone's messages, the
/// starred ones, or those a search finds (in one conversation, [within],
/// or everywhere). Read only: nothing is written here.
class FilterNarrow extends Narrow {
  const FilterNarrow.sender(int this.userId) : starred = false, query = null, within = null;
  const FilterNarrow.starred() : userId = null, starred = true, query = null, within = null;
  const FilterNarrow.search(String this.query, {this.within}) : userId = null, starred = false;

  /// Whose messages, for [FilterNarrow.sender].
  final int? userId;

  /// The messages we starred.
  final bool starred;

  /// The words searched for, for [FilterNarrow.search].
  final String? query;

  /// The conversation searched, if not everywhere.
  final Narrow? within;

  bool get isSearch => query != null;

  @override
  List<Map<String, Object>> toApi() => [
        ...?within?.toApi(),
        if (userId case final id?) {'operator': 'sender', 'operand': id},
        if (starred) {'operator': 'is', 'operand': 'starred'},
        if (query case final q?) {'operator': 'search', 'operand': q},
      ];

  /// A search takes no new messages: only the server knows what matches.
  @override
  bool contains(Message message, int selfUserId) =>
      query == null &&
      (userId == null || message.senderId == userId) &&
      (!starred || message.flags.contains('starred'));

  @override
  bool operator ==(Object other) =>
      other is FilterNarrow &&
      other.userId == userId &&
      other.starred == starred &&
      other.query == query &&
      other.within == within;

  @override
  int get hashCode => Object.hash(userId, starred, query, within);
}

/// A channel in the organization, joined or not.
class Channel {
  const Channel({
    required this.streamId,
    required this.name,
    required this.renderedDescription,
    required this.inviteOnly,
    this.description = '',
    this.creatorId,
  });

  final int streamId;
  final String name;
  final String renderedDescription;
  final bool inviteOnly;

  /// The description as written (Markdown), to edit.
  final String description;
  final int? creatorId;

  factory Channel.fromJson(Map<String, dynamic> json) => Channel(
        streamId: json['stream_id'] as int,
        name: json['name'] as String,
        renderedDescription: (json['rendered_description'] as String?) ?? '',
        inviteOnly: (json['invite_only'] as bool?) ?? false,
        description: (json['description'] as String?) ?? '',
        creatorId: json['creator_id'] as int?,
      );
}

class Topic {
  const Topic({required this.name, required this.maxId});

  final String name;
  final int maxId;
}
