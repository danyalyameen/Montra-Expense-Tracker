import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';

/// What a scanned QR code means to Tilly.
sealed class ScanResult extends Equatable {
  const ScanResult();
}

/// A payment request: an invoice or bill QR with the amount and payee.
final class ScannedPayment extends ScanResult {
  const ScannedPayment({this.amount, this.payee, this.reference});

  final Money? amount;
  final String? payee;
  final String? reference;

  @override
  List<Object?> get props => [amount, payee, reference];
}

/// A friend's Tilly invite (their QR code on the Friends screen).
final class ScannedInvite extends ScanResult {
  const ScannedInvite(this.token);
  final String token;
  @override
  List<Object?> get props => [token];
}

/// Something Tilly cannot use.
final class ScannedOther extends ScanResult {
  const ScannedOther();
  @override
  List<Object?> get props => [];
}

/// Reads the QR codes that carry a payment:
/// - EPC QR / GiroCode (SEPA invoices in Germany, Austria, the Netherlands,
///   Belgium, Finland…): "BCD" … amount like "EUR12.50" … payee name.
/// - Swiss QR-bill ("SPC"): amount and currency, creditor name.
/// - EMVCo merchant QR (shop counters in many countries): tag 54 amount,
///   53 currency, 59 merchant name.
/// and Tilly's own invite links.
abstract final class QrPayment {
  static final RegExp _invite = RegExp(
    r'devnestlab\.com/tilly/invite/([a-z0-9]{16})',
  );

  static ScanResult parse(String raw) {
    final text = raw.trim();
    final invite = _invite.firstMatch(text);
    if (invite != null) return ScannedInvite(invite.group(1)!);
    final lines = text.split(RegExp(r'\r\n|\n|\r'));
    if (lines.first.trim() == 'BCD') return _epc(lines);
    if (lines.first.trim() == 'SPC') return _swiss(lines);
    if (text.startsWith('000201')) return _emv(text);
    return const ScannedOther();
  }

  static String? _line(List<String> l, int i) {
    if (i >= l.length) return null;
    final v = l[i].trim();
    return v.isEmpty ? null : v;
  }

  // 0 BCD, 1 version, 2 charset, 3 SCT, 4 BIC, 5 name, 6 IBAN,
  // 7 amount (EUR12.50), 8 purpose, 9 reference, 10 text, 11 info
  static ScanResult _epc(List<String> l) {
    if (_line(l, 3) != 'SCT') return const ScannedOther();
    Money? amount;
    final a = _line(l, 7);
    final m = a == null
        ? null
        : RegExp(r'^([A-Z]{3})(\d+(?:\.\d{1,2})?)$').firstMatch(a);
    if (m != null) {
      final currency = Currency.tryParse(m.group(1)!);
      if (currency != null) amount = Money.tryParse(m.group(2)!, currency);
    }
    return ScannedPayment(
      amount: amount,
      payee: _line(l, 5),
      reference: _line(l, 10) ?? _line(l, 9),
    );
  }

  // Swiss QR-bill: 5 creditor name, 18 amount, 19 currency, 28 message.
  static ScanResult _swiss(List<String> l) {
    final currency = Currency.tryParse(_line(l, 19) ?? '');
    final a = _line(l, 18);
    return ScannedPayment(
      amount: currency == null || a == null
          ? null
          : Money.tryParse(a, currency),
      payee: _line(l, 5),
      reference: _line(l, 29),
    );
  }

  static const Map<String, String> _numericCurrencies = {
    '978': 'EUR', '826': 'GBP', '840': 'USD', '756': 'CHF', '985': 'PLN', //
    '752': 'SEK', '578': 'NOK', '208': 'DKK', '203': 'CZK', '946': 'RON',
    '348': 'HUF', '124': 'CAD', '036': 'AUD',
  };

  static ScanResult _emv(String s) {
    final tags = <String, String>{};
    var i = 0;
    while (i + 4 <= s.length) {
      final tag = s.substring(i, i + 2);
      final len = int.tryParse(s.substring(i + 2, i + 4));
      if (len == null || i + 4 + len > s.length) break;
      tags[tag] = s.substring(i + 4, i + 4 + len);
      i += 4 + len;
    }
    final currency = Currency.tryParse(_numericCurrencies[tags['53']] ?? '');
    final amount = tags['54'];
    return ScannedPayment(
      amount: currency == null || amount == null
          ? null
          : Money.tryParse(amount, currency),
      payee: tags['59'],
    );
  }
}
