import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';

import 'package:pholders_admin/store.dart';
import '../../core/error/failures.dart';
import '../../theme/app_colors.dart';
import '../common/status_badge.dart';
import 'account_profile.dart';
import 'admin_format.dart';
import 'admin_ui.dart';
import 'records_ui.dart';

/// Detail pages for the view-only records: a header with the key figures
/// above grouped cards, like the account pages. Each fetches its record as it
/// opens and links to the records it references, which open on top.
///
/// The backend never sends clinical text, ID or medical-aid numbers,
/// signatures or QR tokens, so none of these dialogs has a place for them.

/// Badge colours the backend team suggests for a prescription's `state`.
const prescriptionStateColors = <String, Color>{
  'pending': Color(0xFF8A97A0),
  'active': Color(0xFF1FA97C),
  'dispensed': Color(0xFF2F80ED),
  'revoked': AppColors.danger,
};

Widget prescriptionStateBadge(dynamic state) => statusBadge(state, color: prescriptionStateColors['$state']);

/// An order in progress is overdue once it has sat in its status longer than
/// the backend allows (`is_overdue`). Finished orders never are.
Widget overdueBadge() => statusBadge('overdue', color: AppColors.danger);

/// How long an order has been in its current status and who it waits on,
/// flagged when overdue. A finished order has no wait, so it shows "—".
class OrderWaitCell extends StatelessWidget {
  final Map<String, dynamic> order;
  const OrderWaitCell(this.order, {super.key});

  @override
  Widget build(BuildContext context) {
    final hours = order['hours_in_status'];
    if (hours == null) return const CellText('—');
    final overdue = order['is_overdue'] == true;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Flexible(
            child: Text(formatHours(hours),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: overdue ? AppColors.danger : AppColors.textPrimary)),
          ),
          if (overdue) ...[const SizedBox(width: 6), overdueBadge()],
        ]),
        const SizedBox(height: 2),
        Text('Waiting on ${waitingOnLabel(order['waiting_on']).toLowerCase()}',
            overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
      ],
    );
  }
}

Future<void> showOrderDetail(BuildContext context, Object id, {Map<String, dynamic> row = const {}}) =>
    showAdminDetail(context, (_) => _OrderDetail(id: id, row: row));

Future<void> showPaymentDetail(BuildContext context, Object id, {Map<String, dynamic> row = const {}}) =>
    showAdminDetail(context, (_) => _PaymentDetail(id: id, row: row));

Future<void> showAppointmentDetail(BuildContext context, Object id, {Map<String, dynamic> row = const {}}) =>
    showAdminDetail(context, (_) => _AppointmentDetail(id: id, row: row));

/// Every open is written to the audit log with the admin's name, so this is
/// only ever called from an explicit click.
Future<void> showPrescriptionDetail(BuildContext context, Object id, {Map<String, dynamic> row = const {}}) =>
    showAdminDetail(context, (_) => _PrescriptionDetail(id: id, row: row));

// ─── Shared ───────────────────────────────────────────────────────────────────

bool _has(dynamic v) => v != null && '$v'.trim().isNotEmpty && '$v' != '—';

String? _when(dynamic v) => _has(v) ? formatDate(v, withTime: true) : null;

String? _humanOrNull(dynamic v) => _has(v) ? humanize('$v') : null;

/// A person line for the header: name, or `#id` when the name is missing.
String? _who(Map<String, dynamic> r, String prefix) {
  final name = r['${prefix}_name'];
  final id = r['${prefix}_id'];
  if (_has(name)) return '$name';
  return id == null ? null : '${humanize(prefix)} #$id';
}

/// A linked record in a card, or [ProfileFact] "Not provided" without one.
ProfileFact _link(String label, String? text, VoidCallback? onTap) =>
    text == null ? ProfileFact(label, null) : ProfileFact.widget(label, RecordLink(text, onTap: onTap));

/// A wide card holding a small table of related records.
ProfileCard _tableCard(String title, IconData icon, Widget table) => ProfileCard(title, icon, wide: true, body: table);

// ─── Order ────────────────────────────────────────────────────────────────────

/// Statuses an order can no longer leave; the backend refuses to cancel them.
const closedOrderStatuses = {'picked_up', 'cancelled', 'rejected'};

