import 'dart:async';
import 'dart:math' as math;

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/feedback/celebration.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/social/domain/social.dart';
import 'package:expense_tracker/features/social/presentation/friends_page.dart';
import 'package:expense_tracker/features/social/presentation/social_cubit.dart';
import 'package:expense_tracker/features/social/presentation/spin_wheel.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// One shared bill: who is in, your answer, and for the wheel, the spin and
/// the chosen person's happy "I'll treat everyone".
class BillPage extends StatefulWidget {
  const BillPage({required this.id, super.key});

  final String id;

  static String routeFor(String id) => '/friends/bill/$id';

  @override
  State<BillPage> createState() => _BillPageState();
}

class _BillPageState extends State<BillPage> {
  final GlobalKey<SpinWheelState> _wheel = GlobalKey();
  bool _spinning = false;
  String? _landed;

  Future<void> _spin(SharedBill bill) async {
    if (_spinning) return;
    final cubit = context.read<SocialCubit>();
    setState(() => _spinning = true);
    final names = bill.inMembers;
    final payer = await cubit.spin(bill.id);
    if (!mounted || payer == null) {
      if (mounted) setState(() => _spinning = false);
      return;
    }
    final index = names.indexWhere((m) => m.userId == payer);
    await _wheel.currentState?.spin(index < 0 ? 0 : index);
    if (!mounted) return;
    setState(() {
      _spinning = false;
      _landed = names[index < 0 ? 0 : index].name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SocialCubit>().state;
    final bill = state.bills.where((b) => b.id == widget.id).firstOrNull;
    final me = state.userId;
    if (bill == null || me == null) {
      return const DetailScaffold(
        title: 'Bill',
        children: [
          EmptyState(
            icon: AppIcons.transactions,
            title: 'Not found',
            message: 'This bill may have been cancelled.',
          ),
        ],
      );
    }
    final styles = context.textStyles;
    final colors = context.colors;
    final currency =
        Currency.tryParse(bill.currency) ??
        Currency(bill.currency, decimalDigits: 2);
    String money(int minor) => Money(minor, currency).format();
    final mine = bill.memberOf(me);
    final creator = bill.createdBy == me;
    final cubit = context.read<SocialCubit>();

    Widget? bottom;
    if (bill.status == SplitStatus.open &&
        mine?.status == MemberStatus.invited) {
      bottom = Row(
        children: [
          Expanded(
            child: AppButton(
              label: 'Not me',
              variant: AppButtonVariant.tonal,
              expanded: true,
              onPressed: () => cubit.respondBill(bill.id, accept: false),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: AppButton(
              label: 'I was there',
              expanded: true,
              onPressed: () async {
                if (await cubit.respondBill(bill.id, accept: true) &&
                    context.mounted) {
                  AppToast.show(context, 'You are in');
                }
              },
            ),
          ),
        ],
      );
    } else if (bill.mode == SplitMode.wheel &&
        bill.status == SplitStatus.open &&
        creator) {
      bottom = AppButton(
        label: bill.everyoneAnswered
            ? 'Spin the wheel'
            : 'Waiting for everyone to answer',
        icon: AppIcons.sync,
        expanded: true,
        loading: _spinning,
        onPressed: bill.everyoneAnswered && bill.inMembers.length >= 2
            ? () => unawaited(_spin(bill))
            : null,
      );
    }

    // Not while the wheel is still turning: that would give the result away.
    final chosenMe =
        bill.status == SplitStatus.spun && bill.payerId == me && !_spinning;

    return DetailScaffold(
      title: bill.title,
      bottom: chosenMe ? null : bottom,
      children: [
        GlassSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            children: [
              Text(money(bill.totalMinor), style: styles.amountLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                bill.mode == SplitMode.wheel
                    ? 'One person treats everyone'
                    : 'Split equally, ${money(mine?.shareMinor ?? 0)} for you',
                style: styles.subheadline,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        if (bill.mode == SplitMode.wheel &&
            bill.inMembers.length >= 2 &&
            (bill.status == SplitStatus.open ||
                _spinning ||
                _landed != null)) ...[
          Center(
            child: LayoutBuilder(
              builder: (context, box) => SpinWheel(
                key: _wheel,
                size: math.min(320, box.maxWidth - AppSpacing.lg),
                entries: [
                  for (final m in bill.inMembers)
                    WheelEntry(name: m.name, picture: state.avatars[m.userId]),
                ],
              ),
            ),
          ),
          if (_landed != null && !chosenMe) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              '$_landed was chosen! We have asked them.',
              textAlign: TextAlign.center,
              style: styles.headline,
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
        ],
        if (chosenMe) ...[
          _HeroCard(bill: bill, money: money(bill.totalMinor)),
          const SizedBox(height: AppSpacing.xl),
        ],
        GroupedSection(
          header: 'People',
          children: [
            for (final m in bill.members)
              GroupedRow(
                leading: Avatar(name: m.name, picture: state.avatars[m.userId]),
                title: m.userId == me ? '${m.name} (you)' : m.name,
                subtitle: switch (m.status) {
                  MemberStatus.invited => 'Not answered yet',
                  MemberStatus.accepted =>
                    bill.payerId == m.userId &&
                            bill.status == SplitStatus.settled
                        ? (bill.mode == SplitMode.wheel
                              ? 'Treated everyone'
                              : 'Paid')
                        : 'In',
                  MemberStatus.declined => 'Was not there',
                },
                trailing:
                    bill.mode == SplitMode.equal &&
                        m.status != MemberStatus.declined
                    ? Text(money(m.shareMinor), style: styles.callout)
                    : null,
              ),
          ],
        ),
        if (creator &&
            (bill.status == SplitStatus.open ||
                bill.status == SplitStatus.spun)) ...[
          const SizedBox(height: AppSpacing.xl),
          Center(
            child: TextButton(
              onPressed: () => cubit.cancelBill(bill.id),
              child: Text(
                'Cancel this bill',
                style: styles.callout.copyWith(color: colors.expense),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The wheel chose you: a happy moment, not a bill.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.bill, required this.money});

  final SharedBill bill;
  final String money;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;
    final cubit = context.read<SocialCubit>();
    final others = bill.inMembers.length - 1;
    return GlassSurface(
      tint: colors.warning.withValues(alpha: 0.12),
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        children: [
          const Text('🎉', style: TextStyle(fontSize: 48)),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'You are today’s hero!',
            textAlign: TextAlign.center,
            style: styles.title2,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'The wheel picked you to treat $others '
            '${others == 1 ? 'friend' : 'friends'} to ${bill.title} '
            '($money). Good company is worth it, and next time it could be '
            'their turn.',
            textAlign: TextAlign.center,
            style: styles.subheadline,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'I’ll treat everyone',
            expanded: true,
            onPressed: () async {
              if (await cubit.respondPayer(bill.id, accept: true) &&
                  context.mounted) {
                Celebration.show(context);
                AppToast.show(context, 'Thank you, hero!');
              }
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          GlassButtonLink(
            label: 'Not this time, spin again',
            onPressed: () => cubit.respondPayer(bill.id, accept: false),
          ),
        ],
      ),
    );
  }
}

/// A quiet text button for the secondary choice.
class GlassButtonLink extends StatelessWidget {
  const GlassButtonLink({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    child: Text(
      label,
      style: context.textStyles.callout.copyWith(
        color: context.colors.labelSecondary,
      ),
    ),
  );
}
