import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ko.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ko'),
  ];

  /// No description provided for @tabFriends.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get tabFriends;

  /// No description provided for @tabChats.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get tabChats;

  /// No description provided for @tabChannels.
  ///
  /// In en, this message translates to:
  /// **'Channels'**
  String get tabChannels;

  /// No description provided for @tabMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get tabMore;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchHint;

  /// No description provided for @loginEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get loginEmail;

  /// No description provided for @loginUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get loginUsername;

  /// No description provided for @loginPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get loginPassword;

  /// No description provided for @loginButton.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get loginButton;

  /// No description provided for @loginWith.
  ///
  /// In en, this message translates to:
  /// **'Log in with {method}'**
  String loginWith(String method);

  /// No description provided for @loginOr.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get loginOr;

  /// No description provided for @loginFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t log in: {error}'**
  String loginFailed(String error);

  /// No description provided for @loginNoMethods.
  ///
  /// In en, this message translates to:
  /// **'This server has no login method this app supports.'**
  String get loginNoMethods;

  /// No description provided for @serverUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach {server}.'**
  String serverUnreachable(String server);

  /// No description provided for @serverNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'This app has no server set up.'**
  String get serverNotConfigured;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @noChats.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet.'**
  String get noChats;

  /// No description provided for @noChannels.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t joined any channels.'**
  String get noChannels;

  /// No description provided for @noTopics.
  ///
  /// In en, this message translates to:
  /// **'No topics yet.'**
  String get noTopics;

  /// No description provided for @noFriends.
  ///
  /// In en, this message translates to:
  /// **'No one here yet.'**
  String get noFriends;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @messageHint.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get messageHint;

  /// No description provided for @sendFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send the message: {error}'**
  String sendFailed(String error);

  /// No description provided for @loadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load'**
  String get loadFailed;

  /// No description provided for @noMessages.
  ///
  /// In en, this message translates to:
  /// **'No messages yet.'**
  String get noMessages;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version} ({build})'**
  String aboutVersion(String version, int build);

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About this app'**
  String get about;

  /// More tab: opens the list of open source software the app uses, with their licenses.
  ///
  /// In en, this message translates to:
  /// **'Open source licenses'**
  String get openSourceLicenses;

  /// No description provided for @aboutBasedOnZulip.
  ///
  /// In en, this message translates to:
  /// **'Built on Zulip, open source under the Apache License 2.0.'**
  String get aboutBasedOnZulip;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logout;

  /// No description provided for @logoutConfirm.
  ///
  /// In en, this message translates to:
  /// **'Log out of {realm}?'**
  String logoutConfirm(String realm);

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @notesToSelf.
  ///
  /// In en, this message translates to:
  /// **'Notes to self'**
  String get notesToSelf;

  /// No description provided for @reconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get reconnecting;

  /// No description provided for @unknownUser.
  ///
  /// In en, this message translates to:
  /// **'Unknown user'**
  String get unknownUser;

  /// No description provided for @noChatsDetail.
  ///
  /// In en, this message translates to:
  /// **'Start one from the People tab.'**
  String get noChatsDetail;

  /// No description provided for @noMessagesDetail.
  ///
  /// In en, this message translates to:
  /// **'Send the first message.'**
  String get noMessagesDetail;

  /// No description provided for @noSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No results.'**
  String get noSearchResults;

  /// No description provided for @searchMessages.
  ///
  /// In en, this message translates to:
  /// **'Search messages'**
  String get searchMessages;

  /// No description provided for @searchIn.
  ///
  /// In en, this message translates to:
  /// **'Search in {name}'**
  String searchIn(String name);

  /// No description provided for @searchMessagesPrompt.
  ///
  /// In en, this message translates to:
  /// **'Type the words to find.'**
  String get searchMessagesPrompt;

  /// No description provided for @searchMessagesDetail.
  ///
  /// In en, this message translates to:
  /// **'Every message with them is found, newest at the bottom.'**
  String get searchMessagesDetail;

  /// No description provided for @searchClose.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get searchClose;

  /// No description provided for @searchScopeAll.
  ///
  /// In en, this message translates to:
  /// **'All conversations'**
  String get searchScopeAll;

  /// No description provided for @searchScopeRemove.
  ///
  /// In en, this message translates to:
  /// **'Search all conversations'**
  String get searchScopeRemove;

  /// No description provided for @sendMessage.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get sendMessage;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @generalChat.
  ///
  /// In en, this message translates to:
  /// **'general chat'**
  String get generalChat;

  /// No description provided for @photo.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get photo;

  /// No description provided for @spoiler.
  ///
  /// In en, this message translates to:
  /// **'Spoiler'**
  String get spoiler;

  /// No description provided for @edited.
  ///
  /// In en, this message translates to:
  /// **'edited'**
  String get edited;

  /// No description provided for @reactedWith.
  ///
  /// In en, this message translates to:
  /// **'{names} reacted with {emoji}'**
  String reactedWith(String names, String emoji);

  /// No description provided for @copySelection.
  ///
  /// In en, this message translates to:
  /// **'Copy selection'**
  String get copySelection;

  /// No description provided for @copyText.
  ///
  /// In en, this message translates to:
  /// **'Copy text'**
  String get copyText;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied.'**
  String get copied;

  /// No description provided for @reactionFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t react: {error}'**
  String reactionFailed(String error);

  /// No description provided for @sectionDesktop.
  ///
  /// In en, this message translates to:
  /// **'Desktop'**
  String get sectionDesktop;

  /// No description provided for @notifyWhileActive.
  ///
  /// In en, this message translates to:
  /// **'Notify while in use'**
  String get notifyWhileActive;

  /// No description provided for @notifyWhileActiveSubtitle.
  ///
  /// In en, this message translates to:
  /// **'When off, notifies only while in the tray or another window is in use.'**
  String get notifyWhileActiveSubtitle;

  /// No description provided for @closeToTray.
  ///
  /// In en, this message translates to:
  /// **'Close to the tray'**
  String get closeToTray;

  /// No description provided for @closeToTraySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keeps running in the tray, with notifications, after the window closes.'**
  String get closeToTraySubtitle;

  /// No description provided for @startWithWindows.
  ///
  /// In en, this message translates to:
  /// **'Start with Windows'**
  String get startWithWindows;

  /// No description provided for @startWithWindowsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Starts in the tray when the computer starts.'**
  String get startWithWindowsSubtitle;

  /// No description provided for @startAtLogin.
  ///
  /// In en, this message translates to:
  /// **'Open at login'**
  String get startAtLogin;

  /// No description provided for @startAtLoginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Starts in the tray when you log in.'**
  String get startAtLoginSubtitle;

  /// No description provided for @startAtLoginSubtitleMac.
  ///
  /// In en, this message translates to:
  /// **'Starts in the menu bar when you log in to your Mac.'**
  String get startAtLoginSubtitleMac;

  /// No description provided for @closeToMenuBar.
  ///
  /// In en, this message translates to:
  /// **'Close to the menu bar'**
  String get closeToMenuBar;

  /// No description provided for @closeToMenuBarSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keeps running in the menu bar, with notifications, after the window closes.'**
  String get closeToMenuBarSubtitle;

  /// No description provided for @macNotificationSettings.
  ///
  /// In en, this message translates to:
  /// **'macOS notification settings'**
  String get macNotificationSettings;

  /// No description provided for @desktopNotifications.
  ///
  /// In en, this message translates to:
  /// **'New message notifications'**
  String get desktopNotifications;

  /// No description provided for @desktopNotificationsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shows direct messages and mentions as notifications.'**
  String get desktopNotificationsSubtitle;

  /// No description provided for @windowsNotificationSettings.
  ///
  /// In en, this message translates to:
  /// **'Windows notification settings'**
  String get windowsNotificationSettings;

  /// No description provided for @trayOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get trayOpen;

  /// No description provided for @trayQuit.
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get trayQuit;

  /// No description provided for @sectionApp.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get sectionApp;

  /// No description provided for @loginTagline.
  ///
  /// In en, this message translates to:
  /// **'Where we talk together'**
  String get loginTagline;

  /// No description provided for @newChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get newChat;

  /// No description provided for @selectPeople.
  ///
  /// In en, this message translates to:
  /// **'People to talk with'**
  String get selectPeople;

  /// No description provided for @startChat.
  ///
  /// In en, this message translates to:
  /// **'Start chat'**
  String get startChat;

  /// No description provided for @startGroupChat.
  ///
  /// In en, this message translates to:
  /// **'Start group chat ({count})'**
  String startGroupChat(int count);

  /// No description provided for @newChannel.
  ///
  /// In en, this message translates to:
  /// **'Create a channel'**
  String get newChannel;

  /// No description provided for @newChannelSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A place to talk about one subject'**
  String get newChannelSubtitle;

  /// No description provided for @browseChannels.
  ///
  /// In en, this message translates to:
  /// **'Browse channels'**
  String get browseChannels;

  /// No description provided for @browseChannelsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Find and join other channels'**
  String get browseChannelsSubtitle;

  /// No description provided for @channelMenu.
  ///
  /// In en, this message translates to:
  /// **'Channel menu'**
  String get channelMenu;

  /// No description provided for @channelName.
  ///
  /// In en, this message translates to:
  /// **'Channel name'**
  String get channelName;

  /// No description provided for @channelNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Lab news'**
  String get channelNameHint;

  /// No description provided for @channelDescription.
  ///
  /// In en, this message translates to:
  /// **'Change description'**
  String get channelDescription;

  /// No description provided for @channelDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'What is this channel about?'**
  String get channelDescriptionHint;

  /// No description provided for @channelVisibility.
  ///
  /// In en, this message translates to:
  /// **'Who can see it'**
  String get channelVisibility;

  /// No description provided for @channelPublic.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get channelPublic;

  /// No description provided for @channelPublicDetail.
  ///
  /// In en, this message translates to:
  /// **'Anyone in the organization can find and join it'**
  String get channelPublicDetail;

  /// No description provided for @channelPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get channelPrivate;

  /// No description provided for @channelPrivateDetail.
  ///
  /// In en, this message translates to:
  /// **'Only people who are added can see it'**
  String get channelPrivateDetail;

  /// No description provided for @channelMakeDefault.
  ///
  /// In en, this message translates to:
  /// **'Make it a default channel'**
  String get channelMakeDefault;

  /// No description provided for @channelMakeDefaultDetail.
  ///
  /// In en, this message translates to:
  /// **'New members join this channel automatically.'**
  String get channelMakeDefaultDetail;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @createFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create it: {error}'**
  String createFailed(String error);

  /// No description provided for @channelCreated.
  ///
  /// In en, this message translates to:
  /// **'Channel created.'**
  String get channelCreated;

  /// No description provided for @channelExists.
  ///
  /// In en, this message translates to:
  /// **'You\'re already in a channel named {name}.'**
  String channelExists(String name);

  /// No description provided for @join.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get join;

  /// No description provided for @joined.
  ///
  /// In en, this message translates to:
  /// **'Joined'**
  String get joined;

  /// No description provided for @joinFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t join: {error}'**
  String joinFailed(String error);

  /// No description provided for @noOtherChannels.
  ///
  /// In en, this message translates to:
  /// **'No channels to show.'**
  String get noOtherChannels;

  /// No description provided for @leave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leave;

  /// No description provided for @leaveChannel.
  ///
  /// In en, this message translates to:
  /// **'Leave channel'**
  String get leaveChannel;

  /// No description provided for @leaveChannelConfirm.
  ///
  /// In en, this message translates to:
  /// **'Leave #{channel}?'**
  String leaveChannelConfirm(String channel);

  /// No description provided for @leaveChannelDetail.
  ///
  /// In en, this message translates to:
  /// **'You can rejoin any time from Browse channels.'**
  String get leaveChannelDetail;

  /// No description provided for @leaveChannelPrivateDetail.
  ///
  /// In en, this message translates to:
  /// **'This channel is private: you\'ll need to be added again to come back.'**
  String get leaveChannelPrivateDetail;

  /// No description provided for @archive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get archive;

  /// No description provided for @channelFilter.
  ///
  /// In en, this message translates to:
  /// **'Channels to show'**
  String get channelFilter;

  /// No description provided for @channelFilterRecent.
  ///
  /// In en, this message translates to:
  /// **'Active in the last 3 months'**
  String get channelFilterRecent;

  /// No description provided for @channelFilterUnread.
  ///
  /// In en, this message translates to:
  /// **'With unread messages'**
  String get channelFilterUnread;

  /// No description provided for @channelFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All channels'**
  String get channelFilterAll;

  /// No description provided for @channelFilterShowHidden.
  ///
  /// In en, this message translates to:
  /// **'Show {count} hidden channels'**
  String channelFilterShowHidden(int count);

  /// No description provided for @deleteChannel.
  ///
  /// In en, this message translates to:
  /// **'Archive channel'**
  String get deleteChannel;

  /// No description provided for @deleteChannelConfirm.
  ///
  /// In en, this message translates to:
  /// **'Archive #{channel}?'**
  String deleteChannelConfirm(String channel);

  /// No description provided for @deleteChannelDetail.
  ///
  /// In en, this message translates to:
  /// **'It disappears for everyone. Administrators can restore archived channels.'**
  String get deleteChannelDetail;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @actionFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t do that: {error}'**
  String actionFailed(String error);

  /// No description provided for @topicHint.
  ///
  /// In en, this message translates to:
  /// **'Topic'**
  String get topicHint;

  /// No description provided for @allTopics.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get allTopics;

  /// No description provided for @typingOne.
  ///
  /// In en, this message translates to:
  /// **'{name} is typing'**
  String typingOne(String name);

  /// No description provided for @typingTwo.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second} are typing'**
  String typingTwo(String first, String second);

  /// No description provided for @typingMany.
  ///
  /// In en, this message translates to:
  /// **'Several people are typing'**
  String get typingMany;

  /// No description provided for @typing.
  ///
  /// In en, this message translates to:
  /// **'typing'**
  String get typing;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get next;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Name of the Android notification channel for new messages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get notificationChannelMessages;

  /// No description provided for @notificationChannelMessagesDescription.
  ///
  /// In en, this message translates to:
  /// **'New messages in your chats and channels'**
  String get notificationChannelMessagesDescription;

  /// How the user appears in a notification's conversation.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get notificationSelf;

  /// No description provided for @notificationTestTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications work'**
  String get notificationTestTitle;

  /// No description provided for @notificationTestBody.
  ///
  /// In en, this message translates to:
  /// **'This is a test notification from {server}.'**
  String notificationTestBody(String server);

  /// No description provided for @notificationNewMessages.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 new message} other{{count} new messages}}'**
  String notificationNewMessages(int count);

  /// No description provided for @topicChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a topic'**
  String get topicChoose;

  /// No description provided for @topicSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Find a topic or name a new one'**
  String get topicSearchHint;

  /// No description provided for @topicCreate.
  ///
  /// In en, this message translates to:
  /// **'Start new topic \"{name}\"'**
  String topicCreate(String name);

  /// No description provided for @topicsTitle.
  ///
  /// In en, this message translates to:
  /// **'Topics'**
  String get topicsTitle;

  /// No description provided for @emoji.
  ///
  /// In en, this message translates to:
  /// **'Emoji'**
  String get emoji;

  /// No description provided for @emojiSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search emoji'**
  String get emojiSearchHint;

  /// No description provided for @emojiMore.
  ///
  /// In en, this message translates to:
  /// **'More emoji'**
  String get emojiMore;

  /// No description provided for @emojiRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get emojiRecent;

  /// No description provided for @emojiCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get emojiCustom;

  /// No description provided for @emojiSmileys.
  ///
  /// In en, this message translates to:
  /// **'Smileys & emotion'**
  String get emojiSmileys;

  /// No description provided for @emojiPeople.
  ///
  /// In en, this message translates to:
  /// **'People & body'**
  String get emojiPeople;

  /// No description provided for @emojiAnimals.
  ///
  /// In en, this message translates to:
  /// **'Animals & nature'**
  String get emojiAnimals;

  /// No description provided for @emojiFood.
  ///
  /// In en, this message translates to:
  /// **'Food & drink'**
  String get emojiFood;

  /// No description provided for @emojiActivities.
  ///
  /// In en, this message translates to:
  /// **'Activities'**
  String get emojiActivities;

  /// No description provided for @emojiTravel.
  ///
  /// In en, this message translates to:
  /// **'Travel & places'**
  String get emojiTravel;

  /// No description provided for @emojiObjects.
  ///
  /// In en, this message translates to:
  /// **'Objects'**
  String get emojiObjects;

  /// No description provided for @emojiSymbols.
  ///
  /// In en, this message translates to:
  /// **'Symbols'**
  String get emojiSymbols;

  /// No description provided for @emojiFlags.
  ///
  /// In en, this message translates to:
  /// **'Flags'**
  String get emojiFlags;

  /// No description provided for @attach.
  ///
  /// In en, this message translates to:
  /// **'Attach'**
  String get attach;

  /// No description provided for @attachPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get attachPhoto;

  /// No description provided for @attachCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get attachCamera;

  /// No description provided for @attachFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get attachFile;

  /// No description provided for @attachPoll.
  ///
  /// In en, this message translates to:
  /// **'Poll'**
  String get attachPoll;

  /// No description provided for @attachVideoCall.
  ///
  /// In en, this message translates to:
  /// **'Video call'**
  String get attachVideoCall;

  /// No description provided for @attachVoiceCall.
  ///
  /// In en, this message translates to:
  /// **'Voice call'**
  String get attachVoiceCall;

  /// No description provided for @uploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading {name}…'**
  String uploading(String name);

  /// No description provided for @dropFiles.
  ///
  /// In en, this message translates to:
  /// **'Drop files here to upload them'**
  String get dropFiles;

  /// No description provided for @dropNoFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders can\'t be uploaded. Drop the files in them.'**
  String get dropNoFolders;

  /// No description provided for @uploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t upload {name}: {error}'**
  String uploadFailed(String name, String error);

  /// No description provided for @uploadTooBig.
  ///
  /// In en, this message translates to:
  /// **'{name} is over the {limit} MB limit.'**
  String uploadTooBig(String name, int limit);

  /// No description provided for @pollCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'New poll'**
  String get pollCreateTitle;

  /// No description provided for @pollQuestion.
  ///
  /// In en, this message translates to:
  /// **'Question'**
  String get pollQuestion;

  /// No description provided for @pollOption.
  ///
  /// In en, this message translates to:
  /// **'Option {number}'**
  String pollOption(int number);

  /// No description provided for @pollAddOption.
  ///
  /// In en, this message translates to:
  /// **'Add option'**
  String get pollAddOption;

  /// No description provided for @pollCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get pollCreate;

  /// No description provided for @pollNewOptionHint.
  ///
  /// In en, this message translates to:
  /// **'Add an option'**
  String get pollNewOptionHint;

  /// No description provided for @pollVoters.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No votes} other{{count} votes}}'**
  String pollVoters(int count);

  /// No description provided for @callVideoLink.
  ///
  /// In en, this message translates to:
  /// **'Join video call.'**
  String get callVideoLink;

  /// No description provided for @callVoiceLink.
  ///
  /// In en, this message translates to:
  /// **'Join voice call.'**
  String get callVoiceLink;

  /// No description provided for @callVideo.
  ///
  /// In en, this message translates to:
  /// **'Video call'**
  String get callVideo;

  /// No description provided for @callVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice call'**
  String get callVoice;

  /// No description provided for @callJoin.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get callJoin;

  /// No description provided for @editMessage.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editMessage;

  /// No description provided for @editMessageTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit message'**
  String get editMessageTitle;

  /// No description provided for @deleteMessageConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this message?'**
  String get deleteMessageConfirm;

  /// No description provided for @deleteMessageDetail.
  ///
  /// In en, this message translates to:
  /// **'It will disappear for everyone in the conversation.'**
  String get deleteMessageDetail;

  /// No description provided for @presenceActive.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get presenceActive;

  /// No description provided for @presenceIdle.
  ///
  /// In en, this message translates to:
  /// **'Away'**
  String get presenceIdle;

  /// No description provided for @sectionSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get sectionSettings;

  /// No description provided for @personalSettings.
  ///
  /// In en, this message translates to:
  /// **'Personal settings'**
  String get personalSettings;

  /// No description provided for @personalSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Profile, notifications, preferences'**
  String get personalSettingsSubtitle;

  /// No description provided for @organizationSettings.
  ///
  /// In en, this message translates to:
  /// **'Manage organization'**
  String get organizationSettings;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Use system setting'**
  String get languageSystem;

  /// No description provided for @topicShowOnly.
  ///
  /// In en, this message translates to:
  /// **'Show only this topic'**
  String get topicShowOnly;

  /// No description provided for @topicDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete topic'**
  String get topicDelete;

  /// No description provided for @topicDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete the topic \"{topic}\"?'**
  String topicDeleteConfirm(String topic);

  /// No description provided for @topicDeleteDetail.
  ///
  /// In en, this message translates to:
  /// **'All messages in this topic will be deleted. This can\'t be undone.'**
  String get topicDeleteDetail;

  /// No description provided for @topicDeleted.
  ///
  /// In en, this message translates to:
  /// **'Topic deleted'**
  String get topicDeleted;

  /// No description provided for @topicMute.
  ///
  /// In en, this message translates to:
  /// **'Mute topic'**
  String get topicMute;

  /// No description provided for @topicUnmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute topic'**
  String get topicUnmute;

  /// No description provided for @topicFollow.
  ///
  /// In en, this message translates to:
  /// **'Follow topic'**
  String get topicFollow;

  /// No description provided for @topicUnfollow.
  ///
  /// In en, this message translates to:
  /// **'Unfollow topic'**
  String get topicUnfollow;

  /// No description provided for @orgChooseTagline.
  ///
  /// In en, this message translates to:
  /// **'Enter your Zulip organization\'s address.'**
  String get orgChooseTagline;

  /// No description provided for @orgChooseOther.
  ///
  /// In en, this message translates to:
  /// **'Use another server'**
  String get orgChooseOther;

  /// No description provided for @paneNothingOpenChannel.
  ///
  /// In en, this message translates to:
  /// **'Pick a channel from the list.'**
  String get paneNothingOpenChannel;

  /// Shown on a tablet or desktop beside the list while no conversation is open.
  ///
  /// In en, this message translates to:
  /// **'Pick a conversation from the list.'**
  String get paneNothingOpen;

  /// No description provided for @orgSwitch.
  ///
  /// In en, this message translates to:
  /// **'Switch'**
  String get orgSwitch;

  /// No description provided for @orgsTitle.
  ///
  /// In en, this message translates to:
  /// **'Organizations'**
  String get orgsTitle;

  /// No description provided for @orgCurrent.
  ///
  /// In en, this message translates to:
  /// **'In use'**
  String get orgCurrent;

  /// No description provided for @moveTitle.
  ///
  /// In en, this message translates to:
  /// **'Move messages'**
  String get moveTitle;

  /// No description provided for @moveFrom.
  ///
  /// In en, this message translates to:
  /// **'From: {topic}'**
  String moveFrom(String topic);

  /// No description provided for @moveScopeOne.
  ///
  /// In en, this message translates to:
  /// **'This message'**
  String get moveScopeOne;

  /// No description provided for @moveScopeRange.
  ///
  /// In en, this message translates to:
  /// **'A range'**
  String get moveScopeRange;

  /// No description provided for @moveScopeAll.
  ///
  /// In en, this message translates to:
  /// **'Whole topic'**
  String get moveScopeAll;

  /// No description provided for @moveRangeStart.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get moveRangeStart;

  /// No description provided for @moveRangeEnd.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get moveRangeEnd;

  /// No description provided for @moveRangeCount.
  ///
  /// In en, this message translates to:
  /// **'{count} messages'**
  String moveRangeCount(int count);

  /// No description provided for @moveTargetHint.
  ///
  /// In en, this message translates to:
  /// **'Topic to move to'**
  String get moveTargetHint;

  /// No description provided for @moveExistingHint.
  ///
  /// In en, this message translates to:
  /// **'Type a new topic, or pick one below to merge into it.'**
  String get moveExistingHint;

  /// No description provided for @moveMergeNote.
  ///
  /// In en, this message translates to:
  /// **'This topic exists. The messages will be merged into it.'**
  String get moveMergeNote;

  /// No description provided for @moveAction.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get moveAction;

  /// No description provided for @moveMergeAction.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get moveMergeAction;

  /// No description provided for @moveProgress.
  ///
  /// In en, this message translates to:
  /// **'Moving {count} messages…'**
  String moveProgress(int count);

  /// No description provided for @moveDone.
  ///
  /// In en, this message translates to:
  /// **'Moved to {topic}'**
  String moveDone(String topic);

  /// No description provided for @topicMove.
  ///
  /// In en, this message translates to:
  /// **'Move or merge'**
  String get topicMove;

  /// No description provided for @messageMove.
  ///
  /// In en, this message translates to:
  /// **'Move to another topic'**
  String get messageMove;

  /// No description provided for @textSize.
  ///
  /// In en, this message translates to:
  /// **'Text size'**
  String get textSize;

  /// No description provided for @imageCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy image'**
  String get imageCopy;

  /// No description provided for @imageSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get imageSave;

  /// No description provided for @imageDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get imageDownload;

  /// No description provided for @imageDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Saved to your Downloads folder.'**
  String get imageDownloaded;

  /// No description provided for @imageCopied.
  ///
  /// In en, this message translates to:
  /// **'Image copied.'**
  String get imageCopied;

  /// No description provided for @imageSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to your photos.'**
  String get imageSaved;

  /// No description provided for @imageSaveDenied.
  ///
  /// In en, this message translates to:
  /// **'No permission to save to your photos.'**
  String get imageSaveDenied;

  /// No description provided for @channelAddMembers.
  ///
  /// In en, this message translates to:
  /// **'Add members'**
  String get channelAddMembers;

  /// No description provided for @channelAddMembersAction.
  ///
  /// In en, this message translates to:
  /// **'Add {count}'**
  String channelAddMembersAction(int count);

  /// No description provided for @channelMembersAdded.
  ///
  /// In en, this message translates to:
  /// **'Added {count} to the channel.'**
  String channelMembersAdded(int count);

  /// No description provided for @channelAddMembersNone.
  ///
  /// In en, this message translates to:
  /// **'No one left to add: everyone is already in this channel.'**
  String get channelAddMembersNone;

  /// No description provided for @channelMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get channelMembers;

  /// No description provided for @channelMembersCount.
  ///
  /// In en, this message translates to:
  /// **'Members ({count})'**
  String channelMembersCount(int count);

  /// No description provided for @channelMembersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Who is in the channel; add or remove people'**
  String get channelMembersSubtitle;

  /// No description provided for @channelMemberYou.
  ///
  /// In en, this message translates to:
  /// **'you'**
  String get channelMemberYou;

  /// No description provided for @channelMemberAdmin.
  ///
  /// In en, this message translates to:
  /// **'Channel administrator'**
  String get channelMemberAdmin;

  /// No description provided for @channelMemberBot.
  ///
  /// In en, this message translates to:
  /// **'Bot'**
  String get channelMemberBot;

  /// No description provided for @channelRemoveMember.
  ///
  /// In en, this message translates to:
  /// **'Remove from channel'**
  String get channelRemoveMember;

  /// No description provided for @channelRemoveMemberConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from #{channel}?'**
  String channelRemoveMemberConfirm(String name, String channel);

  /// No description provided for @channelRemoveMemberDetail.
  ///
  /// In en, this message translates to:
  /// **'They will no longer get its messages. They can be added again.'**
  String get channelRemoveMemberDetail;

  /// No description provided for @channelMemberRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed {name} from the channel.'**
  String channelMemberRemoved(String name);

  /// No description provided for @chatInfo.
  ///
  /// In en, this message translates to:
  /// **'Chat info'**
  String get chatInfo;

  /// No description provided for @chatInfoPeople.
  ///
  /// In en, this message translates to:
  /// **'{count} people'**
  String chatInfoPeople(int count);

  /// No description provided for @chatInfoMe.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get chatInfoMe;

  /// No description provided for @chatInfoBot.
  ///
  /// In en, this message translates to:
  /// **'Bot'**
  String get chatInfoBot;

  /// No description provided for @imagesAll.
  ///
  /// In en, this message translates to:
  /// **'All pictures in this conversation'**
  String get imagesAll;

  /// No description provided for @imagePrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous picture'**
  String get imagePrevious;

  /// No description provided for @imageNext.
  ///
  /// In en, this message translates to:
  /// **'Next picture'**
  String get imageNext;

  /// No description provided for @imagesNone.
  ///
  /// In en, this message translates to:
  /// **'No pictures in this conversation.'**
  String get imagesNone;

  /// No description provided for @scheduleSend.
  ///
  /// In en, this message translates to:
  /// **'Schedule message'**
  String get scheduleSend;

  /// No description provided for @scheduleToday.
  ///
  /// In en, this message translates to:
  /// **'Today at {time}'**
  String scheduleToday(String time);

  /// No description provided for @scheduleTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow at {time}'**
  String scheduleTomorrow(String time);

  /// No description provided for @scheduleAt.
  ///
  /// In en, this message translates to:
  /// **'{date} at {time}'**
  String scheduleAt(String date, String time);

  /// No description provided for @scheduleCustom.
  ///
  /// In en, this message translates to:
  /// **'Pick a date and time'**
  String get scheduleCustom;

  /// No description provided for @scheduleTooSoon.
  ///
  /// In en, this message translates to:
  /// **'Pick a time later than now.'**
  String get scheduleTooSoon;

  /// No description provided for @scheduleNeedsText.
  ///
  /// In en, this message translates to:
  /// **'Write the message first.'**
  String get scheduleNeedsText;

  /// No description provided for @scheduledFor.
  ///
  /// In en, this message translates to:
  /// **'Scheduled for {when}.'**
  String scheduledFor(String when);

  /// No description provided for @scheduledMessages.
  ///
  /// In en, this message translates to:
  /// **'Scheduled messages'**
  String get scheduledMessages;

  /// No description provided for @scheduledMessagesNone.
  ///
  /// In en, this message translates to:
  /// **'No scheduled messages.'**
  String get scheduledMessagesNone;

  /// No description provided for @scheduledCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 scheduled message} other{{count} scheduled messages}}'**
  String scheduledCount(int count);

  /// No description provided for @scheduledFailed.
  ///
  /// In en, this message translates to:
  /// **'Not sent'**
  String get scheduledFailed;

  /// No description provided for @scheduledSendNow.
  ///
  /// In en, this message translates to:
  /// **'Send now'**
  String get scheduledSendNow;

  /// No description provided for @scheduledReschedule.
  ///
  /// In en, this message translates to:
  /// **'Change time'**
  String get scheduledReschedule;

  /// No description provided for @scheduledEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit text'**
  String get scheduledEdit;

  /// No description provided for @scheduledCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel schedule'**
  String get scheduledCancel;

  /// No description provided for @scheduledCancelConfirm.
  ///
  /// In en, this message translates to:
  /// **'Cancel this scheduled message? It won\'t be sent.'**
  String get scheduledCancelConfirm;

  /// No description provided for @scheduledOpenChat.
  ///
  /// In en, this message translates to:
  /// **'Open conversation'**
  String get scheduledOpenChat;

  /// No description provided for @moreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreOptions;

  /// No description provided for @peopleFilter.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get peopleFilter;

  /// No description provided for @peopleFilterClear.
  ///
  /// In en, this message translates to:
  /// **'Show everyone'**
  String get peopleFilterClear;

  /// No description provided for @peopleOnline.
  ///
  /// In en, this message translates to:
  /// **'Online {count}'**
  String peopleOnline(int count);

  /// No description provided for @peopleEveryone.
  ///
  /// In en, this message translates to:
  /// **'Everyone'**
  String get peopleEveryone;

  /// No description provided for @peopleMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get peopleMembers;

  /// No description provided for @peopleGuests.
  ///
  /// In en, this message translates to:
  /// **'Guests'**
  String get peopleGuests;

  /// No description provided for @deactivatedChatsShow.
  ///
  /// In en, this message translates to:
  /// **'Show chats with deactivated accounts'**
  String get deactivatedChatsShow;

  /// No description provided for @deactivatedChatsHide.
  ///
  /// In en, this message translates to:
  /// **'Hide chats with deactivated accounts'**
  String get deactivatedChatsHide;

  /// No description provided for @deactivatedAccount.
  ///
  /// In en, this message translates to:
  /// **'Deactivated'**
  String get deactivatedAccount;

  /// No description provided for @memberSettings.
  ///
  /// In en, this message translates to:
  /// **'Manage members'**
  String get memberSettings;

  /// No description provided for @memberSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Roles, channels, groups, deactivation'**
  String get memberSettingsSubtitle;

  /// No description provided for @memberSettingsOne.
  ///
  /// In en, this message translates to:
  /// **'Member settings'**
  String get memberSettingsOne;

  /// No description provided for @channelAdmin.
  ///
  /// In en, this message translates to:
  /// **'Channel settings'**
  String get channelAdmin;

  /// No description provided for @channelAdminSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create, rename, describe, archive'**
  String get channelAdminSubtitle;

  /// No description provided for @channelOpen.
  ///
  /// In en, this message translates to:
  /// **'Open channel'**
  String get channelOpen;

  /// No description provided for @channelRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get channelRename;

  /// No description provided for @channelUnarchive.
  ///
  /// In en, this message translates to:
  /// **'Unarchive'**
  String get channelUnarchive;

  /// No description provided for @channelActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get channelActive;

  /// No description provided for @channelArchived.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get channelArchived;

  /// No description provided for @channelNoArchived.
  ///
  /// In en, this message translates to:
  /// **'No archived channels.'**
  String get channelNoArchived;

  /// No description provided for @groupSettings.
  ///
  /// In en, this message translates to:
  /// **'Manage groups'**
  String get groupSettings;

  /// No description provided for @groupSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create groups, members, deactivation'**
  String get groupSettingsSubtitle;

  /// No description provided for @mentionAllChannel.
  ///
  /// In en, this message translates to:
  /// **'Notify everyone in this channel'**
  String get mentionAllChannel;

  /// No description provided for @mentionAllDm.
  ///
  /// In en, this message translates to:
  /// **'Notify everyone in this conversation'**
  String get mentionAllDm;

  /// No description provided for @mentionTopic.
  ///
  /// In en, this message translates to:
  /// **'Notify everyone in this topic'**
  String get mentionTopic;

  /// No description provided for @mentionGroup.
  ///
  /// In en, this message translates to:
  /// **'Group · {count}'**
  String mentionGroup(int count);

  /// No description provided for @commandMe.
  ///
  /// In en, this message translates to:
  /// **'Say it as an action'**
  String get commandMe;

  /// No description provided for @peopleAll.
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String peopleAll(int count);

  /// No description provided for @peopleNoneOnline.
  ///
  /// In en, this message translates to:
  /// **'No one is online now.'**
  String get peopleNoneOnline;

  /// No description provided for @orgColor.
  ///
  /// In en, this message translates to:
  /// **'Organization color'**
  String get orgColor;

  /// No description provided for @orgColorOwnSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shows this organization in this color, for you only'**
  String get orgColorOwnSubtitle;

  /// No description provided for @serverUrlHint.
  ///
  /// In en, this message translates to:
  /// **'your-org.zulipchat.com'**
  String get serverUrlHint;

  /// No description provided for @serverUrlInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter an address like your-org.zulipchat.com.'**
  String get serverUrlInvalid;

  /// No description provided for @orgAdd.
  ///
  /// In en, this message translates to:
  /// **'Add an organization'**
  String get orgAdd;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ko'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ko':
      return AppLocalizationsKo();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
