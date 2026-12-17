import 'dart:convert';
import 'package:http/http.dart' as http;
import 'auth_service.dart';
import '../config/api_config.dart';

class SectionsService {
  final AuthService _authService = AuthService();

  /// GET /api/sections?chapterId= — list documented by the current API.
  Future<Map<String, dynamic>> getSectionsByChapterId(String chapterId) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/sections').replace(
      queryParameters: {'chapterId': chapterId},
    );
    return _get(uri, 'Failed to fetch sections');
  }

  // Get section by ID
  Future<Map<String, dynamic>> getSectionById(String sectionId) async {
    return _get(
      Uri.parse('${ApiConfig.baseUrl}/sections/$sectionId'),
      'Failed to fetch section',
    );
  }

  Future<Map<String, dynamic>> _get(Uri uri, String fallbackError) async {
    try {
      final accessToken = await _authService.getAccessToken();

      if (accessToken == null) {
        return {
          'success': false,
          'error': 'No access token available',
        };
      }

      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
      );

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);

        if (responseData['success'] == true && responseData['data'] != null) {
          return {
            'success': true,
            'data': responseData['data'],
          };
        } else {
          return {
            'success': false,
            'error': responseData['error'] ?? fallbackError,
          };
        }
      } else if (response.statusCode == 401) {
        final refreshResult = await _authService.refreshAccessToken();

        if (refreshResult['success'] == true) {
          return await _get(uri, fallbackError);
        } else {
          return {
            'success': false,
            'error': 'Authentication failed',
            'needsLogin': true,
          };
        }
      } else {
        final error = jsonDecode(response.body);
        return {
          'success': false,
          'error': error['error'] ?? error['message'] ?? fallbackError,
        };
      }
    } catch (e) {
      print('Get section error: $e');
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }
}

// Section model class
class Section {
  final String id;
  final String title;
  final String description;
  final String content;
  final String? imageUrl;
  final int order;
  final bool active;
  final String chapterId;
  final DateTime createdAt;
  final DateTime updatedAt;

  Section({
    required this.id,
    required this.title,
    required this.description,
    required this.content,
    this.imageUrl,
    required this.order,
    required this.active,
    required this.chapterId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Section.fromJson(Map<String, dynamic> json) {
    return Section(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      content: json['content'] ?? '',
      imageUrl: json['imageUrl'],
      order: json['order'] ?? 0,
      active: json['active'] ?? true,
      chapterId: json['chapterId'] ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'])
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'content': content,
      'imageUrl': imageUrl,
      'order': order,
      'active': active,
      'chapterId': chapterId,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }
}