import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';

import 'package:pholders_admin/store.dart';
import '../../core/constants/app_constants.dart';
import '../../theme/app_colors.dart';
import '../common/status_badge.dart';
import 'admin_format.dart';
import 'account_profile.dart';
import 'admin_ui.dart';

/// Shared pieces for patient, doctor and pharmacy accounts: avatar, status
/// actions and the View dialog. Used by the dashboard's Recent Users and the
/// Patients / Doctors directories.

const accountRoleLabels = {'patient': 'Patient', 'doctor': 'Doctor', 'pharmacy': 'Pharmacy'};

/// Display name for a directory row from any of the three account types.
String accountName(Map<String, dynamic> row) {
  final name = row['name']?.toString().trim();
  if (name != null && name.isNotEmpty) return name;
  final pharmacy = row['pharmacy_name']?.toString().trim();
  if (pharmacy != null && pharmacy.isNotEmpty) return pharmacy;
  return personName(row, fallbacks: ['email']);
}

/// Image URL for an account. Uploads may be stored as server-relative paths.
String? accountImageUrl(Map<String, dynamic> row) {
  final raw = (row['profile_image'] ?? row['avatar_url'])?.toString().trim();
  if (raw == null || raw.isEmpty) return null;
  if (raw.startsWith('http')) return raw;
  final host = AppConstants.apiBaseUrl.replaceFirst(RegExp(r'/api/?$'), '');
  return raw.startsWith('/') ? '$host$raw' : '$host/$raw';
}

/// Initials on a tinted circle, replaced by the account's photo when it loads.
class AccountAvatar extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final double radius;

  const AccountAvatar({super.key, required this.name, this.imageUrl, this.radius = 14});

  static const _tints = [
    Color(0xFF14B8A9),
    Color(0xFF2F80ED),
    Color(0xFF7C6FEA),
    Color(0xFFE0577B),
    Color(0xFFE0A83C),
    Color(0xFF1FA97C),
  ];

  @override
  Widget build(BuildContext context) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final initials = words.take(2).map((w) => w[0].toUpperCase()).join();
    final tint = _tints[name.codeUnits.fold<int>(0, (a, b) => a + b) % _tints.length];
    return CircleAvatar(
      radius: radius,
      backgroundColor: tint.withValues(alpha: 0.15),
      foregroundImage: imageUrl == null ? null : NetworkImage(imageUrl!),
      onForegroundImageError: imageUrl == null ? null : (_, __) {},
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(fontSize: radius * 0.75, fontWeight: FontWeight.w700, color: tint),
      ),
    );
  }
}

/// Avatar, name and optional second line, for the first column of a table.
class AccountNameCell extends StatelessWidget {
  final Map<String, dynamic> row;
  final String? subtitle;
  final VoidCallback? onTap;

  const AccountNameCell({super.key, required this.row, this.subtitle, this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = accountName(row);
    final content = Row(children: [
      AccountAvatar(name: name, imageUrl: accountImageUrl(row)),
      const SizedBox(width: 10),
      Expanded(child: CellText(name, strong: true, subtitle: subtitle)),
    ]);
    if (onTap == null) return content;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: content),
    );
  }
}

// ─── Status changes ───────────────────────────────────────────────────────────

/// Asks for confirmation where the change locks someone out, then applies it.
Future<void> changeAccountStatus(
  BuildContext context, {
  required String role,
  required Map<String, dynamic> account,
  required String status,
}) async {
  final name = accountName(account);
  final current = account['status']?.toString();
  final roleLabel = (accountRoleLabels[role] ?? 'account').toLowerCase();

  if (status != 'active') {
    // Pharmacies' status endpoint doesn't revoke sessions; the patient and
    // doctor endpoints do.
    final signsOut = role != 'pharmacy';
    final (title, verb, effect) = switch (status) {
      'blocked' when current == 'pending' => (
          'Reject $name?',
          'Reject',
          'The $roleLabel registration is declined and the account is blocked.'
        ),
      'blocked' => ('Block $name?', 'Block', 'The $roleLabel can no longer sign in.'),
      'suspended' => (
          'Suspend $name?',
          'Suspend',
          'The $roleLabel can no longer sign in until the account is reactivated.'
        ),
      _ => ('Mark $name as pending?', 'Mark Pending', 'The account goes back to awaiting verification.'),
    };
    final ok = await confirmAdmin(
      context,
      title: title,
      message: signsOut ? '$effect They are also signed out on every device.' : effect,
      confirmLabel: verb,
      destructive: status != 'pending',
    );
    if (!ok || !context.mounted) return;
  }

  final id = account['id'];
  if (id == null) return;
  final done = switch (status) {
    'active' when current == 'pending' => '$name approved',
    'active' => '$name reactivated',
    'blocked' when current == 'pending' => '$name rejected',
    _ => '$name is now $status',
  };
  await runAdminMutation(
    context,
    (c) => SetAccountStatusAction(role, id, status, completer: c),
    success: done,
  );
}

