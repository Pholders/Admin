import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:intl/intl.dart';

import 'package:pholders_admin/store.dart';
import '../../theme/app_colors.dart';
import '../admin/admin_format.dart';
import '../admin/admin_ui.dart';

/// How urgent a tile is: its colour, and its place in the list.
enum AlertLevel { critical, warning, clear }

class SystemAlert {
  final String title;
  final String subtitle;
  final IconData icon;
  final int count;
  final AlertLevel level;
  final String? time;
  final VoidCallback? onTap;

  const SystemAlert({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.count,
    required this.level,
    this.time,
    this.onTap,
  });
}

/// What needs an admin's attention, from data already loaded at start-up:
///
/// - critical or high security alerts not yet reviewed (security stats)
/// - orders past their status's time limit (order tracking stats)
/// - doctors and pharmacies waiting for verification, failed payments
///   (the dashboard summary's `alerts`)
///
/// A signal the backend doesn't track yet (it sends `null`, as for flagged
/// prescriptions) is left out rather than shown as zero. Tiles that need
/// attention come first, most urgent first.
class SystemAlertsCard extends StatelessWidget {
  const SystemAlertsCard({super.key});

  /// `09:05 AM` for today, otherwise `3 Nov`.
  static String? _when(dynamic value) {
    final t = DateTime.tryParse('${value ?? ''}');
    if (t == null) return null;
    final local = toSast(t);
    final now = toSast(DateTime.now());
    final today = local.year == now.year && local.month == now.month && local.day == now.day;
    return today ? DateFormat('hh:mm a').format(local) : DateFormat('d MMM').format(local);
  }

  static int _int(dynamic v) => (numOf(v) ?? 0).toInt();

  static String _plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';

  static List<SystemAlert> alertsFrom({
    required Map<String, dynamic> summaryAlerts,
    required Map<String, dynamic>? security,
    required Map<String, dynamic>? tracking,
    required void Function(String route) go,
  }) {
    final list = <SystemAlert>[];

    if (security != null && security.containsKey('unreviewed_critical_or_high')) {
      final count = _int(security['unreviewed_critical_or_high']);
      list.add(SystemAlert(
        title: 'Security alerts',
        subtitle: count == 0 ? 'No critical or high alerts waiting' : '${_plural(count, 'critical or high alert')} to review',
        icon: Icons.gpp_maybe_outlined,
        count: count,
        level: count > 0 ? AlertLevel.critical : AlertLevel.clear,
        onTap: () => go('security_alerts'),
      ));
    }

    final active = tracking == null ? null : mapOf(tracking['active']);
    if (active != null && active.containsKey('overdue')) {
      final count = _int(active['overdue']);
      final byWaiting = mapOf(active['by_waiting_on']);
      final waiting = [
        for (final w in const ['pharmacy', 'medical_aid', 'patient'])
          if (_int(mapOf(byWaiting[w])['overdue']) > 0)
            '${_int(mapOf(byWaiting[w])['overdue'])} on ${waitingOnLabel(w).toLowerCase()}',
      ];
      list.add(SystemAlert(
        title: 'Overdue orders',
        subtitle: count == 0
            ? 'Every order is on time'
            : [_plural(count, 'order'), if (waiting.isNotEmpty) 'waiting ${waiting.join(', ')}'].join(' · '),
        icon: Icons.hourglass_bottom,
        count: count,
        level: count > 0 ? AlertLevel.warning : AlertLevel.clear,
        onTap: () => go('overdue_orders'),
      ));
    }

    final pending = summaryAlerts['pending_verifications'];
    if (pending is Map) {
      final count = _int(pending['count']);
      final doctors = _int(pending['doctors']);
      final pharmacies = _int(pending['pharmacies']);
      final parts = [
        if (doctors > 0) _plural(doctors, 'doctor'),
        if (pharmacies > 0) _plural(pharmacies, 'pharmacy', 'pharmacies'),
      ];
      list.add(SystemAlert(
        title: 'Pending verifications',
        subtitle: count == 0 ? 'None waiting' : '$count waiting · ${parts.join(', ')}',
        icon: Icons.how_to_reg_outlined,
        count: count,
        level: count > 0 ? AlertLevel.warning : AlertLevel.clear,
        time: count == 0 ? null : _when(pending['latest_at']),
        // Open whichever directory has requests waiting (Doctors if both).
        onTap: () => go(pharmacies > 0 && doctors == 0 ? 'pharmacies' : 'doctors'),
      ));
    }

    final failed = summaryAlerts['failed_payments'];
    if (failed is Map) {
      final count = _int(failed['count']);
      final days = (numOf(failed['window_days']) ?? 7).toInt();
      list.add(SystemAlert(
        title: 'Failed payments',
        subtitle: count == 0 ? 'None in the last $days days' : '${_plural(count, 'payment')} in the last $days days',
        icon: Icons.credit_card_off_outlined,
        count: count,
        level: count > 0 ? AlertLevel.warning : AlertLevel.clear,
        time: count == 0 ? null : _when(failed['latest_at']),
        onTap: () => go('billing'),
      ));
    }

    final flagged = summaryAlerts['flagged_prescriptions'];
    if (flagged is Map) {
      final count = _int(flagged['count']);
      list.add(SystemAlert(
        title: 'Flagged prescriptions',
        subtitle: count == 0 ? 'None flagged' : '$count new',
        icon: Icons.flag_outlined,
        count: count,
        level: count > 0 ? AlertLevel.warning : AlertLevel.clear,
        time: count == 0 ? null : _when(flagged['latest_at']),
        onTap: () => go('prescriptions'),
      ));
    }

    // Stable sort: most urgent first, otherwise the order above.
    final ordered = [for (var i = 0; i < list.length; i++) (i, list[i])]
      ..sort((a, b) => a.$2.level.index != b.$2.level.index ? a.$2.level.index - b.$2.level.index : a.$1 - b.$1);
    return [for (final (_, a) in ordered) a];
  }

