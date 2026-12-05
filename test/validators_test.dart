import 'package:flutter_test/flutter_test.dart';
import 'package:bloodbank/utils/validators.dart';

void main() {
  group('password', () {
    test('accepts a policy-compliant password', () {
      expect(Validators.validatePassword('Str0ng!Pass'), isNull);
      expect(Validators.isStrongPassword('Aa1!aaaaaa'), isTrue);
    });

    test('rejects short, or missing a character class', () {
      expect(Validators.validatePassword(''), isNotNull);
      expect(Validators.validatePassword('Aa1!aaaaa'), isNotNull); // 9 chars
      expect(Validators.validatePassword('aa1!aaaaaa'), isNotNull); // no upper
      expect(Validators.validatePassword('AA1!AAAAAA'), isNotNull); // no lower
      expect(Validators.validatePassword('Aaa!aaaaaa'), isNotNull); // no digit
      expect(Validators.validatePassword('Aa1aaaaaaa'), isNotNull); // no symbol
      expect(Validators.validatePassword('123456'), isNotNull);
    });

    test('checklist reports each rule', () {
      final rules = Validators.passwordRules('abc');
      expect(rules.length, 5);
      expect(rules.where((r) => r.satisfied).length, 1); // lowercase only
    });

    test('confirm password must match', () {
      expect(Validators.validateConfirmPassword('a', 'b'), isNotNull);
      expect(
        Validators.validateConfirmPassword('Aa1!aaaaaa', 'Aa1!aaaaaa'),
        isNull,
      );
    });
  });

  group('phone', () {
    test('accepts local and international formats', () {
      expect(Validators.validatePhone('03001234567'), isNull);
      expect(Validators.validatePhone('+923001234567'), isNull);
      expect(Validators.validatePhone('0300-1234567'), isNull);
    });

    test('rejects invalid numbers', () {
      expect(Validators.validatePhone(''), isNotNull);
      expect(Validators.validatePhone('0300123456'), isNotNull); // 10 digits
      expect(Validators.validatePhone('04001234567'), isNotNull);
      expect(Validators.validatePhone('+924001234567'), isNotNull);
      expect(Validators.validatePhone('923001234567'), isNotNull);
      expect(Validators.validatePhone('0300123456a'), isNotNull);
    });

    test('normalizes to +923XXXXXXXXX', () {
      expect(Validators.normalizePhone('03001234567'), '+923001234567');
      expect(Validators.normalizePhone(' +923001234567 '), '+923001234567');
      expect(Validators.normalizePhone('0300 123 4567'), '+923001234567');
      expect(Validators.normalizePhone('12345'), isNull);
    });
  });

  group('cnic', () {
    test('optional by default', () {
      expect(Validators.validateCnic(''), isNull);
      expect(Validators.validateCnic(null), isNull);
      expect(Validators.validateCnic('', required: true), isNotNull);
    });

    test('accepts 13 digits with or without dashes', () {
      expect(Validators.validateCnic('3520212345671'), isNull);
      expect(Validators.validateCnic('35202-1234567-1'), isNull);
    });

    test('rejects wrong length or letters', () {
      expect(Validators.validateCnic('352021234567'), isNotNull);
      expect(Validators.validateCnic('35202-1234567-12'), isNotNull);
      expect(Validators.validateCnic('35202-ABCDEFG-1'), isNotNull);
    });

    test('normalizes to digits only', () {
      expect(Validators.normalizeCnic('35202-1234567-1'), '3520212345671');
      expect(Validators.normalizeCnic('bad'), isNull);
    });
  });

  group('email', () {
    test('valid', () {
      expect(Validators.validateEmail('a.b@example.com'), isNull);
      expect(Validators.validateEmail(' user@mail.pk '), isNull);
    });
    test('invalid', () {
      expect(Validators.validateEmail(''), isNotNull);
      expect(Validators.validateEmail('user@'), isNotNull);
      expect(Validators.validateEmail('user@host'), isNotNull);
      expect(Validators.validateEmail('@host.com'), isNotNull);
      expect(Validators.validateEmail('a b@host.com'), isNotNull);
    });
    test('normalize lowercases and trims', () {
      expect(Validators.normalizeEmail('  A@B.COM '), 'a@b.com');
    });
  });

  group('name', () {
    test('valid', () {
      expect(Validators.validateName('Muhammad Ali'), isNull);
      expect(Validators.validateName("O'Neil Jr."), isNull);
    });
    test('invalid', () {
      expect(Validators.validateName(''), isNotNull);
      expect(Validators.validateName('Al'), isNotNull);
      expect(Validators.validateName('User123'), isNotNull);
      expect(Validators.validateName('x' * 61), isNotNull);
    });
  });

  group('otp', () {
    test('six digits only', () {
      expect(Validators.validateOtp('123456'), isNull);
      expect(Validators.validateOtp('12345'), isNotNull);
      expect(Validators.validateOtp('12a456'), isNotNull);
    });
  });
}
