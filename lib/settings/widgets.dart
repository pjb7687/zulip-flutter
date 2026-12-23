import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../api/zulip_api.dart';
import '../store/store.dart';
import '../ui/adaptive.dart';
import '../ui/common.dart';
import '../ui/theme.dart';
import 'settings_data.dart';

/// The settings screens' own words, in Korean or English, kept beside the
/// code that shows them rather than in the app's ARB files: there are
/// hundreds, and each is used once.
extension Tr on BuildContext {
  bool get isKorean => Localizations.localeOf(this).languageCode == 'ko';
  String t(String ko, String en) => isKorean ? ko : en;
}

/// One option in a choice.
class Choice<T> {
  const Choice(this.value, this.ko, this.en, {this.detailKo, this.detailEn});

  final T value;
  final String ko;
  final String en;
  final String? detailKo;
  final String? detailEn;

  String label(BuildContext context) => context.t(ko, en);
  String? detail(BuildContext context) =>
      detailKo == null ? null : context.t(detailKo!, detailEn ?? detailKo!);
}

SettingsData settingsOf(BuildContext context) => StoreScope.of(context).settings;

/// Reports a failed save in a snack bar.
Future<bool> runSave(BuildContext context, Future<void> Function() save) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = context.t('저장하지 못했습니다', 'Couldn\'t save');
  try {
    await save();
    return true;
  } on ZulipApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$failed: ${e.message}')));
  } on Object catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$failed: $e')));
  }
  return false;
}

void showLocked(BuildContext context, {bool owner = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(owner
          ? context.t('조직 소유자만 바꿀 수 있습니다', 'Only organization owners can change this')
          : context.t('조직 관리자만 바꿀 수 있습니다', 'Only organization administrators can change this')),
    ));
}

// Page structure.

/// A settings screen: grouped cards on the grouped background, rebuilt
/// when the settings change.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.title,
    required this.builder,
    this.notice,
    this.noticeIcon = Icons.lock_outline_rounded,
    this.actions,
    this.floatingActionButton,
  });

  final String title;
  final List<Widget> Function(BuildContext context, SettingsData data) builder;

  /// A note above everything, e.g. that only administrators can change it.
  final String? notice;
  final IconData noticeIcon;
  final List<Widget>? actions;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.groupedBackground,
      appBar: AppBar(
        title: Text(title),
        backgroundColor: colors.groupedBackground,
        surfaceTintColor: Colors.transparent,
        actions: actions,
      ),
      floatingActionButton: floatingActionButton,
      body: ListenableBuilder(
        listenable: data,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (notice != null) NoticeBanner(notice!, icon: noticeIcon),
            ..._build(context, data),
          ],
        ),
      ),
    );
  }
}

extension on SettingsPage {
  /// The rows, or a note if the server's data surprised us: better than
  /// a blank screen.
  List<Widget> _build(BuildContext context, SettingsData data) {
    try {
      return builder(context, data);
    } on Object catch (e, stack) {
      debugPrint('SettingsPage $title: $e\n$stack');
      return [EmptyNote(context.t('이 화면을 그리지 못했습니다: $e', 'Couldn\'t show this screen: $e'))];
    }
  }
}

/// A note in a tinted box, with a lock or info icon.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner(this.text, {super.key, this.icon = Icons.lock_outline_rounded});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: ShapeDecoration(
        color: primary.withValues(alpha: 0.08),
        shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 13.5, height: 1.45, color: colors.textSecondary)),
        ),
      ]),
    );
  }
}

/// Rows in a rounded card, under an optional heading and over an
/// optional footnote.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.label, this.footer, required this.children});

  final String? label;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final data = StoreScope.maybeOf(context)?.settings;
    final rows = [
      for (final c in children)
        if (!(c is SizedBox && c.height == 0) && !(data != null && c is MaybeHidden && !(c as MaybeHidden).shownIn(data))) c,
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (label != null) SectionLabel(label!, padding: const EdgeInsets.fromLTRB(6, 20, 6, 8)),
      if (label == null) const SizedBox(height: 16),
      Material(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 16, color: colors.divider),
            rows[i],
          ],
        ]),
      ),
      if (footer != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Text(footer!, style: TextStyle(fontSize: 12.5, height: 1.45, color: colors.textTertiary)),
        ),
    ]);
  }
}

