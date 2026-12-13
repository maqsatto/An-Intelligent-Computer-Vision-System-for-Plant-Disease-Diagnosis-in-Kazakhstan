/// Build-time configuration; no secrets, no file IO.
class AppConfig {
  const AppConfig({required this.apiOrigin, required this.approximateLocation});

  factory AppConfig.fromEnvironment() => const AppConfig(
        apiOrigin: String.fromEnvironment('AGRO_API_URL', defaultValue: 'http://10.0.2.2:8000'),
        approximateLocation: true,
      );

  final String apiOrigin;
  final bool approximateLocation;
}
