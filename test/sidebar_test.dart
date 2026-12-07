import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pholders_admin/store.dart';
import 'package:pholders_admin/widgets/shell/app_shell.dart';
import 'package:pholders_admin/widgets/sidebar/app_sidebar.dart';
import 'package:redux/redux.dart';

Store<AppState> _store(String route, {List<Middleware<AppState>> middleware = const []}) => Store<AppState>(
      appReducer,
      initialState: AppState(
        authState: const AuthState(token: 't', role: 'admin', userName: 'Ada'),
        navigationState: NavigationState(currentRoute: route),
      ),
      middleware: middleware,
    );

/// A bare shell on a short window, so the lower sidebar sections are below
/// the fold.
Future<void> _pumpShell(WidgetTester tester, Store<AppState> store) async {
  tester.view.physicalSize = const Size(1920, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(StoreProvider<AppState>(
    store: store,
    // The test font is far wider than the real one; the other screen tests
    // shrink it the same way.
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(0.7)),
        child: child!,
      ),
      home: const AppShell(currentPage: 'Test', body: SizedBox()),
    ),
  ));
  await tester.pumpAndSettle();
}

/// Whether [label]'s row is fully inside the sidebar's scrolling list.
bool _shownInSidebar(WidgetTester tester, String label) {
  final list = find.descendant(of: find.byType(AppSidebar), matching: find.byType(Scrollable)).first;
  final listRect = tester.getRect(list);
  final row = find.descendant(of: find.byType(AppSidebar), matching: find.text(label));
  final rowRect = tester.getRect(row);
  return rowRect.top >= listRect.top && rowRect.bottom <= listRect.bottom;
}

void main() {
  testWidgets('The sidebar shows the Pholders logo', (tester) async {
    await _pumpShell(tester, _store('dashboard'));
    final logo = tester.widget<Image>(find.byType(Image).first);
    expect((logo.image as AssetImage).assetName, 'assets/images/logo.png');
    expect(find.text('Pholders'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border), findsNothing, reason: 'the placeholder heart is gone');
  });

  testWidgets('An active tab below the fold is scrolled into view', (tester) async {
    await _pumpShell(tester, _store('support_tickets'));
    expect(_shownInSidebar(tester, 'Support Tickets'), isTrue);
    expect(_shownInSidebar(tester, 'Dashboard'), isFalse, reason: 'it had to scroll');
  });

  testWidgets('An active tab already in view does not scroll the sidebar', (tester) async {
    await _pumpShell(tester, _store('patients'));
    expect(_shownInSidebar(tester, 'Dashboard'), isTrue);
    expect(_shownInSidebar(tester, 'Patients'), isTrue);
  });

  group('remembering the open tab', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    test('is saved on navigation and forgotten on sign-out', () async {
      const storage = FlutterSecureStorage();
      final store = _store('dashboard', middleware: NavigationMiddleware(storage: storage).middleware);

      store.dispatch(const NavigateToAction('overdue_orders'));
      await Future<void>.delayed(Duration.zero);
      expect(await NavigationMiddleware.savedTab(storage), 'overdue_orders');

      store.dispatch(const LogoutAction());
      await Future<void>.delayed(Duration.zero);
      expect(await NavigationMiddleware.savedTab(storage), isNull);
    });
  });
}
