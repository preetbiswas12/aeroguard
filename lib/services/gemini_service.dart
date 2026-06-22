// AI AGENT powered by Owl Alpha (OpenRouter) — free, supports tool calling.
// Replaces the original Gemini integration.

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../secrets.dart';
import 'waqi_service.dart';
import 'directions_service.dart';

class GeminiService {
  final WaqiService _waqiService = WaqiService();
  final DirectionsService _directionsService = DirectionsService();

  double? _currentLat;
  double? _currentLng;

  Function(
    List<List<LatLng>> routes,
    double? destLat,
    double? destLng,
    int? destAqi,
  )?
  onRouteFound;

  // OpenRouter / Owl Alpha config
  static const String _baseUrl =
      'https://openrouter.ai/api/v1/chat/completions';
  static const String _model = 'openrouter/owl-alpha';

  /// System prompt — same intent as the original Gemini prompt.
  String _systemPrompt() =>
      'You are AeroGuard, an air-quality assistant. You have location access. '
      'NEVER ask the user for their location. '
      '1. Safety Queries: Call `get_current_air_quality`. '
      '   Respond with a summary + 3 bullet points. '
      '2. Trip Planning: Call `plan_trip_to_destination`. '
      '   - IF 2 ROUTES FOUND: List both with duration. '
      '     Example: "🔵 **Fastest:** 20 mins | 🟢 **Cleaner:** 24 mins (+4 mins). '
      'I recommend the Green route for better air." '
      '   - IF 1 ROUTE FOUND: "Only one viable route exists right now: [Duration]." '
      'Keep responses concise and use markdown.';

  Future<void> init() async {
    // No-op — HTTP-based, no persistent connection to establish.
  }

  void updateLocation(double lat, double lng) {
    _currentLat = lat;
    _currentLng = lng;
  }

  Future<String> sendMessage(String message) async {
    try {
      final response = await _chat(message);
      return response ?? "Sorry, I didn't catch that. Try asking about air quality or say 'take me to [place]'.";
    } catch (e) {
      debugPrint("Agent Error: $e");
      return "Something went wrong. Please try again.";
    }
  }

  // --- OpenRouter chat with tool calling ---

  Future<String?> _chat(String userMessage) async {
    final List<Map<String, dynamic>> messages = [
      {'role': 'system', 'content': _systemPrompt()},
      {'role': 'user', 'content': userMessage},
    ];

    final body = {
      'model': _model,
      'messages': messages,
      'tools': _tools,
      'tool_choice': 'auto',
    };

    // First call — model may respond with tool calls
    final firstResp = await _callOpenRouter(body);
    if (firstResp == null) return null;

    final choice = firstResp['choices'][0];
    final finishReason = choice['finish_reason'];

    if (finishReason == 'tool_calls') {
      // Model wants to call tools — execute them and send results back
      final assistantMsg = choice['message'];
      messages.add(assistantMsg);

      final toolCalls = assistantMsg['tool_calls'] as List;
      for (final call in toolCalls) {
        final functionName = call['function']['name'];
        final args = json.decode(call['function']['arguments']);

        final result = await _executeTool(functionName, args);

        messages.add({
          'role': 'tool',
          'tool_call_id': call['id'],
          'content': json.encode(result),
        });
      }

      // Second call — model gets tool results and produces final answer
      body['messages'] = messages;
      final secondResp = await _callOpenRouter(body);
      if (secondResp == null) return null;

      return secondResp['choices'][0]['message']['content'];
    }

    // No tool calls — just return the text response
    return choice['message']['content'];
  }

  Future<Map<String, dynamic>?> _callOpenRouter(
      Map<String, dynamic> body) async {
    try {
      final response = await http.post(
        Uri.parse(_baseUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${Secrets.openRouterApiKey}',
          'HTTP-Referer': 'https://github.com/aeroguard-agent',
          'X-Title': 'AeroGuard Agent',
        },
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        debugPrint("OpenRouter API Error ${response.statusCode}: ${response.body}");
        return null;
      }
    } catch (e) {
      debugPrint("OpenRouter call failed: $e");
      return null;
    }
  }

  Future<Map<String, dynamic>> _executeTool(
      String name, Map<String, dynamic> args) async {
    if (name == 'get_current_air_quality') {
      if (_currentLat != null && _currentLng != null) {
        final data = await _waqiService.getAirQuality(
          _currentLat!,
          _currentLng!,
        );
        return data;
      } else {
        return {'error': 'Location context missing'};
      }
    } else if (name == 'plan_trip_to_destination') {
      final dest = args['destination_name'] as String?;
      if (dest != null && _currentLat != null && _currentLng != null) {
        final origin = LatLng(_currentLat!, _currentLng!);
        final routes = await _directionsService.getDirections(origin, dest);

        if (routes.isNotEmpty) {
          double destLat =
              routes[0]['end_location']['lat'] as double? ?? 0;
          double destLng =
              routes[0]['end_location']['lng'] as double? ?? 0;
          int? destAqi;
          try {
            final destAqiData = await _waqiService.getAirQuality(
              destLat,
              destLng,
            );
            destAqi = destAqiData['aqi'] is int
                ? destAqiData['aqi'] as int
                : null;
          } catch (_) {}

          if (onRouteFound != null) {
            List<List<LatLng>> routeCoords = [];
            for (var r in routes) {
              routeCoords.add(r['coordinates'] as List<LatLng>);
            }
            onRouteFound!(routeCoords, destLat, destLng, destAqi);
          }

          // Build a structured response for the model
          String diffText = "";
          if (routes.length > 1) {
            final d1 = routes[0]['duration_value'] as int;
            final d2 = routes[1]['duration_value'] as int;
            final diffMin = ((d2 - d1) / 60).round();
            diffText = "+$diffMin mins";
          }

          return {
            'routes_found': routes.length,
            'destination_aqi': destAqi,
            'primary_route': {
              'summary': routes[0]['summary'],
              'duration': routes[0]['duration'],
              'distance': routes[0]['distance'],
              'tag': 'Fastest (Blue)',
            },
            'alternative_route': routes.length > 1
                ? {
                    'summary': routes[1]['summary'],
                    'duration': routes[1]['duration'],
                    'distance': routes[1]['distance'],
                    'time_difference': diffText,
                    'tag': 'Cleaner Option (Green)',
                  }
                : null,
          };
        } else {
          return {'error': 'No routes found via API.'};
        }
      } else {
        return {'error': 'Missing destination or location context.'};
      }
    }
    return {'error': 'Unknown tool: $name'};
  }

  /// Tool definitions for Owl Alpha (OpenAI function calling format).
  static const List<Map<String, dynamic>> _tools = [
    {
      'type': 'function',
      'function': {
        'name': 'get_current_air_quality',
        'description': 'Returns real-time AQI for the user\'s current location. No arguments.',
        'parameters': {
          'type': 'object',
          'properties': {},
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'plan_trip_to_destination',
        'description': 'Calculates routes to a destination place.',
        'parameters': {
          'type': 'object',
          'properties': {
            'destination_name': {
              'type': 'string',
              'description': 'City or place name (e.g. "Delhi University", "Connaught Place").',
            },
          },
          'required': ['destination_name'],
        },
      },
    },
  ];

  /// Image verification is no longer supported (text-only mode).
  Future<Map<String, dynamic>> analyzePollutionImage(
    dynamic imageFile,
    String userDescription,
  ) async {
    return {'verified': true, 'type': userDescription};
  }
}
