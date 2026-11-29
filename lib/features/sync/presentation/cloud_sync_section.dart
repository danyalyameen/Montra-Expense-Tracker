import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:expense_tracker/features/sync/presentation/sync_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Profile's Cloud sync section: get Pro, sign in, sync status and the
/// account (sign out, delete).
class CloudSyncSection extends StatelessWidget {
  const CloudSyncSection({this.now, super.key});

  final DateTime? now;

  static String syncedLabel(DateTime? last, DateTime now) {
    if (last == null) return 'Not synced yet';
    final ago = now.difference(last);
    if (ago.inMinutes < 1) return 'Synced just now';
    if (ago.inHours < 1) return 'Synced ${ago.inMinutes} min ago';
    if (ago.inDays < 1) return 'Synced ${ago.inHours} h ago';
    return 'Synced ${DateFormat.MMMd().format(last)}';
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncCubit>().state;
    final colors = context.colors;
    final user = sync.user;

    final List<Widget> rows;
    if (!sync.available) {
      rows = const [
        GroupedRow(
          icon: AppIcons.cloudOff,
          title: 'Cloud sync',
          subtitle: 'Not set up in this build',
        ),
      ];
    } else if (!sync.isPro) {
      rows = [
        GroupedRow(
          icon: AppIcons.cloud,
          title: 'Cloud sync',
          subtitle: 'Back up and sync across devices with Pro',
          showChevron: true,
          onTap: () => context.push('${AppRoutes.pro}?from=sync'),
        ),
      ];
    } else if (user == null) {
      rows = [
        GroupedRow(
          icon: AppIcons.cloud,
          title: 'Turn on cloud sync',
          subtitle: 'Sign in with your email, no password needed',
          showChevron: true,
          onTap: () => showSignInSheet(context),
        ),
      ];
    } else {
      final syncing = sync.phase == SyncPhase.syncing;
      rows = [
        GroupedRow(
          icon: sync.phase == SyncPhase.failed
              ? AppIcons.cloudOff
              : AppIcons.cloud,
          title: 'Cloud sync is on',
          subtitle: sync.phase == SyncPhase.failed
              ? sync.message
              : syncing
              ? 'Syncing…'
              : syncedLabel(sync.lastSynced, now ?? DateTime.now()),
          trailing: syncing
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                )
              : Icon(AppIcons.sync, size: 20, color: colors.accent),
          onTap: syncing
              ? null
              : () => unawaited(context.read<SyncCubit>().sync()),
        ),
        GroupedRow(
          icon: AppIcons.mail,
          title: user.email ?? 'Signed in',
          subtitle: 'Your account',
        ),
        GroupedRow(
          icon: AppIcons.signOut,
          title: 'Sign out',
          subtitle: 'Your data stays on this phone',
          onTap: () => _confirmSignOut(context),
        ),
        GroupedRow(
          icon: AppIcons.delete,
          title: 'Delete account',
          subtitle: 'Removes everything stored in the cloud',
          onTap: () => _confirmDelete(context),
        ),
      ];
    }
    return GroupedSection(header: 'Cloud sync', children: rows);
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final cubit = context.read<SyncCubit>();
    final ok = await _confirm(
      context,
      title: 'Sign out?',
      message:
          'Everything stays on this phone. It stops syncing until you sign '
          'in again.',
      action: 'Sign out',
    );
    if (ok) await cubit.signOut();
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final cubit = context.read<SyncCubit>();
    final ok = await _confirm(
      context,
      title: 'Delete your account?',
      message:
          'Your account and everything synced to the cloud, receipt photos '
          'included, are deleted for good. This phone keeps its data. To stop '
          'paying for Pro, cancel the subscription in Google Play as well.',
      action: 'Delete account',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await cubit.deleteAccount();
    } on Object {
      if (context.mounted) {
        await _confirm(
          context,
          title: 'Could not delete',
          message: 'Check your connection and try again.',
          action: 'OK',
          cancel: false,
        );
      }
    }
  }

  static Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
    bool destructive = false,
    bool cancel = true,
  }) async =>
      await showGlassSheet<bool>(
        context,
        title: title,
        builder: (sheetContext) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: sheetContext.textStyles.subheadline,
            ),
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                if (cancel) ...[
                  Expanded(
                    child: AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.tonal,
                      expanded: true,
                      onPressed: () => Navigator.of(sheetContext).pop(false),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                ],
                Expanded(
                  child: AppButton(
                    label: action,
                    expanded: true,
                    color: destructive ? sheetContext.colors.expense : null,
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ) ??
      false;
}

/// Email, then the 6-digit code from the email. No password.
Future<void> showSignInSheet(BuildContext context) => showGlassSheet<void>(
  context,
  title: 'Turn on cloud sync',
  builder: (_) => const _SignIn(),
);

class _SignIn extends StatefulWidget {
  const _SignIn();

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  static final RegExp _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() step) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await step();
    } on CloudAuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) {
        setState(() => _error = 'Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!_emailShape.hasMatch(email)) {
      setState(() => _error = 'Enter your email address');
      return;
    }
    await _run(() async {
      await context.read<SyncCubit>().sendCode(email);
      if (mounted) setState(() => _codeSent = true);
    });
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.length < 6) {
      setState(() => _error = 'Enter the 6-digit code from the email');
      return;
    }
    await _run(() async {
      await context.read<SyncCubit>().verifyCode(_email.text.trim(), code);
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _codeSent
              ? 'We sent a code to ${_email.text.trim()}. It may take a '
                    'minute; check spam too.'
              : 'Use the same email on every device to keep them in sync.',
          textAlign: TextAlign.center,
          style: styles.subheadline,
        ),
        const SizedBox(height: AppSpacing.lg),
        if (!_codeSent)
          _Field(
            controller: _email,
            hint: 'you@example.com',
            keyboardType: TextInputType.emailAddress,
            autofill: const [AutofillHints.email],
            onSubmitted: (_) => _send(),
          )
        else
          _Field(
            controller: _code,
            hint: '6-digit code',
            keyboardType: TextInputType.number,
            autofill: const [AutofillHints.oneTimeCode],
            formatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            onSubmitted: (_) => _verify(),
          ),
        if (_error case final error?) FieldError(error),
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: _codeSent ? 'Verify' : 'Send code',
          expanded: true,
          loading: _busy,
          onPressed: _codeSent ? _verify : _send,
        ),
        if (_codeSent) ...[
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: 'Use another email',
            variant: AppButtonVariant.tonal,
            expanded: true,
            onPressed: _busy
                ? null
                : () => setState(() {
                    _codeSent = false;
                    _code.clear();
                    _error = null;
                  }),
          ),
        ],
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.keyboardType,
    required this.autofill,
    required this.onSubmitted,
    this.formatters = const [],
  });

  final TextEditingController controller;
  final String hint;
  final TextInputType keyboardType;
  final List<String> autofill;
  final ValueChanged<String> onSubmitted;
  final List<TextInputFormatter> formatters;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.backgroundElevated,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: colors.separator),
      ),
      child: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: keyboardType,
        autofillHints: autofill,
        inputFormatters: formatters,
        onSubmitted: onSubmitted,
        style: styles.body,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: styles.body.copyWith(color: colors.labelSecondary),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.lg,
          ),
        ),
      ),
    );
  }
}
