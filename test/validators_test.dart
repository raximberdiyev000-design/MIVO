import 'package:flutter_test/flutter_test.dart';
import 'package:mivo_messenger/core/utils/validators.dart';

void main() {
  group('Validators.phone', () {
    test('normalizes formatted numbers to E.164', () {
      expect(Validators.normalizePhone('+998 90 123-45-67'), '+998901234567');
      expect(Validators.normalizePhone('(1) 555 010 9999'), '+15550109999');
    });

    test('accepts valid numbers', () {
      expect(Validators.phone('+998 90 123 45 67'), isNull);
      expect(Validators.phone('+14155552671'), isNull);
    });

    test('rejects empty, short and too long numbers', () {
      expect(Validators.phone(''), isNotNull);
      expect(Validators.phone(null), isNotNull);
      expect(Validators.phone('12345'), isNotNull);
      expect(Validators.phone('+1234567890123456'), isNotNull);
    });
  });

  group('Validators.username', () {
    test('accepts lowercase letters, digits and underscores', () {
      expect(Validators.username('mivo_user1'), isNull);
      expect(Validators.username('ABC'), isNull); // lowercased before checking
    });

    test('rejects invalid values', () {
      expect(Validators.username(''), isNotNull);
      expect(Validators.username('ab'), isNotNull);
      expect(Validators.username('has space'), isNotNull);
      expect(Validators.username('bad-name'), isNotNull);
      expect(Validators.username('a' * 33), isNotNull);
    });
  });

  group('Validators.displayName / bio', () {
    test('name required and limited', () {
      expect(Validators.displayName('  '), isNotNull);
      expect(Validators.displayName('Ali'), isNull);
      expect(Validators.displayName('a' * 65), isNotNull);
    });

    test('bio limited to 300', () {
      expect(Validators.bio('a' * 300), isNull);
      expect(Validators.bio('a' * 301), isNotNull);
    });
  });
}
