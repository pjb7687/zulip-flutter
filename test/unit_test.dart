import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:zulip/api/models.dart';
import 'package:zulip/config/app_config.dart';
import 'package:zulip/config/list_filters.dart';
import 'package:zulip/auth/web_auth.dart';
import 'package:zulip/api/zulip_api.dart';
import 'package:zulip/settings/settings_data.dart';
import 'package:zulip/api/uri_origin.dart';
import 'package:zulip/store/presence.dart';
import 'package:zulip/store/typing.dart';
import 'package:zulip/store/conversation_images.dart';
import 'package:zulip/store/scheduled_messages.dart';
import 'package:zulip/ui/scheduled.dart';
import 'package:zulip/ui/clipboard_files.dart';
import 'package:zulip/ui/compose_suggestions.dart';
import 'package:zulip/ui/content.dart';
import 'package:zulip/ui/chat.dart' show hashEncode;
import 'package:html/parser.dart' as html_parser;
import 'package:zulip/ui/emoji_picker.dart';
import 'package:zulip/ui/friends_tab.dart';
import 'package:zulip/ui/org_chooser.dart' show parseServerUrl;
import 'package:zulip/auth/account.dart';
import 'package:zulip/ui/poll.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

User _user(int id, String name) => User(
      userId: id,
      email: 'u$id@example.com',
      fullName: name,
      avatarUrl: null,
      isBot: false,
      botOwnerId: null,
      isActive: true,
    );

