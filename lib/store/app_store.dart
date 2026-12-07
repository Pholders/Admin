import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:redux/redux.dart';

import '../core/di/service_locator.dart';
import '../core/usecases/usecase.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../features/auth/domain/usecases/admin_login_usecase.dart';
import '../features/auth/domain/usecases/restore_session_usecase.dart';
import '../features/auth/domain/usecases/verify_admin_otp_usecase.dart';
import '../core/network/admin_api.dart';
import 'middleware/admin_middleware.dart';
import 'middleware/auth_middleware.dart';
import 'middleware/navigation_middleware.dart';
import 'middleware/notification_live_middleware.dart';
import 'reducers/app_reducer.dart';
import 'state/admin_state.dart';
import 'state/app_state.dart';
import 'state/auth_state.dart';
import 'state/navigation_state.dart';

/// Builds the application's Redux store after dependencies are registered.
Future<Store<AppState>> createAppStore() async {
  var initialAuth = AuthState.initial();
  var initialNavigation = AppState.initial().navigationState;
  try {
    final session = await sl<RestoreSessionUseCase>().call(NoParams());
    if (session != null) {
      initialAuth = AuthState(
        token: session.token,
        role: session.role,
        userName: session.userName,
      );
      // A refresh returns to the tab that was open.
      final tab = await NavigationMiddleware.savedTab(sl<FlutterSecureStorage>());
      if (tab != null && tab.isNotEmpty) initialNavigation = NavigationState(currentRoute: tab);
    }
  } catch (_) {
    // An unreadable stored session is treated as signed out.
  }

  final authMiddleware = AuthMiddleware(
    adminLoginUseCase: sl<AdminLoginUseCase>(),
    verifyAdminOtpUseCase: sl<VerifyAdminOtpUseCase>(),
    authRepository: sl<AuthRepository>(),
  );

  final adminMiddleware = AdminMiddleware(api: sl<AdminApi>());

  return Store<AppState>(
    appReducer,
    initialState: AppState(
      authState: initialAuth,
      navigationState: initialNavigation,
      adminState: AdminState.initial(),
    ),
    middleware: [
      ...authMiddleware.middleware,
      ...adminMiddleware.middleware,
      ...NavigationMiddleware(storage: sl<FlutterSecureStorage>()).middleware,
      ...NotificationLiveMiddleware().middleware,
    ],
  );
}
