import 'dart:async';

import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Records auto-recorded subscriptions and bills on the day they renew:
/// when the app opens, whenever it comes back to the foreground, and at
/// midnight while it stays open. Each is dated on its due date, so even a
/// renewal that happened while the app was closed lands on the right day.
class RecurringAutoPost extends StatefulWidget {
  const RecurringAutoPost({required this.child, this.clock, super.key});

  final Widget child;
  final DateTime Function()? clock;

  @override
  State<RecurringAutoPost> createState() => _RecurringAutoPostState();
}

class _RecurringAutoPostState extends State<RecurringAutoPost>
    with WidgetsBindingObserver {
  Timer? _midnight;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _post();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _post();
    } else if (state == AppLifecycleState.paused) {
      _midnight?.cancel();
    }
  }

  void _post() {
    unawaited(context.read<LedgerCubit>().postDueRecurring(_now()));
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = _now();
    final nextDay = DateTime(now.year, now.month, now.day + 1, 0, 0, 1);
    _midnight = Timer(nextDay.difference(now), _post);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
