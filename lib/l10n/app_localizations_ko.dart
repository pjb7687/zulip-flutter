// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get tabFriends => '사람들';

  @override
  String get tabChats => '채팅';

  @override
  String get tabChannels => '채널';

  @override
  String get tabMore => '더보기';

  @override
  String get searchHint => '검색';

  @override
  String get loginEmail => '이메일';

  @override
  String get loginUsername => '아이디';

  @override
  String get loginPassword => '비밀번호';

  @override
  String get loginButton => '로그인';

  @override
  String loginWith(String method) {
    return '$method(으)로 로그인';
  }

  @override
  String get loginOr => '또는';

  @override
  String loginFailed(String error) {
    return '로그인하지 못했습니다: $error';
  }

  @override
  String get loginNoMethods => '이 서버에는 앱에서 쓸 수 있는 로그인 방법이 없습니다.';

  @override
  String serverUnreachable(String server) {
    return '$server에 연결할 수 없습니다.';
  }

  @override
  String get serverNotConfigured => '이 앱에는 서버가 설정되어 있지 않습니다.';

  @override
  String get retry => '다시 시도';

  @override
  String get noChats => '아직 대화가 없습니다.';

  @override
  String get noChannels => '가입한 채널이 없습니다.';

  @override
  String get noTopics => '아직 주제가 없습니다.';

  @override
  String get noFriends => '아직 아무도 없습니다.';

  @override
  String get cancel => '취소';

  @override
  String get start => '시작';

  @override
  String get messageHint => '메시지 입력';

  @override
  String sendFailed(String error) {
    return '메시지를 보내지 못했습니다: $error';
  }

  @override
  String get loadFailed => '불러오지 못했습니다';

  @override
  String get noMessages => '아직 메시지가 없습니다.';

  @override
  String aboutVersion(String version, int build) {
    return '버전 $version ($build)';
  }

  @override
  String get close => '닫기';

  @override
  String get about => '앱 정보';

  @override
  String get openSourceLicenses => '오픈소스 라이선스';

  @override
  String get aboutBasedOnZulip =>
      '오픈소스 Zulip(Apache License 2.0)을 기반으로 만들었습니다.';

  @override
  String get logout => '로그아웃';

  @override
  String logoutConfirm(String realm) {
    return '$realm에서 로그아웃하시겠습니까?';
  }

  @override
  String get yesterday => '어제';

  @override
  String get notesToSelf => '나와의 채팅';

  @override
  String get reconnecting => '다시 연결하는 중…';

  @override
  String get unknownUser => '알 수 없는 사용자';

  @override
  String get noChatsDetail => '사람들 탭에서 대화를 시작할 수 있습니다.';

  @override
  String get noMessagesDetail => '첫 메시지를 보내 보십시오.';

  @override
  String get noSearchResults => '검색 결과가 없습니다.';

  @override
  String get searchMessages => '메시지 검색';

  @override
  String searchIn(String name) {
    return '$name에서 검색';
  }

  @override
  String get searchMessagesPrompt => '찾을 단어를 입력하십시오.';

  @override
  String get searchMessagesDetail =>
      '그 단어가 들어간 메시지를 모두 찾습니다. 최근 메시지가 아래에 나옵니다.';

  @override
  String get searchClose => '검색 닫기';

  @override
  String get searchScopeAll => '전체 대화';

  @override
  String get searchScopeRemove => '전체 대화에서 검색';

  @override
  String get sendMessage => '1:1 채팅';

  @override
  String get send => '보내기';

  @override
  String get generalChat => '주제 없음';

  @override
  String get photo => '사진';

  @override
  String get spoiler => '스포일러';

  @override
  String get edited => '수정됨';

  @override
  String reactedWith(String names, String emoji) {
    return '$names 님이 $emoji 반응을 남겼습니다.';
  }

  @override
  String get copySelection => '선택한 텍스트 복사';

  @override
  String get copyText => '텍스트 복사';

  @override
  String get copied => '복사했습니다.';

  @override
  String reactionFailed(String error) {
    return '반응을 남기지 못했습니다: $error';
  }

  @override
  String get sectionDesktop => '데스크톱';

  @override
  String get notifyWhileActive => '사용 중에도 알림';

  @override
  String get notifyWhileActiveSubtitle => '끄면 트레이에 있거나 다른 창을 쓰는 동안에만 알림을 보냅니다.';

  @override
  String get closeToTray => '닫으면 트레이로 보내기';

  @override
  String get closeToTraySubtitle => '창을 닫아도 트레이에서 계속 실행하며 알림을 받습니다.';

  @override
  String get startWithWindows => 'Windows 시작 시 실행';

  @override
  String get startWithWindowsSubtitle => '컴퓨터를 켜면 트레이에서 시작합니다.';

  @override
  String get startAtLogin => '로그인 시 실행';

  @override
  String get startAtLoginSubtitle => '컴퓨터에 로그인하면 트레이에서 시작합니다.';

  @override
  String get startAtLoginSubtitleMac => 'Mac에 로그인하면 메뉴 막대에서 시작합니다.';

  @override
  String get closeToMenuBar => '닫으면 메뉴 막대로 보내기';

  @override
  String get closeToMenuBarSubtitle => '창을 닫아도 메뉴 막대에서 계속 실행하며 알림을 받습니다.';

  @override
  String get macNotificationSettings => 'macOS 알림 설정';

  @override
  String get desktopNotifications => '새 메시지 알림';

  @override
  String get desktopNotificationsSubtitle => '1:1 채팅과 멘션을 알림으로 보여 줍니다.';

  @override
  String get windowsNotificationSettings => 'Windows 알림 설정';

  @override
  String get trayOpen => '열기';

  @override
  String get trayQuit => '종료';

  @override
  String get sectionApp => '앱';

  @override
  String get loginTagline => '함께 대화하는 공간';

  @override
  String get newChat => '새 채팅';

  @override
  String get selectPeople => '대화할 사람';

  @override
  String get startChat => '채팅 시작';

  @override
  String startGroupChat(int count) {
    return '그룹 채팅 시작 ($count명)';
  }

  @override
  String get newChannel => '새 채널 만들기';

  @override
  String get newChannelSubtitle => '주제별로 대화할 공간을 만듭니다';

  @override
  String get browseChannels => '채널 둘러보기';

  @override
  String get browseChannelsSubtitle => '다른 채널을 찾아 참여합니다';

  @override
  String get channelMenu => '채널 메뉴';

  @override
  String get channelName => '채널 이름';

  @override
  String get channelNameHint => '예: 팀 공지';

  @override
  String get channelDescription => '설명 바꾸기';

  @override
  String get channelDescriptionHint => '어떤 이야기를 나누는 채널입니까?';

  @override
  String get channelVisibility => '공개 범위';

  @override
  String get channelPublic => '공개';

  @override
  String get channelPublicDetail => '조직의 누구나 찾아서 참여할 수 있습니다';

  @override
  String get channelPrivate => '비공개';

  @override
  String get channelPrivateDetail => '초대받은 사람만 볼 수 있습니다';

  @override
  String get channelMakeDefault => '기본 채널로 지정';

  @override
  String get channelMakeDefaultDetail => '새로 가입한 사람이 이 채널에 자동으로 들어갑니다.';

  @override
  String get create => '만들기';

  @override
  String createFailed(String error) {
    return '만들지 못했습니다: $error';
  }

  @override
  String get channelCreated => '채널을 만들었습니다.';

  @override
  String channelExists(String name) {
    return '이미 참여 중인 채널입니다: $name';
  }

  @override
  String get join => '참여';

  @override
  String get joined => '참여 중';

  @override
  String joinFailed(String error) {
    return '참여하지 못했습니다: $error';
  }

  @override
  String get noOtherChannels => '볼 수 있는 채널이 없습니다.';

  @override
  String get leave => '나가기';

  @override
  String get leaveChannel => '채널 나가기';

  @override
  String leaveChannelConfirm(String channel) {
    return '#$channel에서 나가시겠습니까?';
  }

  @override
  String get leaveChannelDetail => '채널 둘러보기에서 언제든 다시 참여할 수 있습니다.';

  @override
  String get leaveChannelPrivateDetail => '비공개 채널이라 다시 들어오려면 초대를 받아야 합니다.';

  @override
  String get archive => '보관';

  @override
  String get channelFilter => '표시할 채널';

  @override
  String get channelFilterRecent => '최근 3개월 사이 글이 있는 채널';

  @override
  String get channelFilterUnread => '안 읽은 글이 있는 채널';

  @override
  String get channelFilterAll => '모든 채널';

  @override
  String channelFilterShowHidden(int count) {
    return '숨긴 채널 $count개 보기';
  }

  @override
  String get deleteChannel => '채널 보관';

  @override
  String deleteChannelConfirm(String channel) {
    return '#$channel 채널을 보관하시겠습니까?';
  }

  @override
  String get deleteChannelDetail =>
      '모든 구성원의 목록에서 사라집니다. 관리자는 보관한 채널을 되살릴 수 있습니다.';

  @override
  String get delete => '삭제';

  @override
  String actionFailed(String error) {
    return '하지 못했습니다: $error';
  }

  @override
  String get topicHint => '주제';

  @override
  String get allTopics => '전체';

  @override
  String typingOne(String name) {
    return '$name님이 입력 중';
  }

  @override
  String typingTwo(String first, String second) {
    return '$first님과 $second님이 입력 중';
  }

  @override
  String get typingMany => '여러 명이 입력 중';

  @override
  String get typing => '입력 중';

  @override
  String get next => '다음';

  @override
  String get save => '저장';

  @override
  String get notificationChannelMessages => '메시지';

  @override
  String get notificationChannelMessagesDescription => '채팅과 채널의 새 메시지';

  @override
  String get notificationSelf => '나';

  @override
  String get notificationTestTitle => '알림이 잘 옵니다';

  @override
  String notificationTestBody(String server) {
    return '$server에서 보낸 시험 알림입니다.';
  }

  @override
  String notificationNewMessages(int count) {
    return '새 메시지 $count개';
  }

  @override
  String get topicChoose => '주제 선택';

  @override
  String get topicSearchHint => '주제 찾기 또는 새 주제 이름';

  @override
  String topicCreate(String name) {
    return '새 주제 \"$name\" 시작';
  }

  @override
  String get topicsTitle => '주제';

  @override
  String get emoji => '이모지';

  @override
  String get emojiSearchHint => '이모지 검색';

  @override
  String get emojiMore => '다른 이모지';

  @override
  String get emojiRecent => '최근 사용';

  @override
  String get emojiCustom => '커스텀';

  @override
  String get emojiSmileys => '표정과 감정';

  @override
  String get emojiPeople => '사람과 몸';

  @override
  String get emojiAnimals => '동물과 자연';

  @override
  String get emojiFood => '음식과 음료';

  @override
  String get emojiActivities => '활동';

  @override
  String get emojiTravel => '여행과 장소';

  @override
  String get emojiObjects => '사물';

  @override
  String get emojiSymbols => '기호';

  @override
  String get emojiFlags => '깃발';

  @override
  String get attach => '첨부';

  @override
  String get attachPhoto => '사진';

  @override
  String get attachCamera => '카메라';

  @override
  String get attachFile => '파일';

  @override
  String get attachPoll => '투표';

  @override
  String get attachVideoCall => '화상 회의';

  @override
  String get attachVoiceCall => '음성 통화';

  @override
  String uploading(String name) {
    return '$name 올리는 중…';
  }

  @override
  String get dropFiles => '여기에 놓으면 파일을 올립니다';

  @override
  String get dropNoFolders => '폴더는 올릴 수 없습니다. 폴더 안의 파일을 놓으십시오.';

  @override
  String uploadFailed(String name, String error) {
    return '$name을(를) 올리지 못했습니다: $error';
  }

  @override
  String uploadTooBig(String name, int limit) {
    return '$name이(가) 최대 크기 ${limit}MB를 넘습니다.';
  }

  @override
  String get pollCreateTitle => '새 투표';

  @override
  String get pollQuestion => '질문';

  @override
  String pollOption(int number) {
    return '선택지 $number';
  }

  @override
  String get pollAddOption => '선택지 추가';

  @override
  String get pollCreate => '만들기';

  @override
  String get pollNewOptionHint => '선택지 추가';

  @override
  String pollVoters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count표',
      zero: '투표 없음',
    );
    return '$_temp0';
  }

  @override
  String get callVideoLink => '화상 회의에 참여하십시오.';

  @override
  String get callVoiceLink => '음성 통화에 참여하십시오.';

  @override
  String get callVideo => '화상 회의';

  @override
  String get callVoice => '음성 통화';

  @override
  String get callJoin => '참여';

  @override
  String get editMessage => '수정';

  @override
  String get editMessageTitle => '메시지 수정';

  @override
  String get deleteMessageConfirm => '이 메시지를 삭제하시겠습니까?';

  @override
  String get deleteMessageDetail => '대화에 있는 모든 사람에게서 사라집니다.';

  @override
  String get presenceActive => '온라인';

  @override
  String get presenceIdle => '자리 비움';

  @override
  String get sectionSettings => '설정';

  @override
  String get personalSettings => '개인 설정';

  @override
  String get personalSettingsSubtitle => '프로필, 알림, 환경설정';

  @override
  String get organizationSettings => '조직 관리';

  @override
  String get language => '언어';

  @override
  String get languageSystem => '시스템 설정 따르기';

  @override
  String get topicShowOnly => '이 주제만 보기';

  @override
  String get topicDelete => '주제 삭제';

  @override
  String topicDeleteConfirm(String topic) {
    return '\"$topic\" 주제를 삭제하시겠습니까?';
  }

  @override
  String get topicDeleteDetail => '이 주제의 메시지가 모두 삭제됩니다. 되돌릴 수 없습니다.';

  @override
  String get topicDeleted => '주제를 삭제했습니다';

  @override
  String get topicMute => '주제 뮤트';

  @override
  String get topicUnmute => '뮤트 해제';

  @override
  String get topicFollow => '주제 팔로우';

  @override
  String get topicUnfollow => '팔로우 해제';

  @override
  String get orgChooseTagline => 'Zulip 조직의 주소를 입력하십시오.';

  @override
  String get orgChooseOther => '다른 서버 사용';

  @override
  String get paneNothingOpenChannel => '왼쪽 목록에서 채널을 고르십시오.';

  @override
  String get paneNothingOpen => '왼쪽 목록에서 대화를 고르십시오.';

  @override
  String get orgSwitch => '조직 변경';

  @override
  String get orgsTitle => '조직';

  @override
  String get orgCurrent => '사용 중';

  @override
  String get moveTitle => '메시지 옮기기';

  @override
  String moveFrom(String topic) {
    return '현재 주제: $topic';
  }

  @override
  String get moveScopeOne => '이 메시지';

  @override
  String get moveScopeRange => '범위 선택';

  @override
  String get moveScopeAll => '주제 전체';

  @override
  String get moveRangeStart => '시작';

  @override
  String get moveRangeEnd => '끝';

  @override
  String moveRangeCount(int count) {
    return '메시지 $count개';
  }

  @override
  String get moveTargetHint => '옮길 주제';

  @override
  String get moveExistingHint => '새 주제를 입력하거나, 아래 주제를 골라 합칩니다.';

  @override
  String get moveMergeNote => '이미 있는 주제입니다. 메시지가 이 주제에 합쳐집니다.';

  @override
  String get moveAction => '옮기기';

  @override
  String get moveMergeAction => '합치기';

  @override
  String moveProgress(int count) {
    return '메시지 $count개를 옮기는 중입니다…';
  }

  @override
  String moveDone(String topic) {
    return '옮겼습니다: $topic';
  }

  @override
  String get topicMove => '옮기기 또는 합치기';

  @override
  String get messageMove => '다른 주제로 옮기기';

  @override
  String get textSize => '글자 크기';

  @override
  String get imageCopy => '이미지 복사';

  @override
  String get imageSave => '저장';

  @override
  String get imageDownload => '다운로드';

  @override
  String get imageDownloaded => '다운로드 폴더에 저장했습니다.';

  @override
  String get imageCopied => '이미지를 복사했습니다.';

  @override
  String get imageSaved => '사진에 저장했습니다.';

  @override
  String get imageSaveDenied => '사진에 저장할 권한이 없습니다.';

  @override
  String get channelAddMembers => '멤버 추가';

  @override
  String channelAddMembersAction(int count) {
    return '$count명 추가';
  }

  @override
  String channelMembersAdded(int count) {
    return '$count명을 채널에 추가했습니다.';
  }

  @override
  String get channelAddMembersNone => '더 추가할 사람이 없습니다. 모두 이 채널에 참여하고 있습니다.';

  @override
  String get channelMembers => '참가자 관리';

  @override
  String channelMembersCount(int count) {
    return '참가자 $count명';
  }

  @override
  String get channelMembersSubtitle => '채널에 참여 중인 사람을 보고 추가하거나 내보냅니다';

  @override
  String get channelMemberYou => '나';

  @override
  String get channelMemberAdmin => '채널 관리자';

  @override
  String get channelMemberBot => '봇';

  @override
  String get channelRemoveMember => '채널에서 내보내기';

  @override
  String channelRemoveMemberConfirm(String name, String channel) {
    return '$name님을 #$channel에서 내보내시겠습니까?';
  }

  @override
  String get channelRemoveMemberDetail =>
      '더 이상 이 채널의 메시지를 받지 않습니다. 나중에 다시 추가할 수 있습니다.';

  @override
  String channelMemberRemoved(String name) {
    return '$name님을 채널에서 내보냈습니다.';
  }

  @override
  String get chatInfo => '채팅방 정보';

  @override
  String chatInfoPeople(int count) {
    return '참석자 $count명';
  }

  @override
  String get chatInfoMe => '나';

  @override
  String get chatInfoBot => '봇';

  @override
  String get imagesAll => '대화의 모든 사진';

  @override
  String get imagePrevious => '이전 사진';

  @override
  String get imageNext => '다음 사진';

  @override
  String get imagesNone => '이 대화에 사진이 없습니다.';

  @override
  String get scheduleSend => '예약 전송';

  @override
  String scheduleToday(String time) {
    return '오늘 $time';
  }

  @override
  String scheduleTomorrow(String time) {
    return '내일 $time';
  }

  @override
  String scheduleAt(String date, String time) {
    return '$date $time';
  }

  @override
  String get scheduleCustom => '날짜와 시간 직접 선택';

  @override
  String get scheduleTooSoon => '지금보다 늦은 시간을 고르십시오.';

  @override
  String get scheduleNeedsText => '보낼 내용을 먼저 입력하십시오.';

  @override
  String scheduledFor(String when) {
    return '$when에 보내도록 예약했습니다.';
  }

  @override
  String get scheduledMessages => '예약 메시지';

  @override
  String get scheduledMessagesNone => '예약된 메시지가 없습니다.';

  @override
  String scheduledCount(int count) {
    return '예약된 메시지 $count개';
  }

  @override
  String get scheduledFailed => '보내지 못함';

  @override
  String get scheduledSendNow => '지금 보내기';

  @override
  String get scheduledReschedule => '시간 바꾸기';

  @override
  String get scheduledEdit => '내용 고치기';

  @override
  String get scheduledCancel => '예약 취소';

  @override
  String get scheduledCancelConfirm => '이 메시지의 예약을 취소하시겠습니까? 메시지는 보내지 않습니다.';

  @override
  String get scheduledOpenChat => '대화 열기';

  @override
  String get moreOptions => '더 보기';

  @override
  String get peopleFilter => '보기';

  @override
  String get peopleFilterClear => '모든 사람 보기';

  @override
  String peopleOnline(int count) {
    return '접속 중 $count';
  }

  @override
  String get peopleEveryone => '모든 사람';

  @override
  String get peopleMembers => '멤버';

  @override
  String get peopleGuests => '게스트';

  @override
  String get deactivatedChatsShow => '비활성 계정과의 채팅 표시';

  @override
  String get deactivatedChatsHide => '비활성 계정과의 채팅 숨기기';

  @override
  String get deactivatedAccount => '비활성 계정';

  @override
  String get memberSettings => '구성원 관리';

  @override
  String get memberSettingsSubtitle => '역할, 채널, 그룹, 비활성화';

  @override
  String get memberSettingsOne => '구성원 설정';

  @override
  String get channelAdmin => '채널 관리';

  @override
  String get channelAdminSubtitle => '채널 만들기, 이름과 설명, 보관';

  @override
  String get channelOpen => '채널 열기';

  @override
  String get channelRename => '이름 바꾸기';

  @override
  String get channelUnarchive => '보관 해제';

  @override
  String get channelActive => '활성';

  @override
  String get channelArchived => '보관됨';

  @override
  String get channelNoArchived => '보관한 채널이 없습니다.';

  @override
  String get groupSettings => '그룹 관리';

  @override
  String get groupSettingsSubtitle => '그룹 만들기, 구성원, 비활성화';

  @override
  String get mentionAllChannel => '이 채널의 모든 사람에게 알림';

  @override
  String get mentionAllDm => '이 대화의 모든 사람에게 알림';

  @override
  String get mentionTopic => '이 주제에 참여한 사람에게 알림';

  @override
  String mentionGroup(int count) {
    return '그룹 · $count명';
  }

  @override
  String get commandMe => '내 행동으로 표시합니다';

  @override
  String peopleAll(int count) {
    return '전체 $count';
  }

  @override
  String get peopleNoneOnline => '지금 접속 중인 사람이 없습니다.';

  @override
  String get orgColor => '조직 색';

  @override
  String get orgColorOwnSubtitle => '이 조직을 나에게만 이 색으로 보여 줍니다';

  @override
  String get serverUrlHint => 'your-org.zulipchat.com';

  @override
  String get serverUrlInvalid => 'your-org.zulipchat.com과 같은 주소를 입력하십시오.';

  @override
  String get orgAdd => '조직 추가';
}
