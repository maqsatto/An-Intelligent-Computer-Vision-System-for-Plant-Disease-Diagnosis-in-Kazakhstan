import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards against the PowerShell/ANSI round-trip that once turned Russian copy into
/// "РЈС‡РµСЃС‚СЊ". The markers are UTF-8 bytes read as cp1251, which never occur in
/// genuine Russian text used here.
void main() {
  test('dart sources contain no double-encoded Cyrillic', () {
    const markers = [
      'РІ', 'Рµ', 'Рѕ', 'С‡', 'С‚', 'Сѓ', 'РЅ', 'СЃ', 'Рґ', 'Рє',
      'Рј', 'Р»', 'Р°', 'Р±', 'Р·', 'Р№', 'СЂ', 'СЊ', 'С‹', 'СЏ',
    ];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final text = file.readAsStringSync();
      for (final marker in markers) {
        expect(
          text.contains(marker),
          isFalse,
          reason: '${file.path} contains double-encoded text: $marker',
        );
      }
      for (var code = 0x80; code <= 0x9f; code++) {
        expect(
          text.contains(String.fromCharCode(code)),
          isFalse,
          reason: '${file.path} contains a stray C1 control character U+${code.toRadixString(16)}',
        );
      }
    }
  });
}
