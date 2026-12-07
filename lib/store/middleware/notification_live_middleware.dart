import 'dart:async';

import 'package:redux/redux.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../core/constants/app_constants.dart';
import '../actions/admin_actions.dart';
import '../actions/auth_actions.dart';
import '../state/admin_state.dart';
import '../state/app_state.dart';

/// Keeps the notification bell current while an admin is signed in.
///
/// The backend pushes each new notification over Socket.IO as
/// `admin:notification` to the `admins` room; on each one the feed and the
/// counts are fetched again. A slow poll of the counts covers a dropped
/// connection (e.g. while the Render instance restarts).
class NotificationLiveMiddleware {
  static const pollEvery = Duration(minutes: 2);

  io.Socket? _socket;
  Timer? _poll;

  List<Middleware<AppState>> get middleware => [_handle];

  void _handle(Store<AppState> store, dynamic action, NextDispatcher next) {
    next(action);
    // The prefetch runs at sign-in and when a saved session is restored.
    if (action is PrefetchAdminDataAction) {
      _start(store);
    } else if (action is LogoutAction || action is SessionExpiredAction) {
      _stop();
    }
  }

  void _start(Store<AppState> store) {
    final token = store.state.authState.token;
    if (token == null || token.isEmpty) return;
    _stop();

    void refresh() {
      final feed = store.state.adminState.of(AdminResource.notifications);
      store.dispatch(FetchAdminResourceAction(AdminResource.notifications,
          params: feed.isIdle ? notificationFeedParams : feed.params));
      store.dispatch(const FetchAdminResourceAction(AdminResource.notificationCounts));
    }

    try {
      final host = AppConstants.apiBaseUrl.replaceFirst(RegExp(r'/api/?$'), '');
      _socket = io.io(
        host,
        io.OptionBuilder()
            .setTransports(['websocket'])
            .setAuth({'token': token})
            .enableReconnection()
            .disableAutoConnect()
            .build(),
      )
        ..on('admin:notification', (_) => refresh())
        ..connect();
    } catch (_) {
      // Live updates are a convenience; the poll below still keeps the bell
      // roughly current.
    }
    _poll = Timer.periodic(
        pollEvery, (_) => store.dispatch(const FetchAdminResourceAction(AdminResource.notificationCounts)));
  }

  void _stop() {
    _poll?.cancel();
    _poll = null;
    _socket
      ?..clearListeners()
      ..dispose();
    _socket = null;
  }
}