/// A row that knows before building whether it has anything to show, so
/// that [SettingsGroup] can leave it out with its divider.
abstract interface class MaybeHidden {
  bool shownIn(SettingsData data);
}

/// Nothing, for a setting the server doesn't have.
const hidden = SizedBox(height: 0);

/// A plain row: a title, an optional subtitle, and a value or control on
/// the right.
class SettingTile extends StatelessWidget {
  const SettingTile({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.leading,
    this.onTap,
    this.enabled = true,
    this.destructive = false,
    this.chevron,
  });

  final String title;
  final String? subtitle;

  /// Shown on the right, dimmed: the current choice.
  final String? value;
  final Widget? trailing;
  final Widget? leading;
  final VoidCallback? onTap;

  /// Dimmed, but still tappable to say why.
  final bool enabled;
  final bool destructive;
  final bool? chevron;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final showChevron = chevron ?? (trailing == null && onTap != null && !destructive);
    return InkWell(
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: theme.textTheme.bodyLarge!.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                        color: destructive ? colors.badge : null)),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!,
                        style: theme.textTheme.bodySmall!.copyWith(height: 1.4, color: colors.textSecondary)),
                  ),
              ]),
            ),
            if (value != null)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.42),
                  child: Text(value!,
                      textAlign: TextAlign.end,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, color: colors.textSecondary)),
                ),
              ),
            if (trailing != null) Padding(padding: const EdgeInsets.only(left: 8), child: trailing),
            if (showChevron)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Icon(Icons.chevron_right_rounded, color: colors.textTertiary),
              ),
          ]),
        ),
      ),
    );
  }
}

/// A row that opens another screen, with an icon in a tinted square.
class NavTile extends StatelessWidget {
  const NavTile({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.locked = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  /// Viewable, but not changeable by us.
  final bool locked;

  @override
  Widget build(BuildContext context) => SettingTile(
        title: title,
        subtitle: subtitle,
        onTap: onTap,
        leading: Container(
          width: 32,
          height: 32,
          decoration: ShapeDecoration(
            color: color.withValues(alpha: 0.13),
            shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        trailing: locked
            ? Icon(Icons.lock_outline_rounded, size: 16, color: AppColors.of(context).textTertiary)
            : null,
        chevron: true,
      );
}

Future<void> push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

// Pickers.

/// A sheet of choices with a check by the current one.  Returns the
/// choice in a record, as null may itself be a choice.
Future<({T value})?> pickChoice<T>(
  BuildContext context, {
  required String title,
  required List<Choice<T>> choices,
  required Object? current,
}) =>
    showSheet<({T value})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        final colors = AppColors.of(context);
        final primary = Theme.of(context).colorScheme.primary;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text(title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600)),
              ),
              Flexible(
                child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
                  for (final c in choices)
                    InkWell(
                      onTap: () => Navigator.pop(context, (value: c.value)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(c.label(context),
                                  style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: c.value == current ? FontWeight.w600 : FontWeight.w400,
                                      color: c.value == current ? primary : colors.text)),
                              if (c.detail(context) case final detail?)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(detail,
                                      style: TextStyle(fontSize: 12.5, color: colors.textSecondary)),
                                ),
                            ]),
                          ),
                          if (c.value == current) Icon(Icons.check_rounded, color: primary, size: 22),
                        ]),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        );
      },
    );

