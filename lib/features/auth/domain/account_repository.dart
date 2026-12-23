abstract interface class AccountRepository {
  /// Whether deletion must ask for the password; other accounts confirm with
  /// the provider they signed in with.
  bool get usesPassword;

  /// Confirms who is asking, then permanently erases the account and its data.
  Future<void> deleteAccount({String? password});
}
