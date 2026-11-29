/// Input rules for backups, shared by the UI and the backup service.
abstract final class BackupRules {
  /// Minimum length of a backup passphrase.
  static const int minPassphraseLength = 10;

  /// File extension of backups, without the dot.
  static const String fileExtension = 'etbak';

  /// Error text for a backup [passphrase], or `null` when acceptable.
  static String? validatePassphrase(String? passphrase) {
    if ((passphrase ?? '').length < minPassphraseLength) {
      return 'Use at least $minPassphraseLength characters';
    }
    return null;
  }
}