/// Whether an admin may cancel an order in [status]. Unknown (not loaded yet)
/// counts as no, so the button never flashes up for a closed order.
bool orderCancellable(dynamic status) {
  final s = '${status ?? ''}'.trim().toLowerCase();
  return s.isNotEmpty && !closedOrderStatuses.contains(s);
}

Future<void> _cancelOrder(BuildContext context, RecordDetailState s) async {
  final id = s.widget.id;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final outcome = await showDialog<_CancelOutcome>(
    context: context,
    builder: (_) => CancelOrderDialog(orderId: id, record: s.record),
  );
  if (!s.mounted || outcome == null) return;
  if (outcome.order != null) {
    s.replace({...s.record, ...outcome.order!});
    showAdminSnack(
        messenger,
        outcome.notified
            ? 'Order #$id cancelled. The patient has been told.'
            : 'Order #$id cancelled. The patient was not notified.');
  } else {
    // Refused (e.g. it was collected meanwhile): show what it is now.
    s.reload();
  }
}

class _CancelOutcome {
  final Map<String, dynamic>? order;
  final bool notified;
  const _CancelOutcome(this.order, this.notified);
}

/// Asks why the order is being cancelled and whether to tell the patient,
/// then cancels it. Stays open on failure with the server's reason.
class CancelOrderDialog extends StatefulWidget {
  final Object orderId;
  final Map<String, dynamic> record;
  const CancelOrderDialog({super.key, required this.orderId, this.record = const {}});

  static const maxReason = 500;

  @override
  State<CancelOrderDialog> createState() => _CancelOrderDialogState();
}

class _CancelOrderDialogState extends State<CancelOrderDialog> {
  final _reason = TextEditingController();
  bool _notify = true;
  bool _busy = false;
  bool _refused = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = 'Give a reason. It is saved on the order and shown to the patient if they are told.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final completer = Completer<dynamic>();
    StoreProvider.of<AppState>(context, listen: false)
        .dispatch(CancelOrderAction(widget.orderId, reason: reason, notifyPatient: _notify, completer: completer));
    try {
      final order = mapOf(await completer.future);
      if (mounted) Navigator.pop(context, _CancelOutcome(order, _notify));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _refused = true;
        _error = e is Failure ? e.message : 'Could not cancel the order.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    final who = [_who(r, 'patient'), _who(r, 'pharmacy')].whereType<String>().join(' · ');
    return AdminDialog(
      title: 'Cancel order #${widget.orderId}?',
      subtitle: [if (who.isNotEmpty) who, if (_has(r['status'])) 'Now ${humanize('${r['status']}')}'].join(' · '),
      width: 520,
      actions: [
        SecondaryButton(
          label: 'Keep order',
          // After a refusal, closing reloads the page to show the real status.
          onPressed: _busy ? null : () => Navigator.pop(context, _refused ? const _CancelOutcome(null, false) : null),
        ),
        PrimaryButton(
          label: 'Cancel order',
          icon: Icons.cancel_outlined,
          color: AppColors.danger,
          busy: _busy,
          onPressed: _submit,
        ),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const Text(
          'The order stops here and the pharmacy will not prepare it. This cannot be undone, '
          'and it is recorded in the audit log under your name.',
          style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: 'Reason',
          required: true,
          child: TextField(
            controller: _reason,
            enabled: !_busy,
            autofocus: true,
            maxLines: 3,
            maxLength: CancelOrderDialog.maxReason,
            style: const TextStyle(fontSize: 13.5, color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: 'e.g. Pharmacy has not responded for two days',
              hintStyle: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
              isDense: true,
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.divider)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
            ),
            onChanged: (_) {
              if (_error != null && !_refused) setState(() => _error = null);
            },
          ),
        ),
        const SizedBox(height: 4),
        SwitchListTile(
          value: _notify,
          onChanged: _busy ? null : (v) => setState(() => _notify = v),
          contentPadding: EdgeInsets.zero,
          activeThumbColor: AppColors.primary,
          title: const Text('Tell the patient',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
          subtitle: Text(
            _notify
                ? 'They get a message with the reason.'
                : 'No message is sent. Use this if you have already spoken to them.',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
            ),
            child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: AppColors.danger, height: 1.4)),
          ),
        ],
      ]),
    );
  }
}

