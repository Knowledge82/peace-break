import 'package:flutter_test/flutter_test.dart';
import 'package:peace_break/domain/validators.dart';

void main() {
  group('username (R-AUTH-3)', () {
    test('accepts 3..10 letters and digits', () {
      expect(Validators.username('abc'), isNull);
      expect(Validators.username('Valera1982'), isNull); // exactly 10
    });

    test('rejects wrong length', () {
      expect(Validators.username('ab'), ValidationError.usernameLength);
      expect(Validators.username('abcdefghijk'), ValidationError.usernameLength);
    });

    test('rejects non-alphanumeric characters', () {
      expect(Validators.username('val_era'), ValidationError.usernameCharacters);
      expect(Validators.username('valéra'), ValidationError.usernameCharacters);
      expect(Validators.username('va lera'), ValidationError.usernameCharacters);
    });

    test('empty', () {
      expect(Validators.username('   '), ValidationError.empty);
    });

    test('normalization is case-insensitive (docs/01 Q7)', () {
      expect(Validators.normalizeUsername(' Valera '),
          Validators.normalizeUsername('valera'));
    });
  });

  group('email (R-AUTH-2)', () {
    test('accepts usual addresses', () {
      expect(Validators.email('v@x.com'), isNull);
      expect(Validators.email('first.last+tag@campus.42barcelona.com'), isNull);
    });

    test('rejects broken addresses', () {
      expect(Validators.email('nope'), ValidationError.emailInvalid);
      expect(Validators.email('a@b'), ValidationError.emailInvalid);
      expect(Validators.email('a b@c.com'), ValidationError.emailInvalid);
      expect(Validators.email(''), ValidationError.empty);
    });
  });

  group('password (R-AUTH-4)', () {
    test('accepts a strong password', () {
      expect(Validators.password('Abcdef1!'), isNull);
    });

    test('reports each missing class', () {
      expect(Validators.password('Ab1!'), ValidationError.passwordTooShort);
      expect(Validators.passwordProblems('abcdefg1!'),
          [ValidationError.passwordNoUppercase]);
      expect(Validators.passwordProblems('ABCDEFG1!'),
          [ValidationError.passwordNoLowercase]);
      expect(Validators.passwordProblems('Abcdefgh!'),
          [ValidationError.passwordNoDigit]);
      expect(Validators.passwordProblems('Abcdefg12'),
          [ValidationError.passwordNoSpecial]);
    });

    test('a space is not a special character and is rejected', () {
      expect(Validators.passwordProblems('Abcdef1 x'), [
        ValidationError.passwordNoSpecial,
        ValidationError.passwordHasSpaces,
      ]);
    });

    test('lists all problems at once for a live checklist', () {
      expect(Validators.passwordProblems('abc').length, 4);
    });

    test('confirmation', () {
      expect(Validators.confirmPassword('Abcdef1!', 'Abcdef1!'), isNull);
      expect(Validators.confirmPassword('Abcdef1!', 'Abcdef1?'),
          ValidationError.passwordsDoNotMatch);
    });
  });

  test('login identifier: username or email (R-AUTH-8)', () {
    expect(Validators.looksLikeEmail('valera'), isFalse);
    expect(Validators.looksLikeEmail('v@x.com'), isTrue);
  });
}
