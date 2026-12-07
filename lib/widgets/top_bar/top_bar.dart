import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';

import 'package:pholders_admin/store.dart';
import '../../core/utils/logout.dart';
import '../../theme/app_colors.dart';
import '../admin/account_ui.dart';
import '../admin/admin_format.dart';
import 'notifications_panel.dart';

/// Where you are, at the top of the content panel.
class TopBar extends StatelessWidget {
  final String breadcrumbTrail; // e.g. "Pholders"
  final String currentPage; // e.g. "Dashboard"

  const TopBar({
    super.key,
    required this.breadcrumbTrail,
    required this.currentPage,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          '$breadcrumbTrail  >  ',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 15),
        ),
        Flexible(
          child: Text(
            currentPage,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// The notification bell and the signed-in admin's menu, in the window's
/// top-right corner.
class TopBarActions extends StatelessWidget {
  const TopBarActions({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(mainAxisSize: MainAxisSize.min, children: [
      NotificationBell(),
      SizedBox(width: 12),
      ProfileMenu(),
    ]);
  }
}

/// The signed-in admin: photo or initials, name and role, opening a menu
/// with their account, settings and sign-out.
class ProfileMenu extends StatelessWidget {
  const ProfileMenu({super.key});

  @override
  Widget build(BuildContext context) {
    return StoreConnector<AppState, Map<String, dynamic>>(
      converter: (store) {
        final profile = mapOf(store.state.adminState.of(AdminResource.profile).data);
        return {
          ...profile,
          // Until the profile arrives, the name from sign-in.
          if (!profile.containsKey('first_name') && store.state.authState.userName != null)
            'name': store.state.authState.userName,
        };
      },
      distinct: true,
      builder: (context, p) {
        final name = accountName(p);
        final displayName = name == '—' ? 'Admin' : name;
        final email = p['email']?.toString();
        final role = humanize('${p['role'] ?? 'admin'}');
        final avatar = AccountAvatar(name: displayName, imageUrl: accountImageUrl(p), radius: 18);

        return PopupMenuButton<String>(
          tooltip: 'Your account',
          offset: const Offset(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          color: AppColors.cardBackground,
          elevation: 10,
          onSelected: (v) {
            if (v == 'logout') {
              performLogout(context);
            } else {
              StoreProvider.of<AppState>(context, listen: false).dispatch(NavigateToAction(v));
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem<String>(
              enabled: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  AccountAvatar(name: displayName, imageUrl: accountImageUrl(p), radius: 20),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(displayName,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                      if (email != null)
                        Text(email,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    ]),
                  ),
                ]),
              ),
            ),
            const PopupMenuDivider(),
            _item('account', Icons.person_outline, 'My account'),
            _item('settings', Icons.settings_outlined, 'Settings'),
            _item('admin_tools', Icons.build_outlined, 'Admin tools'),
            const PopupMenuDivider(),
            _item('logout', Icons.logout, 'Sign out', color: AppColors.danger),
          ],
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(30),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              avatar,
              const SizedBox(width: 10),
              Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(displayName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                ),
                Text(role, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              ]),
              const SizedBox(width: 6),
              const Icon(Icons.keyboard_arrow_down, size: 18, color: AppColors.textSecondary),
            ]),
          ),
        );
      },
    );
  }

  static PopupMenuItem<String> _item(String value, IconData icon, String label, {Color? color}) => PopupMenuItem(
        value: value,
        child: Row(children: [
          Icon(icon, size: 18, color: color ?? AppColors.textSecondary),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(fontSize: 13.5, color: color ?? AppColors.textPrimary)),
        ]),
      );
}
