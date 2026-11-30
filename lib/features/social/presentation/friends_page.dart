import 'dart:async';
import 'dart:io';

import 'package:expense_tracker/core/config/brand.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/scan/domain/qr_payment.dart';
import 'package:expense_tracker/features/scan/presentation/qr_scanner.dart';
import 'package:expense_tracker/features/social/data/invite_links.dart';
import 'package:expense_tracker/features/social/domain/avatar_image.dart';
import 'package:expense_tracker/features/social/domain/social.dart';
import 'package:expense_tracker/features/social/presentation/bill_page.dart';
import 'package:expense_tracker/features/social/presentation/new_bill_sheet.dart';
import 'package:expense_tracker/features/social/presentation/social_cubit.dart';
import 'package:expense_tracker/features/sync/presentation/cloud_sync_section.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

/// Friends: your code, requests, shared bills (equal or the wheel) and
/// savings challenges. Needs an account; your money stays private, friends
/// see only the bills you share and challenge percentages.
class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});

  static const String route = '/friends';

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  @override
  void initState() {
    super.initState();
    unawaited(context.read<SocialCubit>().refresh());
  }

  Future<void> _addFriend() async {
    final cubit = context.read<SocialCubit>();
    var code = '';
    final go = await showGlassSheet<bool>(
      context,
      title: 'Add a friend',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ask your friend for their ${Brand.appName} code. It is on their '
            'Friends screen.',
            textAlign: TextAlign.center,
            style: sheetContext.textStyles.subheadline,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            hint: 'Friend code, e.g. k7p2xq9m',
            textCapitalization: TextCapitalization.none,
            maxLength: 8,
            onChanged: (v) => code = v,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'Send request',
            expanded: true,
            onPressed: () => Navigator.of(sheetContext).pop(true),
          ),
        ],
      ),
    );
    if (go != true || code.trim().isEmpty) return;
    final result = await cubit.addFriend(code);
    if (!mounted || result == null) return;
    AppToast.show(
      context,
      result == 'accepted' ? 'You are now friends' : 'Request sent',
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SocialCubit>().state;
    final notice = state.notice;
    if (notice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppToast.show(context, notice);
        context.read<SocialCubit>().clearNotice();
      });
    }
    final message = state.message;
    if (message != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(message)));
        context.read<SocialCubit>().clearMessage();
      });
    }

    if (!state.available) {
      return _friendsScaffold(
        children: [
          const EmptyState(
            icon: AppIcons.user,
            title: 'Not set up in this build',
            message: 'Friends need Tilly’s server.',
          ),
        ],
      );
    }
    if (!state.signedIn) return _SignedOut(invited: state.invitePending);
    if (state.loaded && state.me == null) return const _ChooseName();
    if (!state.loaded) {
      return _friendsScaffold(
        children: [
          const SizedBox(height: 120),
          const Center(child: CircularProgressIndicator.adaptive()),
        ],
      );
    }

    final me = state.me!;
    final received = state.friends
        .where((f) => f.status == FriendStatus.received)
        .toList();
    final sent = state.friends.where((f) => f.status == FriendStatus.sent);
    final styles = context.textStyles;

    return _friendsScaffold(
      children: [
        _CodeCard(me: me, picture: state.avatars[me.id]),
        const SizedBox(height: AppSpacing.lg),
        _Actions(
          hasFriends: state.accepted.isNotEmpty,
          onAddFriend: _addFriend,
        ),
        const SizedBox(height: AppSpacing.xxl),
        if (received.isNotEmpty ||
            state.billsToAnswer.isNotEmpty ||
            state.challengesToAnswer.isNotEmpty) ...[
          GroupedSection(
            header: 'Needs your answer',
            children: [
              for (final f in received)
                GroupedRow(
                  leading: Avatar(
                    name: f.profile.name,
                    picture: state.avatars[f.profile.id],
                  ),
                  title: f.profile.name,
                  subtitle: 'Wants to be friends',
                  trailing: _YesNo(
                    yes: 'Accept',
                    onYes: () => context.read<SocialCubit>().respondFriend(
                      f.profile.id,
                      accept: true,
                    ),
                    onNo: () => context.read<SocialCubit>().respondFriend(
                      f.profile.id,
                      accept: false,
                    ),
                  ),
                ),
              for (final b in state.billsToAnswer)
                GroupedRow(
                  icon: b.mode == SplitMode.wheel
                      ? AppIcons.sync
                      : AppIcons.transactions,
                  title: b.title,
                  subtitle: b.status == SplitStatus.spun
                      ? 'The wheel chose you!'
                      : 'Were you there? ${_money(b.totalMinor, b.currency)} '
                            'in total',
                  showChevron: true,
                  onTap: () => context.push(BillPage.routeFor(b.id)),
                ),
              for (final c in state.challengesToAnswer)
                GroupedRow(
                  icon: AppIcons.savings,
                  title: c.name,
                  subtitle:
                      'Save ${c.targetPercent}% of your income this month',
                  trailing: _YesNo(
                    yes: 'Join',
                    onYes: () => context.read<SocialCubit>().respondChallenge(
                      c.id,
                      accept: true,
                    ),
                    onNo: () => context.read<SocialCubit>().respondChallenge(
                      c.id,
                      accept: false,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
        GroupedSection(
          header: 'Friends',
          children: [
            for (final f in state.accepted)
              GroupedRow(
                leading: Avatar(
                  name: f.profile.name,
                  picture: state.avatars[f.profile.id],
                ),
                title: f.profile.name,
                subtitle: lastSeenLabel(f.profile.lastSeen, DateTime.now()),
              ),
            for (final f in sent)
              GroupedRow(
                leading: Avatar(
                  name: f.profile.name,
                  picture: state.avatars[f.profile.id],
                ),
                title: f.profile.name,
                subtitle: 'Request sent',
              ),
            GroupedRow(
              icon: AppIcons.link,
              title: 'Invite with a link',
              subtitle: 'They become your friend when they open it',
              onTap: () => unawaited(shareInvite(context)),
            ),
            GroupedRow(
              icon: AppIcons.scan,
              title: 'Scan a friend’s QR',
              subtitle: 'From their Friends screen, side by side',
              onTap: () => unawaited(scanFriend(context)),
            ),
            GroupedRow(
              icon: AppIcons.add,
              title: 'Add with a code',
              subtitle: 'For friends who already use ${Brand.appName}',
              onTap: _addFriend,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        GroupedSection(
          children: [
            GroupedRow(
              icon: AppIcons.privacy,
              title: 'Last online and picture',
              subtitle: switch (state.privacy.visibility) {
                ShareWith.everyone => 'All your friends see them',
                ShareWith.selected =>
                  '${state.privacy.viewers.length} chosen friends see them',
                ShareWith.nobody => 'Hidden from everyone',
              },
              showChevron: true,
              onTap: () => unawaited(editPrivacy(context)),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        if (state.bills.isNotEmpty) ...[
          GroupedSection(
            header: 'Shared bills',
            children: [
              for (final b in state.bills.take(15))
                GroupedRow(
                  icon: b.mode == SplitMode.wheel
                      ? AppIcons.sync
                      : AppIcons.transactions,
                  title: b.title,
                  subtitle: _billStatus(b, state.userId),
                  trailing: Text(
                    _money(b.totalMinor, b.currency),
                    style: styles.callout,
                  ),
                  showChevron: true,
                  onTap: () => context.push(BillPage.routeFor(b.id)),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
        _Challenges(challenges: state.challenges, me: state.userId),
      ],
    );
  }

  static String _billStatus(SharedBill b, String? me) => switch (b.status) {
    SplitStatus.open when b.mode == SplitMode.wheel =>
      b.everyoneAnswered ? 'Ready to spin' : 'Waiting for answers',
    SplitStatus.open => 'Waiting for answers',
    SplitStatus.spun =>
      b.payerId == me
          ? 'The wheel chose you'
          : '${b.memberOf(b.payerId ?? '')?.name ?? 'Someone'} was chosen',
    SplitStatus.settled =>
      b.mode == SplitMode.wheel
          ? '${b.memberOf(b.payerId ?? '')?.name ?? 'Someone'} treated everyone'
          : 'Split ${b.inMembers.length} ways',
    SplitStatus.cancelled => 'Cancelled',
  };
}

String _money(int minor, String code) => Money(
  minor,
  Currency.tryParse(code) ?? Currency(code, decimalDigits: 2),
).format();

/// A coloured circle with initials.
class Avatar extends StatelessWidget {
  const Avatar({required this.name, this.size = 36, this.picture, super.key});

  final String name;
  final double size;

  /// Their picture saved on the phone, when they have one you may see.
  final String? picture;

  static const List<Color> _colors = [
    Color(0xFF0C7D6D),
    Color(0xFF6366F1),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF0EA5E9),
    Color(0xFF22B573),
  ];

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+'));
    final initials = parts
        .take(2)
        .map((p) => p.isEmpty ? '' : p[0].toUpperCase())
        .join();
    final path = picture;
    if (path != null) {
      return ClipOval(
        child: Image.file(
          File(path),
          cacheWidth: (size * 3).round(),
          width: size,
          height: size,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => Avatar(name: name, size: size),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _colors[name.hashCode.abs() % _colors.length],
      ),
      child: Text(
        initials,
        style: TextStyle(
          color: const Color(0xFFFFFFFF),
          fontWeight: FontWeight.w700,
          fontSize: size * 0.38,
        ),
      ),
    );
  }
}

class _YesNo extends StatelessWidget {
  const _YesNo({required this.yes, required this.onYes, required this.onNo});

  final String yes;
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      GlassIconButton(
        icon: AppIcons.close,
        semanticLabel: 'Decline',
        onPressed: onNo,
      ),
      const SizedBox(width: AppSpacing.xs),
      AppButton(label: yes, compact: true, onPressed: onYes),
    ],
  );
}

/// Shares the user's invite link. Whoever opens it, and signs up if they
/// are new, becomes their friend at once.
Future<void> shareInvite(BuildContext context) async {
  final token = await context.read<SocialCubit>().inviteToken();
  if (token == null) return;
  await SharePlus.instance.share(
    ShareParams(
      text:
          'Split bills and spin the wheel with me on ${Brand.appName}: '
          '${InviteUrls.link(token)}',
    ),
  );
}

/// Your invite as a QR code, for a friend standing next to you.
Future<void> showMyQr(BuildContext context) async {
  final token = await context.read<SocialCubit>().inviteToken();
  if (token == null || !context.mounted) return;
  await showGlassSheet<void>(
    context,
    title: 'Your QR code',
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(16),
          ),
          child: QrImageView(
            data: InviteUrls.link(token),
            size: 220,
            backgroundColor: const Color(0xFFFFFFFF),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Your friend scans this in ${Brand.appName} (Friends → Scan a '
          'friend’s QR), or with their camera to get the app.',
          textAlign: TextAlign.center,
          style: sheetContext.textStyles.subheadline,
        ),
      ],
    ),
  );
}

/// Scans a friend's QR code and makes you friends.
Future<void> scanFriend(BuildContext context) async {
  final cubit = context.read<SocialCubit>();
  final r = await scanQr(context, hint: 'Point at your friend’s Tilly QR code');
  if (!context.mounted || r == null) return;
  if (r is! ScannedInvite) {
    AppToast.show(context, 'That is not a Tilly friend code');
    return;
  }
  await cubit.rememberInvite(r.token);
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.me, this.picture});

  final SocialProfile me;
  final String? picture;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;
    return GlassSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          PressableScale(
            onPressed: () => unawaited(changePicture(context)),
            semanticLabel: 'Change your picture',
            child: Avatar(name: me.name, size: 48, picture: picture),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(me.name, style: styles.headline),
                const SizedBox(height: 2),
                Text(
                  'Your code: ${me.code}',
                  style: styles.callout.copyWith(
                    color: colors.labelSecondary,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          GlassIconButton(
            icon: AppIcons.duplicate,
            semanticLabel: 'Copy code',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: me.code));
              if (context.mounted) AppToast.show(context, 'Code copied');
            },
          ),
          GlassIconButton(
            icon: AppIcons.scan,
            semanticLabel: 'Show my QR code',
            onPressed: () => unawaited(showMyQr(context)),
          ),
          GlassIconButton(
            icon: AppIcons.link,
            semanticLabel: 'Invite a friend',
            onPressed: () => unawaited(shareInvite(context)),
          ),
        ],
      ),
    );
  }
}

/// The savings challenge sheet.
Future<void> startChallenge(BuildContext context) async {
  final cubit = context.read<SocialCubit>();
  final friends = cubit.state.accepted;
  if (friends.isEmpty) return;
  var target = 10.0;
  final chosen = <String>{for (final f in friends) f.profile.id};
  final go = await showGlassSheet<bool>(
    context,
    title: 'Savings challenge',
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Save ${target.round()}% of your income this month',
            textAlign: TextAlign.center,
            style: sheetContext.textStyles.headline,
          ),
          Slider(
            value: target,
            min: 5,
            max: 50,
            divisions: 9,
            label: '${target.round()}%',
            onChanged: (v) => setSheet(() => target = v),
          ),
          Text(
            'Friends see only percentages, never amounts.',
            textAlign: TextAlign.center,
            style: sheetContext.textStyles.footnote,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final f in friends)
                FilterChip(
                  label: Text(f.profile.name),
                  selected: chosen.contains(f.profile.id),
                  onSelected: (on) => setSheet(
                    () => on
                        ? chosen.add(f.profile.id)
                        : chosen.remove(f.profile.id),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'Start the challenge',
            expanded: true,
            onPressed: () => Navigator.of(sheetContext).pop(true),
          ),
        ],
      ),
    ),
  );
  if (go != true || chosen.isEmpty) return;
  final ok = await cubit.createChallenge(
    name: 'Save ${target.round()}%',
    targetPercent: target.round(),
    friendIds: chosen.toList(),
  );
  if (ok && context.mounted) AppToast.show(context, 'Challenge started');
}

