import 'dart:async';

import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/push/domain/push_service.dart';
import 'package:expense_tracker/features/reminders/data/reminder_scheduler.dart';
import 'package:expense_tracker/features/social/presentation/social_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Friends' push notifications in the app: a tapped notification opens its
/// bill or Friends, one that arrives while the app is open shows briefly,
/// and permission is asked once, when the user joins Friends (not before
/// they know what it is for).
class PushRunner extends StatefulWidget {
  const PushRunner({
    required this.push,
    required this.permission,
    required this.settings,
    required this.onOpen,
    required this.onMessage,
    required this.child,
    super.key,
  });

  final PushService push;
  final ReminderScheduler permission;
  final SettingsStore settings;

  /// Opens a route from a notification (always a Friends screen).
  final ValueChanged<String> onOpen;

  /// Shows a message that arrived while the app was open.
  final ValueChanged<PushMessage> onMessage;
  final Widget child;

  static const String askedKey = 'push_permission_asked';

  @override
  State<PushRunner> createState() => _PushRunnerState();
}

class _PushRunnerState extends State<PushRunner> {
  final List<StreamSubscription<Object?>> _subs = [];

  @override
  void initState() {
    super.initState();
    if (!widget.push.available) return;
    _subs
      ..add(widget.push.taps.listen(widget.onOpen))
      ..add(widget.push.messages.listen(widget.onMessage));
    unawaited(_openLaunch());
  }

  Future<void> _openLaunch() async {
    final route = await widget.push.launchRoute();
    if (route != null && mounted) widget.onOpen(route);
  }

  Future<void> _askOnce() async {
    if (widget.settings.read(PushRunner.askedKey) != null) return;
    await widget.settings.write(PushRunner.askedKey, 'true');
    try {
      await widget.permission.requestPermission();
    } on Object {
      // The system said no or cannot ask; Friends still works in the app.
    }
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.push.available) return widget.child;
    return BlocListener<SocialCubit, SocialState>(
      listenWhen: (a, b) => a.me == null && b.me != null,
      listener: (_, _) => unawaited(_askOnce()),
      child: widget.child,
    );
  }
}
