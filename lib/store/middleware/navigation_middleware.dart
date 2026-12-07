import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:redux/redux.dart';

import '../actions/auth_actions.dart';
import '../actions/navigation_actions.dart';
import '../state/app_state.dart';

/// Remembers the open sidebar tab so a browser refresh comes back to it
/// instead of the Dashboard. Forgotten on sign-out, so the next sign-in
/// starts on the Dashboard.
class NavigationMiddleware {
  static const storageKey = 'admin_current_tab';

  final FlutterSecureStorage storage;

  NavigationMiddleware({required this.storage});

  /// The tab saved by the last session, or `null`.
  static Future<String?> savedTab(FlutterSecureStorage storage) async {
    try {
      return await storage.read(key: storageKey);
    } catch (_) {
      return null; // Unreadable storage just means starting on the Dashboard.
    }
  }

  List<Middleware<AppState>> get middleware => [_remember];

  void _remember(Store<AppState> store, dynamic action, NextDispatcher next) {
    next(action);
    try {
      if (action is NavigateToAction) {
        storage.write(key: storageKey, value: action.route).catchError((_) {});
      } else if (action is LogoutAction || action is SessionExpiredAction) {
        storage.delete(key: storageKey).catchError((_) {});
      }
    } catch (_) {
      // Remembering the tab is a convenience; never let it break navigation.
    }
  }
}