void main() {
  group('friends order', () {
    test('Korean names in 가나다 order, then Latin, then the rest', () {
      final users = [
        _user(1, 'bob'),
        _user(2, '하은'),
        _user(3, 'Alice'),
        _user(4, '김철수'),
        _user(5, '1st'),
        _user(6, '강민'),
        _user(7, '나래'),
      ]..sort(compareNames);
      expect(users.map((u) => u.fullName), ['강민', '김철수', '나래', '하은', 'Alice', 'bob', '1st']);
    });

    test('initials group double consonants with plain ones', () {
      expect(nameInitial('김철수'), 'ㄱ');
      expect(nameInitial('꽃님'), 'ㄱ');
      expect(nameInitial('쌍둥이'), 'ㅅ');
      expect(nameInitial('하은'), 'ㅎ');
      expect(nameInitial('alice'), 'A');
      expect(nameInitial('1st'), '#');
      expect(nameInitial(''), '#');
    });
  });

  group('web login', () {
    const apiKey = 'abcdefghijklmnopqrstuvwxyz012345';
    final otp = generateOtp();

    String encrypt(String key, String pad) {
      final out = StringBuffer();
      for (var i = 0; i < key.length; i++) {
        final p = int.parse(pad.substring(2 * i, 2 * i + 2), radix: 16);
        out.write((key.codeUnitAt(i) ^ p).toRadixString(16).padLeft(2, '0'));
      }
      return out.toString();
    }

    Uri redirect(String scheme) => Uri(
          scheme: scheme,
          host: 'login',
          queryParameters: {
            'realm': 'https://chat.example.com',
            'email': 'me@example.com',
            'user_id': '7',
            'otp_encrypted_api_key': encrypt(apiKey, otp),
          },
        );

    test('decodes the API key sent to the app scheme', () {
      final payload =
          WebAuthPayload.parse(redirect('kr.example.chat'), scheme: 'kr.example.chat', otp: otp);
      expect(payload.apiKey, apiKey);
      expect(payload.email, 'me@example.com');
      expect(payload.userId, 7);
    });

    test('refuses a redirect to another scheme', () {
      expect(
        () => WebAuthPayload.parse(redirect('zulip'), scheme: 'kr.example.chat', otp: otp),
        throwsFormatException,
      );
    });
  });

  test('DM narrows leave out our own user, except with ourselves', () {
    expect(DmNarrow.ofParticipants([3, 1, 2], 1).key, '2,3');
    expect(DmNarrow.ofParticipants([1], 1).key, '1');
  });

  group('message text', () {
    test('flattens HTML to one line, with emoji as characters', () {
      const html = '<p>Hi <strong>there</strong> <span aria-label="wave" class="emoji emoji-1f44b" '
          'role="img" title="wave">:wave:</span><br>\nsecond line</p>\n<ul>\n<li>one</li>\n</ul>';
      expect(plainText(html), 'Hi there 👋 second line one');
      expect(plainText(html, keepLines: true), 'Hi there 👋\nsecond line\none');
    });

    test('an image becomes the placeholder; custom emoji their names', () {
      const html = '<div class="message_inline_image"><a href="/user_uploads/1/a.png">'
          '<img src="/user_uploads/thumbnail/1/a.png/840x560.webp"></a></div>'
          '<p><img alt=":party:" class="emoji" src="/user_avatars/2/emoji/images/3.png"></p>';
      expect(plainText(html, image: 'Photo'), 'Photo :party:');
    });

    test('emoji codes with several codepoints', () {
      expect(emojiCharacters('1f44d'), '👍');
      expect(emojiCharacters('1f468-200d-1f4bb'), '👨‍💻');
      expect(emojiCharacters('zulip'), isNull);
    });
  });

  test('reactions from a message and from an event', () {
    final fromMessage = Reaction.fromJson(
        {'emoji_name': '+1', 'emoji_code': '1f44d', 'reaction_type': 'unicode_emoji', 'user_id': 5});
    final fromEvent = Reaction.fromJson({
      'emoji_name': '+1',
      'emoji_code': '1f44d',
      'reaction_type': 'unicode_emoji',
      'user_id': 5,
      'message_id': 10,
      'op': 'add',
    });
    expect(fromMessage.key, fromEvent.key);
    expect(fromEvent.userId, 5);
  });

  group('typing', () {
    Map<String, dynamic> dm(String op, int sender, List<int> recipients) => {
          'type': 'typing',
          'op': op,
          'message_type': 'direct',
          'sender': {'user_id': sender},
          'recipients': [for (final id in recipients) {'user_id': id}],
        };
    Map<String, dynamic> topic(String op, int sender, String name) => {
          'type': 'typing',
          'op': op,
          'message_type': 'stream',
          'sender': {'user_id': sender},
          'stream_id': 9,
          'topic': name,
        };

    test('start and stop in a DM, and not our own', () {
      final typing = TypingStatus(selfUserId: 1);
      addTearDown(typing.dispose);
      var notified = 0;
      typing.addListener(() => notified++);
      typing.handleEvent(dm('start', 2, [1, 2]));
      typing.handleEvent(dm('start', 2, [1, 2]));
      typing.handleEvent(dm('start', 1, [1, 2]));
      expect(typing.typistsIn(DmNarrow([2])), [2]);
      expect(notified, 1);
      typing.handleEvent(dm('stop', 2, [1, 2]));
      expect(typing.typistsIn(DmNarrow([2])), isEmpty);
      expect(notified, 2);
    });

    test('a channel shows who types in any of its topics', () {
      final typing = TypingStatus(selfUserId: 1);
      addTearDown(typing.dispose);
      typing.handleEvent(topic('start', 2, 'Lunch'));
      typing.handleEvent(topic('start', 3, 'news'));
      expect(typing.typistsIn(const TopicNarrow(9, 'lunch')), [2]);
      expect(typing.typistsIn(const ChannelNarrow(9))..sort(), [2, 3]);
      expect(typing.typistsIn(const ChannelNarrow(8)), isEmpty);
    });
  });

  group('poll', () {
    Message pollMessageWith(List<(int, String)> events) => Message.fromJson({
          'id': 1, 'sender_id': 10, 'sender_full_name': 'A', 'avatar_url': null, 'timestamp': 0,
          'content': '<p>/poll Lunch?</p>', 'type': 'stream', 'stream_id': 3, 'subject': 't',
          'flags': <String>[], 'reactions': <Object>[],
          'submessages': [
            {'id': 1, 'sender_id': 10, 'msg_type': 'widget',
             'content': '{"widget_type":"poll","extra_data":{"question":"Lunch?","options":["Rice","Noodles"]}}'},
            for (final (i, (sender, content)) in events.indexed)
              {'id': i + 2, 'sender_id': sender, 'msg_type': 'widget', 'content': content},
          ],
        });

    test('counts votes, takes them back, and adds options', () {
      final poll = PollData.of(pollMessageWith([
        (20, '{"type":"vote","key":"canned,0","vote":1}'),
        (30, '{"type":"vote","key":"canned,0","vote":1}'),
        (30, '{"type":"vote","key":"canned,0","vote":-1}'),
        (30, '{"type":"vote","key":"canned,1","vote":1}'),
        (20, '{"type":"new_option","idx":1,"option":"Bread"}'),
        (20, '{"type":"new_option","idx":2,"option":"Rice"}'),
        (30, '{"type":"vote","key":"20,1","vote":1}'),
        (30, '{"type":"question","question":"Not yours"}'),
        (10, '{"type":"question","question":"Dinner?"}'),
      ]), 20)!;
      expect(poll.question, 'Dinner?');
      expect([for (final o in poll.options.values) o.text], ['Rice', 'Noodles', 'Bread']);
      expect(poll.options['canned,0']!.voters, {20});
      expect(poll.options['canned,1']!.voters, {30});
      expect(poll.options['20,1']!.voters, {30});
      expect(poll.nextIdx, 2);
    });

    test('is null for an ordinary message', () {
      final m = pollMessageWith([])..submessages = [];
      expect(PollData.of(m, 1), isNull);
    });

    test('message to start one', () {
      expect(pollMessage(' Lunch? ', ['Rice', ' ', 'Noodles ']), '/poll Lunch?\nRice\nNoodles');
    });
  });

  test('originOrNull: null for links without an origin, where Uri.origin throws', () {
    expect(Uri.parse('https://chat.example.com/a?b').originOrNull, 'https://chat.example.com');
    expect(Uri.parse('mailto:someone@example.com').originOrNull, isNull);
    expect(Uri.parse('#narrow/channel/1-general').originOrNull, isNull);
    expect(Uri.parse('/user_uploads/1/a.png').originOrNull, isNull);
  });

  test('presence: active, then away, then offline as time passes', () {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final presence = Presence(ZulipApi(realmUrl: Uri.parse('https://example.com')))
      ..applyInitial({
        'server_presence_offline_threshold_seconds': 140,
        'presences': {
          '1': {'active_timestamp': now - 30, 'idle_timestamp': now - 30},
          '2': {'active_timestamp': now - 600, 'idle_timestamp': now - 60},
          '3': {'active_timestamp': now - 600, 'idle_timestamp': now - 600},
        },
      });
    expect(presence.status(1), PresenceStatus.active);
    expect(presence.status(2), PresenceStatus.idle);
    expect(presence.status(3), PresenceStatus.offline);
    expect(presence.status(4), PresenceStatus.offline);
    presence.handleEvent({
      'presences': {'3': {'active_timestamp': now, 'idle_timestamp': now}},
    });
    expect(presence.status(3), PresenceStatus.active);
  });

  group('organizations', () {
    test('web logins come back to zulip://', () {
      expect(AppConfig.loginScheme, 'zulip');
    });

    test('a typed server address becomes the server\'s origin', () {
      expect(parseServerUrl('chat.zulip.org'), Uri.parse('https://chat.zulip.org'));
      expect(parseServerUrl(' https://chat.zulip.org/#narrow/stream/1 '), Uri.parse('https://chat.zulip.org'));
      expect(parseServerUrl('http://localhost:9991/login/'), Uri.parse('http://localhost:9991'));
      expect(parseServerUrl(''), isNull);
      expect(parseServerUrl('not a server'), isNull);
      expect(parseServerUrl('ftp://chat.zulip.org'), isNull);
    });

    test('server settings give the organization\'s own address', () {
      expect(ServerSettings.fromJson({'realm_url': 'https://a.zulipchat.com'}).realmUrl, Uri.parse('https://a.zulipchat.com'));
      // Before Zulip 9.0 (feature level 257) the key was realm_uri.
      expect(ServerSettings.fromJson({'realm_uri': 'https://b.org'}).realmUrl, Uri.parse('https://b.org'));
      expect(ServerSettings.fromJson({}).realmUrl, isNull);
    });

    test('an account keeps its organization name and is one per user per server', () {
      const a = Account(realmUrl: 'https://a.org', email: 'x@a.org', apiKey: 'k', userId: 7, realmName: 'A');
      final back = Account.fromJson(a.toJson());
      expect(back.realmName, 'A');
      expect(back.key, a.key);
      expect(a.copyWith(apiKey: 'k2').key, a.key);
      expect(Account.fromJson({'realmUrl': 'https://a.org', 'email': 'x', 'apiKey': 'k', 'userId': 7}).realmName, isNull);
    });
  });

  group('email', () {
    test('shows the real address, never a made-up one', () {
      expect(visibleEmailOf('a@pusan.ac.kr', 'user12@chat.example.org'), 'a@pusan.ac.kr');
      expect(visibleEmailOf(null, 'user12@chat.example.org'), isNull);
      expect(visibleEmailOf(null, 'b@pusan.ac.kr'), 'b@pusan.ac.kr');
      final user = User.fromJson({
        'user_id': 12,
        'email': 'user12@chat.example.org',
        'delivery_email': 'c@pusan.ac.kr',
        'full_name': 'C',
      });
      expect(user.visibleEmail, 'c@pusan.ac.kr');
      expect(user.copyWith(setDeliveryEmail: true).visibleEmail, isNull);
    });
  });

  group('topics policy', () {
    test('a channel keeps its own policy and its changes', () {
      final sub = Subscription.fromJson({'stream_id': 1, 'name': 'x', 'topics_policy': 'empty_topic_only'});
      expect(sub.topicsPolicy, 'empty_topic_only');
      expect(sub.withProperty('topics_policy', 'disable_empty_topic').topicsPolicy, 'disable_empty_topic');
      expect(Subscription.fromJson({'stream_id': 1, 'name': 'x'}).topicsPolicy, 'inherit');
    });
  });

  group('settings', () {
    SettingsData load() => SettingsData(ZulipApi(realmUrl: Uri.parse('https://example.com')), 5)
      ..applyInitial({
        'user_settings': {'twenty_four_hour_time': false, 'color_scheme': 1},
        'realm_name': 'Lab',
        'realm_can_add_custom_emoji_group': 11,
        'realm_can_invite_users_group': {'direct_members': [7], 'direct_subgroups': [12]},
        'realm_users': [
          {'user_id': 5, 'full_name': 'Me', 'email': 'me@x', 'role': 400},
          {'user_id': 7, 'full_name': 'Admin', 'email': 'a@x', 'role': 200},
        ],
        'realm_user_groups': [
          {'id': 10, 'name': 'role:administrators', 'is_system_group': true, 'members': [7], 'direct_subgroup_ids': []},
          {'id': 11, 'name': 'role:members', 'is_system_group': true, 'members': [], 'direct_subgroup_ids': [10, 13]},
          {'id': 12, 'name': 'Lab', 'is_system_group': false, 'members': [], 'direct_subgroup_ids': [13]},
          {'id': 13, 'name': 'Students', 'is_system_group': false, 'members': [5], 'direct_subgroup_ids': [11]},
        ],
      });

    test('reads the register response', () {
      final data = load();
      expect(data.realm['name'], 'Lab');
      expect(data.user['twenty_four_hour_time'], false);
      expect(data.isAdmin, isFalse);
      expect(data.canEdit(SettingTarget.user, 'color_scheme'), isTrue);
      expect(data.canEdit(SettingTarget.realm, 'name'), isFalse);
    });

    test('group settings resolve subgroups, without looping on cycles', () {
      final data = load();
      expect(data.can('can_add_custom_emoji_group'), isTrue);
      expect(data.can('can_invite_users_group'), isTrue);
      expect(data.isInGroupSetting(10, 5), isFalse);
      expect(data.isInGroupSetting({'direct_members': [7], 'direct_subgroups': []}, 5), isFalse);
    });

    test('events keep it current', () {
      final data = load();
      data.handleEvent({'type': 'user_settings', 'op': 'update', 'property': 'twenty_four_hour_time', 'value': true});
      data.handleEvent({'type': 'realm', 'op': 'update_dict', 'property': 'default', 'data': {'name': 'BMI'}});
      data.handleEvent({'type': 'realm_user', 'op': 'update', 'person': {'user_id': 5, 'role': 200}});
      data.handleEvent({'type': 'user_group', 'op': 'remove_members', 'group_id': 13, 'user_ids': [5]});
      data.handleEvent({'type': 'user_status', 'user_id': 5, 'status_text': 'In the lab', 'emoji_name': '', 'emoji_code': '', 'reaction_type': 'unicode_emoji'});
      data.handleEvent({'type': 'user_topic', 'stream_id': 1, 'topic_name': 'x', 'last_updated': 1, 'visibility_policy': 3});
      expect(data.user['twenty_four_hour_time'], true);
      expect(data.realm['name'], 'BMI');
      expect(data.isAdmin, isTrue);
      expect(data.can('can_add_custom_emoji_group'), isFalse);
      expect(data.statuses[5], {'status_text': 'In the lab'});
      expect(data.userTopics.single['visibility_policy'], 3);
      data.handleEvent({'type': 'user_topic', 'stream_id': 1, 'topic_name': 'X', 'last_updated': 2, 'visibility_policy': 0});
      expect(data.userTopics, isEmpty);
    });
  });

  test('a link keeps its style and is tappable on every piece of its text', () {
    final recognizer = TapGestureRecognizer();
    const style = TextStyle(decoration: TextDecoration.underline);
    final span = linkSpan([
      const TextSpan(text: 'release '),
      const TextSpan(text: 'blog', style: TextStyle(fontWeight: FontWeight.w700)),
    ], style, recognizer);
    expect(span.style, style);
    final pieces = <TextSpan>[];
    span.visitChildren((s) {
      if (s is TextSpan && s.text != null) pieces.add(s);
      return true;
    });
    expect(pieces.map((s) => s.text), ['release ', 'blog']);
    expect(pieces.every((s) => identical(s.recognizer, recognizer)), isTrue);
    recognizer.dispose();
  });

  test('pasted content without a name is named by the time and its type', () {
    final at = DateTime(2026, 12, 19, 21, 5, 9);
    expect(pastedName('image/png', at), 'pasted-20261219-210509.png');
    expect(pastedName('image/jpeg', at), 'pasted-20261219-210509.jpg');
    expect(pastedName('application/pdf', at), 'pasted-20261219-210509.pdf');
    expect(pastedName(null, at), 'pasted-20261219-210509.bin');
  });

  test('pasted bytes keep their name, which the upload needs', () async {
    // XFile.fromData ignores `name` off the web; the path carries it.
    final file = XFile.fromData(Uint8List.fromList([1, 2, 3]), path: 'pasted.png', name: 'pasted.png');
    expect(file.name, 'pasted.png');
    expect(await file.length(), 3);
    expect(await file.openRead().expand((chunk) => chunk).toList(), [1, 2, 3]);
  });

  test('a message\'s pictures: inline previews and pictures in the text, in order, not YouTube or ones still loading', () {
    final message = Message.fromJson({
      'id': 7, 'sender_id': 10, 'sender_full_name': 'A', 'avatar_url': null, 'timestamp': 0,
      'type': 'private', 'display_recipient': <Object>[], 'flags': <String>[], 'reactions': <Object>[],
      'content': '<p>look</p>'
          '<div class="message_inline_image"><a href="/user_uploads/1/a/one.png">'
          '<img src="/user_uploads/thumbnail/1/a/one.png/840x560.webp"></a></div>'
          '<div class="youtube-video message_inline_image"><a href="https://youtu.be/x">'
          '<img src="https://i.ytimg.com/vi/x/default.jpg"></a></div>'
          '<div class="message_inline_image"><a href="/user_uploads/1/b/two.png">'
          '<img class="image-loading-placeholder" src="/static/loading.png"></a></div>'
          '<div class="message_inline_image"><a href="/user_uploads/1/c/three.jpg">'
          '<img src="/user_uploads/thumbnail/1/c/three.jpg/840x560.webp"></a></div>'
          // `![...](...)`: in the text, the original at data-original-src.
          '<p><img class="inline-image" data-original-src="/user_uploads/1/d/four.png"'
          ' src="/user_uploads/thumbnail/1/d/four.png/840x560.webp"> and '
          '<img class="inline-image image-loading-placeholder" data-original-src="/user_uploads/1/e/five.png"'
          ' src="/static/images/loading/loader-black.svg"></p>',
    });
    final images = imagesOf(message, Uri.parse('https://chat.example.org').resolve);
    expect([for (final i in images) i.full.path],
        ['/user_uploads/1/a/one.png', '/user_uploads/1/c/three.jpg', '/user_uploads/1/d/four.png']);
    expect(images.last.thumb.path, '/user_uploads/thumbnail/1/d/four.png/840x560.webp');
    expect(images.first.thumb.path, '/user_uploads/thumbnail/1/a/one.png/840x560.webp');
    expect(images.every((i) => i.messageId == 7 && i.sender == 'A'), isTrue);
  });

  test('scheduled messages follow their events, soonest first', () {
    final scheduled = ScheduledMessages();
    Map<String, dynamic> stream(int id, int at, {String topic = 'plans'}) => {
          'scheduled_message_id': id,
          'type': 'stream',
          'to': 7,
          'topic': topic,
          'content': 'hi $id',
          'rendered_content': '<p>hi $id</p>',
          'scheduled_delivery_timestamp': at,
          'failed': false,
        };
    scheduled.load([
      stream(1, 2000),
      {
        'scheduled_message_id': 2,
        'type': 'private',
        'to': [5, 9],
        'content': 'dm',
        'rendered_content': '<p>dm</p>',
        'scheduled_delivery_timestamp': 1000,
        'failed': true,
      },
    ]);
    expect(scheduled.all.map((m) => m.id), [2, 1]);
    expect(scheduled.all.first.narrow, DmNarrow([9, 5]));
    expect(scheduled.all.first.failed, isTrue);

    scheduled.handleEvent({'type': 'scheduled_messages', 'op': 'add', 'scheduled_messages': [stream(3, 500, topic: 'other')]});
    expect(scheduled.all.map((m) => m.id), [3, 2, 1]);
    scheduled.handleEvent({'type': 'scheduled_messages', 'op': 'update', 'scheduled_message': stream(3, 3000, topic: 'other')});
    expect(scheduled.all.map((m) => m.id), [2, 1, 3]);

    expect(scheduled.inNarrow(const ChannelNarrow(7)).map((m) => m.id), [1, 3]);
    expect(scheduled.inNarrow(const TopicNarrow(7, 'Plans')).map((m) => m.id), [1]);
    expect(scheduled.inNarrow(DmNarrow([5, 9])).map((m) => m.id), [2]);

    scheduled.handleEvent({'type': 'scheduled_messages', 'op': 'remove', 'scheduled_message_id': 2});
    expect(scheduled.all.map((m) => m.id), [1, 3]);
  });

  test('schedule presets are later than now and next Monday is after tomorrow', () {
    // Sunday 2026-12-20 at 15:00: 9 am today has passed; tomorrow is
    // Monday, so "Monday" means the one after.
    final sunday = DateTime(2026, 12, 20, 15);
    expect(schedulePresets(sunday), [
      DateTime(2026, 12, 20, 16),
      DateTime(2026, 12, 21, 9),
      DateTime(2026, 12, 21, 16),
      DateTime(2026, 12, 28, 9),
    ]);
    // Wednesday morning: next Monday is five days on.
    final wednesday = DateTime(2026, 12, 23, 8);
    expect(schedulePresets(wednesday).first, DateTime(2026, 12, 23, 9));
    expect(schedulePresets(wednesday).last, DateTime(2026, 12, 28, 9));
    // Right before 4 pm, 4 pm is left out.
    expect(schedulePresets(DateTime(2026, 12, 23, 15, 57)).first, DateTime(2026, 12, 24, 9));
  });

  test('people filters read back as kept', () {
    for (final f in [PeopleFilter.everyone, PeopleFilter.members, PeopleFilter.guests, PeopleFilter.deactivated,
        PeopleFilter.group(12)]) {
      expect(PeopleFilter.parse(f.name), f);
    }
    expect(PeopleFilter.parse('group:12').groupId, 12);
    expect(PeopleFilter.parse(null), PeopleFilter.everyone);
    expect(PeopleFilter.parse('group:x'), PeopleFilter.everyone);
    expect(PeopleFilter.parse('bots'), PeopleFilter.everyone);
  });

  test('@ and / open completions only where they start something', () {
    SuggestionTrigger? at(String text) => suggestionTrigger(text, text.length);
    expect(at('@'), (start: 0, query: '', command: false, channel: false));
    expect(at('hi @jeo'), (start: 3, query: 'jeo', command: false, channel: false));
    expect(at('hi @Jeongbin P'), (start: 3, query: 'Jeongbin P', command: false, channel: false));
    expect(at('mail me@example.com'), isNull);
    expect(at('hi @**Jeongbin Park** '), isNull);
    expect(at('hi @a  '), isNull);
    expect(at('hi @a\nb'), isNull);
    expect(at('/'), (start: 0, query: '', command: true, channel: false));
    expect(at('/po'), (start: 0, query: 'po', command: true, channel: false));
    expect(at('a /po'), isNull);
    expect(at('/poll '), isNull);
    expect(at('see #gen'), (start: 4, query: 'gen', command: false, channel: true));
    expect(at('issue#12'), isNull);
    expect(at('see #**general** '), isNull);
    // Only up to the cursor.
    expect(suggestionTrigger('hi @jeo there', 7), (start: 3, query: 'jeo', command: false, channel: false));
  });

  test('mentions name the user, with the ID when the name is shared', () {
    expect(userMention('Jeongbin Park', 7, duplicate: false), '@**Jeongbin Park** ');
    expect(userMention('Jeongbin Park', 7, duplicate: true), '@**Jeongbin Park|7** ');
    expect(groupMention('students'), '@*students* ');
  });

  test('message links encode as Zulip does', () {
    expect(hashEncode('a b.c(d)'), 'a.20b.2Ec.28d.29');
    expect(hashEncode('5-일반'), '5-.EC.9D.BC.EB.B0.98');
  });

  test('a HEIC picture opens at the web copy', () {
    final img = html_parser.parseFragment(
      '<img src="/user_uploads/thumbnail/2/ab/x/IMG.heic/840x560.webp" data-transcoded-image="4032x3024.webp">',
    ).querySelector('img')!;
    expect(fullImageSrc(img, '/user_uploads/2/ab/x/IMG.heic'), '/user_uploads/thumbnail/2/ab/x/IMG.heic/4032x3024.webp');
    final plain = html_parser.parseFragment('<img src="/t/840x560.webp">').querySelector('img')!;
    expect(fullImageSrc(plain, '/o.jpg'), '/o.jpg');
  });

  group('network', () {
    test('a request the network drops is asked again; a message sent is not', () async {
      var gets = 0;
      var posts = 0;
      final api = ZulipApi(
        realmUrl: Uri.parse('https://example.com'),
        client: MockClient((request) async {
          if (request.method == 'GET') {
            if (++gets == 1) throw http.ClientException('net::ERR_NETWORK_CHANGED', request.url);
          } else {
            posts++;
            throw http.ClientException('net::ERR_NETWORK_CHANGED', request.url);
          }
          return http.Response('{"result":"success","msg":""}', 200);
        }),
      );
      await api.get('users/me');
      expect(gets, 2);
      await expectLater(api.sendMessage(DmNarrow([2]), 'hi'), throwsA(isA<http.ClientException>()));
      expect(posts, 1);
      expect(ZulipApi.isDropped(ZulipApiException(400, 'BAD_REQUEST', '')), isFalse);
    });
  });

  test('a search looks in its conversation, or everywhere', () {
    expect(const FilterNarrow.search('회의').toApi(), [
      {'operator': 'search', 'operand': '회의'},
    ]);
    expect(FilterNarrow.search('회의', within: DmNarrow([7])).toApi(), [
      {'operator': 'dm', 'operand': [7]},
      {'operator': 'search', 'operand': '회의'},
    ]);
    expect(FilterNarrow.search('a', within: const ChannelNarrow(3)), FilterNarrow.search('a', within: const ChannelNarrow(3)));
  });
}