class _OrderDetail extends StatelessWidget {
  final Object id;
  final Map<String, dynamic> row;
  const _OrderDetail({required this.id, required this.row});

  @override
  Widget build(BuildContext context) {
    return RecordDetailLoader(
      kind: AdminRecordKind.order,
      id: id,
      row: row,
      builder: (context, s) {
        final r = s.record;
        final rxId = r['prescription_id'];
        final overdue = r['is_overdue'] == true;
        final inProgress = r['hours_in_status'] != null;
        return ProfilePage(
          statusBar: s.statusBar,
          dialogTitle: 'Order #$id',
          dialogSubtitle: [r['pharmacy_name'], r['patient_name']].whereType<Object>().join(' · '),
          header: (_) => ProfileHeader(
            avatar: const ProfileIcon(Icons.receipt_long_outlined),
            name: 'Order #$id',
            role: 'Order',
            badges: [
              statusBadge(r['status']),
              if (overdue) overdueBadge(),
              if (_has(r['payment_type'])) StatusBadge(status: humanize('${r['payment_type']}')),
            ],
            contacts: [
              if (_who(r, 'patient') != null) (Icons.person_outline, _who(r, 'patient')!),
              if (_who(r, 'pharmacy') != null) (Icons.local_pharmacy_outlined, _who(r, 'pharmacy')!),
            ],
            stats: [
              ProfileStat('Total', formatRand(r['total_amount']), Icons.payments_outlined),
              ProfileStat(
                  'Patient pays', formatRand(r['patient_responsibility']), Icons.account_balance_wallet_outlined),
              if (inProgress)
                ProfileStat(
                  overdue ? 'Overdue · in status for' : 'In status for',
                  formatHours(r['hours_in_status']),
                  overdue ? Icons.warning_amber_rounded : Icons.hourglass_bottom,
                ),
              ProfileStat('Ordered', formatDate(r['created_at']), Icons.event_outlined),
            ],
            actions: [
              if (orderCancellable(r['status']))
                PendingBuilder(
                  mutationKey: 'order.cancel.$id',
                  builder: (context, busy) => PrimaryButton(
                    label: 'Cancel order',
                    icon: Icons.cancel_outlined,
                    color: AppColors.danger,
                    busy: busy,
                    onPressed: () => _cancelOrder(context, s),
                  ),
                ),
            ],
          ),
          cards: [
            ProfileCard('Progress', Icons.route_outlined, facts: [
              ProfileFact.widget('Status', statusBadge(r['status'])),
              if (inProgress) ...[
                ProfileFact.widget(
                  'In this status for',
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(formatHours(r['hours_in_status']),
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: overdue ? AppColors.danger : AppColors.textPrimary)),
                    if (overdue) ...[const SizedBox(width: 8), overdueBadge()],
                  ]),
                ),
                ProfileFact('Waiting on', waitingOnLabel(r['waiting_on'])),
                ProfileFact('Overdue after', formatHours(r['overdue_after_hours'])),
              ],
              ProfileFact('In status since', _when(r['status_since'])),
              const ProfileFact('Collection', 'At the pharmacy'),
            ]),
            ProfileCard('Payment', Icons.payments_outlined, facts: [
              ProfileFact('Payment type', _humanOrNull(r['payment_type'])),
              ProfileFact('Total', formatRand(r['total_amount'])),
              ProfileFact('Patient pays', formatRand(r['patient_responsibility'])),
              if (r['restocking_fee_amount'] != null)
                ProfileFact('Restocking fee', formatRand(r['restocking_fee_amount'])),
              _link('Payment', r['payment_id'] == null ? null : '#${r['payment_id']}',
                  r['payment_id'] == null ? null : () => showPaymentDetail(context, r['payment_id'])),
              if (r['stripe_payment_intent_id'] != null)
                ProfileFact('Stripe payment intent', '${r['stripe_payment_intent_id']}'),
            ]),
            ProfileCard('People', Icons.people_outline, facts: [
              ProfileFact('Patient', _who(r, 'patient')),
              ProfileFact('Patient email', r['patient_email']?.toString()),
              ProfileFact('Pharmacy', _who(r, 'pharmacy')),
              _link(
                'Prescription',
                _has(r['prescription_number']) ? '${r['prescription_number']}' : (rxId == null ? null : '#$rxId'),
                rxId == null ? null : () => showPrescriptionDetail(context, rxId),
              ),
            ]),
            ProfileCard('Key dates', Icons.event_note_outlined, facts: [
              ProfileFact('Ordered', _when(r['created_at'])),
              ProfileFact('Accepted', _when(r['accepted_at']), missing: 'Not yet'),
              ProfileFact('Prepared', _when(r['prepared_at']), missing: 'Not yet'),
              ProfileFact('Ready to collect', _when(r['ready_at']), missing: 'Not yet'),
              ProfileFact('Collected', _when(r['completed_at']), missing: 'Not yet'),
              if (r['cancelled_at'] != null) ProfileFact('Cancelled', _when(r['cancelled_at'])),
            ]),
            for (final (label, key) in const [
              ('Pharmacy notes', 'pharmacy_notes'),
              ('Cancellation reason', 'cancellation_reason'),
              ('Rejection reason', 'rejection_reason'),
            ])
              if (_has(r[key])) ProfileCard(label, Icons.notes_outlined, wide: true, body: PlainTextBlock('${r[key]}')),
            if (r['status_history'] is List)
              ProfileCard('Status history', Icons.timeline,
                  wide: true, body: _StatusTimeline(recordsOf(r['status_history']))),
          ],
        );
      },
    );
  }
}