/// The ⋯ menu for an account row: View plus the status changes that make
/// sense from its current status. A pending account gets the design's
/// "Verify (Approve)" and "Reject".
class AccountActionsMenu extends StatelessWidget {
  final String role;
  final Map<String, dynamic> account;

  const AccountActionsMenu({super.key, required this.role, required this.account});

  @override
  Widget build(BuildContext context) {
    final status = account['status']?.toString() ?? 'active';
    return PendingBuilder(
      mutationKey: 'account.$role.${account['id']}.status',
      builder: (context, busy) {
        if (busy) {
          return const Padding(
            padding: EdgeInsets.all(6),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
            ),
          );
        }
        return PopupMenuButton<String>(
          tooltip: 'Actions',
          icon: const Icon(Icons.more_vert, size: 17, color: AppColors.textSecondary),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          itemBuilder: (context) => [
            const PopupMenuItem(value: 'view', child: Text('View')),
            if (status == 'pending') ...[
              const PopupMenuItem(value: 'active', child: Text('Verify (Approve)')),
              const PopupMenuItem(value: 'blocked', child: Text('Reject')),
            ] else ...[
              if (status != 'active') const PopupMenuItem(value: 'active', child: Text('Reactivate')),
              if (status == 'active') const PopupMenuItem(value: 'suspended', child: Text('Suspend')),
              if (status != 'blocked') const PopupMenuItem(value: 'blocked', child: Text('Block')),
            ],
          ],
          onSelected: (value) {
            if (value == 'view') {
              showAccountDetail(context, role: role, account: account);
            } else {
              changeAccountStatus(context, role: role, account: account, status: value);
            }
          },
        );
      },
    );
  }
}

// ─── View dialog ──────────────────────────────────────────────────────────────

/// Opens an account's details: the list row at once, then the full record
/// from `GET /admin/{patients|doctors|pharmacies}/:id`. A patient view is
/// audit-logged on the server.
Future<void> showAccountDetail(
  BuildContext context, {
  required String role,
  required Map<String, dynamic> account,
}) async {
  final store = StoreProvider.of<AppState>(context, listen: false);
  await showAdminDetail(context, (_) => _AccountDetailDialog(role: role, account: account));
  store.dispatch(const ClearAdminResourceAction(AdminResource.accountDetail));
}

class _AccountDetailDialog extends StatelessWidget {
  final String role;
  final Map<String, dynamic> account;

  const _AccountDetailDialog({required this.role, required this.account});

  @override
  Widget build(BuildContext context) {
    return AdminResourceBuilder(
      resource: AdminResource.accountDetail,
      load: {'role': role, 'id': account['id']},
      builder: _frame,
    );
  }

