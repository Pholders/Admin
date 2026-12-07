import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';

import 'package:pholders_admin/store.dart';
import '../../screens/security_alerts_screen.dart';
import '../../screens/support_tickets_screen.dart';
import '../../theme/app_colors.dart';
import '../admin/account_ui.dart';
import '../admin/admin_format.dart';
import '../admin/admin_ui.dart';
import '../admin/record_details.dart';
import '../admin/records_ui.dart';

/// The bell in the top bar: unread count, red when something high priority
/// is unread. Opens [NotificationsPanel].
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    return StoreConnector<AppState, (int, int)>(
      onInit: (store) {
        if (store.state.adminState.of(AdminResource.notificationCounts).isIdle) {
          store.dispatch(const FetchAdminResourceAction(AdminResource.notificationCounts));
        }
      },
      converter: (store) {
        final c = mapOf(store.state.adminState.of(AdminResource.notificationCounts).data);
        return ((numOf(c['unread_count']) ?? 0).toInt(), (numOf(c['unread_high_count']) ?? 0).toInt());
      },
      distinct: true,
      builder: (context, counts) {
        final (unread, high) = counts;
        return Tooltip(
          message: unread == 0
              ? 'Notifications'
              : '$unread unread${high > 0 ? ', $high high priority' : ''}',
          child: InkResponse(
            radius: 24,
            onTap: () => showNotificationsPanel(context),
            child: SizedBox(
              width: 42,
              height: 42,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(color: AppColors.cardBackground, shape: BoxShape.circle),
                  child: Icon(unread > 0 ? Icons.notifications_active_outlined : Icons.notifications_none,
                      color: AppColors.textPrimary, size: 22),
                ),
                if (unread > 0)
                  Positioned(
                    top: -2,
                    right: -4,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: high > 0 ? AppColors.danger : AppColors.primary,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.contentBackground, width: 2),
                      ),
                      child: Text(unread > 99 ? '99+' : '$unread',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// Opens the feed as a panel under the top bar, refreshing it first.
Future<void> showNotificationsPanel(BuildContext context) {
  final store = StoreProvider.of<AppState>(context, listen: false);
  store.dispatch(const FetchAdminResourceAction(AdminResource.notifications, params: notificationFeedParams));
  store.dispatch(const FetchAdminResourceAction(AdminResource.notificationCounts));
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.08),
    builder: (_) => const Align(
      alignment: Alignment.topRight,
      child: Padding(
        // Just under the bell in the window's top-right corner.
        padding: EdgeInsets.only(top: 64, right: 16, left: 16, bottom: 24),
        child: NotificationsPanel(),
      ),
    ),
  );
}

class NotificationsPanel extends StatefulWidget {
  const NotificationsPanel({super.key});

  @override
  State<NotificationsPanel> createState() => _NotificationsPanelState();
}

class _NotificationsPanelState extends State<NotificationsPanel> {
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardBackground,
      elevation: 12,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 620),
        child: AdminResourceBuilder(
          resource: AdminResource.notifications,
          builder: (context, data) {
            final body = mapOf(data.data);
            final all = recordsOf(data.data, ['notifications']);
            final shown = _unreadOnly ? all.where((n) => n['is_read'] != true).toList() : all;
            final unread = (numOf(body['unread_count']) ?? all.where((n) => n['is_read'] != true).length).toInt();
            final high = (numOf(body['unread_high_count']) ?? 0).toInt();
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 6),
                child: Row(children: [
                  const Text('Notifications',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                  const SizedBox(width: 8),
                  if (unread > 0) _Pill('$unread new', color: high > 0 ? AppColors.danger : AppColors.primary),
                  const Spacer(),
                  if (unread > 0)
                    TextButton(
                      onPressed: () => StoreProvider.of<AppState>(context, listen: false)
                          .dispatch(const MarkAllNotificationsReadAction()),
                      style: TextButton.styleFrom(foregroundColor: AppColors.primaryDark),
                      child: const Text('Mark all as read', style: TextStyle(fontSize: 12.5)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(children: [
                  _Tab('All', selected: !_unreadOnly, onTap: () => setState(() => _unreadOnly = false)),
                  const SizedBox(width: 6),
                  _Tab('Unread', selected: _unreadOnly, onTap: () => setState(() => _unreadOnly = true)),
                  if (data.isLoading) ...[
                    const Spacer(),
                    const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                  ],
                ]),
              ),
              const Divider(height: 1, color: AppColors.divider),
              Flexible(
                child: data.hasError && !data.hasData
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: ErrorPanel(
                          message: 'Notifications could not be loaded: ${data.error}',
                          compact: true,
                          onRetry: () => reloadAdmin(context, AdminResource.notifications),
                        ),
                      )
                    : shown.isEmpty
                        ? _Empty(unreadOnly: _unreadOnly, loading: !data.hasData)
                        : ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: shown.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1, indent: 72, color: AppColors.divider),
                            itemBuilder: (context, i) => _NotificationTile(shown[i]),
                          ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _NotificationTile extends StatefulWidget {
  final Map<String, dynamic> n;
  const _NotificationTile(this.n);

  @override
  State<_NotificationTile> createState() => _NotificationTileState();
}

class _NotificationTileState extends State<_NotificationTile> {
  bool _hover = false;

  static const _looks = <String, (IconData, Color)>{
    'support_ticket': (Icons.support_agent_outlined, Color(0xFF2F80ED)),
    'security_alert': (Icons.gpp_maybe_outlined, AppColors.danger),
    'order_overdue': (Icons.hourglass_bottom, Color(0xFFE0A83C)),
    'order_rejected': (Icons.remove_shopping_cart_outlined, Color(0xFFE0577B)),
    'provider_joined': (Icons.person_add_alt_1_outlined, AppColors.primary),
    'review_low_rating': (Icons.star_half_rounded, Color(0xFF7C6FEA)),
  };

  void _dispatch(dynamic action) => StoreProvider.of<AppState>(context, listen: false).dispatch(action);

  @override
  Widget build(BuildContext context) {
    final n = widget.n;
    final unread = n['is_read'] != true;
    final high = n['priority'] == 'high';
    final (icon, color) = _looks['${n['type']}'] ?? (Icons.notifications_none, AppColors.textSecondary);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: InkWell(
        onTap: () {
          if (unread) _dispatch(MarkNotificationReadAction(n['id']));
          Navigator.of(context).pop();
          openNotificationTarget(context, n);
        },
        child: Container(
          color: unread ? AppColors.activeNavBackground.withValues(alpha: 0.35) : null,
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text('${n['title'] ?? humanize('${n['type'] ?? ''}')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                            color: AppColors.textPrimary)),
                  ),
                  if (unread)
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(left: 6),
                      decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                    ),
                ]),
                if ('${n['body'] ?? ''}'.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text('${n['body']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, height: 1.35, color: AppColors.textSecondary)),
                ],
                const SizedBox(height: 6),
                Row(children: [
                  Text(timeAgo(n['created_at']), style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                  if (high) ...[const SizedBox(width: 8), const _Pill('High priority', color: AppColors.danger)],
                ]),
              ]),
            ),
            AnimatedOpacity(
              opacity: _hover ? 1 : 0.35,
              duration: const Duration(milliseconds: 120),
              child: PopupMenuButton<String>(
                tooltip: 'More',
                icon: const Icon(Icons.more_horiz, size: 18, color: AppColors.textSecondary),
                onSelected: (v) => _dispatch(v == 'dismiss'
                    ? DismissNotificationAction(n['id'])
                    : MarkNotificationReadAction(n['id'], read: v == 'read')),
                itemBuilder: (_) => [
                  PopupMenuItem(value: unread ? 'read' : 'unread', child: Text(unread ? 'Mark as read' : 'Mark as unread')),
                  const PopupMenuItem(value: 'dismiss', child: Text('Dismiss')),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Goes to the screen a notification is about and opens the record there:
/// the ticket, the alert, the order, the new doctor or pharmacy. A low
/// review opens Doctor Reviews.
void openNotificationTarget(BuildContext context, Map<String, dynamic> n) {
  final d = mapOf(n['data']);
  final store = StoreProvider.of<AppState>(context, listen: false);
  void go(String route, [void Function(BuildContext c)? open]) {
    store.dispatch(NavigateToAction(route));
    if (open != null) openDetailOnScreen(open);
  }

  switch ('${n['type']}') {
    case 'support_ticket' when d['ticketId'] != null:
      go('support_tickets', (c) => showTicketDetail(c, d['ticketId']));
    case 'security_alert' when d['alertId'] != null:
      go('security_alerts', (c) async {
        final alert = await fetchAdminRecord(c, AdminRecordKind.securityAlert, d['alertId']);
        if (c.mounted) showAlertDetail(c, alert);
      });
    case 'order_overdue' when d['orderId'] != null:
      go('overdue_orders', (c) => showOrderDetail(c, d['orderId']));
    case 'order_rejected' when d['orderId'] != null:
      go('all_orders', (c) => showOrderDetail(c, d['orderId']));
    case 'provider_joined' when d['userId'] != null && (d['userType'] == 'doctor' || d['userType'] == 'pharmacy'):
      final role = '${d['userType']}';
      go(role == 'doctor' ? 'doctors' : 'pharmacies',
          (c) => showAccountDetail(c, role: role, account: {'id': d['userId']}));
    case 'review_low_rating':
      go('reviews');
    case 'security_alert':
      go('security_alerts');
    case 'support_ticket':
      go('support_tickets');
  }
}

class _Tab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Tab(this.label, {required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.textPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.textSecondary)),
        ),
      );
}

class _Pill extends StatelessWidget {
  final String label;
  final Color color;
  const _Pill(this.label, {required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
        child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
      );
}

class _Empty extends StatelessWidget {
  final bool unreadOnly;
  final bool loading;
  const _Empty({required this.unreadOnly, required this.loading});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (loading)
            const CircularProgressIndicator(strokeWidth: 2)
          else ...[
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(color: AppColors.activeNavBackground, shape: BoxShape.circle),
              child: const Icon(Icons.notifications_none, color: AppColors.primaryDark),
            ),
            const SizedBox(height: 12),
            Text(unreadOnly ? "You're all caught up" : 'No notifications yet',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            const SizedBox(height: 4),
            const Text('New tickets, alerts and overdue orders show up here.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          ],
        ]),
      );
}