  @override
  Widget build(BuildContext context) {
    return StoreConnector<AppState, (RemoteData, RemoteData, RemoteData)>(
      onInit: (store) {
        // All three are prefetched at start-up; fetch any that weren't.
        for (final r in const [
          AdminResource.dashboardSummary,
          AdminResource.securityAlertStats,
          AdminResource.orderTrackingStats,
        ]) {
          if (store.state.adminState.of(r).isIdle) store.dispatch(FetchAdminResourceAction(r));
        }
      },
      converter: (store) => (
        store.state.adminState.of(AdminResource.dashboardSummary),
        store.state.adminState.of(AdminResource.securityAlertStats),
        store.state.adminState.of(AdminResource.orderTrackingStats),
      ),
      distinct: true,
      builder: (context, slots) {
        final (summary, security, tracking) = slots;
        final alerts = alertsFrom(
          summaryAlerts: mapOf(mapOf(summary.data)['alerts']),
          security: security.hasData ? mapOf(security.data) : null,
          tracking: tracking.hasData ? mapOf(tracking.data) : null,
          go: (route) => StoreProvider.of<AppState>(context, listen: false).dispatch(NavigateToAction(route)),
        );
        final needing = alerts.where((a) => a.level != AlertLevel.clear).length;
        final loading = !summary.hasData && (summary.isLoading || summary.isIdle);

        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.cardBackground,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.warning_amber_rounded, size: 18, color: AppColors.textPrimary),
                const SizedBox(width: 8),
                const Text('System alerts',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                const Spacer(),
                if (alerts.isNotEmpty)
                  _HeaderPill(
                    needing == 0 ? 'All clear' : '$needing need${needing == 1 ? 's' : ''} attention',
                    color: needing == 0
                        ? AppColors.primary
                        : alerts.first.level == AlertLevel.critical
                            ? AppColors.danger
                            : AppColors.alertIcon,
                  ),
              ]),
              const SizedBox(height: 16),
              if (loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else if (summary.hasError && alerts.isEmpty)
                ErrorPanel(
                  message: 'Alerts could not be loaded: ${summary.error}',
                  compact: true,
                  onRetry: () => reloadAdmin(context, AdminResource.dashboardSummary),
                )
              else if (alerts.isEmpty)
                const EmptyState(message: 'No alerts.')
              else
                for (final alert in alerts) ...[
                  _AlertTile(alert: alert),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _AlertTile extends StatelessWidget {
  final SystemAlert alert;
  const _AlertTile({required this.alert});

  @override
  Widget build(BuildContext context) {
    final (accent, background) = switch (alert.level) {
      AlertLevel.critical => (AppColors.danger, const Color(0xFFFDECEC)),
      AlertLevel.warning => (AppColors.alertIcon, AppColors.alertBackground),
      AlertLevel.clear => (AppColors.primary, AppColors.contentBackground.withValues(alpha: 0.6)),
    };
    final clear = alert.level == AlertLevel.clear;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: alert.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: accent.withValues(alpha: 0.15), shape: BoxShape.circle),
                child: Icon(clear ? Icons.check_circle_outline : alert.icon, size: 18, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(alert.title,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                    const SizedBox(height: 2),
                    Text(alert.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!clear)
                    Container(
                      constraints: const BoxConstraints(minWidth: 24),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(10)),
                      child: Text(alert.count > 99 ? '99+' : '${alert.count}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                    )
                  else
                    const Icon(Icons.chevron_right, size: 16, color: AppColors.textSecondary),
                  if (alert.time != null) ...[
                    const SizedBox(height: 6),
                    Text(alert.time!, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  final String label;
  final Color color;
  const _HeaderPill(this.label, {required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
        child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
      );
}