/// `status_history` arrives oldest first, which is the order it reads in.
class _StatusTimeline extends StatelessWidget {
  final List<Map<String, dynamic>> events;
  const _StatusTimeline(this.events);

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const EmptyState(message: 'No status changes recorded.');
    return Column(children: [
      for (var i = 0; i < events.length; i++)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 22,
              child: Column(children: [
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: i == events.length - 1 ? AppColors.primary : AppColors.primaryLight,
                    shape: BoxShape.circle,
                  ),
                ),
                if (i < events.length - 1) Expanded(child: Container(width: 2, color: AppColors.divider)),
              ]),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (events[i]['from_status'] != null) ...[
                      statusBadge(events[i]['from_status']),
                      const Icon(Icons.arrow_forward, size: 14, color: AppColors.textSecondary),
                    ],
                    statusBadge(events[i]['to_status']),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    [
                      formatDate(events[i]['created_at'], withTime: true),
                      if (events[i]['actor_type'] != null)
                        'by ${events[i]['actor_type']}${events[i]['actor_id'] == null ? '' : ' #${events[i]['actor_id']}'}',
                      // How long the order stayed in this step; up to now
                      // for the current one, none for a final status.
                      if (events[i]['hours_in_status'] != null)
                        i == events.length - 1
                            ? '${formatHours(events[i]['hours_in_status'])} so far'
                            : 'stayed ${formatHours(events[i]['hours_in_status'])}',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                  ),
                  if ('${events[i]['notes'] ?? ''}'.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('${events[i]['notes']}', style: const TextStyle(fontSize: 12.5, color: AppColors.textPrimary)),
                  ],
                ]),
              ),
            ),
          ]),
        ),
    ]);
  }
}

// ─── Payment ──────────────────────────────────────────────────────────────────

class _PaymentDetail extends StatelessWidget {
  final Object id;
  final Map<String, dynamic> row;
  const _PaymentDetail({required this.id, required this.row});

