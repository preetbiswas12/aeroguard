// FILE TO HANDLE THE AIR QUALITY SIDE
// Uses Open-Meteo — free, no API key required.

import 'dart:convert';
import 'package:http/http.dart' as http;

class WaqiService {
  static const String _baseUrl =
      'https://air-quality-api.open-meteo.com/v1/air-quality';

  /// Fetch AQI for the given latitude/longitude and return a small map
  /// with `aqi`, `city`, `dominentpol` and `timestamp` when available.
  Future<Map<String, dynamic>> getAirQuality(double lat, double lng) async {
    final String url =
        '$_baseUrl?latitude=$lat&longitude=$lng&current=us_aqi,pm2_5,pm10&timezone=auto';

    try {
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        final current = data['current'] as Map<String, dynamic>?;
        if (current != null && current['us_aqi'] != null) {
          // Derive dominant pollutant from pm2_5 / pm10 values
          final double pm25 = (current['pm2_5'] as num?)?.toDouble() ?? 0;
          final double pm10 = (current['pm10'] as num?)?.toDouble() ?? 0;
          final String dominentpol = pm25 >= pm10 ? 'pm25' : 'pm10';

          return {
            'aqi': current['us_aqi'].toInt(),
            'city': 'Open-Meteo ($lat, $lng)',
            'dominentpol': dominentpol,
            'timestamp': current['time'] ?? DateTime.now().toIso8601String(),
          };
        }
      }
      throw Exception('Failed to load air quality data');
    } catch (e) {
      print("Error fetching AQI: $e");
      return {'aqi': -1, 'error': e.toString()};
    }
  }
}
