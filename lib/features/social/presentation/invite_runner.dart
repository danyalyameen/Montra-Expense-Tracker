import 'dart:async';

import 'package:expense_tracker/features/social/data/invite_links.dart';
import 'package:expense_tracker/features/social/presentation/social_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Picks up friend invites (an opened link, or a Play install from one),
/// keeps them until the user has an account, and opens Friends.
class InviteRunner extends StatefulWidget {
  const InviteRunner({
    required this.links,
    required this.onOpenFriends,
    required this.child,
    super.key,
  });

  final InviteLinks links;
  final VoidCallback onOpenFriends;
  final Widget child;

  @override
  State<InviteRunner> createState() => _InviteRunnerState();
}

class _InviteRunnerState extends State<InviteRunner> {
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
    _sub = widget.links.incoming.listen((_) => unawaited(_check()));
  }

  Future<void> _check() async {
    String? token;
    try {
      token = await widget.links.take();
    } on Object {
      token = null;
    }
    if (token == null || !mounted) return;
    await context.read<SocialCubit>().rememberInvite(token);
    if (mounted) widget.onOpenFriends();
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
