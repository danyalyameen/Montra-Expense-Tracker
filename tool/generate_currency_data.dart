// Generates lib/core/money/currency_data.dart from Unicode CLDR data.
//
// Download the two input files from https://github.com/unicode-org/cldr-json:
//   cldr-json/cldr-core/supplemental/currencyData.json
//   cldr-json/cldr-numbers-full/main/en/currencies.json
//
// Then run:
//   dart run tool/generate_currency_data.dart <currencyData.json> \
//     <currencies.json> <cldr-version>
//   dart format lib/core/money/currency_data.dart

import 'dart:convert';
import 'dart:io';

typedef Json = Map<String, Object?>;

Json _object(Object? value) => value! as Json;

/// A single-quoted Dart string literal for [value].
String _dartString(String value) {
  final escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$');
  return "'$escaped'";
}

void main(List<String> args) {
  if (args.length != 3) {
    stderr.writeln(
      'Usage: dart run tool/generate_currency_data.dart '
      '<currencyData.json> <currencies.json> <cldr-version>',
    );
    exit(64);
  }

  final currencyData = _object(
    _object(
      _object(jsonDecode(File(args[0]).readAsStringSync()))['supplemental'],
    )['currencyData'],
  );
  final names = _object(
    _object(
      _object(
        _object(
          _object(jsonDecode(File(args[1]).readAsStringSync()))['main'],
        )['en'],
      )['numbers'],
    )['currencies'],
  );
  final cldrVersion = args[2];

  final fractions = _object(currencyData['fractions']);
  final defaultDigits = int.parse(
    _object(fractions['DEFAULT'])['_digits']! as String,
  );
  final regions = _object(currencyData['region']);

  // Country -> its current legal-tender currency (CLDR lists newest first).
  final countryCurrency = <String, String>{};
  final usedCurrencies = <String>{};
  for (final MapEntry(key: region, value: history) in regions.entries) {
    // Keep real countries only: skip numeric UN M.49 areas, groupings such
    // as EU/UN, and private-use codes (X*, except XK for Kosovo).
    if (!RegExp(r'^[A-Z]{2}$').hasMatch(region)) continue;
    if (const {'EU', 'EZ', 'UN', 'QO', 'ZZ'}.contains(region)) continue;
    if (region.startsWith('X') && region != 'XK') continue;
    for (final entry in history! as List<Object?>) {
      final MapEntry(key: code, value: info) = _object(entry).entries.single;
      final details = _object(info);
      final isCurrent = !details.containsKey('_to');
      final isTender = details['_tender'] != 'false';
      if (isCurrent && isTender) {
        countryCurrency.putIfAbsent(region, () => code);
        usedCurrencies.add(code);
      }
    }
  }

  final codes = usedCurrencies.toList()..sort();
  final buffer = StringBuffer()
    ..writeln('// GENERATED FILE. DO NOT EDIT BY HAND.')
    ..writeln('// Source: Unicode CLDR $cldrVersion (unicode-org/cldr-json),')
    ..writeln('// via tool/generate_currency_data.dart.')
    ..writeln('// CLDR data is licensed under the Unicode License v3.')
    ..writeln()
    ..writeln('/// ISO 4217 code -> (English name, digits after the decimal).')
    ..writeln('const Map<String, (String, int)> currencyTable = {');
  for (final code in codes) {
    final digitsInfo = fractions[code] as Json?;
    final digits = digitsInfo == null
        ? defaultDigits
        : int.parse(digitsInfo['_digits']! as String);
    final name = (names[code] as Json?)?['displayName'] as String? ?? code;
    buffer.writeln("  '$code': (${_dartString(name)}, $digits),");
  }
  buffer
    ..writeln('};')
    ..writeln()
    ..writeln('/// ISO 3166 country code -> current ISO 4217 currency code.')
    ..writeln('const Map<String, String> countryCurrency = {');
  final countries = countryCurrency.keys.toList()..sort();
  for (final country in countries) {
    buffer.writeln("  '$country': '${countryCurrency[country]}',");
  }
  buffer.writeln('};');

  File('lib/core/money/currency_data.dart')
      .writeAsStringSync(buffer.toString());
  stdout.writeln(
    'Wrote ${codes.length} currencies and ${countries.length} countries.',
  );
}
