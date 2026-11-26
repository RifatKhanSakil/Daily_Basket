// PRD rule: phone numbers are digits only, at most 11 digits.

import 'package:daily_basket/common.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs [kPhoneFormatters] the way a text field does when [typed] is pasted
/// into an empty field.
String typePhone(String typed) {
  var value = TextEditingValue(
    text: typed,
    selection: TextSelection.collapsed(offset: typed.length),
  );
  for (final f in kPhoneFormatters) {
    value = f.formatEditUpdate(TextEditingValue.empty, value);
  }
  return value.text;
}

void main() {
  group('validatePhone', () {
    test('accepts 1 to 11 digits', () {
      expect(validatePhone('0'), isNull);
      expect(validatePhone('01712345678'), isNull);
      expect(validatePhone('  01712345678  '), isNull); // trimmed
    });
    test('rejects empty input', () {
      expect(validatePhone(''), 'Phone number is required');
      expect(validatePhone(null), 'Phone number is required');
      expect(validatePhone('   '), 'Phone number is required');
    });
    test('rejects more than 11 digits', () {
      expect(validatePhone('017123456789'), isNotNull);
    });
    test('rejects anything that is not a digit', () {
      expect(validatePhone('+8801712345'), isNotNull);
      expect(validatePhone('0171-234567'), isNotNull);
      expect(validatePhone('0171 234567'), isNotNull);
      expect(validatePhone('01a12345678'), isNotNull);
    });
  });

  test('kPhonePattern matches the database CHECK constraint', () {
    expect(kPhonePattern.pattern, r'^[0-9]{1,11}$');
  });

  group('phone input formatters', () {
    test('strip non-digits', () {
      expect(typePhone('017-1234 abc'), '0171234');
    });
    test('cap the length at 11 digits', () {
      expect(typePhone('0171234567899999'), '01712345678');
    });
  });
}
