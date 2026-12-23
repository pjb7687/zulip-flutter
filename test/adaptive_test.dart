import 'package:flutter_test/flutter_test.dart';
import 'package:zulip/l10n/app_localizations.dart';
import 'package:zulip/ui/adaptive.dart';
import 'package:zulip/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A home page in miniature: a list with one entry, and beside it a
/// [DetailPane] when the screen is wide, as HomePage lays them out.
class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) {
    final list = Builder(
      builder: (context) => TextButton(
        onPressed: () => openPage(context, Scaffold(appBar: AppBar(title: const Text('Chat')))),
        child: const Text('open'),
      ),
    );
    if (!isWideLayout(context)) return Scaffold(body: list);
    return Scaffold(
      body: Row(children: [
        SizedBox(width: 300, child: list),
        Expanded(child: DetailPane(tab: DetailPane.chats, onOpen: () {})),
      ]),
    );
  }
}

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: buildTheme(const Color(0xFF1D6FB8), Brightness.light),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: const _Home(),
  ));
}

void main() {
  testWidgets('wide: a page opens in the pane beside the list, without a back button', (tester) async {
    await _pump(tester, const Size(1100, 800));
    expect(find.text('Pick a conversation from the list.'), findsOneWidget);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('open'), findsOneWidget, reason: 'the list stays');
    expect(find.byType(BackButton), findsNothing);
    // Opening again replaces it rather than stacking a second one.
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Chat'), findsOneWidget);
  });

  testWidgets('a phone turned sideways keeps the phone layout', (tester) async {
    await _pump(tester, const Size(832, 384));
    expect(find.byType(DetailPane), findsNothing);
  });

  testWidgets('narrow: a page opens as a screen of its own', (tester) async {
    await _pump(tester, const Size(400, 800));
    expect(find.byType(DetailPane), findsNothing);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('open'), findsNothing);
    expect(find.byType(BackButton), findsOneWidget);
  });
}
