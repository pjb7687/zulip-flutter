import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../api/zulip_api.dart';
import '../app.dart';
import '../auth/account.dart';
import '../auth/browser_sign_in.dart';
import '../auth/web_auth.dart';
import '../config/app_config.dart';
import '../config/app_config.g.dart';
import 'common.dart';
import 'org_chooser.dart';
import 'theme.dart';

/// Logs in to a Zulip organization, with the methods the server offers:
/// SSO and the like through the browser (Zulip's mobile login flow), or a
/// username and password.  That is the app's one organization, or in a
/// generic app [server] or one whose address the user enters.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.onLoggedIn, this.server, this.onCancel});

  final ValueChanged<Account> onLoggedIn;

  /// In a generic app, the server to log in to; null to let the user pick.
  final Uri? server;

  /// When adding another organization: closes the page.
  final VoidCallback? onCancel;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  /// The server to log in to; null while a generic app's user picks one.
  Uri? _server;
  ZulipApi? _api;
  final _username = TextEditingController();
  final _password = TextEditingController();
  ServerSettings? _settings;
  Object? _loadError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final server = widget.server ?? (appConfig.generic || appConfig.server.isEmpty ? null : appConfig.serverUrl);
    if (server != null) _choose(server);
  }

  @override
  void dispose() {
    _api?.close();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Starts on [server]'s login, or (null) goes back to picking one.
  void _choose(Uri? server) {
    _api?.close();
    setState(() {
      _server = server;
      _api = server == null ? null : ZulipApi(realmUrl: server);
      _settings = null;
      _loadError = null;
    });
    if (server != null) _load();
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) return;
    setState(() => _loadError = null);
    try {
      final settings = await api.serverSettings();
      if (mounted && api == _api) setState(() => _settings = settings);
    } on Object catch (e) {
      if (mounted && api == _api) setState(() => _loadError = e);
    }
  }

  /// The organization's address: as its server tells it, else as entered.
  Uri get _realm => _settings?.realmUrl ?? _server!;

  Future<void> _run(Future<Account> Function() login) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final account = await login();
      widget.onLoggedIn(account);
    } on Object catch (e) {
      // The user closing the browser is not an error worth reporting.
      if (e.toString().contains('CANCELED')) return;
      messenger.showSnackBar(SnackBar(content: Text(l10n.loginFailed('$e'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Account> _webLogin(ExternalAuthMethod method) async {
    final realm = _realm;
    final otp = generateOtp();
    final start = realm.resolve(method.loginUrl);
    final url = start.replace(queryParameters: {...start.queryParameters, 'mobile_flow_otp': otp});
    const scheme = AppConfig.loginScheme;
    final result = await webAuthenticate(url: url.toString(), callbackUrlScheme: scheme);
    final payload = WebAuthPayload.parse(Uri.parse(result), scheme: scheme, otp: otp);
    if (payload.realm.origin != realm.origin) throw const FormatException('Login came back from another server');
    return Account(
      realmUrl: serverKey(realm),
      email: payload.email,
      apiKey: payload.apiKey,
      userId: payload.userId,
      realmName: _settings?.realmName,
    );
  }

  Future<Account> _passwordLogin() async {
    final result = await _api!.fetchApiKey(_username.text.trim(), _password.text);
    return Account(
      realmUrl: serverKey(_realm),
      email: result.email,
      apiKey: result.apiKey,
      userId: result.userId,
      realmName: _settings?.realmName,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final settings = _settings;

    final server = _server;
    Widget actions;
    if (server == null && appConfig.generic) {
      actions = ServerEntry(onPick: _choose);
    } else if (server == null) {
      actions = Text(l10n.serverNotConfigured, textAlign: TextAlign.center);
    } else if (_loadError != null) {
      actions = Column(mainAxisSize: MainAxisSize.min, children: [
        Text(l10n.serverUnreachable(server.host),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium!.copyWith(color: colors.textSecondary)),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(onPressed: _load, child: Text(l10n.retry)),
        ),
      ]);
    } else if (settings == null) {
      actions = const SizedBox(height: 54, child: Loading());
    } else {
      final hasExternal = settings.externalMethods.isNotEmpty;
      actions = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final method in settings.externalMethods)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: _busy ? null : () => _run(() => _webLogin(method)),
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2))
                    : Text(l10n.loginWith(method.displayName)),
              ),
            ),
          if (settings.passwordLogin) ...[
            if (hasExternal)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(children: [
                  Expanded(child: Divider(color: colors.divider)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(l10n.loginOr, style: theme.textTheme.bodySmall),
                  ),
                  Expanded(child: Divider(color: colors.divider)),
                ]),
              ),
            TextField(
              controller: _username,
              keyboardType:
                  settings.emailUsernames ? TextInputType.emailAddress : TextInputType.text,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                hintText: settings.emailUsernames ? l10n.loginEmail : l10n.loginUsername,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _password,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _run(_passwordLogin),
              decoration: InputDecoration(hintText: l10n.loginPassword),
            ),
            const SizedBox(height: 14),
            if (hasExternal)
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: _busy ? null : () => _run(_passwordLogin),
                child: Text(l10n.loginButton),
              )
            else
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: _busy ? null : () => _run(_passwordLogin),
                child: Text(l10n.loginButton),
              ),
          ],
          if (!hasExternal && !settings.passwordLogin)
            Text(l10n.loginNoMethods, textAlign: TextAlign.center),
        ],
      );
    }

    final name = appConfig.nameFor(Localizations.localeOf(context));
    final realm = settings?.realmName ?? '';
    // A generic app picking a server, or one picked by the user who may
    // want another.
    final choosing = appConfig.generic && server == null;
    final canChooseOther = appConfig.generic && server != null && widget.server == null;
    // A generic app has a button or two, not a form: they stay with the
    // mark, the group a little above the middle.
    final grouped = appConfig.generic;
    return Scaffold(
      appBar: widget.onCancel == null
          ? null
          : AppBar(
              automaticallyImplyLeading: false,
              actions: [IconButton(icon: const Icon(Icons.close_rounded), onPressed: widget.onCancel)],
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(children: [
                      const Spacer(flex: 3),
                      if (AppLogo.available) ...[
                        const AppLogo(height: 64, maxWidth: 300),
                        const SizedBox(height: 22),
                      ] else ...[
                        const AppMark(size: 84),
                        const SizedBox(height: 26),
                        Text(name,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall!.copyWith(fontSize: 26)),
                        const SizedBox(height: 8),
                      ],
                      Text(
                        choosing
                            ? l10n.orgChooseTagline
                            : realm.isNotEmpty && realm != name
                                ? realm
                                : l10n.loginTagline,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge!.copyWith(color: colors.textSecondary),
                      ),
                      if (grouped) const SizedBox(height: 40) else Spacer(flex: choosing ? 2 : 4),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: KeyedSubtree(key: ValueKey((server, settings != null)), child: actions),
                      ),
                      const SizedBox(height: 20),
                      if (server != null)
                        Text(server.host, style: theme.textTheme.bodySmall!.copyWith(color: colors.textTertiary)),
                      if (canChooseOther)
                        TextButton(onPressed: () => _choose(null), child: Text(l10n.orgChooseOther)),
                      if (grouped) const Spacer(flex: 4),
                      const SizedBox(height: 16),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