  @override
  Widget build(BuildContext context) {
    return RecordDetailLoader(
      kind: AdminRecordKind.payment,
      id: id,
      row: row,
      builder: (context, s) {
        final r = s.record;
        final apptId = r['appointment_id'];
        return ProfilePage(
          statusBar: s.statusBar,
          dialogTitle: 'Payment #$id',
          dialogSubtitle: formatRand(r['amount']),
          header: (_) => ProfileHeader(
            avatar: const ProfileIcon(Icons.payments_outlined),
            name: 'Payment #$id',
            role: 'Payment',
            badges: [
              statusBadge(r['payment_status']),
              if (_has(r['payment_method'])) StatusBadge(status: humanize('${r['payment_method']}')),
            ],
            contacts: [
              if (_who(r, 'patient') != null) (Icons.person_outline, _who(r, 'patient')!),
              if (_who(r, 'doctor') != null) (Icons.medical_services_outlined, _who(r, 'doctor')!),
            ],
            stats: [
              ProfileStat('Amount', formatRand(r['amount']), Icons.payments_outlined),
              ProfileStat('Paid on', formatDate(r['created_at']), Icons.event_outlined),
            ],
          ),
          cards: [
            ProfileCard('Payment', Icons.receipt_outlined, facts: [
              ProfileFact('Amount', formatRand(r['amount'])),
              ProfileFact.widget('Status', statusBadge(r['payment_status'])),
              ProfileFact('Method', _humanOrNull(r['payment_method'])),
              if (r['medical_aid_provider'] != null) ProfileFact('Medical aid', '${r['medical_aid_provider']}'),
            ]),
            ProfileCard('People', Icons.people_outline, facts: [
              ProfileFact('Patient', _who(r, 'patient')),
              ProfileFact('Patient email', r['patient_email']?.toString()),
              ProfileFact('Doctor', _who(r, 'doctor')),
              _link('Appointment', apptId == null ? null : '#$apptId',
                  apptId == null ? null : () => showAppointmentDetail(context, apptId)),
            ]),
            ProfileCard('Stripe', Icons.credit_card, facts: [
              ProfileFact('Payment intent', r['stripe_payment_intent_id']?.toString()),
              ProfileFact('Transaction', r['stripe_transaction_id']?.toString()),
              ProfileFact('Receipt', r['receipt_url']?.toString()),
            ]),
            ProfileCard('Record', Icons.history, facts: [
              ProfileFact('Created', _when(r['created_at'])),
              ProfileFact('Updated', _when(r['updated_at'])),
            ]),
            if (_has(r['notes']))
              ProfileCard('Notes', Icons.notes_outlined, wide: true, body: PlainTextBlock('${r['notes']}')),
          ],
        );
      },
    );
  }
}

// ─── Appointment ──────────────────────────────────────────────────────────────

class _AppointmentDetail extends StatelessWidget {
  final Object id;
  final Map<String, dynamic> row;
  const _AppointmentDetail({required this.id, required this.row});

