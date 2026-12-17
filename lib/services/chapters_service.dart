import 'dart:convert';
import 'package:http/http.dart' as http;
import 'auth_service.dart';
import 'sections_service.dart';
import '../config/api_config.dart';

class ChaptersService {
  final AuthService _authService = AuthService();

  // Get all chapters
  Future<Map<String, dynamic>> getChapters({
    String? airlineId,
    bool includeInactive = false,
  }) async {
    try {
      final accessToken = await _authService.getAccessToken();

      if (accessToken == null) {
        return {
          'success': false,
          'error': 'No access token available',
          'needsLogin': true,
        };
      }

      // Build query parameters
      final queryParams = <String, String>{};
      if (airlineId != null && airlineId.isNotEmpty) {
        queryParams['airlineId'] = airlineId;
      }
      if (includeInactive) {
        queryParams['includeInactive'] = 'true';
      }

      final uri = Uri.parse('${ApiConfig.baseUrl}/chapters')
          .replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);

      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
      );


      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        final chapters = _asList(responseData);
        if (chapters != null) {
          final count = responseData is Map ? responseData['count'] : null;
          return {
            'success': true,
            'data': chapters,
            'count': count ?? chapters.length,
          };
        }
        return {
          'success': false,
          'error': responseData is Map
              ? (responseData['error'] ?? 'Failed to fetch chapters')
              : 'Failed to fetch chapters',
        };
      } else if (response.statusCode == 401) {
        // Token might be expired, try to refresh
        final refreshResult = await _authService.refreshAccessToken();

        if (refreshResult['success'] == true) {
          // Retry the request with new token
          return await getChapters(
            airlineId: airlineId,
            includeInactive: includeInactive,
          );
        } else {
          return {
            'success': false,
            'error': 'Authentication failed',
            'needsLogin': true,
          };
        }
      } else {
        try {
          final error = jsonDecode(response.body);
          return {
            'success': false,
            'error': error['error'] ??
                error['message'] ??
                'Failed to fetch chapters',
          };
        } catch (e) {
          return {
            'success': false,
            'error': 'Server error: ${response.statusCode}',
          };
        }
      }
    } catch (e) {
      print('Get chapters error: $e');
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }

  // Get chapter by ID
  Future<Map<String, dynamic>> getChapterById(String chapterId) async {
    try {
      final accessToken = await _authService.getAccessToken();

      if (accessToken == null) {
        return {
          'success': false,
          'error': 'No access token available',
          'needsLogin': true,
        };
      }

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/chapters/$chapterId'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
      );


      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        final chapter = _asObject(responseData);
        if (chapter != null) {
          await _attachSections(chapter);
          return {
            'success': true,
            'data': chapter,
          };
        }
        return {
          'success': false,
          'error': responseData is Map
              ? (responseData['error'] ?? 'Failed to fetch chapter')
              : 'Failed to fetch chapter',
        };
      } else if (response.statusCode == 401) {
        // Token might be expired, try to refresh
        final refreshResult = await _authService.refreshAccessToken();

        if (refreshResult['success'] == true) {
          // Retry the request with new token
          return await getChapterById(chapterId);
        } else {
          return {
            'success': false,
            'error': 'Authentication failed',
            'needsLogin': true,
          };
        }
      } else {
        try {
          final error = jsonDecode(response.body);
          return {
            'success': false,
            'error':
                error['error'] ?? error['message'] ?? 'Failed to fetch chapter',
          };
        } catch (e) {
          return {
            'success': false,
            'error': 'Server error: ${response.statusCode}',
          };
        }
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }

  /// GET /api/chapters is a raw array. Older responses use {success, data}.
  List<dynamic>? _asList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map && decoded['success'] != false && decoded['data'] is List) {
      return decoded['data'] as List;
    }
    return null;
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

  /// Chapter detail no longer embeds sections. Load GET /api/sections?chapterId=.
  Future<void> _attachSections(Map<String, dynamic> chapter) async {
    final existing = chapter['sections'];
    if (existing is List && existing.isNotEmpty) return;
    final id = chapter['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final result = await SectionsService().getSectionsByChapterId(id);
    if (result['success'] == true && result['data'] is List) {
      chapter['sections'] = result['data'];
    }
  }
}

// Chapter model class
class Chapter {
  final String id;
  final String title;
  final String description;
  final int chapterNumber;
  final String? imageUrl;
  final int order;
  final bool active;
  final String airlineId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final ChapterAirline? airline;
  final int sectionsCount;
  final List<Section>? sections;

  Chapter({
    required this.id,
    required this.title,
    required this.description,
    required this.chapterNumber,
    this.imageUrl,
    required this.order,
    required this.active,
    required this.airlineId,
    required this.createdAt,
    required this.updatedAt,
    this.airline,
    this.sectionsCount = 0,
    this.sections,
  });

  factory Chapter.fromJson(Map<String, dynamic> json) {
    // Parse sections if available
    List<Section>? sectionsList;
    if (json['sections'] != null && json['sections'] is List) {
      try {
        sectionsList = (json['sections'] as List)
            .map((sectionJson) =>
                Section.fromJson(sectionJson as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order));
      } catch (e) {
        print('Error parsing sections: $e');
        sectionsList = null;
      }
    }

    // Parse sectionsCount
    int count = 0;
    if (json['_count'] != null && json['_count']['sections'] != null) {
      count = json['_count']['sections'] as int;
    } else if (sectionsList != null) {
      count = sectionsList.length;
    }

    return Chapter(
      id: json['id'] ?? json['_id'] ?? '',
      title: json['title'] ?? json['name'] ?? '',
      description: json['description'] ?? '',
      chapterNumber: json['chapterNumber'] ?? json['order'] ?? 0,
      imageUrl: json['imageUrl'],
      order: json['order'] ?? json['chapterNumber'] ?? 0,
      active: json['active'] ?? json['isActive'] ?? true,
      airlineId: json['airlineId'] ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'])
          : DateTime.now(),
      airline: json['airline'] != null
          ? ChapterAirline.fromJson(json['airline'] as Map<String, dynamic>)
          : null,
      sectionsCount: count,
      sections: sectionsList,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'chapterNumber': chapterNumber,
      'imageUrl': imageUrl,
      'order': order,
      'active': active,
      'airlineId': airlineId,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      if (airline != null) 'airline': airline!.toJson(),
      '_count': {'sections': sectionsCount},
      if (sections != null)
        'sections': sections!.map((s) => s.toJson()).toList(),
    };
  }
}

// Airline model for chapter
class ChapterAirline {
  final String id;
  final String name;
  final String code;

  ChapterAirline({
    required this.id,
    required this.name,
    required this.code,
  });

  factory ChapterAirline.fromJson(Map<String, dynamic> json) {
    return ChapterAirline(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      code: json['code'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'code': code,
    };
  }
}