  Widget _frame(BuildContext context, RemoteData data) {
    // The list row until the full record arrives, then the full record.
    final record = data.hasData ? {...account, ...mapOf(data.data)} : account;
    final name = accountName(record);
    final status = record['status']?.toString() ?? 'active';
    final roleLabel = accountRoleLabels[role] ?? humanize(role);
    final auditNote = role == 'patient' ? 'Viewing a patient record is logged in the audit trail' : null;

    final actions = <Widget>[
      if (status == 'pending') ...[
        SecondaryButton(
            label: 'Reject',
            icon: Icons.close,
            onPressed: () => changeAccountStatus(context, role: role, account: record, status: 'blocked')),
        PrimaryButton(
            label: 'Verify (Approve)',
            icon: Icons.verified_outlined,
            onPressed: () => changeAccountStatus(context, role: role, account: record, status: 'active')),
      ] else if (status == 'active')
        SecondaryButton(
            label: 'Suspend',
            icon: Icons.pause_circle_outline,
            onPressed: () => changeAccountStatus(context, role: role, account: record, status: 'suspended'))
      else
        PrimaryButton(
            label: 'Reactivate',
            icon: Icons.play_circle_outline,
            onPressed: () => changeAccountStatus(context, role: role, account: record, status: 'active')),
    ];

    final loadState = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // The row's own fields show at once; the full record fills in.
      if (data.isLoading)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: LinearProgressIndicator(
              minHeight: 2, color: AppColors.primary, backgroundColor: AppColors.activeNavBackground),
        ),
      if (data.hasError) ...[
        ErrorPanel(
          message: 'Showing the list details only — the full record could not be loaded: ${data.error}',
          compact: true,
          onRetry: () => reloadAdmin(context, AdminResource.accountDetail),
        ),
        const SizedBox(height: 12),
      ],
    ]);

    return ProfilePage(
      statusBar: loadState,
      dialogTitle: name,
      dialogSubtitle: [roleLabel, auditNote].whereType<String>().join(' · '),
      actions: actions,
      header: (inline) => ProfileHeader(
        avatar: AccountAvatar(name: name, imageUrl: accountImageUrl(record), radius: 38),
        name: name,
        role: roleLabel,
        badges: _badges(record, status),
        contacts: [
          if (_has(record['email'])) (Icons.mail_outline, '${record['email']}'),
          if (_has(record['phone'])) (Icons.phone_outlined, '${record['phone']}'),
          if (_has(record['website'])) (Icons.language, '${record['website']}'),
        ],
        stats: _stats(record),
        actions: inline ? actions : const [],
        note: auditNote,
      ),
      cards: _cards(record),
    );
  }

  // ─── Header ─────────────────────────────────────────────────────────────

  List<Widget> _badges(Map<String, dynamic> r, String status) => [
        StatusBadge(status: humanize(status)),
        if (r['email_verified'] == true) const StatusBadge(status: 'Email verified', color: AppColors.primary),
        if (r['email_verified'] == false) const StatusBadge(status: 'Email unverified', color: Color(0xFFE0A83C)),
        if (r['account_frozen'] == true) const StatusBadge(status: 'Frozen', color: AppColors.danger),
        if (_has(r['tier'])) StatusBadge(status: '${humanize('${r['tier']}')} tier'),
      ];

  List<ProfileStat> _stats(Map<String, dynamic> r) {
    final age = ageFrom(r['date_of_birth']);
    return [
      ProfileStat('Member since', formatDate(r['created_at']), Icons.event_outlined),
      if (role == 'patient') ...[
        if (age != null) ProfileStat('Age', age, Icons.cake_outlined),
        if (_has(r['medical_aid_type']))
          ProfileStat('Medical aid', humanize('${r['medical_aid_type']}'), Icons.health_and_safety_outlined),
      ],
      if (role == 'doctor') ...[
        ProfileStat('Rating', _rating(r), Icons.star_outline_rounded),
        if (_has(r['consultation_fee'])) ProfileStat('Consultation', _fee(r), Icons.payments_outlined),
      ],
      if (role == 'pharmacy') ...[
        ProfileStat('Hours', r['is_24_hours'] == true ? 'Open 24 hours' : 'Regular hours', Icons.schedule),
      ],
      ProfileStat('Last updated', formatDate(r['updated_at']), Icons.update),
    ];
  }

  // ─── Grouped cards ──────────────────────────────────────────────────────

  List<ProfileCard> _cards(Map<String, dynamic> r) {
    final cards = switch (role) {
      'doctor' => _doctorCards(r),
      'pharmacy' => _pharmacyCards(r),
      _ => _patientCards(r),
    };
    final other = _otherFacts(r);
    return [
      ...cards,
      if (other.isNotEmpty) ProfileCard('Other details', Icons.more_horiz, facts: other),
    ];
  }

  List<ProfileCard> _patientCards(Map<String, dynamic> r) => [
        ProfileCard('Personal', Icons.person_outline, facts: [
          ProfileFact('First name', r['first_name']?.toString()),
          ProfileFact('Last name', r['last_name']?.toString()),
          ProfileFact('Gender', _text(r['gender'])),
          ProfileFact('Date of birth', _has(r['date_of_birth']) ? formatDate(r['date_of_birth']) : null),
          ProfileFact('Nationality', r['nationality']?.toString()),
          ProfileFact('Medical aid', _text(r['medical_aid_type'])),
        ]),
        _contactCard(r),
        _addressCard(r, province: r['state']),
        _accountCard(r, extra: [
          ProfileFact.flag('Two-factor sign-in', r['two_fa_enabled'], yes: 'On', no: 'Off'),
          ProfileFact.flag('Face ID', r['face_id_enabled'], yes: 'On', no: 'Off'),
          ProfileFact.flag('Fingerprint', r['fingerprint_enabled'], yes: 'On', no: 'Off'),
          ProfileFact('Password changed', _date(r['password_changed_at'])),
        ]),
      ];

  List<ProfileCard> _doctorCards(Map<String, dynamic> r) => [
        ProfileCard('Professional', Icons.medical_services_outlined, facts: [
          ProfileFact('Specialisation', r['specialization']?.toString()),
          ProfileFact('HPCSA number', r['hpcsa_number']?.toString()),
          ProfileFact('Qualification', r['qualification']?.toString()),
          ProfileFact('Experience', _experience(r['experience'])),
          ProfileFact('Rating', _rating(r)),
          ProfileFact('Tier', _text(r['tier'])),
        ]),
        ProfileCard('Practice', Icons.local_hospital_outlined, facts: [
          ProfileFact('Clinic', r['clinic_name']?.toString()),
          ProfileFact('Clinic address', r['clinic_address']?.toString()),
          ProfileFact('Consultation fee', _has(r['consultation_fee']) ? _fee(r) : null),
          ProfileFact('Hours', joinParts([_time(r['opens_at']), _time(r['closes_at'])], ' – ')),
          ProfileFact('Availability', _describe(r['availability'])),
        ]),
        _contactCard(r),
        _addressCard(r, province: r['province'], coordinates: true),
        if (_has(r['bio']) || _has(r['details']))
          ProfileCard('About', Icons.notes_outlined,
              wide: true,
              body: profileText([
                if (_has(r['bio'])) '${r['bio']}',
                if (_describe(r['details']) != null) _describe(r['details'])!,
              ].join('\n\n'))),
        _accountCard(r),
      ];

  List<ProfileCard> _pharmacyCards(Map<String, dynamic> r) {
    final services = [
      if (r['services'] is List)
        for (final s in r['services'] as List)
          if (!'$s'.toLowerCase().contains('deliver')) s,
    ];
    return [
      ProfileCard('Pharmacy', Icons.local_pharmacy_outlined, facts: [
        ProfileFact('Name', r['pharmacy_name']?.toString()),
        ProfileFact('Licence number', r['license_number']?.toString()),
        ProfileFact('Partner tier', _text(r['tier'])),
        ProfileFact('Website', r['website']?.toString()),
      ]),
      ProfileCard('Owner & contact', Icons.badge_outlined, facts: [
        ProfileFact('Owner', joinParts([r['first_name'], r['last_name']], ' ')),
        ProfileFact('Email', r['email']?.toString()),
        ProfileFact('Phone', r['phone']?.toString()),
        ProfileFact.flag('Email verified', r['email_verified']),
      ]),
      // Orders are collected at the pharmacy; delivery isn't offered, so the
      // delivery columns are left out entirely.
      ProfileCard('Opening hours', Icons.storefront_outlined, facts: [
        ProfileFact.flag('Open 24 hours', r['is_24_hours']),
        ProfileFact('Operating hours', _describe(r['operating_hours'])),
      ]),
      _addressCard(r, province: r['province'], coordinates: true),
      if (services.isNotEmpty)
        ProfileCard('Services', Icons.checklist_rtl,
            wide: true,
            body: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in services) ProfileChip(humanize('$s')),
            ])),
      if (_has(r['description']))
        ProfileCard('About', Icons.notes_outlined, wide: true, body: profileText('${r['description']}')),
      _accountCard(r),
    ];
  }

  ProfileCard _contactCard(Map<String, dynamic> r) => ProfileCard('Contact', Icons.contact_mail_outlined, facts: [
        ProfileFact('Email', r['email']?.toString()),
        ProfileFact('Phone', r['phone']?.toString()),
        ProfileFact.flag('Email verified', r['email_verified']),
        ProfileFact('Verified on', _date(r['email_verified_at'])),
      ]);

  ProfileCard _addressCard(Map<String, dynamic> r, {dynamic province, bool coordinates = false}) =>
      ProfileCard('Address', Icons.place_outlined, facts: [
        ProfileFact('Street', r['address']?.toString()),
        if (role != 'pharmacy') ProfileFact('Suburb', r['suburb']?.toString()),
        ProfileFact('City', r['city']?.toString()),
        ProfileFact('Province', province?.toString()),
        ProfileFact('Postal code', r['zip_code']?.toString()),
        if (coordinates)
          ProfileFact(
              'Coordinates',
              _has(r['latitude']) && _has(r['longitude'])
                  ? '${_coordinate(r['latitude'])}, ${_coordinate(r['longitude'])}'
                  : null),
      ]);

  ProfileCard _accountCard(Map<String, dynamic> r, {List<ProfileFact> extra = const []}) =>
      ProfileCard('Account & security', Icons.shield_outlined, facts: [
        ProfileFact('Account ID', '#${r['id']}'),
        ProfileFact.widget('Status', StatusBadge(status: humanize('${r['status'] ?? 'active'}'))),
        if (role == 'patient') ProfileFact.flag('Frozen', r['account_frozen']),
        ...extra,
        ProfileFact('Joined', _date(r['created_at'])),
        ProfileFact('Last updated', _date(r['updated_at'])),
      ]);

  /// Fields the cards above don't cover, so a column the backend adds later
  /// still shows somewhere. Anything that looks like a credential never does.
  List<ProfileFact> _otherFacts(Map<String, dynamic> r) {
    const shown = {
      'id',
      'role',
      'name',
      'first_name',
      'last_name',
      'pharmacy_name',
      'status',
      'profile_image',
      'avatar_url',
      'email',
      'phone',
      'website',
      'email_verified',
      'email_verified_at',
      'account_frozen',
      'tier',
      'created_at',
      'updated_at',
      'gender',
      'date_of_birth',
      'nationality',
      'medical_aid_type',
      'address',
      'suburb',
      'city',
      'state',
      'province',
      'zip_code',
      'latitude',
      'longitude',
      'two_fa_enabled',
      'face_id_enabled',
      'fingerprint_enabled',
      'password_changed_at',
      'specialization',
      'hpcsa_number',
      'qualification',
      'experience',
      'rating',
      'review_count',
      'clinic_name',
      'clinic_address',
      'consultation_fee',
      'currency',
      'opens_at',
      'closes_at',
      'availability',
      'bio',
      'details',
      'license_number',
      'is_24_hours',
      'operating_hours',
      'delivery_available',
      'delivery_radius',
      'services',
      'description',
    };
    final secret = RegExp(r'password|token|secret|otp|hash|salt', caseSensitive: false);
    return [
      for (final e in r.entries)
        if (!shown.contains(e.key) && !secret.hasMatch(e.key) && _has(e.value))
          ProfileFact(humanize(e.key), _describe(e.value)),
    ];
  }

  // ─── Formatting ─────────────────────────────────────────────────────────

  static bool _has(dynamic v) => v != null && '$v'.trim().isNotEmpty;

  static String? _text(dynamic v) => _has(v) ? humanize('$v') : null;

  static String? _date(dynamic v) => _has(v) ? formatDate(v, withTime: true) : null;

  /// `"08:00:00"` → `"08:00"`.
  static String? _time(dynamic v) {
    if (!_has(v)) return null;
    final s = '$v';
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

  static String _rating(Map<String, dynamic> r) {
    final rating = numOf(r['rating']);
    final reviews = numOf(r['review_count']) ?? 0;
    if (rating == null || reviews == 0) return 'No reviews yet';
    return '${formatNumber(rating, decimals: 1)} ★ · ${formatNumber(reviews)} reviews';
  }

  static String _fee(Map<String, dynamic> r) {
    final currency = '${r['currency'] ?? 'ZAR'}'.toUpperCase();
    return currency == 'ZAR' ? formatRand(r['consultation_fee']) : '$currency ${r['consultation_fee']}';
  }

  static String? _experience(dynamic v) {
    if (!_has(v)) return null;
    final n = numOf(v);
    return n == null ? '$v' : '${formatNumber(n)} ${n == 1 ? 'year' : 'years'}';
  }

  /// Postgres sends coordinates as strings with eight decimals.
  static String _coordinate(dynamic v) {
    final n = numOf(v);
    return n == null ? '$v' : n.toStringAsFixed(5);
  }

  /// JSON values (opening hours, availability) as readable lines:
  /// `{"monday": {"open": "08:00", "close": "17:00"}}` → `Monday: 08:00 – 17:00`.
  static String? _describe(dynamic v) {
    if (!_has(v)) return null;
    if (v is Map) {
      if (v.isEmpty) return null;
      return [
        for (final e in v.entries) '${humanize('${e.key}')}: ${_describeValue(e.value)}',
      ].join('\n');
    }
    if (v is List) return v.isEmpty ? null : v.map(_describeValue).join(', ');
    if (v is bool) return v ? 'Yes' : 'No';
    return '$v';
  }

  static String _describeValue(dynamic v) {
    if (v is Map) return v.values.map(_describeValue).join(' – ');
    if (v is List) return v.map(_describeValue).join(', ');
    if (v is bool) return v ? 'Yes' : 'No';
    return '$v';
  }
}
