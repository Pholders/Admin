import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../common/status_badge.dart';
import 'admin_format.dart';
import 'admin_ui.dart';
import 'detail_host.dart' show AdminDetailScope;

/// The details of a patient, doctor or pharmacy account, grouped into cards
/// (personal, contact, address, practice, security, ...) under a profile
/// header, instead of one long list of fields.

/// One label and its value in a [ProfileCard]. A `null` or empty [value]
/// reads [missing] ("Not provided" by default), so a missing detail is
/// visible rather than hidden.
class ProfileFact {
  final String label;
  final String? value;
  final Widget? widget;
  final String missing;

  const ProfileFact(this.label, this.value, {this.missing = 'Not provided'}) : widget = null;
  const ProfileFact.widget(this.label, Widget this.widget)
      : value = null,
        missing = 'Not provided';

  /// `true`/`false` as a small on/off pill.
  ProfileFact.flag(this.label, dynamic on, {String yes = 'Yes', String no = 'No'})
      : value = null,
        missing = 'Not provided',
        widget = on == null ? null : _Flag(on == true, on == true ? yes : no);

  bool get isEmpty => widget == null && (value == null || value!.trim().isEmpty || value == '—');
}

/// A titled group of facts, laid out as label / value rows.
class ProfileCard {
  final String title;
  final IconData icon;
  final List<ProfileFact> facts;

  /// Free content under (or instead of) the rows, e.g. a bio or chips.
  final Widget? body;

  /// Spans the whole width rather than half.
  final bool wide;

  const ProfileCard(this.title, this.icon, {this.facts = const [], this.body, this.wide = false});
}

/// A small figure in the header, e.g. "Member since · 4 Nov 2026".
class ProfileStat {
  final String label;
  final String value;
  final IconData icon;
  const ProfileStat(this.label, this.value, this.icon);
}

/// The header: photo, name, role and status badges, contact lines, a strip of
/// key figures, and the account's actions.
class ProfileHeader extends StatelessWidget {
  final Widget avatar;
  final String name;
  final String role;
  final List<Widget> badges;
  final List<(IconData, String)> contacts;
  final List<ProfileStat> stats;
  final List<Widget> actions;
  final String? note;

  const ProfileHeader({
    super.key,
    required this.avatar,
    required this.name,
    required this.role,
    this.badges = const [],
    this.contacts = const [],
    this.stats = const [],
    this.actions = const [],
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final identity = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
        _RoleChip(role),
      ]),
      if (badges.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: badges),
      ],
      if (contacts.isNotEmpty) ...[
        const SizedBox(height: 12),
        Wrap(spacing: 18, runSpacing: 8, children: [
          for (final (icon, text) in contacts)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 15, color: AppColors.primaryDark),
              const SizedBox(width: 6),
              SelectableText(text, style: const TextStyle(fontSize: 13, color: AppColors.textPrimary)),
            ]),
        ]),
      ],
      if (note != null) ...[
        const SizedBox(height: 10),
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.policy_outlined, size: 14, color: AppColors.textSecondary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(note!, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          ),
        ]),
      ],
    ]);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDDF4F0), AppColors.cardBackground],
        ),
        border: Border.all(color: AppColors.divider),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LayoutBuilder(builder: (context, c) {
          final head = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: AppColors.cardBackground, shape: BoxShape.circle),
              child: avatar,
            ),
            const SizedBox(width: 18),
            Expanded(child: identity),
          ]);
          final buttons = Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.end, children: actions);
          if (actions.isEmpty) return head;
          if (c.maxWidth < 820) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              head,
              const SizedBox(height: 16),
              buttons,
            ]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: head),
            const SizedBox(width: 16),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 340), child: buttons),
          ]);
        }),
        if (stats.isNotEmpty) ...[
          const SizedBox(height: 20),
          Wrap(spacing: 10, runSpacing: 10, children: [for (final s in stats) _StatPill(s)]),
        ],
      ]),
    );
  }
}

/// [cards] two to a row on a wide screen (wide cards span both), one to a
/// row on a narrow one.
class ProfileCards extends StatelessWidget {
  final List<ProfileCard> cards;
  const ProfileCards(this.cards, {super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      const gap = 16.0;
      final twoUp = c.maxWidth >= 760;
      final half = twoUp ? (c.maxWidth - gap) / 2 : c.maxWidth;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final card in cards) SizedBox(width: card.wide ? c.maxWidth : half, child: _CardView(card)),
      ]);
    });
  }
}

class _CardView extends StatelessWidget {
  final ProfileCard card;
  const _CardView(this.card);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.activeNavBackground,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(card.icon, size: 17, color: AppColors.primaryDark),
          ),
          const SizedBox(width: 10),
          Text(card.title,
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        ]),
        const SizedBox(height: 10),
        for (var i = 0; i < card.facts.length; i++) _FactRow(card.facts[i], last: i == card.facts.length - 1),
        if (card.body != null) ...[
          if (card.facts.isNotEmpty) const SizedBox(height: 12),
          card.body!,
          const SizedBox(height: 6),
        ],
      ]),
    );
  }
}