/// Asks for text, one line or several; null if cancelled.  Unlike
/// [promptText] it allows an empty answer.
Future<String?> promptValue(
  BuildContext context, {
  required String title,
  String? message,
  String initial = '',
  String? hint,
  int? maxLength,
  bool multiline = false,
  TextInputType? keyboardType,
  bool obscure = false,
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (message != null) ...[
          Text(message, style: TextStyle(fontSize: 13.5, color: AppColors.of(context).textSecondary)),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: controller,
          autofocus: true,
          maxLength: maxLength,
          minLines: multiline ? 3 : 1,
          maxLines: multiline ? 8 : 1,
          obscureText: obscure,
          keyboardType: keyboardType ?? (multiline ? TextInputType.multiline : null),
          decoration: InputDecoration(hintText: hint),
        ),
      ]),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: AppColors.of(context).textSecondary),
          child: Text(context.t('취소', 'Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: Text(context.t('저장', 'Save')),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

// Rows bound to a setting.

/// Whether to show and allow a setting row: hidden if the server doesn't
/// have it, dimmed if we may not change it.
({bool show, bool editable}) _access(SettingsData data, SettingTarget target, String key) =>
    (show: data.has(target, key), editable: data.canEdit(target, key));

void _locked(BuildContext context, String key) =>
    showLocked(context, owner: SettingsData.ownerOnly.contains(key));

class BoolSetting extends StatelessWidget implements MaybeHidden {
  @override
  bool shownIn(SettingsData data) => data.has(target, settingKey);

  const BoolSetting(this.target, this.settingKey, this.title, {super.key, this.subtitle});

  final SettingTarget target;
  final String settingKey;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final access = _access(data, target, settingKey);
    if (!access.show) return hidden;
    final value = data.value(target, settingKey) == true;
    void set(bool v) => runSave(context, () => data.save(target, {settingKey: v}));
    return SettingTile(
      title: title,
      subtitle: subtitle,
      enabled: access.editable,
      onTap: access.editable ? () => set(!value) : () => _locked(context, settingKey),
      trailing: Switch.adaptive(value: value, onChanged: access.editable ? set : null),
    );
  }
}

class ChoiceSetting<T> extends StatelessWidget implements MaybeHidden {
  @override
  bool shownIn(SettingsData data) => data.has(target, settingKey);

  const ChoiceSetting(this.target, this.settingKey, this.title, this.choices, {super.key, this.subtitle});

  final SettingTarget target;
  final String settingKey;
  final String title;
  final String? subtitle;
  final List<Choice<T>> choices;

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final access = _access(data, target, settingKey);
    if (!access.show) return hidden;
    final current = data.value(target, settingKey);
    final label = choices.where((c) => c.value == current).firstOrNull?.label(context) ?? '${current ?? ''}';
    return SettingTile(
      title: title,
      subtitle: subtitle,
      value: label,
      enabled: access.editable,
      onTap: () async {
        if (!access.editable) return _locked(context, settingKey);
        final picked = await pickChoice(context, title: title, choices: choices, current: current);
        if (picked == null || picked.value == current || !context.mounted) return;
        await runSave(context, () => data.save(target, {settingKey: picked.value}));
      },
    );
  }
}

class TextSetting extends StatelessWidget implements MaybeHidden {
  @override
  bool shownIn(SettingsData data) => data.has(target, settingKey);

  const TextSetting(this.target, this.settingKey, this.title,
      {super.key, this.subtitle, this.maxLength, this.multiline = false, this.hint, this.emptyLabel, this.json = false});

  final SettingTarget target;
  final String settingKey;
  final String title;
  final String? subtitle;
  final int? maxLength;
  final bool multiline;
  final String? hint;

  /// Shown when the value is empty.
  final String? emptyLabel;

  /// Whether the API takes this string as JSON.
  final bool json;

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final access = _access(data, target, settingKey);
    if (!access.show) return hidden;
    final current = (data.value(target, settingKey) as String?) ?? '';
    return SettingTile(
      title: title,
      subtitle: multiline ? (current.isEmpty ? emptyLabel ?? subtitle : current) : subtitle,
      value: multiline ? null : (current.isEmpty ? emptyLabel : current),
      enabled: access.editable,
      onTap: () async {
        if (!access.editable) return _locked(context, settingKey);
        final v = await promptValue(context,
            title: title, initial: current, maxLength: maxLength, multiline: multiline, hint: hint);
        if (v == null || v == current || !context.mounted) return;
        await runSave(context,
            () => data.save(target, {settingKey: json ? SettingsData.json(v) : v}, local: {settingKey: v}));
      },
    );
  }
}

