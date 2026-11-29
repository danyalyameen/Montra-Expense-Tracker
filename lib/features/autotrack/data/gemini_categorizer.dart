import 'package:expense_tracker/features/autotrack/domain/ai_categorizer.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Calls the `categorize` Edge Function, which holds the Gemini key.
final class GeminiCategorizer implements AiCategorizer {
  GeminiCategorizer(this._client);

  final SupabaseClient _client;

  static const int batch = 50;

  @override
  bool get available => true;

  @override
  Future<Map<String, String>> categorize(
    List<AiItem> items,
    List<Category> categories,
  ) async {
    final cats = [
      for (final c in categories)
        if (c.type != TransactionType.transfer)
          {'id': c.id, 'name': c.name, 'type': c.type.name},
    ].take(80).toList();
    final out = <String, String>{};
    for (var i = 0; i < items.length; i += batch) {
      final chunk = items.skip(i).take(batch);
      final res = await _client.functions.invoke(
        'categorize',
        body: {
          'items': [
            for (final it in chunk)
              {
                'id': it.id,
                'text': it.text.length > 120
                    ? it.text.substring(0, 120)
                    : it.text,
                'type': it.type.name,
                if (it.hint != null && it.hint!.isNotEmpty)
                  'hint': it.hint!.length > 60
                      ? it.hint!.substring(0, 60)
                      : it.hint,
              },
          ],
          'categories': cats,
        },
      );
      final data = res.data;
      if (data is Map && data['categories'] is Map) {
        (data['categories'] as Map).forEach((k, v) {
          if (k is String && v is String) out[k] = v;
        });
      }
    }
    return out;
  }
}
