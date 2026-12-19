// Registration / settings validation rules (R-AUTH-2, R-AUTH-3, R-AUTH-4).
//
// Validators return a ValidationError (or null when the value is valid),
// never a ready-made string: the UI decides how to phrase the message
// (and in which language). This keeps the rules testable without Flutter.
//
// These checks are for user experience. The backend re-checks the same rules
// (CHECK constraints, unique index), because a client can always be bypassed.

enum ValidationError {
  empty,
  emailInvalid,
  usernameLength,
  usernameCharacters,
  passwordTooShort,
  passwordNoUppercase,
  passwordNoLowercase,
  passwordNoDigit,
  passwordNoSpecial,
  passwordHasSpaces,
  passwordsDoNotMatch,
}

abstract final class Validators {
  static const int usernameMin = 3;
  static const int usernameMax = 10;
  static const int passwordMin = 8;

  // Pragmatic e-mail check: something@something.tld, no spaces.
  // A fully RFC 5322-compliant regex is enormous and still can't prove the
  // address exists; Supabase Auth validates again on sign-up.
  static final RegExp _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static final RegExp _usernameChars = RegExp(r'^[A-Za-z0-9]+$');
  static final RegExp _upper = RegExp(r'[A-Z]');
  static final RegExp _lower = RegExp(r'[a-z]');
  static final RegExp _digit = RegExp(r'[0-9]');
  // "Special" = anything that is not a letter, digit or whitespace.
  static final RegExp _special = RegExp(r'[^A-Za-z0-9\s]');
  static final RegExp _space = RegExp(r'\s');

  static ValidationError? email(String value) {
    final v = value.trim();
    if (v.isEmpty) return ValidationError.empty;
    if (!_email.hasMatch(v)) return ValidationError.emailInvalid;
    return null;
  }

  /// R-AUTH-3: 3–10 characters, letters and digits only.
  /// Uniqueness is checked by the backend (case-insensitive, see docs/01 Q7).
  static ValidationError? username(String value) {
    final v = value.trim();
    if (v.isEmpty) return ValidationError.empty;
    if (v.length < usernameMin || v.length > usernameMax) {
      return ValidationError.usernameLength;
    }
    if (!_usernameChars.hasMatch(v)) return ValidationError.usernameCharacters;
    return null;
  }

  /// R-AUTH-4: >= 8 chars, upper, lower, digit, special. No whitespace
  /// (our own rule: trailing spaces from autocomplete cause "wrong password"
  /// mysteries that are very hard to debug).
  ///
  /// Returns only the *first* problem. Use [passwordProblems] to show a
  /// live checklist under the field.
  static ValidationError? password(String value) {
    final problems = passwordProblems(value);
    return problems.isEmpty ? null : problems.first;
  }

  static List<ValidationError> passwordProblems(String value) {
    if (value.isEmpty) return const [ValidationError.empty];
    return [
      if (value.length < passwordMin) ValidationError.passwordTooShort,
      if (!_upper.hasMatch(value)) ValidationError.passwordNoUppercase,
      if (!_lower.hasMatch(value)) ValidationError.passwordNoLowercase,
      if (!_digit.hasMatch(value)) ValidationError.passwordNoDigit,
      if (!_special.hasMatch(value)) ValidationError.passwordNoSpecial,
      if (_space.hasMatch(value)) ValidationError.passwordHasSpaces,
    ];
  }

  static ValidationError? confirmPassword(String password, String confirm) {
    if (confirm.isEmpty) return ValidationError.empty;
    if (password != confirm) return ValidationError.passwordsDoNotMatch;
    return null;
  }

  /// Login field accepts a username OR an e-mail (R-AUTH-8).
  static bool looksLikeEmail(String identifier) => identifier.contains('@');

  /// Canonical form used for uniqueness comparisons (docs/01 Q7).
  static String normalizeUsername(String value) => value.trim().toLowerCase();
}