class NumberSetting extends StatelessWidget implements MaybeHidden {
  @override
  bool shownIn(SettingsData data) => data.has(target, settingKey);

  const NumberSetting(this.target, this.settingKey, this.title, {super.key, this.subtitle, this.unit, this.min, this.max});

  final SettingTarget target;
  final String settingKey;
  final String title;
  final String? subtitle;
  final String? unit;
  final int? min;
  final int? max;

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final access = _access(data, target, settingKey);
    if (!access.show) return hidden;
    final current = data.value(target, settingKey);
    return SettingTile(
      title: title,
      subtitle: subtitle,
      value: current == null ? '' : '$current${unit ?? ''}',
      enabled: access.editable,
      onTap: () async {
        if (!access.editable) return _locked(context, settingKey);
        final v = await promptValue(context,
            title: title,
            initial: '${current ?? ''}',
            keyboardType: TextInputType.number,
            message: min != null && max != null ? '$min–$max' : null);
        final n = int.tryParse(v?.trim() ?? '');
        if (n == null || n == current || !context.mounted) return;
        if ((min != null && n < min!) || (max != null && n > max!)) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(context.t('$min에서 $max 사이로 입력하십시오', 'Enter $min to $max'))));
          return;
        }
        await runSave(context, () => data.save(target, {settingKey: n}));
      },
    );
  }
}

/// A time limit in seconds, as a choice of common ones or a custom number
/// of minutes; null (sent as `"unlimited"`) for none.
class TimeLimitSetting extends StatelessWidget implements MaybeHidden {
  @override
  bool shownIn(SettingsData data) => data.has(SettingTarget.realm, settingKey);

  const TimeLimitSetting(this.settingKey, this.title, {super.key, this.subtitle, this.allowUnlimited = true});

  final String settingKey;
  final String title;
  final String? subtitle;
  final bool allowUnlimited;

  static const _presets = [120, 600, 3600, 86400, 604800];

  static String describe(BuildContext context, int? seconds) {
    if (seconds == null) return context.t('제한 없음', 'Any time');
    if (seconds % 604800 == 0) return context.t('${seconds ~/ 604800}주', '${seconds ~/ 604800} week(s)');
    if (seconds % 86400 == 0) return context.t('${seconds ~/ 86400}일', '${seconds ~/ 86400} day(s)');
    if (seconds % 3600 == 0) return context.t('${seconds ~/ 3600}시간', '${seconds ~/ 3600} hour(s)');
    return context.t('${seconds ~/ 60}분', '${seconds ~/ 60} minute(s)');
  }

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final access = _access(data, SettingTarget.realm, settingKey);
    if (!access.show) return hidden;
    final current = data.realm[settingKey] as int?;
    return SettingTile(
      title: title,
      subtitle: subtitle,
      value: describe(context, current),
      enabled: access.editable,
      onTap: () async {
        if (!access.editable) return _locked(context, settingKey);
        final picked = await pickChoice<int?>(context, title: title, current: current, choices: [
          if (allowUnlimited) const Choice(null, '제한 없음', 'Any time'),
          for (final s in _presets) Choice(s, describe(context, s), describe(context, s)),
          const Choice(-1, '직접 입력 (분)', 'Custom (minutes)'),
        ]);
        if (picked == null || !context.mounted) return;
        var seconds = picked.value;
        if (seconds == -1) {
          final v = await promptValue(context,
              title: title, initial: current == null ? '' : '${current ~/ 60}', keyboardType: TextInputType.number,
              message: context.t('분 단위', 'In minutes'));
          final minutes = int.tryParse(v?.trim() ?? '');
          if (minutes == null || minutes <= 0 || !context.mounted) return;
          seconds = minutes * 60;
        }
        if (seconds == current) return;
        await runSave(
            context,
            () => data.save(SettingTarget.realm, {settingKey: seconds ?? SettingsData.json('unlimited')},
                local: {settingKey: seconds}));
      },
    );
  }
}

// Group settings.

/// Which groups a group setting may be, as the server allows.
class GroupRule {
  const GroupRule({this.everyone = false, this.nobody = true, this.systemOnly});

