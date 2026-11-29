import 'dart:async';

import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Records captured bank payments at launch and whenever the app comes
/// back, and opens the review list when Tilly's own "payment spotted"
/// notification is tapped.
class AutoTrackRunner extends StatefulWidget {
  const AutoTrackRunner({
    required this.child,
    required this.onOpenReview,
    super.key,
  });

  final Widget child;
  final VoidCallback onOpenReview;

  @override
  State<AutoTrackRunner> createState() => _AutoTrackRunnerState();
}

class _AutoTrackRunnerState extends State<AutoTrackRunner>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _routes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final cubit = context.read<AutoTrackCubit>();
    _routes = cubit.platform.openRoute.listen((_) => widget.onOpenReview());
    unawaited(_start(cubit));
  }

  Future<void> _start(AutoTrackCubit cubit) async {
    await cubit.refresh();
    final route = await cubit.platform.takeLaunchRoute();
    if (route != null && mounted) widget.onOpenReview();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(context.read<AutoTrackCubit>().refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_routes?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