  @override
  Widget build(BuildContext context) {
    return RecordDetailLoader(
      kind: AdminRecordKind.appointment,
      id: id,
      row: row,
      builder: (context, s) {
        final r = s.record;
        final payments = recordsOf(r['payments']);
        final prescriptions = recordsOf(r['prescriptions']);
        final time = [
          if (r['time_period'] != null) humanize('${r['time_period']}'),
          if (r['time_slot'] != null) '${r['time_slot']}',
        ].join(', ');
        return ProfilePage(
          statusBar: s.statusBar,
          dialogTitle: 'Appointment #$id',
          dialogSubtitle: appointmentWhen(r),
          header: (_) => ProfileHeader(
            avatar: const ProfileIcon(Icons.event_available_outlined),
            name: 'Appointment #$id',
            role: 'Appointment',
            badges: [
              statusBadge(r['status']),
              if (_has(r['payment_status']))
                StatusBadge(status: 'Payment ${humanize('${r['payment_status']}').toLowerCase()}'),
            ],
            contacts: [
              if (_who(r, 'patient') != null) (Icons.person_outline, _who(r, 'patient')!),
              if (_who(r, 'doctor') != null) (Icons.medical_services_outlined, _who(r, 'doctor')!),
            ],
            stats: [
              // A plain date: shown as-is, with no time-zone shift.
              ProfileStat('Date', formatDate(r['appointment_date']), Icons.calendar_today_outlined),
              if (time.isNotEmpty) ProfileStat('Time', time, Icons.schedule),
              ProfileStat('Fee', formatRand(r['consultation_fee']), Icons.payments_outlined),
              ProfileStat('Booked', formatDate(r['created_at']), Icons.event_note_outlined),
            ],
          ),
          cards: [
            ProfileCard('Visit', Icons.event_outlined, facts: [
              ProfileFact('When', appointmentWhen(r)),
              ProfileFact.widget('Status', statusBadge(r['status'])),
              ProfileFact(
                'Doctor accepted',
                r['doctor_accepted'] == null
                    ? null
                    : r['doctor_accepted'] == true
                        ? 'Yes, ${formatDate(r['doctor_accepted_at'], withTime: true)}'
                        : 'No',
                missing: 'Not yet',
              ),
            ]),
            ProfileCard('People', Icons.people_outline, facts: [
              ProfileFact('Patient', _who(r, 'patient')),
              ProfileFact('Patient email', r['patient_email']?.toString()),
              ProfileFact('Doctor', _who(r, 'doctor')),
            ]),
            ProfileCard('Payment', Icons.payments_outlined, facts: [
              ProfileFact('Consultation fee', formatRand(r['consultation_fee'])),
              ProfileFact.widget('Payment status', statusBadge(r['payment_status'])),
              ProfileFact('Payment method', _humanOrNull(r['payment_method'])),
            ]),
            ProfileCard('Record', Icons.history, facts: [
              ProfileFact('Booked', _when(r['created_at'])),
              ProfileFact('Updated', _when(r['updated_at'])),
            ]),
            if (r.containsKey('payments'))
              _tableCard(
                'Payments',
                Icons.receipt_outlined,
                RecordTable(
                  rows: payments,
                  emptyMessage: 'No payments for this appointment.',
                  onRowTap: (p) => showPaymentDetail(context, p['id'], row: p),
                  columns: [
                    RecordColumn('Payment', width: 100, cell: (p) => CellText('#${p['id']}', strong: true)),
                    RecordColumn('Amount', width: 110, cell: (p) => CellText(formatRand(p['amount']))),
                    RecordColumn('Method', width: 140, cell: (p) => CellText(humanize('${p['payment_method'] ?? ''}'))),
                    const RecordColumn('Status', field: 'payment_status', width: 130),
                    RecordColumn('Created', width: 160, cell: (p) => dateCell(p['created_at'])),
                  ],
                ),
              ),
            if (r.containsKey('prescriptions'))
              _tableCard(
                'Prescriptions',
                Icons.medication_outlined,
                RecordTable(
                  rows: prescriptions,
                  emptyMessage: 'No prescriptions from this appointment.',
                  // Opening one is audit-logged; it happens on the click only.
                  onRowTap: (p) => showPrescriptionDetail(context, p['id'], row: p),
                  columns: [
                    RecordColumn('Prescription',
                        width: 180,
                        cell: (p) => CellText('${p['prescription_number'] ?? '#${p['id']}'}', strong: true)),
                    const RecordColumn('Signature', field: 'signature_status', width: 130),
                    RecordColumn('Created', width: 160, cell: (p) => dateCell(p['created_at'])),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// `"12 Nov 2026 · Morning, 09:30"`. `appointment_date` is a plain date and is
/// shown as-is, with no time-zone shift.
String appointmentWhen(Map<String, dynamic> r) => [
      formatDate(r['appointment_date']),
      [
        if (r['time_period'] != null) humanize('${r['time_period']}'),
        if (r['time_slot'] != null) '${r['time_slot']}',
      ].join(', '),
    ].where((s) => s.isNotEmpty && s != '—').join(' · ');

// ─── Prescription ─────────────────────────────────────────────────────────────

class _PrescriptionDetail extends StatelessWidget {
  final Object id;
  final Map<String, dynamic> row;
  const _PrescriptionDetail({required this.id, required this.row});

  static const _auditNote = 'Opening a prescription is recorded in the audit log under your name';

  @override
  Widget build(BuildContext context) {
    return RecordDetailLoader(
      kind: AdminRecordKind.prescription,
      id: id,
      row: row,
      builder: (context, s) {
        final r = s.record;
        final apptId = r['appointment_id'];
        final claimedBy = r['claimed_by_pharmacy_name'] ?? r['claimed_by_pharmacy_id'];
        final dispensedBy = r['dispensed_by_pharmacy_name'] ?? r['dispensed_by_pharmacy_id'];
        final number = '${r['prescription_number'] ?? 'Prescription #$id'}';
        final revoked = r['is_revoked'] == true;
        return ProfilePage(
          statusBar: s.statusBar,
          dialogTitle: number,
          dialogSubtitle: _auditNote,
          header: (_) => ProfileHeader(
            avatar: const ProfileIcon(Icons.medication_outlined),
            name: number,
            role: 'Prescription',
            badges: [
              prescriptionStateBadge(r['state']),
              if (_has(r['signature_status'])) StatusBadge(status: humanize('${r['signature_status']}')),
              if (r['claimed'] == true) const StatusBadge(status: 'Claimed', color: Color(0xFF2F80ED)),
            ],
            contacts: [
              if (_who(r, 'patient') != null) (Icons.person_outline, _who(r, 'patient')!),
              if (_who(r, 'doctor') != null) (Icons.medical_services_outlined, _who(r, 'doctor')!),
            ],
            stats: [
              ProfileStat('Medicines', formatValue(r['item_count']), Icons.medication_liquid_outlined),
              ProfileStat('Written', formatDate(r['created_at']), Icons.edit_calendar_outlined),
              if (_has(r['signed_at'])) ProfileStat('Signed', formatDate(r['signed_at']), Icons.draw_outlined),
            ],
            note: _auditNote,
          ),
          cards: [
            ProfileCard('Prescription', Icons.description_outlined, facts: [
              ProfileFact.widget('State', prescriptionStateBadge(r['state'])),
              ProfileFact.widget('Signature', statusBadge(r['signature_status'])),
              ProfileFact('Medicines', r['item_count'] == null ? null : '${r['item_count']}'),
              ProfileFact('Signed', _when(r['signed_at']), missing: 'Not yet'),
              ProfileFact('Written', _when(r['created_at'])),
            ]),
            ProfileCard('People', Icons.people_outline, facts: [
              ProfileFact('Patient', _who(r, 'patient')),
              ProfileFact('Doctor', _who(r, 'doctor')),
              _link('Appointment', apptId == null ? null : '#$apptId',
                  apptId == null ? null : () => showAppointmentDetail(context, apptId)),
            ]),
            ProfileCard('Pharmacy claim', Icons.local_pharmacy_outlined, facts: [
              ProfileFact.flag('Claimed', r['claimed'] ?? false),
              if (r['claimed'] == true) ...[
                ProfileFact('Claimed by', claimedBy?.toString()),
                ProfileFact('Claimed on', _when(r['claimed_at'])),
                ProfileFact('Claim expires', _when(r['claim_expires_at'])),
              ],
            ]),
            ProfileCard('Dispensing', Icons.inventory_2_outlined, facts: [
              ProfileFact.flag('Dispensed', r['is_dispensed'] ?? false),
              if (r['is_dispensed'] == true) ...[
                ProfileFact('Dispensed by', dispensedBy?.toString()),
                ProfileFact('Dispensed on', _when(r['dispensed_at'])),
              ],
            ]),
            if (revoked)
              ProfileCard('Revoked', Icons.block,
                  wide: true,
                  facts: [
                    ProfileFact('Revoked on', _when(r['revoked_at'])),
                  ],
                  body: _has(r['revoke_reason']) ? PlainTextBlock('${r['revoke_reason']}') : null),
            if (r.containsKey('orders'))
              _tableCard(
                'Orders',
                Icons.receipt_long_outlined,
                RecordTable(
                  rows: recordsOf(r['orders']),
                  emptyMessage: 'No orders for this prescription.',
                  onRowTap: (o) => showOrderDetail(context, o['id'], row: o),
                  columns: [
                    RecordColumn('Order', width: 90, cell: (o) => CellText('#${o['id']}', strong: true)),
                    const RecordColumn('Status', field: 'status', width: 140),
                    RecordColumn('Pharmacy', width: 220, cell: (o) => personCell(o, 'pharmacy')),
                    RecordColumn('Created', width: 160, cell: (o) => dateCell(o['created_at'])),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Plain text from users or staff, shown as written: line breaks kept, never
/// interpreted as markup.
class PlainTextBlock extends StatelessWidget {
  final String text;
  const PlainTextBlock(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.contentBackground.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: SelectableText(text, style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.textPrimary)),
    );
  }
}