  final bool everyone;
  final bool nobody;

  /// The only system groups allowed, with no custom combinations.
  final List<String>? systemOnly;
}

const groupRules = <String, GroupRule>{
  'can_access_all_users_group': GroupRule(systemOnly: ['role:everyone', 'role:members']),
  'can_create_web_public_channel_group':
      GroupRule(systemOnly: ['role:moderators', 'role:administrators', 'role:owners', 'role:nobody']),
  'can_delete_own_message_group': GroupRule(everyone: true),
  'can_mention_many_users_group': GroupRule(everyone: true),
  'can_move_messages_between_topics_group': GroupRule(everyone: true),
  'can_resolve_topics_group': GroupRule(everyone: true),
  'can_set_topics_policy_group': GroupRule(everyone: true),
  'can_summarize_topics_group': GroupRule(everyone: true),
  'direct_message_initiator_group': GroupRule(everyone: true),
  'direct_message_permission_group': GroupRule(everyone: true),
  'workplace_users_group': GroupRule(everyone: true),
  'can_manage_all_groups': GroupRule(nobody: false),
  'can_manage_billing_group': GroupRule(nobody: false),
};

const _systemGroupNames = <String, (String, String)>{
  'role:internet': ('인터넷의 모든 사람', 'Everyone on the internet'),
  'role:everyone': ('관리자, 운영자, 멤버, 게스트', 'Admins, moderators, members and guests'),
  'role:members': ('관리자, 운영자, 멤버', 'Admins, moderators and members'),
  'role:fullmembers': ('관리자, 운영자, 정회원', 'Admins, moderators and full members'),
  'role:moderators': ('관리자, 운영자', 'Admins and moderators'),
  'role:administrators': ('관리자', 'Admins'),
  'role:owners': ('소유자', 'Owners'),
  'role:nobody': ('아무도 없음', 'Nobody'),
};

String groupName(BuildContext context, Map<String, dynamic> group) {
  final name = group['name'] as String;
  if (group['is_system_group'] == true) {
    final known = _systemGroupNames[name];
    if (known != null) return context.t(known.$1, known.$2);
  }
  return name;
}

/// A group setting's value in words: a group's name, or the people and
/// groups in a combination.
String describeGroupSetting(BuildContext context, SettingsData data, Object? value) {
  if (value is int) {
    final group = data.groupById(value);
    return group == null ? '#$value' : groupName(context, group);
  }
  if (value is Map) {
    final names = [
      for (final g in (value['direct_subgroups'] as List?) ?? const [])
        if (data.groupById(g as int) case final group?) groupName(context, group),
      for (final u in (value['direct_members'] as List?) ?? const []) data.nameOf(u as int),
    ];
    if (names.isEmpty) return context.t('아무도 없음', 'Nobody');
    if (names.length <= 2) return names.join(', ');
    return context.t('${names.take(2).join(', ')} 외 ${names.length - 2}', '${names.take(2).join(', ')} +${names.length - 2}');
  }
  return '';
}

class GroupSetting extends StatelessWidget implements MaybeHidden {
  @override
  bool shownIn(SettingsData data) => data.has(SettingTarget.realm, settingKey);

  const GroupSetting(this.settingKey, this.title, {super.key, this.subtitle});

  final String settingKey;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final access = _access(data, SettingTarget.realm, settingKey);
    if (!access.show) return hidden;
    final current = data.realm[settingKey];
    return SettingTile(
      title: title,
      subtitle: subtitle,
      value: describeGroupSetting(context, data, current),
      enabled: access.editable,
      onTap: () async {
        if (!access.editable) return _locked(context, settingKey);
        final picked = await pickGroupSetting(context, title: title, rule: groupRules[settingKey] ?? const GroupRule(), current: current);
        if (picked == null || !context.mounted) return;
        await runSave(context, () => data.save(SettingTarget.realm, {settingKey: picked}));
      },
    );
  }
}