class _FactRow extends StatelessWidget {
  final ProfileFact fact;
  final bool last;
  const _FactRow(this.fact, {required this.last});

  @override
  Widget build(BuildContext context) {
    final missing = fact.isEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 150,
          child: Text(fact.label, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: fact.widget != null
              ? Align(alignment: Alignment.centerLeft, child: fact.widget)
              : SelectableText(
                  missing ? fact.missing : fact.value!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: missing ? FontWeight.w400 : FontWeight.w600,
                    fontStyle: missing ? FontStyle.italic : FontStyle.normal,
                    color: missing ? AppColors.textMuted : AppColors.textPrimary,
                  ),
                ),
        ),
      ]),
    );
  }
}

class _StatPill extends StatelessWidget {
  final ProfileStat stat;
  const _StatPill(this.stat);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(stat.icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(stat.label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          const SizedBox(height: 2),
          Text(stat.value,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        ]),
      ]),
    );
  }
}

class _RoleChip extends StatelessWidget {
  final String role;
  const _RoleChip(this.role);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(20)),
      child: Text(role,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: 0.3)),
    );
  }
}

class _Flag extends StatelessWidget {
  final bool on;
  final String label;
  const _Flag(this.on, this.label);

  @override
  Widget build(BuildContext context) {
    final color = on ? AppColors.primaryDark : AppColors.textSecondary;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(on ? Icons.check_circle : Icons.remove_circle_outline, size: 15, color: color),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
    ]);
  }
}

/// A rounded tag, e.g. one of a pharmacy's services.
class ProfileChip extends StatelessWidget {
  final String label;
  const ProfileChip(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: AppColors.activeNavBackground, borderRadius: BorderRadius.circular(20)),
      child:
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.primaryDark, fontWeight: FontWeight.w600)),
    );
  }
}

/// A status badge for the header: the account's status, or a warning.
Widget profileBadge(String label, {Color? color}) => StatusBadge(status: label, color: color);

/// Plain, selectable text for a bio or description.
Widget profileText(String text) =>
    SelectableText(text, style: const TextStyle(fontSize: 13, height: 1.55, color: AppColors.textPrimary));

/// `"34 years"` from a plain `YYYY-MM-DD` date of birth, or `null`.
String? ageFrom(dynamic dateOfBirth) {
  final dob = DateTime.tryParse('${dateOfBirth ?? ''}');
  if (dob == null) return null;
  final now = toSast(DateTime.now());
  var years = now.year - dob.year;
  if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) years--;
  return years < 0 ? null : '$years years';
}

/// Joins the non-empty parts of an address.
String? joinParts(Iterable<dynamic> parts, [String separator = ', ']) {
  final kept = [
    for (final p in parts)
      if (p != null && '$p'.trim().isNotEmpty) '$p'.trim()
  ];
  return kept.isEmpty ? null : kept.join(separator);
}

/// A round tile with an icon, standing in for a photo on a record that
/// isn't a person (an order, an appointment, a prescription).
class ProfileIcon extends StatelessWidget {
  final IconData icon;
  const ProfileIcon(this.icon, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 76,
        height: 76,
        decoration: const BoxDecoration(color: AppColors.activeNavBackground, shape: BoxShape.circle),
        child: Icon(icon, size: 34, color: AppColors.primaryDark),
      );
}

/// A whole detail page: [header] above the [cards]. Inside a screen it
/// replaces the table, with Back above it; outside the app shell (a bare
/// test) it falls back to a dialog with a Done button.
class ProfilePage extends StatelessWidget {
  /// Builds the header; `inline` is false in the dialog, where the actions
  /// move to the dialog's own button row.
  final ProfileHeader Function(bool inline) header;
  final List<ProfileCard> cards;

  /// Loading and error state for the record, shown above the header.
  final Widget? statusBar;

  final String dialogTitle;
  final String? dialogSubtitle;
  final List<Widget> actions;

  const ProfilePage({
    super.key,
    required this.header,
    required this.cards,
    required this.dialogTitle,
    this.dialogSubtitle,
    this.statusBar,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdminDetailScope.maybeOf(context);
    final content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (statusBar != null) statusBar!,
      header(scope != null),
      const SizedBox(height: 16),
      ProfileCards(cards),
      const SizedBox(height: 8),
    ]);

    if (scope == null) {
      return AdminDialog(
        title: dialogTitle,
        subtitle: dialogSubtitle,
        width: 980,
        actions: [...actions, PrimaryButton(label: 'Done', onPressed: () => closeAdminDetail(context))],
        child: content,
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextButton.icon(
        onPressed: () => closeAdminDetail(context),
        icon: const Icon(Icons.arrow_back, size: 16),
        label: Text(scope.depth > 0 ? 'Back' : 'Back to list', style: const TextStyle(fontSize: 13)),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.textSecondary,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        ),
      ),
      const SizedBox(height: 8),
      Expanded(child: SingleChildScrollView(child: content)),
    ]);
  }
}