class _Challenges extends StatelessWidget {
  const _Challenges({required this.challenges, required this.me});

  final List<SavingsChallenge> challenges;
  final String? me;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;
    final now = DateTime.now();
    final current = challenges
        .where(
          (c) =>
              c.month.year == now.year &&
              c.month.month == now.month &&
              c.members.any(
                (m) => m.userId == me && m.status == MemberStatus.accepted,
              ),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in current) ...[
          GlassSurface(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.name, style: styles.headline),
                Text(
                  'This month · saved, as a share of income',
                  style: styles.footnote.copyWith(color: colors.labelSecondary),
                ),
                const SizedBox(height: AppSpacing.md),
                for (final (i, m) in c.board.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: Text('${i + 1}', style: styles.callout),
                        ),
                        Avatar(name: m.name, size: 28),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.userId == me ? '${m.name} (you)' : m.name,
                                style: styles.callout,
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: (m.progress / c.targetPercent).clamp(
                                    0,
                                    1,
                                  ),
                                  minHeight: 6,
                                  color: m.progress >= c.targetPercent
                                      ? colors.income
                                      : colors.accent,
                                  backgroundColor: colors.separator,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          '${m.progress.toStringAsFixed(0)}%',
                          style: styles.callout.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        AppButton(
          label: 'Start a savings challenge',
          icon: AppIcons.savings,
          variant: AppButtonVariant.tonal,
          expanded: true,
          onPressed: () => startChallenge(context),
        ),
      ],
    );
  }
}

