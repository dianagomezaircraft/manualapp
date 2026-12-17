import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/airline.dart';

class AirlineService {
  
  // Get all airlines
  Future<List<Airline>> getAllAirlines({required String token}) async {
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/airlines'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to load airlines');
    }

    final decoded = jsonDecode(response.body);
    final airlinesData = _asList(decoded);
    return airlinesData
        .whereType<Map>()
        .map((json) => Airline.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  // Get airline by ID
  Future<Airline> getAirlineById({
    required String airlineId,
    required String token,
  }) async {
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/airlines/$airlineId'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to load airline');
    }

    final decoded = jsonDecode(response.body);
    final airline = _asObject(decoded);
    if (airline == null) {
      throw Exception('Invalid airline response');
    }
    return Airline.fromJson(airline);
  }

  /// GET /api/airlines is a raw array. Older responses use {success, data}.
  List<dynamic> _asList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map && decoded['success'] == false) {
      throw Exception(decoded['error']?.toString() ?? 'Invalid airlines response');
    }
    if (decoded is Map && decoded['data'] is List) {
      return decoded['data'] as List;
    }
    throw Exception('Invalid airlines response');
  }

  Map<String, dynamic>? _asObject(dynamic decoded) {
    if (decoded is! Map) return null;
    if (decoded['success'] == false) return null;
    if (decoded['data'] is Map) {
      return Map<String, dynamic>.from(decoded['data'] as Map);
    }
    if (decoded['id'] != null) return Map<String, dynamic>.from(decoded);
    return null;
  }
}