// The ONLY place that turns error codes into words for the player.
// Codes come from the domain (ValidationError) and the data layer
// (AppFailure); screens just call these functions.

import '../data/repositories.dart';
import '../domain/validators.dart';

String validationMessage(ValidationError e) => switch (e) {
      ValidationError.empty => 'Required',
      ValidationError.emailInvalid => 'Not a valid e-mail',
      ValidationError.usernameLength =>
        '${Validators.usernameMin}–${Validators.usernameMax} characters',
      ValidationError.usernameCharacters => 'Only letters and digits',
      ValidationError.passwordTooShort =>
        'At least ${Validators.passwordMin} characters',
      ValidationError.passwordNoUppercase => 'An uppercase letter',
      ValidationError.passwordNoLowercase => 'A lowercase letter',
      ValidationError.passwordNoDigit => 'A digit',
      ValidationError.passwordNoSpecial => 'A special character (!@#…)',
      ValidationError.passwordHasSpaces => 'No spaces',
      ValidationError.passwordsDoNotMatch => 'Passwords do not match',
    };

/// Form-field validator adapter: null = valid.
String? Function(String?) validatorOf(ValidationError? Function(String) rule) =>
    (value) {
      final error = rule(value ?? '');
      return error == null ? null : validationMessage(error);
    };

String failureMessage(Object error) {
  if (error is! AppFailure) return 'Something went wrong. Please try again.';
  return switch (error.code) {
    FailureCode.network => 'No connection. Check your internet and retry.',
    FailureCode.invalidCredentials => 'Wrong username/e-mail or password.',
    FailureCode.emailTaken => 'This e-mail is already registered.',
    FailureCode.usernameTaken => 'This username is already taken.',
    FailureCode.invalidInput => 'Some data is not valid.',
    FailureCode.notEnoughCoins => 'Not enough coins.',
    FailureCode.alreadyOwned => 'You already own this item.',
    FailureCode.notOwned => 'You do not own this item.',
    FailureCode.itemNotFound => 'This item does not exist anymore.',
    FailureCode.maxLivesReached => 'You already have the maximum lives.',
    FailureCode.stageLocked => 'This stage is still locked.',
    FailureCode.sessionExpired => 'Your session expired. Please log in again.',
    FailureCode.unknown => 'Something went wrong. Please try again.',
  };
}