/// Picks a group-setting value: a system group, one of the organization's
/// groups, or a combination of people and groups.
Future<Object?> pickGroupSetting(BuildContext context,
    {required String title, required GroupRule rule, required Object? current}) async {
  final data = settingsOf(context);
  final system = rule.systemOnly ??
      [
        if (rule.everyone) 'role:everyone',
        'role:members',
        'role:fullmembers',
        'role:moderators',
        'role:administrators',
        'role:owners',
        if (rule.nobody) 'role:nobody',
      ];
  final choices = <Choice<Object?>>[
    for (final name in system)
      if (data.systemGroup(name) case final g?)
        Choice<Object?>(g['id'] as int, _systemGroupNames[name]!.$1, _systemGroupNames[name]!.$2),
    if (rule.systemOnly == null) ...[
      for (final g in data.groups)
        if (g['is_system_group'] != true && g['deactivated'] != true)
          Choice<Object?>(g['id'] as int, g['name'] as String, g['name'] as String,
              detailKo: '사용자 그룹', detailEn: 'User group'),
      const Choice<Object?>('custom', '사람과 그룹 직접 고르기…', 'Choose people and groups…'),
    ],
  ];
  final picked = await pickChoice<Object?>(context, title: title, choices: choices, current: current is int ? current : (current is Map ? 'custom' : null));
  if (picked == null || !context.mounted) return null;
  if (picked.value != 'custom') return picked.value;
  return Navigator.of(context).push<Object?>(MaterialPageRoute(
    builder: (_) => _GroupCombinationPage(title: title, initial: current),
  ));
}

class _GroupCombinationPage extends StatefulWidget {
  const _GroupCombinationPage({required this.title, required this.initial});

  final String title;
  final Object? initial;

  @override
  State<_GroupCombinationPage> createState() => _GroupCombinationPageState();
}

class _GroupCombinationPageState extends State<_GroupCombinationPage> {
  final Set<int> _users = {};
  final Set<int> _groups = {};
  String _query = '';

  @override
  void initState() {
    super.initState();
    final v = widget.initial;
    if (v is Map) {
      _users.addAll(((v['direct_members'] as List?) ?? const []).cast<int>());
      _groups.addAll(((v['direct_subgroups'] as List?) ?? const []).cast<int>());
    } else if (v is int) {
      _groups.add(v);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final colors = AppColors.of(context);
    final q = _query.toLowerCase();
    final groups = [
      for (final g in data.groups)
        if (g['deactivated'] != true &&
            (g['is_system_group'] != true || _systemGroupNames.containsKey(g['name'])) &&
            g['name'] != 'role:internet' &&
            groupName(context, g).toLowerCase().contains(q))
          g,
    ];
    final people = [
      for (final u in data.activeHumans)
        if ((u['full_name'] as String).toLowerCase().contains(q)) u,
    ];
    return Scaffold(
      backgroundColor: colors.groupedBackground,
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: colors.groupedBackground,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, {
              'direct_members': _users.toList()..sort(),
              'direct_subgroups': _groups.toList()..sort(),
            }),
            child: Text(context.t('완료', 'Done')),
          ),
        ],
      ),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom), children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: context.t('이름으로 찾기', 'Search by name'),
            ),
          ),
        ),
        SettingsGroup(label: context.t('그룹', 'Groups'), children: [
          for (final g in groups)
            CheckboxListTile(
              value: _groups.contains(g['id']),
              title: Text(groupName(context, g)),
              onChanged: (v) => setState(() => v! ? _groups.add(g['id'] as int) : _groups.remove(g['id'])),
            ),
        ]),
        SettingsGroup(label: context.t('사람', 'People'), children: [
          for (final u in people)
            CheckboxListTile(
              value: _users.contains(u['user_id']),
              title: Text(u['full_name'] as String),
              subtitle: emailOf(u) == null ? null : Text(emailOf(u)!),
              onChanged: (v) => setState(() => v! ? _users.add(u['user_id'] as int) : _users.remove(u['user_id'])),
            ),
        ]),
      ]),
    );
  }
}

// Channels.

/// The organization's channels we can see, fetched once per screen.
Future<List<Channel>> loadChannels(BuildContext context) => StoreScope.of(context).api.getChannels();

