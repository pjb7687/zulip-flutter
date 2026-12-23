import 'package:material_ui/material_ui.dart';

import '../auth/account.dart';
import '../config/org_color.dart';
import '../settings/widgets.dart' show Tr;
import '../store/session.dart';
import 'common.dart';
import 'login_page.dart';
import 'theme.dart';

/// The origin of [server] as accounts keep it, without a trailing slash.
String serverKey(Uri server) => server.origin;

/// Opens the login for another organization, or for [server]; on success
/// the app switches to it.
Future<void> addOrganization(BuildContext context, {Uri? server}) {
  final session = SessionScope.of(context);
  return Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (routeContext) => LoginPage(
      server: server,
      onCancel: () => Navigator.pop(routeContext),
      onLoggedIn: (account) {
        Navigator.pop(routeContext);
        session.logIn(account);
      },
    ),
  ));
}

/// [input] as a Zulip server's address: `https://` is assumed, and a path,
/// query or fragment is dropped.  Null if it can't be one.
Uri? parseServerUrl(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'https://$text';
  final url = Uri.tryParse(text);
  if (url == null || (url.scheme != 'https' && url.scheme != 'http') || url.host.isEmpty || !url.host.contains('.') && url.host != 'localhost') {
    return null;
  }
  return Uri(scheme: url.scheme, host: url.host, port: url.hasPort ? url.port : null);
}

/// Asks for the Zulip server to log in to, by its address.
class ServerEntry extends StatefulWidget {
  const ServerEntry({super.key, required this.onPick});

  final ValueChanged<Uri> onPick;

  @override
  State<ServerEntry> createState() => _ServerEntryState();
}

class _ServerEntryState extends State<ServerEntry> {
  final _field = TextEditingController();
  bool _invalid = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _submit() {
    final url = parseServerUrl(_field.text);
    if (url == null) {
      setState(() => _invalid = true);
      return;
    }
    widget.onPick(url);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _field,
        autofocus: true,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textInputAction: TextInputAction.go,
        onChanged: (_) {
          if (_invalid) setState(() => _invalid = false);
        },
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          hintText: l10n.serverUrlHint,
          errorText: _invalid ? l10n.serverUrlInvalid : null,
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        onPressed: _submit,
        child: Text(l10n.next),
      ),
    ]);
  }
}

/// An organization in a list: a letter mark (in the organization's colour,
/// when one was chosen), its name and its host.
class OrgTile extends StatelessWidget {
  const OrgTile({super.key, required this.name, required this.host, this.color, this.subtitle, this.trailing, this.onTap});

  final String name;
  final String host;

  /// The organization's colour ([OrgColor]).
  final Color? color;

  /// Shown under the name instead of [host].
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final primary = theme.colorScheme.primary;
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: color ?? primary.withValues(alpha: 0.12),
              shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(letter,
                style: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: color != null ? OrgColor.on(color!) : primary)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
              ...[
                const SizedBox(height: 2),
                Text(subtitle ?? host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall!.copyWith(color: colors.textSecondary)),
              ],
            ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ]),
      ),
    );
  }
}

/// More's list of organizations in a generic app: the ones logged in to
/// (tap to switch), and a row to log in to another.
class OrganizationsCard extends StatelessWidget {
  const OrganizationsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final l10n = context.l10n;
    final colors = AppColors.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    final current = session.account;
    final rows = <Widget>[
      for (final a in session.accounts)
        OrgTile(
          name: a.realmName ?? Uri.parse(a.realmUrl).host,
          host: Uri.parse(a.realmUrl).host,
          color: a.color == null ? null : Color(a.color!),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (a.key == current?.key)
              Icon(Icons.check_circle_rounded, color: primary, semanticLabel: l10n.orgCurrent),
            _AccountMenu(account: a),
          ]),
          onTap: a.key == current?.key ? null : () => session.switchTo(a),
        ),
      const AddOrgRow(),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionLabel(l10n.orgsTitle, padding: const EdgeInsets.fromLTRB(6, 14, 6, 8)),
      Material(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 64, color: colors.divider),
            rows[i],
          ],
        ]),
      ),
    ]);
  }
}

/// An organization's menu in the list: logging out of it, the one in use
/// or another, which takes it from the list.
class _AccountMenu extends StatelessWidget {
  const _AccountMenu({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return PopupMenuButton<void>(
      tooltip: context.t('조직 메뉴', 'Organization menu'),
      icon: Icon(Icons.more_vert_rounded, color: AppColors.of(context).textSecondary),
      itemBuilder: (context) => [
        PopupMenuItem<void>(onTap: () => _logOut(context, session), child: Text(context.l10n.logout)),
      ],
    );
  }

  Future<void> _logOut(BuildContext context, Session session) async {
    final name = account.realmName ?? Uri.parse(account.realmUrl).host;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.logout),
        content: Text(context.l10n.logoutConfirm(name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l10n.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.of(context).badge),
            child: Text(context.l10n.logout),
          ),
        ],
      ),
    );
    if (ok == true) await session.logOutOf(account);
  }
}

