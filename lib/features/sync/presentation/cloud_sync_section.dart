import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/brand.dart';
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
          subtitle: 'Sign in or create an account',
          showChevron: true,
          onTap: () => showSignInSheet(context),
        ),
      ];
    } else if (sync.otherAccountData) {
      rows = [
        GroupedRow(
          icon: AppIcons.cloudOff,
          title: 'This phone has another account\'s data',
          subtitle:
              'Nothing syncs to ${user.email ?? 'this account'} until you '
              'choose.',
        ),
        GroupedRow(
          icon: AppIcons.restore,
          title: 'Start fresh',
          subtitle: 'Remove this phone\'s data and use this account\'s',
          showChevron: true,
          onTap: () => _confirmStartFresh(context),
        ),
        GroupedRow(
          icon: AppIcons.cloud,
          title: 'Add this phone\'s data',
          subtitle: 'Copy everything here into this account',
          showChevron: true,
          onTap: () => _confirmKeep(context),
        ),
        GroupedRow(
          icon: AppIcons.signOut,
          title: 'Sign out',
          subtitle: 'Your data stays on this phone',
          onTap: () => _confirmSignOut(context),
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

  Future<void> _confirmStartFresh(BuildContext context) async {
    final cubit = context.read<SyncCubit>();
    final ok = await _confirm(
      context,
      title: 'Remove this phone\'s data?',
      message:
          'The data now on this phone is removed, then this account\'s data '
          'is downloaded. Make a backup first if you want to keep it.',
      action: 'Start fresh',
      destructive: true,
    );
    if (ok) await cubit.startFresh();
  }

  Future<void> _confirmKeep(BuildContext context) async {
    final cubit = context.read<SyncCubit>();
    final ok = await _confirm(
      context,
      title: 'Add this data to this account?',
      message:
          'Everything on this phone, including data from the account that '
          'was signed in before, is copied into this account.',
      action: 'Add data',
    );
    if (ok) await cubit.keepAndAdd();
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

/// Sign in with email and password, or create an account (confirmed with a
/// code from the email), or reset a forgotten password with a code.
Future<void> showSignInSheet(BuildContext context) => showGlassSheet<void>(
  context,
  title: 'Your ${Brand.appName} account',
  builder: (_) => const _SignIn(),
);

enum _Step { signIn, signUp, confirm, forgot, reset }

class _SignIn extends StatefulWidget {
  const _SignIn();

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _code = TextEditingController();
  _Step _step = _Step.signIn;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _notice;

  static const int minPassword = 8;
  static final RegExp _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  String get _emailText => _email.text.trim();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  void _go(_Step step, {String? notice}) => setState(() {
    _step = step;
    _error = null;
    _notice = notice;
    _code.clear();
    if (step == _Step.reset || step == _Step.signUp) _password.clear();
  });

  Future<void> _run(Future<void> Function(SyncCubit sync) step) async {
    if (_busy) return; // one request at a time, even on a double tap
    final sync = context.read<SyncCubit>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await step(sync);
    } on CloudAuthException catch (e) {
      if (!mounted) return;
      if (e.unconfirmed) {
        _go(_Step.confirm, notice: e.message);
      } else {
        setState(() => _error = e.message);
      }
    } on Object {
      if (mounted) {
        setState(() => _error = 'Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _checkEmail() =>
      _emailShape.hasMatch(_emailText) ? null : 'Enter a valid email address.';

  String? _checkPassword() => _password.text.length >= minPassword
      ? null
      : 'Use at least $minPassword characters.';

  String? _checkCode() => _code.text.trim().length >= 6
      ? null
      : 'Enter the 6-digit code from the email.';

  bool _valid(List<String? Function()> checks) {
    for (final check in checks) {
      if (check() case final message?) {
        setState(() => _error = message);
        return false;
      }
    }
    return true;
  }

  void _close() {
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _submit() async {
    switch (_step) {
      case _Step.signIn:
        if (!_valid([
          _checkEmail,
          () => _password.text.isEmpty ? 'Enter your password.' : null,
        ])) {
          return;
        }
        await _run((sync) async {
          await sync.signIn(_emailText, _password.text);
          _close();
        });
      case _Step.signUp:
        if (!_valid([_checkEmail, _checkPassword])) return;
        await _run((sync) async {
          final signedIn = await sync.signUp(_emailText, _password.text);
          if (signedIn) {
            _close();
          } else if (mounted) {
            _go(_Step.confirm);
          }
        });
      case _Step.confirm:
        if (!_valid([_checkCode])) return;
        await _run((sync) async {
          await sync.confirmSignUp(_emailText, _code.text.trim());
          _close();
        });
      case _Step.forgot:
        if (!_valid([_checkEmail])) return;
        await _run((sync) async {
          await sync.sendPasswordReset(_emailText);
          if (mounted) _go(_Step.reset);
        });
      case _Step.reset:
        if (!_valid([_checkCode, _checkPassword])) return;
        await _run((sync) async {
          await sync.resetPassword(
            _emailText,
            _code.text.trim(),
            _password.text,
          );
          _close();
        });
    }
  }

  Future<void> _resend() => _run((sync) async {
    if (_step == _Step.reset) {
      await sync.sendPasswordReset(_emailText);
    } else {
      await sync.resendConfirmation(_emailText);
    }
    if (mounted) setState(() => _notice = 'We have sent you a new code.');
  });

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;
    final (intro, action) = switch (_step) {
      _Step.signIn => (
        'Sign in to back up your data and keep your devices in sync.',
        'Sign in',
      ),
      _Step.signUp => (
        'Create an account to back up your data and keep your devices in '
            'sync.',
        'Create account',
      ),
      _Step.confirm => (
        'Enter the 6-digit code we sent to $_emailText to confirm your email.',
        'Confirm',
      ),
      _Step.forgot => (
        'Enter your email and we will send you a code to reset your password.',
        'Send code',
      ),
      _Step.reset => (
        'Enter the code we sent to $_emailText and choose a new password.',
        'Reset password',
      ),
    };
    final askEmail =
        _step == _Step.signIn || _step == _Step.signUp || _step == _Step.forgot;
    final askPassword =
        _step == _Step.signIn || _step == _Step.signUp || _step == _Step.reset;
    final askCode = _step == _Step.confirm || _step == _Step.reset;
    final newPassword = _step != _Step.signIn;

    return AutofillGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(intro, textAlign: TextAlign.center, style: styles.subheadline),
          if (_notice case final notice?) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              notice,
              textAlign: TextAlign.center,
              style: styles.footnote.copyWith(color: colors.accent),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          if (askEmail) ...[
            _Field(
              key: const ValueKey('email'),
              controller: _email,
              hint: 'Email',
              keyboardType: TextInputType.emailAddress,
              autofill: const [AutofillHints.email],
              action: TextInputAction.next,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (askCode) ...[
            _Field(
              key: const ValueKey('code'),
              controller: _code,
              hint: '6-digit code',
              keyboardType: TextInputType.number,
              autofill: const [AutofillHints.oneTimeCode],
              formatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              action: askPassword ? TextInputAction.next : TextInputAction.done,
              onSubmitted: askPassword ? null : (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (askPassword)
            _Field(
              key: ValueKey(newPassword ? 'new-password' : 'password'),
              controller: _password,
              hint: newPassword ? 'New password (8+ characters)' : 'Password',
              keyboardType: TextInputType.visiblePassword,
              autofill: [
                if (newPassword)
                  AutofillHints.newPassword
                else
                  AutofillHints.password,
              ],
              obscure: !_showPassword,
              action: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              trailing: IconButton(
                tooltip: _showPassword ? 'Hide password' : 'Show password',
                icon: Icon(
                  _showPassword ? AppIcons.hideAmounts : AppIcons.showAmounts,
                  size: 20,
                  color: colors.labelSecondary,
                ),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
          if (_error case final error?) FieldError(error),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            label: action,
            expanded: true,
            loading: _busy,
            onPressed: _busy ? null : _submit,
          ),
          const SizedBox(height: AppSpacing.sm),
          ...switch (_step) {
            _Step.signIn => [
              _Link('Forgot password?', () => _go(_Step.forgot)),
              _Link('New here? Create an account', () => _go(_Step.signUp)),
            ],
            _Step.signUp => [
              _Link(
                'Already have an account? Sign in',
                () => _go(_Step.signIn),
              ),
            ],
            _Step.confirm || _Step.reset => [
              _Link('Send a new code', _busy ? null : _resend),
              _Link('Back to sign in', () => _go(_Step.signIn)),
            ],
            _Step.forgot => [_Link('Back to sign in', () => _go(_Step.signIn))],
          },
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.label, this.onTap);

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        // A comfortable touch target around a short text.
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: context.textStyles.subheadline.copyWith(
            color: context.colors.accent,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.keyboardType,
    required this.autofill,
    required this.action,
    this.onSubmitted,
    this.formatters = const [],
    this.obscure = false,
    this.trailing,
    super.key,
  });

  final TextEditingController controller;
  final String hint;
  final TextInputType keyboardType;
  final List<String> autofill;
  final TextInputAction action;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter> formatters;
  final bool obscure;
  final Widget? trailing;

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
        keyboardType: keyboardType,
        autofillHints: autofill,
        inputFormatters: formatters,
        textInputAction: action,
        onSubmitted: onSubmitted,
        obscureText: obscure,
        autocorrect: false,
        enableSuggestions: !obscure,
        style: styles.body,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: styles.body.copyWith(color: colors.labelSecondary),
          border: InputBorder.none,
          suffixIcon: trailing,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.lg,
          ),
        ),
      ),
    );
  }
}