class _SignedOut extends StatelessWidget {
  const _SignedOut({required this.invited});

  /// They opened a friend's invite link: say so.
  final bool invited;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    return _friendsScaffold(
      bottom: AppButton(
        label: 'Sign in or create an account',
        expanded: true,
        onPressed: () => showSignInSheet(context),
      ),
      children: [
        const SizedBox(height: AppSpacing.xl),
        const Center(child: Avatar(name: 'Tilly Friends', size: 72)),
        const SizedBox(height: AppSpacing.xl),
        Text(
          invited ? 'A friend invited you' : 'Split bills with friends',
          textAlign: TextAlign.center,
          style: styles.title2,
        ),
        if (invited) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Create an account and choose your name: you will be friends '
            'straight away.',
            textAlign: TextAlign.center,
            style: styles.callout,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Text(
          'Share a bill equally, or spin the wheel to see who treats '
          'everyone. Save together with a monthly challenge. Friends only '
          'see the bills you share and challenge percentages, never your '
          'own money.',
          textAlign: TextAlign.center,
          style: styles.subheadline,
        ),
      ],
    );
  }
}

class _ChooseName extends StatefulWidget {
  const _ChooseName();

  @override
  State<_ChooseName> createState() => _ChooseNameState();
}

class _ChooseNameState extends State<_ChooseName> {
  String _name = '';
  Uint8List? _photo;
  bool _saving = false;

