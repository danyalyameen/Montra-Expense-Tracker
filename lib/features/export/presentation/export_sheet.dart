import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/core/sharing/file_sharer.dart';
import 'package:expense_tracker/features/export/domain/csv_export.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// "Export data" from the original app's Profile: pick a period, get a CSV
/// spreadsheet through the share sheet.
Future<void> showExportSheet(BuildContext context, {DateTime? now}) =>
    showGlassSheet<void>(
      context,
      title: 'Export data',
      builder: (_) => _ExportSheet(now: now ?? DateTime.now()),
    );

class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.now});

  final DateTime now;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  ExportRange _range = ExportRange.thisMonth;
  bool _exporting = false;
  String? _error;

  Future<void> _export(LedgerState ledger) async {
    if (_exporting) return; // a second tap shares nothing twice
    setState(() {
      _exporting = true;
      _error = null;
    });
    final sharer = context.read<FileSharer>();
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    try {
      await sharer.shareText(
        fileName: exportFileName(widget.now),
        content: transactionsCsv(
          ledger,
          transactionsIn(ledger, _range, widget.now),
        ),
        mimeType: 'text/csv',
        origin: origin,
      );
      if (mounted) {
        context.track(AnalyticsEvent.csvExported, {'range': _range.name});
      }
      if (mounted) {
        AppToast.show(context, 'Spreadsheet exported');
        Navigator.of(context).pop();
      }
    } on Object {
      if (!mounted) return;
      unawaited(AppHaptics.error());
      setState(() {
        _exporting = false;
        _error = 'Could not export. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final colors = context.colors;
    final styles = context.textStyles;
    final count = transactionsIn(ledger, _range, widget.now).length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'A CSV spreadsheet of your transactions, for Excel, Google '
          'Sheets or Numbers.',
          textAlign: TextAlign.center,
          style: styles.subheadline,
        ),
        const SizedBox(height: AppSpacing.lg),
        GroupedSection(
          header: 'Period',
          children: [
            for (final range in ExportRange.values)
              Semantics(
                selected: range == _range,
                child: GroupedRow(
                  title: range.label,
                  subtitle: _countLabel(
                    transactionsIn(ledger, range, widget.now).length,
                  ),
                  trailing: range == _range
                      ? Icon(AppIcons.check, color: colors.accent)
                      : null,
                  onTap: () => setState(() => _range = range),
                ),
              ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.md),
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: styles.footnote.copyWith(color: colors.expense),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: count == 0
              ? 'Nothing to export'
              : 'Export ${_countLabel(count)}',
          icon: AppIcons.export,
          expanded: true,
          loading: _exporting,
          onPressed: count == 0 ? null : () => _export(ledger),
        ),
      ],
    );
  }

  static String _countLabel(int count) =>
      count == 1 ? '1 transaction' : '$count transactions';
}