/// One of the organization's channel settings, like where new channels
/// are announced; -1 for none.
class ChannelSetting extends StatelessWidget implements MaybeHidden {
  @override
  bool shownIn(SettingsData data) => data.has(SettingTarget.realm, settingKey);

  const ChannelSetting(this.settingKey, this.title, {super.key, this.subtitle});

  final String settingKey;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final store = StoreScope.of(context);
    final access = _access(data, SettingTarget.realm, settingKey);
    if (!access.show) return hidden;
    final current = data.realm[settingKey] as int?;
    final name = current == null || current < 0
        ? context.t('사용 안 함', 'Disabled')
        : '#${store.subscriptions[current]?.name ?? current}';
    return SettingTile(
      title: title,
      subtitle: subtitle,
      value: name,
      enabled: access.editable,
      onTap: () async {
        if (!access.editable) return _locked(context, settingKey);
        final List<Channel> channels;
        try {
          channels = await loadChannels(context);
        } on Object {
          return;
        }
        if (!context.mounted) return;
        final picked = await pickChoice<int>(context, title: title, current: current ?? -1, choices: [
          const Choice(-1, '사용 안 함', 'Disabled'),
          for (final c in channels..sort((a, b) => a.name.compareTo(b.name)))
            Choice(c.streamId, '#${c.name}', '#${c.name}'),
        ]);
        if (picked == null || picked.value == current || !context.mounted) return;
        await runSave(context, () => data.save(SettingTarget.realm, {settingKey: picked.value}));
      },
    );
  }
}

/// A list row with a delete or more button, for list settings.
class ItemTile extends StatelessWidget {
  const ItemTile({super.key, required this.title, this.subtitle, this.leading, this.onTap, this.onDelete, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? leading;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SettingTile(
        title: title,
        subtitle: subtitle,
        leading: leading,
        onTap: onTap,
        chevron: onTap != null && onDelete == null && trailing == null,
        trailing: trailing ??
            (onDelete == null
                ? null
                : IconButton(
                    onPressed: onDelete,
                    tooltip: context.t('삭제', 'Delete'),
                    icon: Icon(Icons.delete_outline_rounded, color: AppColors.of(context).textTertiary),
                  )),
      );
}

/// A centered note for an empty list.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
        child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: AppColors.of(context).textTertiary)),
      );
}

/// A full-width button under a list, to add to it.
class AddButton extends StatelessWidget {
  const AddButton(this.label, {super.key, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: FilledButton.tonalIcon(
          onPressed: onPressed,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          icon: const Icon(Icons.add_rounded),
          label: Text(label),
        ),
      );
}

/// Asks before something that can't be undone.
Future<bool> confirmDanger(BuildContext context, String title, String message, String action) =>
    confirm(context, title: title, message: message, action: action, destructive: true);

String formatDate(BuildContext context, int seconds) {
  final d = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  return context.isKorean
      ? '${d.year}. ${d.month}. ${d.day}.'
      : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

String formatBytes(num bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

/// The role's name.
String roleName(BuildContext context, int role) => switch (role) {
      Role.owner => context.t('소유자', 'Owner'),
      Role.admin => context.t('관리자', 'Administrator'),
      Role.moderator => context.t('운영자', 'Moderator'),
      Role.guest => context.t('게스트', 'Guest'),
      _ => context.t('멤버', 'Member'),
    };

/// A user's address to show, from their raw data: the real one, or none
/// rather than Zulip's made-up one.
String? emailOf(Map<String, dynamic>? user) =>
    visibleEmailOf(user?['delivery_email'] as String?, user?['email'] as String?);

/// A user's avatar from their API JSON: with the dot for whether they are
/// online, like every avatar, when the store knows them.
Widget avatarOf(Map<String, dynamic>? user, {double size = 36}) => Builder(builder: (context) {
      final known = StoreScope.maybeOf(context)?.users[user?['user_id']];
      if (known != null) return UserAvatar(user: known, size: size);
      return Avatar(name: (user?['full_name'] as String?) ?? '', url: user?['avatar_url'] as String?, size: size);
    });
