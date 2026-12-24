// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get tabFriends => 'People';

  @override
  String get tabChats => 'Chats';

  @override
  String get tabChannels => 'Channels';

  @override
  String get tabMore => 'More';

  @override
  String get searchHint => 'Search';

  @override
  String get loginEmail => 'Email';

  @override
  String get loginUsername => 'Username';

  @override
  String get loginPassword => 'Password';

  @override
  String get loginButton => 'Log in';

  @override
  String loginWith(String method) {
    return 'Log in with $method';
  }

  @override
  String get loginOr => 'or';

  @override
  String loginFailed(String error) {
    return 'Couldn\'t log in: $error';
  }

  @override
  String get loginNoMethods =>
      'This server has no login method this app supports.';

  @override
  String serverUnreachable(String server) {
    return 'Couldn\'t reach $server.';
  }

  @override
  String get serverNotConfigured => 'This app has no server set up.';

  @override
  String get retry => 'Retry';

  @override
  String get noChats => 'No conversations yet.';

  @override
  String get noChannels => 'You haven\'t joined any channels.';

  @override
  String get noTopics => 'No topics yet.';

  @override
  String get noFriends => 'No one here yet.';

  @override
  String get cancel => 'Cancel';

  @override
  String get start => 'Start';

  @override
  String get messageHint => 'Message';

  @override
  String sendFailed(String error) {
    return 'Couldn\'t send the message: $error';
  }

  @override
  String get loadFailed => 'Couldn\'t load';

  @override
  String get noMessages => 'No messages yet.';

  @override
  String aboutVersion(String version, int build) {
    return 'Version $version ($build)';
  }

  @override
  String get close => 'Close';

  @override
  String get about => 'About this app';

  @override
  String get openSourceLicenses => 'Open source licenses';

  @override
  String get aboutBasedOnZulip =>
      'Built on Zulip, open source under the Apache License 2.0.';

  @override
  String get logout => 'Log out';

  @override
  String logoutConfirm(String realm) {
    return 'Log out of $realm?';
  }

  @override
  String get yesterday => 'Yesterday';

  @override
  String get notesToSelf => 'Notes to self';

  @override
  String get reconnecting => 'Reconnecting…';

  @override
  String get unknownUser => 'Unknown user';

  @override
  String get noChatsDetail => 'Start one from the People tab.';

  @override
  String get noMessagesDetail => 'Send the first message.';

  @override
  String get noSearchResults => 'No results.';

  @override
  String get searchMessages => 'Search messages';

  @override
  String searchIn(String name) {
    return 'Search in $name';
  }

  @override
  String get searchMessagesPrompt => 'Type the words to find.';

  @override
  String get searchMessagesDetail =>
      'Every message with them is found, newest at the bottom.';

  @override
  String get searchClose => 'Close search';

  @override
  String get searchScopeAll => 'All conversations';

  @override
  String get searchScopeRemove => 'Search all conversations';

  @override
  String get sendMessage => 'Message';

  @override
  String get send => 'Send';

  @override
  String get generalChat => 'general chat';

  @override
  String get photo => 'Photo';

  @override
  String get spoiler => 'Spoiler';

  @override
  String get edited => 'edited';

  @override
  String reactedWith(String names, String emoji) {
    return '$names reacted with $emoji';
  }

  @override
  String get copySelection => 'Copy selection';

  @override
  String get copyText => 'Copy text';

  @override
  String get copied => 'Copied.';

  @override
  String reactionFailed(String error) {
    return 'Couldn\'t react: $error';
  }

  @override
  String get sectionDesktop => 'Desktop';

  @override
  String get notifyWhileActive => 'Notify while in use';

  @override
  String get notifyWhileActiveSubtitle =>
      'When off, notifies only while in the tray or another window is in use.';

  @override
  String get closeToTray => 'Close to the tray';

  @override
  String get closeToTraySubtitle =>
      'Keeps running in the tray, with notifications, after the window closes.';

  @override
  String get startWithWindows => 'Start with Windows';

  @override
  String get startWithWindowsSubtitle =>
      'Starts in the tray when the computer starts.';

  @override
  String get startAtLogin => 'Open at login';

  @override
  String get startAtLoginSubtitle => 'Starts in the tray when you log in.';

  @override
  String get startAtLoginSubtitleMac =>
      'Starts in the menu bar when you log in to your Mac.';

  @override
  String get closeToMenuBar => 'Close to the menu bar';

  @override
  String get closeToMenuBarSubtitle =>
      'Keeps running in the menu bar, with notifications, after the window closes.';

  @override
  String get macNotificationSettings => 'macOS notification settings';

  @override
  String get desktopNotifications => 'New message notifications';

  @override
  String get desktopNotificationsSubtitle =>
      'Shows direct messages and mentions as notifications.';

  @override
  String get windowsNotificationSettings => 'Windows notification settings';

  @override
  String get trayOpen => 'Open';

  @override
  String get trayQuit => 'Quit';

  @override
  String get sectionApp => 'App';

  @override
  String get loginTagline => 'Where we talk together';

  @override
  String get newChat => 'New chat';

  @override
  String get selectPeople => 'People to talk with';

  @override
  String get startChat => 'Start chat';

  @override
  String startGroupChat(int count) {
    return 'Start group chat ($count)';
  }

  @override
  String get newChannel => 'Create a channel';

  @override
  String get newChannelSubtitle => 'A place to talk about one subject';

  @override
  String get browseChannels => 'Browse channels';

  @override
  String get browseChannelsSubtitle => 'Find and join other channels';

  @override
  String get channelMenu => 'Channel menu';

  @override
  String get channelName => 'Channel name';

  @override
  String get channelNameHint => 'e.g. Lab news';

  @override
  String get channelDescription => 'Change description';

  @override
  String get channelDescriptionHint => 'What is this channel about?';

  @override
  String get channelVisibility => 'Who can see it';

  @override
  String get channelPublic => 'Public';

  @override
  String get channelPublicDetail =>
      'Anyone in the organization can find and join it';

  @override
  String get channelPrivate => 'Private';

  @override
  String get channelPrivateDetail => 'Only people who are added can see it';

  @override
  String get channelMakeDefault => 'Make it a default channel';

  @override
  String get channelMakeDefaultDetail =>
      'New members join this channel automatically.';

  @override
  String get create => 'Create';

  @override
  String createFailed(String error) {
    return 'Couldn\'t create it: $error';
  }

  @override
  String get channelCreated => 'Channel created.';

  @override
  String channelExists(String name) {
    return 'You\'re already in a channel named $name.';
  }

  @override
  String get join => 'Join';

  @override
  String get joined => 'Joined';

  @override
  String joinFailed(String error) {
    return 'Couldn\'t join: $error';
  }

  @override
  String get noOtherChannels => 'No channels to show.';

  @override
  String get leave => 'Leave';

  @override
  String get leaveChannel => 'Leave channel';

  @override
  String leaveChannelConfirm(String channel) {
    return 'Leave #$channel?';
  }

  @override
  String get leaveChannelDetail =>
      'You can rejoin any time from Browse channels.';

  @override
  String get leaveChannelPrivateDetail =>
      'This channel is private: you\'ll need to be added again to come back.';

  @override
  String get archive => 'Archive';

  @override
  String get channelFilter => 'Channels to show';

  @override
  String get channelFilterRecent => 'Active in the last 3 months';

  @override
  String get channelFilterUnread => 'With unread messages';

  @override
  String get channelFilterAll => 'All channels';

  @override
  String channelFilterShowHidden(int count) {
    return 'Show $count hidden channels';
  }

  @override
  String get deleteChannel => 'Archive channel';

  @override
  String deleteChannelConfirm(String channel) {
    return 'Archive #$channel?';
  }

  @override
  String get deleteChannelDetail =>
      'It disappears for everyone. Administrators can restore archived channels.';

  @override
  String get delete => 'Delete';

  @override
  String actionFailed(String error) {
    return 'Couldn\'t do that: $error';
  }

  @override
  String get topicHint => 'Topic';

  @override
  String get allTopics => 'All';

  @override
  String typingOne(String name) {
    return '$name is typing';
  }

  @override
  String typingTwo(String first, String second) {
    return '$first and $second are typing';
  }

  @override
  String get typingMany => 'Several people are typing';

  @override
  String get typing => 'typing';

  @override
  String get next => 'Continue';

  @override
  String get save => 'Save';

  @override
  String get notificationChannelMessages => 'Messages';

  @override
  String get notificationChannelMessagesDescription =>
      'New messages in your chats and channels';

  @override
  String get notificationSelf => 'Me';

  @override
  String get notificationTestTitle => 'Notifications work';

  @override
  String notificationTestBody(String server) {
    return 'This is a test notification from $server.';
  }

  @override
  String notificationNewMessages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new messages',
      one: '1 new message',
    );
    return '$_temp0';
  }

  @override
  String get topicChoose => 'Choose a topic';

  @override
  String get topicSearchHint => 'Find a topic or name a new one';

  @override
  String topicCreate(String name) {
    return 'Start new topic \"$name\"';
  }

  @override
  String get topicsTitle => 'Topics';

  @override
  String get emoji => 'Emoji';

  @override
  String get emojiSearchHint => 'Search emoji';

  @override
  String get emojiMore => 'More emoji';

  @override
  String get emojiRecent => 'Recent';

  @override
  String get emojiCustom => 'Custom';

  @override
  String get emojiSmileys => 'Smileys & emotion';

  @override
  String get emojiPeople => 'People & body';

  @override
  String get emojiAnimals => 'Animals & nature';

  @override
  String get emojiFood => 'Food & drink';

  @override
  String get emojiActivities => 'Activities';

  @override
  String get emojiTravel => 'Travel & places';

  @override
  String get emojiObjects => 'Objects';

  @override
  String get emojiSymbols => 'Symbols';

  @override
  String get emojiFlags => 'Flags';

  @override
  String get attach => 'Attach';

  @override
  String get attachPhoto => 'Photo';

  @override
  String get attachCamera => 'Camera';

  @override
  String get attachFile => 'File';

  @override
  String get attachPoll => 'Poll';

  @override
  String get attachVideoCall => 'Video call';

  @override
  String get attachVoiceCall => 'Voice call';

  @override
  String uploading(String name) {
    return 'Uploading $name…';
  }

  @override
  String get dropFiles => 'Drop files here to upload them';

  @override
  String get dropNoFolders =>
      'Folders can\'t be uploaded. Drop the files in them.';

  @override
  String uploadFailed(String name, String error) {
    return 'Couldn\'t upload $name: $error';
  }

  @override
  String uploadTooBig(String name, int limit) {
    return '$name is over the $limit MB limit.';
  }

  @override
  String get pollCreateTitle => 'New poll';

  @override
  String get pollQuestion => 'Question';

  @override
  String pollOption(int number) {
    return 'Option $number';
  }

  @override
  String get pollAddOption => 'Add option';

  @override
  String get pollCreate => 'Create';

  @override
  String get pollNewOptionHint => 'Add an option';

  @override
  String pollVoters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count votes',
      zero: 'No votes',
    );
    return '$_temp0';
  }

  @override
  String get callVideoLink => 'Join video call.';

  @override
  String get callVoiceLink => 'Join voice call.';

  @override
  String get callVideo => 'Video call';

  @override
  String get callVoice => 'Voice call';

  @override
  String get callJoin => 'Join';

  @override
  String get editMessage => 'Edit';

  @override
  String get editMessageTitle => 'Edit message';

  @override
  String get deleteMessageConfirm => 'Delete this message?';

  @override
  String get deleteMessageDetail =>
      'It will disappear for everyone in the conversation.';

  @override
  String get presenceActive => 'Online';

  @override
  String get presenceIdle => 'Away';

  @override
  String get sectionSettings => 'Settings';

  @override
  String get personalSettings => 'Personal settings';

  @override
  String get personalSettingsSubtitle => 'Profile, notifications, preferences';

  @override
  String get organizationSettings => 'Manage organization';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'Use system setting';

  @override
  String get topicShowOnly => 'Show only this topic';

  @override
  String get topicDelete => 'Delete topic';

  @override
  String topicDeleteConfirm(String topic) {
    return 'Delete the topic \"$topic\"?';
  }

  @override
  String get topicDeleteDetail =>
      'All messages in this topic will be deleted. This can\'t be undone.';

  @override
  String get topicDeleted => 'Topic deleted';

  @override
  String get topicMute => 'Mute topic';

  @override
  String get topicUnmute => 'Unmute topic';

  @override
  String get topicFollow => 'Follow topic';

  @override
  String get topicUnfollow => 'Unfollow topic';

  @override
  String get orgChooseTagline => 'Enter your Zulip organization\'s address.';

  @override
  String get orgChooseOther => 'Use another server';

  @override
  String get paneNothingOpenChannel => 'Pick a channel from the list.';

  @override
  String get paneNothingOpen => 'Pick a conversation from the list.';

  @override
  String get orgSwitch => 'Switch';

  @override
  String get orgsTitle => 'Organizations';

  @override
  String get orgCurrent => 'In use';

  @override
  String get moveTitle => 'Move messages';

  @override
  String moveFrom(String topic) {
    return 'From: $topic';
  }

  @override
  String get moveScopeOne => 'This message';

  @override
  String get moveScopeRange => 'A range';

  @override
  String get moveScopeAll => 'Whole topic';

  @override
  String get moveRangeStart => 'From';

  @override
  String get moveRangeEnd => 'To';

  @override
  String moveRangeCount(int count) {
    return '$count messages';
  }

  @override
  String get moveTargetHint => 'Topic to move to';

  @override
  String get moveExistingHint =>
      'Type a new topic, or pick one below to merge into it.';

  @override
  String get moveMergeNote =>
      'This topic exists. The messages will be merged into it.';

  @override
  String get moveAction => 'Move';

  @override
  String get moveMergeAction => 'Merge';

  @override
  String moveProgress(int count) {
    return 'Moving $count messages…';
  }

  @override
  String moveDone(String topic) {
    return 'Moved to $topic';
  }

  @override
  String get topicMove => 'Move or merge';

  @override
  String get messageMove => 'Move to another topic';

  @override
  String get textSize => 'Text size';

  @override
  String get imageCopy => 'Copy image';

  @override
  String get imageSave => 'Save';

  @override
  String get imageDownload => 'Download';

  @override
  String get imageDownloaded => 'Saved to your Downloads folder.';

  @override
  String get imageCopied => 'Image copied.';

  @override
  String get imageSaved => 'Saved to your photos.';

  @override
  String get imageSaveDenied => 'No permission to save to your photos.';

  @override
  String get channelAddMembers => 'Add members';

  @override
  String channelAddMembersAction(int count) {
    return 'Add $count';
  }

  @override
  String channelMembersAdded(int count) {
    return 'Added $count to the channel.';
  }

  @override
  String get channelAddMembersNone =>
      'No one left to add: everyone is already in this channel.';

  @override
  String get channelMembers => 'Members';

  @override
  String channelMembersCount(int count) {
    return 'Members ($count)';
  }

  @override
  String get channelMembersSubtitle =>
      'Who is in the channel; add or remove people';

  @override
  String get channelMemberYou => 'you';

  @override
  String get channelMemberAdmin => 'Channel administrator';

  @override
  String get channelMemberBot => 'Bot';

  @override
  String get channelRemoveMember => 'Remove from channel';

  @override
  String channelRemoveMemberConfirm(String name, String channel) {
    return 'Remove $name from #$channel?';
  }

  @override
  String get channelRemoveMemberDetail =>
      'They will no longer get its messages. They can be added again.';

  @override
  String channelMemberRemoved(String name) {
    return 'Removed $name from the channel.';
  }

  @override
  String get chatInfo => 'Chat info';

  @override
  String chatInfoPeople(int count) {
    return '$count people';
  }

  @override
  String get chatInfoMe => 'You';

  @override
  String get chatInfoBot => 'Bot';

  @override
  String get imagesAll => 'All pictures in this conversation';

  @override
  String get imagePrevious => 'Previous picture';

  @override
  String get imageNext => 'Next picture';

  @override
  String get imagesNone => 'No pictures in this conversation.';

  @override
  String get scheduleSend => 'Schedule message';

  @override
  String scheduleToday(String time) {
    return 'Today at $time';
  }

  @override
  String scheduleTomorrow(String time) {
    return 'Tomorrow at $time';
  }

  @override
  String scheduleAt(String date, String time) {
    return '$date at $time';
  }

  @override
  String get scheduleCustom => 'Pick a date and time';

  @override
  String get scheduleTooSoon => 'Pick a time later than now.';

  @override
  String get scheduleNeedsText => 'Write the message first.';

  @override
  String scheduledFor(String when) {
    return 'Scheduled for $when.';
  }

  @override
  String get scheduledMessages => 'Scheduled messages';

  @override
  String get scheduledMessagesNone => 'No scheduled messages.';

  @override
  String scheduledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scheduled messages',
      one: '1 scheduled message',
    );
    return '$_temp0';
  }

  @override
  String get scheduledFailed => 'Not sent';

  @override
  String get scheduledSendNow => 'Send now';

  @override
  String get scheduledReschedule => 'Change time';

  @override
  String get scheduledEdit => 'Edit text';

  @override
  String get scheduledCancel => 'Cancel schedule';

  @override
  String get scheduledCancelConfirm =>
      'Cancel this scheduled message? It won\'t be sent.';

  @override
  String get scheduledOpenChat => 'Open conversation';

  @override
  String get moreOptions => 'More options';

  @override
  String get peopleFilter => 'Show';

  @override
  String get peopleFilterClear => 'Show everyone';

  @override
  String peopleOnline(int count) {
    return 'Online $count';
  }

  @override
  String get peopleEveryone => 'Everyone';

  @override
  String get peopleMembers => 'Members';

  @override
  String get peopleGuests => 'Guests';

  @override
  String get deactivatedChatsShow => 'Show chats with deactivated accounts';

  @override
  String get deactivatedChatsHide => 'Hide chats with deactivated accounts';

  @override
  String get deactivatedAccount => 'Deactivated';

  @override
  String get memberSettings => 'Manage members';

  @override
  String get memberSettingsSubtitle => 'Roles, channels, groups, deactivation';

  @override
  String get memberSettingsOne => 'Member settings';

  @override
  String get channelAdmin => 'Channel settings';

  @override
  String get channelAdminSubtitle => 'Create, rename, describe, archive';

  @override
  String get channelOpen => 'Open channel';

  @override
  String get channelRename => 'Rename';

  @override
  String get channelUnarchive => 'Unarchive';

  @override
  String get channelActive => 'Active';

  @override
  String get channelArchived => 'Archived';

  @override
  String get channelNoArchived => 'No archived channels.';

  @override
  String get groupSettings => 'Manage groups';

  @override
  String get groupSettingsSubtitle => 'Create groups, members, deactivation';

  @override
  String get mentionAllChannel => 'Notify everyone in this channel';

  @override
  String get mentionAllDm => 'Notify everyone in this conversation';

  @override
  String get mentionTopic => 'Notify everyone in this topic';

  @override
  String mentionGroup(int count) {
    return 'Group · $count';
  }

  @override
  String get commandMe => 'Say it as an action';

  @override
  String peopleAll(int count) {
    return 'All $count';
  }

  @override
  String get peopleNoneOnline => 'No one is online now.';

  @override
  String get orgColor => 'Organization color';

  @override
  String get orgColorOwnSubtitle =>
      'Shows this organization in this color, for you only';

  @override
  String get serverUrlHint => 'your-org.zulipchat.com';

  @override
  String get serverUrlInvalid =>
      'Enter an address like your-org.zulipchat.com.';

  @override
  String get orgAdd => 'Add an organization';
}
