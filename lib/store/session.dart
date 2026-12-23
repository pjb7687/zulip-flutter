import 'package:material_ui/material_ui.dart';

import '../api/zulip_api.dart';
import '../auth/account.dart';
import '../config/org_color.dart';
import '../notifications/notifications.dart';
import '../notifications/push_device.dart';
import 'store.dart';

enum SessionStatus { starting, loggedOut, loading, failed, ready }

/// The account in use and its [ZulipStore], through login, loading,
/// switching between accounts (in a generic app) and logout.
class Session extends ChangeNotifier {
  SessionStatus get status => _status;
  SessionStatus _status = SessionStatus.starting;

  Account? get account => _account;
  Account? _account;

  /// Every account kept on this device, the one in use among them.
  List<Account> get accounts => _accounts;
  List<Account> _accounts = const [];

  ZulipStore? get store => _store;
  ZulipStore? _store;

  /// Why loading the store failed, when [status] is [SessionStatus.failed].
  Object? get error => _error;
  Object? _error;

  bool _disposed = false;

  /// The colour the app wears: one being picked, else the one the user
  /// chose for the organization in use, else the app's own.
  Color brand(Color fallback) {
    final picked = OrgColor.preview.value;
    if (picked != null) return picked;
    final kept = _account?.color;
    return kept != null ? Color(kept) : fallback;
  }

  /// Keeps [color] for the account in use: on this device only, to tell
  /// organizations apart.
  Future<void> setColor(Color color) async {
    final account = _account;
    if (account == null) return;
    final colored = account.copyWith(color: color.toARGB32());
    await AccountStorage.write(colored);
    if (_disposed || _account?.key != account.key) return;
    _account = colored;
    _accounts = await AccountStorage.readAll();
    notifyListeners();
  }

  /// Reads the saved accounts, if any, and loads the one in use.
  Future<void> start() async {
    _accounts = await AccountStorage.readAll();
    final account = await AccountStorage.read();
    if (_disposed) return;
    if (account == null) {
      _set(SessionStatus.loggedOut);
    } else {
      _account = account;
      await load();
    }
  }

  /// Keeps [account] (in place of one for the same user) and switches to it.
  Future<void> logIn(Account account) async {
    await AccountStorage.write(account);
    _accounts = await AccountStorage.readAll();
    _replaceStore();
    _account = account;
    await load();
  }

  /// Switches to another of the kept accounts.
  Future<void> switchTo(Account account) async {
    if (account.key == _account?.key && _status == SessionStatus.ready) return;
    await AccountStorage.setActive(account);
    _replaceStore();
    _account = account;
    await load();
  }

  Future<void> load() async {
    final account = _account;
    if (account == null) return;
    _error = null;
    _set(SessionStatus.loading);
    try {
      final store = await ZulipStore.load(account);
      if (_disposed || _account != account) return store.dispose();
      store.onUnauthorized = logOut;
      _store = store;
      Notifications.activeAccount = account.key;
      _set(SessionStatus.ready);
      // A new name, now or when an administrator changes it.
      store.settings.addListener(() {
        if (_store == store && _account != null) _keepRealmInfo(_account!, store);
      });
      await _keepRealmInfo(account, store);
    } on Object catch (e) {
      if (_disposed || _account != account) return;
      _error = e;
      _set(SessionStatus.failed);
    }
  }

  /// Remembers the organization's name with the account, to show when
  /// choosing between accounts.
  Future<void> _keepRealmInfo(Account account, ZulipStore store) async {
    final realm = store.settings.realm;
    final name = realm['name'] is String && (realm['name'] as String).isNotEmpty ? realm['name'] as String : null;
    if (name == null || name == account.realmName) return;
    final named = account.copyWith(realmName: name);
    await AccountStorage.write(named);
    if (_disposed || _account?.key != account.key) return;
    _account = named;
    _accounts = await AccountStorage.readAll();
    notifyListeners();
  }

  /// Logs out of the account in use; another kept account, if there is
  /// one, takes its place.
  Future<void> logOut() async {
    final account = _account;
    final store = _store;
    _store = null;
    _account = null;
    _set(SessionStatus.loading);
    Notifications.activeAccount = null;
    if (account != null) {
      // Before the account's storage goes: the device ID is kept there.
      final others = _accounts.where((a) => a.key != account.key);
      await PushRegistrar.forget(account, store?.api, last: others.isEmpty);
      await Notifications.clearAccount(account);
      await AccountStorage.remove(account);
    }
    _accounts = await AccountStorage.readAll();
    // Once the screens that used the store are gone.
    if (store != null) WidgetsBinding.instance.addPostFrameCallback((_) => store.dispose());
    final next = await AccountStorage.read();
    if (next != null) {
      _account = next;
      await load();
      return;
    }
    await Notifications.clearAll();
    await AccountStorage.clear();
    _set(SessionStatus.loggedOut);
  }

  /// Logs out of [account], the one in use (as [logOut]) or another kept
  /// one, which goes from the list without leaving the one in use.
  Future<void> logOutOf(Account account) async {
    if (account.key == _account?.key) return logOut();
    final others = _accounts.where((a) => a.key != account.key);
    final api = ZulipApi(realmUrl: Uri.parse(account.realmUrl), email: account.email, apiKey: account.apiKey);
    await PushRegistrar.forget(account, api, last: others.isEmpty);
    await Notifications.clearAccount(account);
    await AccountStorage.remove(account);
    _accounts = await AccountStorage.readAll();
    if (!_disposed) notifyListeners();
  }

  /// Lets go of the store in use, once the screens using it are gone.
  void _replaceStore() {
    final store = _store;
    _store = null;
    if (store != null) WidgetsBinding.instance.addPostFrameCallback((_) => store.dispose());
  }

  void _set(SessionStatus status) {
    _status = status;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _store?.dispose();
    super.dispose();
  }
}

class SessionScope extends InheritedNotifier<Session> {
  const SessionScope({super.key, required Session session, required super.child})
      : super(notifier: session);

  static Session of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}
