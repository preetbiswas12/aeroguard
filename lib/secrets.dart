// AeroGuard Agent — API keys.
// All map/AQI/routing services (OpenStreetMap, Open-Meteo, OSRM, Nominatim)
// are free and need no keys. Only the AI agent needs a key.
//
// The OpenRouter key is injected at build time via --dart-define.
// For local development, run:
//   flutter run --dart-define=OPENROUTER_API_KEY=your_key_here
// For CI/CD, set the OPENROUTER_API_KEY GitHub secret.

class Secrets {
  static const String openRouterApiKey =
      String.fromEnvironment('OPENROUTER_API_KEY', defaultValue: '');
  // Get your free key at https://aqicn.org/data-platform/token/
  static const String waqiApiKey =
      String.fromEnvironment('WAQI_API_KEY', defaultValue: '');
}
