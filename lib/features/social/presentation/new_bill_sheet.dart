import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_segmented.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/scan/domain/qr_payment.dart';
import 'package:expense_tracker/features/scan/presentation/qr_scanner.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:expense_tracker/features/social/domain/social.dart';
import 'package:expense_tracker/features/social/presentation/friends_page.dart';
import 'package:expense_tracker/features/social/presentation/social_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// "Split a bill": what, how much, with whom, and how: equally, or spin
/// the wheel to see who treats everyone. Friends are asked to confirm.
Future<void> showNewBillSheet(
  BuildContext context, {
  SplitMode mode = SplitMode.equal,
}) => showGlassSheet<void>(
  context,
  title: mode == SplitMode.wheel ? 'Spin the wheel' : 'Split a bill',
  builder: (_) => _NewBill(mode: mode),
);

class _NewBill extends StatefulWidget {
  const _NewBill({required this.mode});

  final SplitMode mode;

  @override
  State<_NewBill> createState() => _NewBillState();
}

class _NewBillState extends State<_NewBill> {
  String _title = '';
  String _amount = '';
  late SplitMode _mode = widget.mode;
  final Set<String> _chosen = {};
  bool _saving = false;
  int _scans = 0;

  Future<void> _scan() async {
    final r = await scanQr(context, hint: 'Point at the QR code on the bill');
    if (!mounted || r == null) return;
    if (r is! ScannedPayment || (r.amount == null && r.payee == null)) {
      AppToast.show(context, 'No bill found in that QR code');
      return;
    }
    setState(() {
      if (r.amount case final a? when a.currency.code == _currency.code) {
        _amount = a.toInputString();
      }
      if (r.payee case final p?) _title = p;
      _scans++;
    });
  }

  Currency get _currency => context.read<CurrencyCubit>().state.currency;
  Money? get _total => Money.tryParse(_amount, _currency);

  bool get _valid =>
      _title.trim().isNotEmpty &&
      (_total?.isPositive ?? false) &&
      _chosen.isNotEmpty;

  Future<void> _send() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    final ok = await context.read<SocialCubit>().createBill(
      title: _title,
      total: _total!,
      occurredAt: DateTime.now(),
      mode: _mode,
      friendIds: _chosen.toList(),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      AppToast.show(
        context,
        _mode == SplitMode.wheel
            ? 'Invites sent. Spin once everyone answers'
            : 'Bill shared. Friends will confirm',
      );
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends = context.watch<SocialCubit>().state.accepted;
    final styles = context.textStyles;
    final colors = context.colors;
    final people = _chosen.length + 1;
    final total = _total;
    final each = total == null || !total.isPositive
        ? null
        : Money((total.minorUnits / people).ceil(), _currency);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(AppIcons.scan, size: 18),
            label: const Text('Scan the bill’s QR'),
            onPressed: () => unawaited(_scan()),
          ),
        ),
        AppTextField(
          key: ValueKey('title-$_scans'),
          initialValue: _title,
          hint: 'What was it? e.g. Dinner at Nando’s',
          maxLength: 60,
          onChanged: (v) => setState(() => _title = v),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: ValueKey('total-$_scans'),
          initialValue: _amount,
          hint: 'Total (${_currency.code})',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (v) => setState(() => _amount = v),
        ),
        const SizedBox(height: AppSpacing.lg),
        GlassSegmentedControl<SplitMode>(
          segments: const [
            (SplitMode.equal, 'Split equally'),
            (SplitMode.wheel, 'Spin the wheel'),
          ],
          selected: _mode,
          onChanged: (m) => setState(() => _mode = m),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('With', style: styles.footnote),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final f in friends)
              AnimatedScale(
                scale: _chosen.contains(f.profile.id) ? 1.06 : 1,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                child: FilterChip(
                  avatar: Avatar(name: f.profile.name, size: 22),
                  label: Text(f.profile.name),
                  selected: _chosen.contains(f.profile.id),
                  onSelected: (on) => setState(
                    () => on
                        ? _chosen.add(f.profile.id)
                        : _chosen.remove(f.profile.id),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SizeTransition(sizeFactor: a, child: child),
          ),
          child: _chosen.isEmpty
              ? const SizedBox.shrink(key: ValueKey('none'))
              : GlassSurface(
                  key: ValueKey('$_mode$people${each?.minorUnits}'),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Text(
                    _mode == SplitMode.wheel
                        ? 'The wheel picks one of $people people to treat '
                              'everyone. Each friend confirms first.'
                        : each == null
                        ? 'Split between $people people'
                        : 'About ${each.format()} each for $people people. '
                              'Each friend confirms they were there.',
                    textAlign: TextAlign.center,
                    style: styles.callout.copyWith(color: colors.label),
                  ),
                ),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppButton(
          label: _mode == SplitMode.wheel
              ? 'Invite to the wheel'
              : 'Share the bill',
          expanded: true,
          loading: _saving,
          onPressed: _valid ? () => unawaited(_send()) : null,
        ),
      ],
    );
  }
}