/// A row that opens the login for another organization.
class AddOrgRow extends StatelessWidget {
  const AddOrgRow({super.key});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: () => addOrganization(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(children: [
          SizedBox(width: 38, child: Icon(Icons.add_rounded, color: primary)),
          const SizedBox(width: 12),
          Text(context.l10n.orgAdd, style: Theme.of(context).textTheme.titleMedium!.copyWith(color: primary)),
        ]),
      ),
    );
  }
}

/// A computer's organization switcher, from the rail beside [anchor] (the
/// button's rectangle on screen): the organizations logged in to, the
/// current one checked, then a row to log in to another.
Future<void> showOrgMenu(BuildContext context, Rect anchor) async {
  final session = SessionScope.of(context);
  final l10n = context.l10n;
  final theme = Theme.of(context);
  final colors = AppColors.of(context);
  final current = session.account;

  PopupMenuItem<Object> item(Object value, String name, String host, {bool checked = false, int? color}) =>
      PopupMenuItem<Object>(
        value: value,
        enabled: !checked,
        height: 52,
        child: Row(children: [
          SizedBox(
            width: 28,
            child: checked ? Icon(Icons.check_rounded, size: 20, color: theme.colorScheme.primary) : null,
          ),
          const SizedBox(width: 8),
          // The organization's colour, as its navigation wears it.
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color == null ? colors.fill : Color(color),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall!.copyWith(color: colors.text)),
              Text(host, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
            ]),
          ),
        ]),
      );

  final overlay = Overlay.of(context, rootOverlay: true).context.findRenderObject()! as RenderBox;
  final at = overlay.globalToLocal(anchor.topRight) & Size(0, anchor.height);
  const add = Object();
  final picked = await showMenu<Object>(
    context: context,
    useRootNavigator: true,
    position: RelativeRect.fromRect(at.translate(6, 0), Offset.zero & overlay.size),
    constraints: const BoxConstraints(minWidth: 240, maxWidth: 340),
    items: [
      for (final a in session.accounts)
        item(a, a.realmName ?? Uri.parse(a.realmUrl).host, Uri.parse(a.realmUrl).host,
            checked: a.key == current?.key, color: a.color),
      const PopupMenuDivider(),
      PopupMenuItem<Object>(
        value: add,
        height: 48,
        child: Row(children: [
          SizedBox(width: 28, child: Icon(Icons.add_rounded, size: 20, color: theme.colorScheme.primary)),
          const SizedBox(width: 8),
          Text(l10n.orgAdd, style: theme.textTheme.titleSmall!.copyWith(color: theme.colorScheme.primary)),
        ]),
      ),
    ],
  );
  if (!context.mounted) return;
  if (picked case final Account account) {
    await session.switchTo(account);
  } else if (identical(picked, add)) {
    await addOrganization(context);
  }
}

/// A phone's organization switcher, from the tab bar: the organizations
/// logged in to, the current one checked, then a row to log in to another.
Future<void> showOrgSheet(BuildContext context) {
  final session = SessionScope.of(context);
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final l10n = sheetContext.l10n;
      final primary = Theme.of(sheetContext).colorScheme.primary;
      final colors = AppColors.of(sheetContext);
      final current = session.account;
      final rows = <Widget>[
        for (final a in session.accounts)
          OrgTile(
            name: a.realmName ?? Uri.parse(a.realmUrl).host,
            host: Uri.parse(a.realmUrl).host,
            color: a.color == null ? null : Color(a.color!),
            trailing: a.key == current?.key
                ? Icon(Icons.check_circle_rounded, color: primary, semanticLabel: l10n.orgCurrent)
                : null,
            onTap: a.key == current?.key
                ? null
                : () {
                    Navigator.pop(sheetContext);
                    session.switchTo(a);
                  },
          ),
        InkWell(
          onTap: () {
            Navigator.pop(sheetContext);
            addOrganization(context);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(children: [
              SizedBox(width: 38, child: Icon(Icons.add_rounded, color: primary)),
              const SizedBox(width: 12),
              Text(l10n.orgAdd, style: Theme.of(sheetContext).textTheme.titleMedium!.copyWith(color: primary)),
            ]),
          ),
        ),
      ];
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionLabel(l10n.orgsTitle, padding: const EdgeInsets.fromLTRB(14, 0, 14, 8)),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 64, color: colors.divider),
            rows[i],
          ],
        ]),
      );
    },
  );
}