  Future<void> _pick() async {
    final jpeg = await pickAvatar(context);
    if (jpeg != null && mounted) setState(() => _photo = jpeg);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final cubit = context.read<SocialCubit>();
    if (await cubit.setName(_name) && _photo != null) {
      await cubit.setAvatar(_photo!);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final valid = _name.trim().length >= 2 && _name.trim().length <= 40;
    final colors = context.colors;
    return _friendsScaffold(
      bottom: AppButton(
        label: 'Continue',
        expanded: true,
        loading: _saving,
        onPressed: valid ? () => unawaited(_save()) : null,
      ),
      children: [
        Text('Set up your profile', style: context.textStyles.title2),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Friends see your name on shared bills and challenges. Your '
          'picture and last online follow your privacy setting.',
          style: context.textStyles.subheadline,
        ),
        const SizedBox(height: AppSpacing.xl),
        Center(
          child: PressableScale(
            onPressed: () => unawaited(_pick()),
            semanticLabel: 'Add a profile picture',
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.accent.withValues(alpha: 0.12),
                image: _photo == null
                    ? null
                    : DecorationImage(
                        image: MemoryImage(_photo!),
                        fit: BoxFit.cover,
                      ),
              ),
              child: _photo == null
                  ? Icon(AppIcons.camera, color: colors.accent, size: 32)
                  : null,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Center(
          child: Text(
            _photo == null ? 'Add a picture (optional)' : 'Tap to change',
            style: context.textStyles.footnote,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        AppTextField(
          hint: 'Full name, e.g. Danyal Yameen',
          textCapitalization: TextCapitalization.words,
          maxLength: 40,
          onChanged: (v) => setState(() => _name = v),
        ),
      ],
    );
  }
}

/// Picks a photo and makes it a small square JPEG; null if cancelled.
Future<Uint8List?> pickAvatar(BuildContext context) async {
  final source = await showGlassSheet<ImageSource>(
    context,
    title: 'Profile picture',
    builder: (sheetContext) => GroupedSection(
      children: [
        GroupedRow(
          icon: AppIcons.camera,
          title: 'Take a photo',
          onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
        ),
        GroupedRow(
          icon: AppIcons.gallery2,
          title: 'Choose from photos',
          onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
        ),
      ],
    ),
  );
  if (source == null) return null;
  try {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1024,
      preferredCameraDevice: CameraDevice.front,
      requestFullMetadata: false,
    );
    if (picked == null) return null;
    return await compute(avatarJpeg, await picked.readAsBytes());
  } on Object {
    return null;
  }
}

/// Change or remove your picture from the Friends screen.
Future<void> changePicture(BuildContext context) async {
  final cubit = context.read<SocialCubit>();
  final has = cubit.state.me?.hasAvatar ?? false;
  if (has) {
    final remove = await showGlassSheet<bool>(
      context,
      title: 'Profile picture',
      builder: (sheetContext) => GroupedSection(
        children: [
          GroupedRow(
            icon: AppIcons.camera,
            title: 'Change picture',
            onTap: () => Navigator.of(sheetContext).pop(false),
          ),
          GroupedRow(
            icon: AppIcons.delete,
            title: 'Remove picture',
            onTap: () => Navigator.of(sheetContext).pop(true),
          ),
        ],
      ),
    );
    if (remove == null || !context.mounted) return;
    if (remove) {
      await cubit.removeAvatar();
      return;
    }
  }
  final jpeg = await pickAvatar(context);
  if (jpeg != null) await cubit.setAvatar(jpeg);
}

/// Everyone / selected friends / nobody, for last online and picture.
Future<void> editPrivacy(BuildContext context) async {
  final cubit = context.read<SocialCubit>();
  var mode = cubit.state.privacy.visibility;
  final chosen = {...cubit.state.privacy.viewers};
  final friends = cubit.state.accepted;
  final ok = await showGlassSheet<bool>(
    context,
    title: 'Last online and picture',
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) {
        final styles = sheetContext.textStyles;
        GroupedRow option(ShareWith m, String title, String subtitle) =>
            GroupedRow(
              title: title,
              subtitle: subtitle,
              trailing: mode == m
                  ? Icon(AppIcons.check, color: sheetContext.colors.accent)
                  : null,
              onTap: () => setSheet(() => mode = m),
            );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GroupedSection(
              children: [
                option(
                  ShareWith.everyone,
                  'All friends',
                  'Every friend sees them',
                ),
                option(
                  ShareWith.selected,
                  'Selected friends',
                  'Only the friends you choose',
                ),
                option(ShareWith.nobody, 'Nobody', 'No one sees them'),
              ],
            ),
            if (mode == ShareWith.selected) ...[
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final f in friends)
                    FilterChip(
                      avatar: Avatar(name: f.profile.name, size: 22),
                      label: Text(f.profile.name),
                      selected: chosen.contains(f.profile.id),
                      onSelected: (on) => setSheet(
                        () => on
                            ? chosen.add(f.profile.id)
                            : chosen.remove(f.profile.id),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text(
              'It works both ways: you see a friend’s last online and '
              'picture only if you would show them yours.',
              textAlign: TextAlign.center,
              style: styles.footnote,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: 'Save',
              expanded: true,
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
          ],
        );
      },
    ),
  );
  if (ok != true) return;
  await cubit.setPrivacy(
    PrivacySettings(
      visibility: mode,
      viewers: mode == ShareWith.selected ? chosen : const {},
    ),
  );
}

Widget _friendsScaffold({required List<Widget> children, Widget? bottom}) =>
    PageScaffold(
      title: 'Friends',
      children: [
        ...children,
        if (bottom != null) ...[const SizedBox(height: AppSpacing.xxl), bottom],
      ],
    );

/// Split a bill, spin the wheel, start a challenge: always one tap away.
/// With no friends yet, each one starts by adding a friend.
class _Actions extends StatelessWidget {
  const _Actions({required this.hasFriends, required this.onAddFriend});

  final bool hasFriends;
  final VoidCallback onAddFriend;

  @override
  Widget build(BuildContext context) {
    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: PressableScale(
        onPressed: hasFriends ? onTap : onAddFriend,
        semanticLabel: label,
        child: GlassSurface(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.md,
            horizontal: AppSpacing.xs,
          ),
          child: Column(
            children: [
              Icon(icon, color: context.colors.accent),
              const SizedBox(height: AppSpacing.xs),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: context.textStyles.footnote.copyWith(
                  fontWeight: FontWeight.w600,
                  color: context.colors.label,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        action(
          AppIcons.transactions,
          'Split a bill',
          () => showNewBillSheet(context),
        ),
        const SizedBox(width: AppSpacing.sm),
        action(
          AppIcons.sync,
          'Spin the wheel',
          () => showNewBillSheet(context, mode: SplitMode.wheel),
        ),
        const SizedBox(width: AppSpacing.sm),
        action(AppIcons.savings, 'Challenge', () => startChallenge(context)),
      ],
    );
  }
}
