import 'package:flutter_test/flutter_test.dart';
import 'package:pholders_admin/widgets/dashboard/system_alerts_card.dart';

void main() {
  final visited = <String>[];
  List<SystemAlert> alerts({
    Map<String, dynamic> summary = const {},
    Map<String, dynamic>? security,
    Map<String, dynamic>? tracking,
  }) =>
      SystemAlertsCard.alertsFrom(summaryAlerts: summary, security: security, tracking: tracking, go: visited.add);

  setUp(visited.clear);

  test('Security, overdue orders, verifications and failed payments, most urgent first', () {
    final list = alerts(
      summary: {
        'pending_verifications': {'count': 0, 'doctors': 0, 'pharmacies': 0},
        'failed_payments': {'count': 2, 'window_days': 7, 'latest_at': '2026-11-04T09:05:00Z'},
        'flagged_prescriptions': null,
      },
      security: {'unreviewed_critical_or_high': 3},
      tracking: {
        'active': {
          'total': 5,
          'overdue': 5,
          'by_waiting_on': {
            'pharmacy': {'count': 1, 'overdue': 1},
            'medical_aid': {'count': 4, 'overdue': 4},
            'patient': {'count': 0, 'overdue': 0},
          },
        },
      },
    );

    expect([for (final a in list) a.title],
        ['Security alerts', 'Overdue orders', 'Failed payments', 'Pending verifications']);
    expect([for (final a in list) a.level],
        [AlertLevel.critical, AlertLevel.warning, AlertLevel.warning, AlertLevel.clear]);
    expect(list[0].subtitle, '3 critical or high alerts to review');
    expect(list[1].subtitle, '5 orders · waiting 1 on pharmacy, 4 on medical aid');
    expect(list[2].subtitle, '2 payments in the last 7 days');
    expect(list[3].subtitle, 'None waiting');
    expect(list.any((a) => a.title == 'Flagged prescriptions'), isFalse, reason: 'not tracked yet');
  });

  test('Every tile opens its screen', () {
    final list = alerts(
      summary: {
        'pending_verifications': {'count': 1, 'doctors': 0, 'pharmacies': 1},
        'failed_payments': {'count': 0, 'window_days': 7},
      },
      security: {'unreviewed_critical_or_high': 0},
      tracking: {
        'active': {'overdue': 0, 'by_waiting_on': {}},
      },
    );
    for (final a in list) {
      a.onTap!();
    }
    expect(visited, ['pharmacies', 'security_alerts', 'overdue_orders', 'billing'],
        reason: 'pending first (needs attention), then the clear ones in their usual order');
  });

  test('Signals not loaded yet are left out', () {
    expect(alerts(), isEmpty);
  });
}
