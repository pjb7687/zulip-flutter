import 'package:material_ui/material_ui.dart';

import 'config/app_config.g.dart';
import 'config/app_language.dart';
import 'config/app_text_size.dart';
import 'config/list_filters.dart';
import 'config/org_color.dart';
import 'desktop/desktop_window.dart';
import 'l10n/app_localizations.dart';
import 'store/session.dart';
import 'store/store.dart';
import 'ui/adaptive.dart';
import 'ui/autoscroll.dart';
import 'ui/common.dart';
import 'ui/home_page.dart';
import 'ui/login_page.dart';
import 'ui/theme.dart';

class ZulipApp extends StatefulWidget {
  const ZulipApp({super.key});

  @override
  State<ZulipApp> createState() => _ZulipAppState();
}

class _ZulipAppState extends State<ZulipApp> {
  final _session = Session();

  // Built once per colour: the app rebuilds on each settings change, and
  // the same themes keep that from reaching every widget.  The colour is
  // the one chosen for the organization ([OrgColor]); while one is being
  // picked, a few more.
  static final _appBrand = Color(appConfig.color);
  final _themes = <(int, Brightness), ThemeData>{};

  ThemeData _theme(Color brand, Brightness brightness) {
    if (_themes.length > 12) _themes.clear();
    return _themes.putIfAbsent((brand.toARGB32(), brightness), () => buildTheme(brand, brightness));
  }

  @override
  void initState() {
    super.initState();
    _session.start();
    AppLanguage.instance.load();
    AppTextSize.instance.load();
    ListFilters.instance.load();
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _session,
      // The user's Zulip theme applies here too, and the language picked
      // in the More tab.
      builder: (context, _) => ListenableBuilder(
        listenable: Listenable.merge([
          _session.store?.settings ?? _session,
          AppLanguage.instance,
          AppTextSize.instance,
          OrgColor.preview,
        ]),
        builder: (context, _) {
          final brand = _session.brand(_appBrand);
          return MaterialApp(
        // A new account gets a new navigator, so no screen outlives its store.
        key: ValueKey(_session.account?.apiKey),
        debugShowCheckedModeBanner: false,
        scrollBehavior: const AppScrollBehavior(),
        onGenerateTitle: (context) => appConfig.nameFor(Localizations.localeOf(context)),
        theme: _theme(brand, Brightness.light),
        darkTheme: _theme(brand, Brightness.dark),
        themeMode: switch (_session.store?.settings.user['color_scheme']) {
          2 => ThemeMode.dark,
          3 => ThemeMode.light,
          _ => ThemeMode.system,
        },
        locale: AppLanguage.instance.locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) {
          final account = _session.account;
          final appName = appConfig.nameFor(Localizations.localeOf(context));
          DesktopWindow.trayMenu(open: context.l10n.trayOpen, quit: context.l10n.trayQuit);
          DesktopWindow.title(appConfig.generic && account != null
              ? '$appName - ${account.realmName ?? Uri.parse(account.realmUrl).host}'
              : appName);
          Widget app = SessionScope(
            session: _session,
            child: StoreScope(store: _session.store, child: child!),
          );
          if (isDesktop) app = RightClickTracker(child: app);
          // The text size picked in the More tab, on top of the phone's.
          var media = MediaQuery.of(context)
              .copyWith(textScaler: AppTextSize.instance.apply(MediaQuery.textScalerOf(context)));
          // On Android nothing goes under the system navigation bar: the app
          // sits beside it (below a phone's screen, or at its side turned
          // sideways, as is a camera cutout), and the bar shows the page's
          // background.  With the keyboard up the bottom padding is zero, so
          // nothing changes then.
          if (Theme.of(context).platform == TargetPlatform.android) {
            final padding = media.padding;
            media = media.removePadding(removeLeft: true, removeRight: true, removeBottom: true);
            return ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Padding(
                padding: EdgeInsets.only(left: padding.left, right: padding.right, bottom: padding.bottom),
                child: MediaQuery(data: media, child: app),
              ),
            );
          }
          return MediaQuery(data: media, child: app);
        },
        home: const _Gate(),
        );
        },
      ),
    );
  }
}

/// The first screen: login, loading, or the app.
class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final Widget child = switch (session.status) {
      SessionStatus.starting || SessionStatus.loading => const _Splash(),
      SessionStatus.loggedOut => LoginPage(onLoggedIn: session.logIn),
      SessionStatus.failed => Scaffold(
          body: EmptyState(
            icon: Icons.cloud_off_rounded,
            mascot: Mascot.puzzled,
            text: context.l10n.serverUnreachable(_serverLabel(session.account?.realmUrl ?? appConfig.server, session.account?.realmName)),
            detail: '${session.error}',
            action: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              OutlinedButton(onPressed: session.logOut, child: Text(context.l10n.logout)),
              // In a generic app, the other organizations still work.
              for (final other in session.accounts)
                if (other.key != session.account?.key)
                  OutlinedButton(
                    onPressed: () => session.switchTo(other),
                    child: Text(other.realmName ?? Uri.parse(other.realmUrl).host),
                  ),
              FilledButton(onPressed: session.load, child: Text(context.l10n.retry)),
            ]),
          ),
        ),
      SessionStatus.ready => const HomePage(),
    };
    return AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: child);
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (AppLogo.available)
              const AppLogo(height: 56, maxWidth: 280)
            else
              const AppMark(size: 76),
            const SizedBox(height: 28),
            SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(color: AppColors.of(context).textTertiary),
            ),
          ]),
        ),
      );
}

/// The organization's logo, in the user's language and the theme's
/// brightness, for an app that has one (see [AppConfig.logoLanguages]).
///
/// It takes [height], or less when it would be wider than [maxWidth], and
/// keeps its box while the image loads.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, required this.height, required this.maxWidth});

  final double height;
  final double maxWidth;

  static bool get available => appConfig.logoLanguages.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final languages = appConfig.logoLanguages;
    final language = languages.contains(locale.languageCode)
        ? locale.languageCode
        : languages.contains('en')
            ? 'en'
            : languages.first;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: height,
      width: maxWidth,
      child: Image.asset(
        'assets/app/logo_$language${dark ? '_dark' : ''}.png',
        fit: BoxFit.contain,
        semanticLabel: appConfig.nameFor(locale),
      ),
    );
  }
}

/// The app's mark: its icon when bundled, else a chat bubble on the brand color.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    final brand = Color(appConfig.color);
    final shape = RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(size * 0.3));
    final shadows = [
      BoxShadow(
        color: brand.withValues(alpha: 0.28),
        blurRadius: size * 0.3,
        offset: Offset(0, size * 0.1),
      ),
    ];
    if (appConfig.hasIcon) {
      return DecoratedBox(
        decoration: ShapeDecoration(shape: shape, shadows: shadows),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: shape),
          child: Image.asset('assets/app/icon.png',
              width: size, height: size, fit: BoxFit.cover, filterQuality: FilterQuality.medium, excludeFromSemantics: true),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(size * 0.3)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(brand, Colors.white, 0.18)!, brand],
        ),
        shadows: [
          BoxShadow(
            color: brand.withValues(alpha: 0.28),
            blurRadius: size * 0.3,
            offset: Offset(0, size * 0.1),
          ),
        ],
      ),
      child: Icon(Icons.chat_bubble_rounded, color: Colors.white, size: size * 0.5),
    );
  }
}

/// A server as the user knows it: by its host.
String _serverLabel(String realmUrl, String? realmName) => Uri.parse(realmUrl).host;
