import 'package:equatable/equatable.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';

/// A merchant to categorize. Only its name (and the bank's own category,
/// when known) leaves the phone: never amounts, dates or accounts.
final class AiItem extends Equatable {
  const AiItem({
    required this.id,
    required this.text,
    required this.type,
    this.hint,
  });

  final String id;
  final String text;
  final TransactionType type;
  final String? hint;

  @override
  List<Object?> get props => [id, text, type, hint];
}

/// Chooses categories with an AI model (Gemini, through Tilly's server).
abstract interface class AiCategorizer {
  bool get available;

  /// Item id → category id, for those it could place. Throws on failure.
  Future<Map<String, String>> categorize(
    List<AiItem> items,
    List<Category> categories,
  );
}

final class NoAiCategorizer implements AiCategorizer {
  const NoAiCategorizer();
  @override
  bool get available => false;
  @override
  Future<Map<String, String>> categorize(
    List<AiItem> items,
    List<Category> categories,
  ) async => const {};
}
