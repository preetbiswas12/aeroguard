// FILE FOR GETTING ROUTES | One/Two
// Uses OSRM (Open Source Routing Machine) + Nominatim — free, no API key.

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class DirectionsService {
  static const String _osrmBaseUrl =
      'https://router.project-osrm.org/route/v1/driving';
  static const String _nominatimBaseUrl =
      'https://nominatim.openstreetmap.org/search';

  /// Geocode a destination name to coordinates via Nominatim.
  /// Tries the raw query first, then falls back to appending region hints.
  Future<LatLng?> _geocode(String destination) async {
    // Try the raw query first
    LatLng? result = await _geocodeQuery(destination);
    if (result != null) return result;

    // If that fails, try appending common disambiguators
    // (helps with vague queries like "my college" → "my college India")
    final fallbacks = [
      '$destination, India',
      '$destination, Delhi',
      '$destination, New Delhi',
      '$destination, Uttar Pradesh',
    ];
    for (final query in fallbacks) {
      result = await _geocodeQuery(query);
      if (result != null) return result;
    }

    return null;
  }

  Future<LatLng?> _geocodeQuery(String query) async {
    final String url =
        '$_nominatimBaseUrl?q=${Uri.encodeComponent(query)}&format=json&limit=1';

    try {
      final response = await http.get(
        Uri.parse(url),
        headers: {'User-Agent': 'AeroGuard/1.0 (Flutter)'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> results = json.decode(response.body);
        if (results.isNotEmpty) {
          final lat = double.parse(results[0]['lat']);
          final lng = double.parse(results[0]['lon']);
          return LatLng(lat, lng);
        }
      }
      return null;
    } catch (e) {
      debugPrint("Geocoding Error: $e");
      return null;
    }
  }

  /// Fetch up to 2 route summaries (coordinates, distance, duration, etc.)
  Future<List<Map<String, dynamic>>> getDirections(
    LatLng origin,
    String destination,
  ) async {
    try {
      // 1. Geocode destination name → coordinates
      final LatLng? destCoord = await _geocode(destination);
      if (destCoord == null) return [];

      // 2. Call OSRM with GeoJSON geometry
      final String url =
          '$_osrmBaseUrl/${origin.longitude},${origin.latitude};${destCoord.longitude},${destCoord.latitude}?overview=full&geometries=geojson&alternatives=true';

      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        List<Map<String, dynamic>> tempRoutes = [];

        if ((data['routes'] as List).isNotEmpty) {
          for (var route in (data['routes'] as List)) {
            final leg = route['legs'][0];
            final List<dynamic> geojsonCoords =
                route['geometry']['coordinates'] as List;

            // GeoJSON is [lng, lat] pairs — convert to LatLng
            final coords = geojsonCoords.map((c) {
              final pair = c as List;
              return LatLng(
                (pair[1] as num).toDouble(),
                (pair[0] as num).toDouble(),
              );
            }).toList();

            tempRoutes.add({
              'coordinates': coords,
              'distance': leg['distance']['text'],
              'duration': leg['duration']['text'],
              'duration_value': leg['duration']['value'], // seconds
              'end_address': destination,
              'summary': destination,
              'end_location': {
                'lat': destCoord.latitude,
                'lng': destCoord.longitude,
              },
            });
          }

          // Sort by duration so fastest route is first
          tempRoutes.sort(
            (a, b) => (a['duration_value'] as int).compareTo(
              b['duration_value'] as int,
            ),
          );

          return tempRoutes.take(2).toList();
        }
      }
      return [];
    } catch (e) {
      debugPrint("Directions Error: $e");
      return [];
    }
  }
}
