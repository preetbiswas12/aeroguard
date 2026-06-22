// FILE TO HANDLE THE AIR QUALITY SIDE
// Uses AQICN (World Air Quality Index) — real ground monitoring stations.
// Free tier: 1000 requests/day. Get your token at https://aqicn.org/data-platform/token/

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../secrets.dart';

class WaqiService {
  static const String _baseUrl = 'https://api.waqi.info/feed/geo';

  /// Fetch AQI for the given latitude/longitude and return a small map
  /// with `aqi`, `city`, `dominentpol`, `pm25`, `pm10` and `timestamp`.
  Future<Map<String, dynamic>> getAirQuality(double lat, double lng) async {
    final String url =
        '$_baseUrl:$lat;$lng/?token=${Secrets.waqiApiKey}';

    try {
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;

        if (data['status'] == 'ok' && data['data'] != null) {
          final result = data['data'] as Map<String, dynamic>;
          final int aqi = (result['aqi'] as num).toInt();
          final String city = result['city']?['name'] ?? 'Unknown';
          final String dominantPol = result['dominentpol'] ?? 'pm25';
          final String timestamp = result['time']?['s'] ??
              DateTime.now().toIso8601String();

          // Extract individual pollutant values from iaqi
          final iaqi = result['iaqi'] as Map<String, dynamic>?;
          double pm25 = 0;
          double pm10 = 0;
          if (iaqi != null) {
            if (iaqi['pm25'] != null) {
              pm25 = (iaqi['pm25']['v'] as num?)?.toDouble() ?? 0;
            }
            if (iaqi['pm10'] != null) {
              pm10 = (iaqi['pm10']['v'] as num?)?.toDouble() ?? 0;
            }
          }

          debugPrint(
              "AQICN response: aqi=$aqi, city=$city, dom=$dominantPol, "
              "pm2.5=$pm25, pm10=$pm10, coords=($lat, $lng), time=$timestamp");

          return {
            'aqi': aqi,
            'city': city,
            'dominentpol': dominantPol,
            'pm25': pm25,
            'pm10': pm10,
            'timestamp': timestamp,
          };
        }
      }
      throw Exception('Failed to load air quality data');
    } catch (e) {
      debugPrint("Error fetching AQI: $e");
      return {'aqi': -1, 'error': e.toString()};
    }
  }
}
