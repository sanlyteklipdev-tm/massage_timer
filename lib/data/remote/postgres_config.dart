/// PostgreSQL birikme sazlamalary.
///
/// Baza her salonyň öz kompýuterinde durýar we diňe 127.0.0.1-i diňleýär,
/// şonuň üçin daşyndan elýeterli däl.
class PostgresConfig {
  PostgresConfig._();

  static const String host = '127.0.0.1';
  static const int port = 5432;
  static const String database = 'massage';
  static const String username = 'massage_app';

  /// Parol koda ýazylmaýar — repozitoriý açyk, git taryhy hemişelik galýar.
  /// Her salon üçin ýygnananda berilýär:
  ///
  ///   flutter run   -d windows --release --dart-define=PG_PASSWORD=...
  ///   flutter build windows    --release --dart-define=PG_PASSWORD=...
  static const String password = String.fromEnvironment(
    'PG_PASSWORD',
    defaultValue: 'change_me',
  );

  /// Telefondan birikmek üçin kompýuteriň ýerli tor salgysy gerek
  /// (127.0.0.1 telefonda öz özüne salgylanýar).
  /// Meselem: '192.168.1.50'
  static const String? lanHost = null;

  /// Hakyky ulanylýan host
  static String get effectiveHost => lanHost ?? host;
}
