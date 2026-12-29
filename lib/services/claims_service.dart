import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:intl/intl.dart';

import '../config/api_config.dart';
import '../models/claim.dart';
import 'auth_service.dart';

class ClaimsResult<T> {
  final bool success;
  final T? data;
  final String? error;
  final bool needsLogin;
  final Map<String, String> fieldErrors;

  /// HTTP status of a failed request; null when no response arrived.
  final int? statusCode;

  const ClaimsResult({
    required this.success,
    this.data,
    this.error,
    this.needsLogin = false,
    this.fieldErrors = const {},
    this.statusCode,
  });
}

/// Why replies could not be marked as read. [network] covers every failure
/// worth trying again later.
enum MarkReadError { forbidden, network }

class ClaimsService {
  ClaimsService._();
  static final ClaimsService instance = ClaimsService._();

  final AuthService _authService = AuthService();
  final List<Claim> _cache = [];

  List<Claim> get all => List.unmodifiable(_cache);

  Claim? byId(String id) {
    try {
      return _cache.firstWhere((c) => c.id == id || c.number == id);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _isArtsAdmin() async {
    final role = (await _authService.getUserRole()).toUpperCase();
    // Claims inbox, status changes and recipients are SUPER_ADMIN only.
    return role == 'SUPER_ADMIN';
  }

  String? _asId(dynamic value) {
    if (value == null) return null;
    final id = value.toString().trim();
    if (id.isEmpty || id == 'null') return null;
    return id;
  }

  String? _airlineIdFromUser(Map<String, dynamic>? user) {
    if (user == null) return null;
    final top = _asId(user['airlineId']) ?? _asId(user['airline_id']);
    if (top != null) return top;
    final airline = user['airline'];
    if (airline is Map) {
      return _asId(airline['id']) ?? _asId(airline['airlineId']);
    }
    return null;
  }

  /// Airline of the signed-in user. Refreshes /auth/me when the stored profile has none.
  Future<String?> _resolveAirlineId(String? explicit) async {
    final passed = _asId(explicit);
    if (passed != null) return passed;
    final stored = _airlineIdFromUser(await _authService.getUserData());
    if (stored != null) return stored;
    return _airlineIdFromUser(await _authService.refreshCurrentUser());
  }

  Future<ClaimsResult<bool>> isModuleEnabled() async {
    final result = await _request(
      () async {
        final token = await _requireToken();
        return http.get(
          Uri.parse('${ApiConfig.baseUrl}/feature-flags/claims'),
          headers: _headers(token),
        );
      },
    );
    if (!result.success) {
      // Don't block the app if the flag endpoint is missing.
      if (result.needsLogin) return result.copyWith(data: false);
      return const ClaimsResult(success: true, data: true);
    }
    final enabled = _flagEnabled(result.data);
    _lastModuleAnswer = enabled;
    return ClaimsResult(success: true, data: enabled);
  }

  bool? _lastModuleAnswer;

  /// Whether the conversation may be shown now. Asks the server every time; if
  /// that fails, uses its last answer, and false if it never answered.
  Future<bool> conversationEnabled() async {
    final result = await isModuleEnabled();
    if (result.needsLogin) return false;
    // isModuleEnabled reports "on" after a failure, so only trust the cache.
    return _lastModuleAnswer ?? false;
  }

  bool _flagEnabled(Map<String, dynamic>? body) {
    if (body == null) return true;
    bool? asBool(dynamic v) {
      if (v is bool) return v;
      if (v is String) {
        final s = v.toLowerCase();
        if (s == 'true' || s == 'on' || s == 'enabled') return true;
        if (s == 'false' || s == 'off' || s == 'disabled') return false;
      }
      return null;
    }

    final data = body['data'];
    if (data is Map) {
      return asBool(data['enabled']) ??
          asBool(data['claims']) ??
          asBool(data['value']) ??
          false;
    }
    if (data is bool) return data;
    return asBool(body['enabled']) ?? asBool(body['claims']) ?? false;
  }

  Future<ClaimsResult<List<Claim>>> list({
    String? status,
    String? q,
    String? airlineId,
    String? type,
  }) async {
    final admin = await _isArtsAdmin();
    final resolvedAirlineId = await _resolveAirlineId(airlineId);
    if (!admin && resolvedAirlineId == null) {
      return const ClaimsResult(
        success: false,
        error: 'Your account has no airline assigned.',
      );
    }
    final collected = <Claim>[];
    String? cursor;
    var page = 1;
    var usePages = admin;

    for (var i = 0; i < 20; i++) {
      final query = <String, String>{};
      if (status != null && status.isNotEmpty) query['status'] = status;
      if (q != null && q.trim().isNotEmpty) query['q'] = q.trim();
      if (type != null && type.isNotEmpty) query['type'] = type;
      if (resolvedAirlineId != null) query['airlineId'] = resolvedAirlineId;
      if (usePages) {
        query['page'] = '$page';
        query['pageSize'] = '50';
      } else {
        query['limit'] = '50';
        if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
      }

      final result = await _request(
        () async {
          final token = await _requireToken();
          final uri = Uri.parse('${ApiConfig.baseUrl}/claims')
              .replace(queryParameters: query);
          return http.get(uri, headers: _headers(token));
        },
      );

      if (!result.success) {
        return ClaimsResult(
          success: false,
          error: result.error,
          needsLogin: result.needsLogin,
        );
      }

      final body = result.data!;
      final batch = _parseClaimList(body);
      collected.addAll(batch);
      final totalPages = body['totalPages'];
      final next = _nextCursor(body);
      if (!usePages && (next != null || cursor != null)) {
        if (next != null && next.isNotEmpty && next != cursor) {
          cursor = next;
          continue;
        }
        break;
      }
      if (totalPages is int) {
        if (page >= totalPages) break;
        usePages = true;
        page += 1;
        continue;
      }
      if (usePages && batch.length >= 50) {
        page += 1;
        continue;
      }
      break;
    }

    _cache
      ..clear()
      ..addAll(collected);
    return ClaimsResult(success: true, data: collected);
  }

  List<Claim> _parseClaimList(Map<String, dynamic> body) {
    dynamic raw = body['data'];
    if (raw is Map) {
      raw = raw['data'] ??
          raw['claims'] ??
          raw['items'] ??
          raw['results'] ??
          raw['rows'];
    }
    final list = <Claim>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          list.add(Claim.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return list;
  }

  String? _nextCursor(Map<String, dynamic> body) {
    String? asString(dynamic v) => v is String && v.isNotEmpty ? v : null;
    final nested = body['data'];
    if (nested is Map) {
      return asString(nested['nextCursor']) ??
          asString(nested['cursor']) ??
          asString(nested['next']);
    }
    return asString(body['nextCursor']) ??
        asString(body['cursor']) ??
        asString(body['next']);
  }

  Future<ClaimsResult<List<ClaimType>>> listTypes() async {
    final result = await _request(
      () async {
        final token = await _requireToken();
        return http.get(
          Uri.parse('${ApiConfig.baseUrl}/claims/types'),
          headers: _headers(token),
        );
      },
    );
    if (!result.success) {
      return ClaimsResult(
        success: false,
        error: result.error,
        needsLogin: result.needsLogin,
      );
    }
    return ClaimsResult(success: true, data: _parseTypes(result.data));
  }

  List<ClaimType> _parseTypes(Map<String, dynamic>? body) {
    dynamic raw = body?['data'] ?? body;
    if (raw is Map) {
      raw = raw['types'] ?? raw['data'] ?? raw['items'] ?? raw['results'];
    }
    final types = <ClaimType>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is String) {
          final type = claimTypeFromApi(item);
          if (type != null) types.add(type);
        } else if (item is Map) {
          final active = item['active'] ?? item['enabled'];
          if (active == false) continue;
          final type = claimTypeFromApi(
            (item['type'] ?? item['id'] ?? item['key'] ?? item['name'])
                ?.toString(),
          );
          if (type != null && !types.contains(type)) types.add(type);
        }
      }
    }
    return types;
  }

  /// Raw entries of GET /claims/{id}/messages (read only).
  ///
  /// The response is `{success, data: [...], count}` (seen on 2026-12-28; not in
  /// the Swagger). The entries follow its `ClaimMessage` schema, still unverified.
  Future<ClaimsResult<List<dynamic>>> messages(String claimId) async {
    final result = await _request(() async {
      final token = await _requireToken();
      return http.get(
        Uri.parse('${ApiConfig.baseUrl}/claims/$claimId/messages'),
        headers: _headers(token),
      );
    });
    final data = result.data?['data'];
    final ok = result.success && data is List;
    return ClaimsResult(
      success: ok,
      data: ok ? data : null,
      error: ok ? null : result.error ?? 'Could not load messages.',
      needsLogin: result.needsLogin,
    );
  }

  /// PROPOSED: this endpoint is not in the Swagger yet. Marks the agent replies
  /// up to [upToMessageId] as read; idempotent. Null = done. Never throws.
  Future<MarkReadError?> markRepliesRead(
      String claimId, String upToMessageId) async {
    final result = await _request(() async {
      final token = await _requireToken();
      return http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/claims/'
                '${Uri.encodeComponent(claimId)}/messages/read'),
            headers: _headers(token),
            body: jsonEncode({'upToMessageId': upToMessageId}),
          )
          .timeout(const Duration(seconds: 20));
    }, ok: const {200, 204});
    if (result.success) return null;
    return result.statusCode == 403 || result.statusCode == 404
        ? MarkReadError.forbidden
        : MarkReadError.network;
  }

  Future<ClaimsResult<Claim>> getClaim(String id) async {
    final encoded = Uri.encodeComponent(id);
    final airlineId = await _resolveAirlineId(null);
    final result = await _request(
      () async {
        final token = await _requireToken();
        final uri = Uri.parse('${ApiConfig.baseUrl}/claims/$encoded').replace(
          queryParameters:
              airlineId == null ? null : {'airlineId': airlineId},
        );
        return http.get(uri, headers: _headers(token));
      },
    );
    if (!result.success) {
      return ClaimsResult(
        success: false,
        error: result.error,
        needsLogin: result.needsLogin,
      );
    }
    final claim = _parseClaim(result.data);
    if (claim == null) {
      return const ClaimsResult(success: false, error: 'Invalid claim response');
    }
    _upsert(claim);
    return ClaimsResult(success: true, data: claim);
  }

  Future<ClaimsResult<Claim>> submit(ClaimDraft draft) async {
    final user = await _authService.getUserData();
    final admin = await _isArtsAdmin();
    final airlineId = _airlineIdFromUser(user);
    if (admin && (airlineId == null || airlineId.isEmpty)) {
      return const ClaimsResult(
        success: false,
        error:
            'SUPER_ADMIN must send airlineId. Select an airline on your profile before submitting.',
      );
    }

    final body = _draftToForm(
      draft,
      airlineId: admin ? airlineId : null,
    );
    final idempotencyKey = draft.idempotencyKey ??=
        '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(0x7fffffff)}';

    final result = await _request(
      () async {
        final token = await _requireToken();
        return http.post(
          Uri.parse('${ApiConfig.baseUrl}/claims'),
          headers: {
            ..._headers(token),
            'Idempotency-Key': idempotencyKey,
          },
          body: jsonEncode({
            ...body,
            'idempotencyKey': idempotencyKey,
          }),
        );
      },
      ok: {200, 201},
    );

    if (!result.success) {
      // Only a definite rejection frees the key. After a lost connection or a
      // server error the claim may already exist, so the retry must reuse it.
      final code = result.statusCode;
      if (code != null && code < 500 && code != 409) {
        draft.idempotencyKey = null;
      }
      return ClaimsResult(
        success: false,
        error: result.error,
        needsLogin: result.needsLogin,
        fieldErrors: result.fieldErrors,
      );
    }
    final claim = _parseClaim(result.data);
    if (claim == null) {
      return const ClaimsResult(success: false, error: 'Invalid claim response');
    }
    _cache.insert(0, claim);

    final pending = [...draft.photos, ...draft.files]
        .where((file) => file.bytes != null && file.bytes!.isNotEmpty)
        .toList();
    if (pending.isEmpty) {
      return ClaimsResult(success: true, data: claim);
    }
    // Se sube un archivo por petición: si el servidor rechaza uno (p. ej. un
    // video), los demás adjuntos igual quedan guardados en el claim.
    var latest = claim;
    final failed = <String>[];
    var needsLogin = false;
    for (final file in pending) {
      final uploaded = await uploadFiles(claimId: claim.id, files: [file]);
      if (uploaded.success && uploaded.data != null) {
        latest = uploaded.data!;
      } else {
        failed.add(file.name);
        needsLogin = needsLogin || uploaded.needsLogin;
      }
    }
    if (failed.isNotEmpty) {
      final saved = pending.length - failed.length;
      return ClaimsResult(
        success: false,
        data: latest,
        error:
            'Claim ${claim.number} was created. $saved of ${pending.length} files were saved; these could not be uploaded: ${failed.join(', ')}.',
        needsLogin: needsLogin,
      );
    }
    return ClaimsResult(success: true, data: latest);
  }

  Future<ClaimsResult<Claim>> updateStatus({
    required String id,
    required ClaimStatus status,
    required ClaimStatus expectedStatus,
    String? note,
  }) async {
    final result = await _request(
      () async {
        final token = await _requireToken();
        return http.patch(
          Uri.parse('${ApiConfig.baseUrl}/claims/${Uri.encodeComponent(id)}/status'),
          headers: _headers(token),
          body: jsonEncode({
            'status': status.name,
            'expectedStatus': expectedStatus.name,
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          }),
        );
      },
    );
    if (!result.success) {
      return ClaimsResult(
        success: false,
        error: result.error,
        needsLogin: result.needsLogin,
      );
    }
    final claim = _parseClaim(result.data);
    if (claim == null) {
      return const ClaimsResult(success: false, error: 'Invalid claim response');
    }
    _upsert(claim);
    return ClaimsResult(success: true, data: claim);
  }

  static const int maxFiles = 10;
  static const int maxFileBytes = 10 * 1024 * 1024;
  // Videos (about 10-20 minutes) get a higher limit than images and PDFs.
  static const int maxVideoBytes = 200 * 1024 * 1024;
  static const Set<String> allowedExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'gif',
    'pdf',
    'mp4',
    'mov',
  };

  String? validateFiles(List<ClaimAttachment> files, {int alreadyAttached = 0}) {
    if (files.isEmpty) return 'Add at least one file.';
    if (alreadyAttached + files.length > maxFiles) {
      return 'You can attach up to $maxFiles files.';
    }
    for (final file in files) {
      final ext = _extension(file.name);
      if (!allowedExtensions.contains(ext)) {
        return '${file.name}: use JPEG, PNG, WEBP, HEIC, GIF, MP4, MOV or PDF.';
      }
      final size = file.bytes?.length ?? 0;
      if (size <= 0) return '${file.name}: the file is empty.';
      if (file.isVideo) {
        if (size > maxVideoBytes) {
          return '${file.name}: each video must be 200 MB or less.';
        }
      } else if (size > maxFileBytes) {
        return '${file.name}: each file must be 10 MB or less.';
      }
    }
    return null;
  }

  Future<ClaimsResult<Claim>> uploadFiles({
    required String claimId,
    required List<ClaimAttachment> files,
    int alreadyAttached = 0,
  }) async {
    final invalid = validateFiles(files, alreadyAttached: alreadyAttached);
    if (invalid != null) {
      return ClaimsResult(success: false, error: invalid);
    }

    final result = await _request(
      () async {
        final token = await _requireToken();
        final request = http.MultipartRequest(
          'POST',
          Uri.parse(
            '${ApiConfig.baseUrl}/claims/${Uri.encodeComponent(claimId)}/attachments',
          ),
        );
        request.headers['Authorization'] = 'Bearer $token';
        request.headers['Accept'] = 'application/json';
        for (final file in files) {
          request.files.add(await _multipartFile(file));
        }
        final streamed = await request.send();
        return http.Response.fromStream(streamed);
      },
      ok: {200, 201},
    );
    if (!result.success) {
      return ClaimsResult(
        success: false,
        error: result.error,
        needsLogin: result.needsLogin,
      );
    }
    final claim = _parseClaim(result.data);
    if (claim == null) return getClaim(claimId);
    _upsert(claim);
    return ClaimsResult(success: true, data: claim);
  }

  Future<ClaimsResult<Claim>> deleteAttachment({
    required String claimId,
    required String attachmentId,
  }) async {
    final result = await _request(
      () async {
        final token = await _requireToken();
        return http.delete(
          Uri.parse(
            '${ApiConfig.baseUrl}/claims/${Uri.encodeComponent(claimId)}/attachments/${Uri.encodeComponent(attachmentId)}',
          ),
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        );
      },
      ok: {200, 204},
    );
    if (!result.success) {
      return ClaimsResult(
        success: false,
        error: result.error,
        needsLogin: result.needsLogin,
      );
    }
    return getClaim(claimId);
  }

  Future<http.MultipartFile> _multipartFile(ClaimAttachment file) async {
    final mime = file.mimeType ?? _mimeFor(file.name);
    final type = MediaType.parse(mime);
    if (file.bytes != null && file.bytes!.isNotEmpty) {
      return http.MultipartFile.fromBytes(
        'files',
        file.bytes!,
        filename: file.name,
        contentType: type,
      );
    }
    final path = file.path;
    if (path != null && path.isNotEmpty) {
      return http.MultipartFile.fromPath(
        'files',
        path,
        filename: file.name,
        contentType: type,
      );
    }
    throw StateError('Missing file data for ${file.name}');
  }

  String _extension(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  String _mimeFor(String name) {
    switch (_extension(name)) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'heic':
        return 'image/heic';
      case 'gif':
        return 'image/gif';
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'pdf':
        return 'application/pdf';
      default:
        return 'application/octet-stream';
    }
  }

  Future<ClaimsResult<String>> attachmentUrl({
    required String claimId,
    required String attachmentId,
  }) async {
    final result = await _request(
      () async {
        final token = await _requireToken();
        return http.get(
          Uri.parse(
            '${ApiConfig.baseUrl}/claims/${Uri.encodeComponent(claimId)}/attachments/${Uri.encodeComponent(attachmentId)}/url',
          ),
          headers: _headers(token),
        );
      },
    );
    if (!result.success) {
      return ClaimsResult(
        success: false,
        error: result.error,
        needsLogin: result.needsLogin,
      );
    }
    final url = _extractUrl(result.data);
    if (url != null && url.isNotEmpty) {
      return ClaimsResult(success: true, data: _absoluteUrl(url));
    }
    final token = _extractToken(result.data);
    if (token != null && token.isNotEmpty) {
      final download = Uri.parse(
        '${ApiConfig.baseUrl}/claims/attachments/${Uri.encodeComponent(attachmentId)}/download',
      ).replace(queryParameters: {'token': token});
      return ClaimsResult(success: true, data: download.toString());
    }
    return const ClaimsResult(success: false, error: 'No download URL');
  }

  String? _extractUrl(Map<String, dynamic>? body) {
    if (body == null) return null;
    final data = body['data'];
    if (data is String) return data;
    if (data is Map) {
      final u = data['url'] ?? data['signedUrl'] ?? data['downloadUrl'];
      if (u is String) return u;
    }
    final u = body['url'] ?? body['signedUrl'] ?? body['downloadUrl'];
    return u is String ? u : null;
  }

  String? _extractToken(Map<String, dynamic>? body) {
    if (body == null) return null;
    final data = body['data'];
    if (data is Map) {
      final token = data['token'] ?? data['signedToken'];
      if (token is String && token.isNotEmpty) return token;
    }
    final token = body['token'] ?? body['signedToken'];
    return token is String && token.isNotEmpty ? token : null;
  }

  String _absoluteUrl(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    if (!url.startsWith('/')) return url;
    final base = ApiConfig.baseUrl;
    final origin = base.endsWith('/api') ? base.substring(0, base.length - 4) : base;
    return '$origin$url';
  }

  Claim? _parseClaim(Map<String, dynamic>? body) {
    if (body == null) return null;
    dynamic data = body['data'] ?? body;
    if (data is Map && data['data'] is Map && data['id'] == null) {
      data = data['data'];
    }
    if (data is! Map) return null;
    return Claim.fromJson(Map<String, dynamic>.from(data));
  }

  void _upsert(Claim claim) {
    final index = _cache.indexWhere((c) => c.id == claim.id);
    if (index >= 0) {
      _cache[index] = claim;
    } else {
      _cache.insert(0, claim);
    }
  }

  Map<String, dynamic> _draftToForm(
    ClaimDraft draft, {
    String? airlineId,
  }) {
    String? n(String v) {
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    // A field hidden by its Yes/No question is not sent, even if it has text.
    String? when(bool? answer, String v) => answer == true ? n(v) : null;

    final map = <String, dynamic>{
      'type': (draft.type ?? ClaimType.incident).name,
      'fullName': draft.fullName.trim(),
      'airline': draft.airline.trim(),
      'email': draft.email.trim(),
      'phone': draft.phone.trim(),
      'date': draft.date == null
          ? null
          : DateFormat('yyyy-MM-dd').format(draft.date!),
      'time': draft.time.trim(),
      'location': draft.location.trim(),
      'insurerClaimNumber': n(draft.insurerClaimNumber),
      'category': n(draft.category),
      'registration': n(draft.registration),
      'aircraftType': n(draft.aircraftType),
      'flightNumber': n(draft.flightNumber),
      'flightPhase': n(draft.flightPhase),
      'description': n(draft.description),
      'estimatedAmount': n(draft.estimatedAmount),
      'damageOccurred': draft.damageOccurred,
      'damageDescription': when(draft.damageOccurred, draft.damageDescription),
      'injuriesOccurred': draft.injuriesOccurred,
      'injuriesText': when(draft.injuriesOccurred, draft.injuriesText),
      'thirdPartyInvolved': draft.thirdPartyInvolved,
      'thirdPartyName': draft.type == ClaimType.majorLoss
          ? when(draft.thirdPartyInvolved, draft.thirdPartyName)
          : n(draft.thirdPartyName),
      'thirdPartyType': n(draft.thirdPartyType),
      'thirdPartyContact': n(draft.thirdPartyContact),
      'theirInsurer': n(draft.theirInsurer),
      'authoritiesNotified': draft.authoritiesNotified,
      'authorityRef': n(draft.authorityRef),
      // Legacy single-person fields, summarised from the affected list.
      'injuredRole': n(draft.affected.isEmpty
          ? draft.injuredRole
          : draft.affected.first.role),
      'numberInjured': n(draft.affected.isEmpty
          ? draft.numberInjured
          : '${draft.affected.length}'),
      'severity': n(draft.affected.isEmpty
          ? draft.severity
          : draft.affected.any((a) => a.fatal)
              ? 'Fatal'
              : draft.affected.any((a) => a.severity == 'Serious')
                  ? 'Serious'
                  : 'Minor'),
      if (draft.affected.isNotEmpty)
        'affectedPeople': [
          for (final a in draft.affected)
            {
              'role': a.role,
              'severity': a.severity,
              if (kNumberInjuredPerAffected) 'numberInjured': a.numberInjured,
            }
        ],
      if (draft.hasInjured || draft.hasFatal)
        'nationalities': [
          if (draft.hasInjured)
            for (final x in draft.injuredNationalities)
              {'status': 'injured', 'nationality': x.nationality, 'quantity': x.quantity},
          if (draft.hasFatal)
            for (final x in draft.fatalNationalities)
              {'status': 'fatal', 'nationality': x.nationality, 'quantity': x.quantity},
        ],
      if (draft.extraAircraft.any((e) => e.isComplete))
        'additionalAircraft': [
          for (final e in draft.extraAircraft.where((e) => e.isComplete))
            {'registration': e.registration.trim(), 'aircraftType': e.aircraftType},
        ],
      'medicalAttention': draft.medicalAttention,
      'hospital': when(draft.medicalAttention, draft.hospital),
      'witnesses': n(draft.witnesses),
      'claimDamage': n(draft.claimDamage),
      'amountClaimed': n(draft.amountClaimed),
      'writtenClaim': draft.writtenClaim,
      'legalAction': draft.legalAction,
      'lawyer': n(draft.lawyer),
      if (airlineId != null && airlineId.isNotEmpty) 'airlineId': airlineId,
    };

    map.removeWhere((key, value) => value == null);
    return map;
  }

  Map<String, String> _headers(String token) => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      };

  Future<String> _requireToken() async {
    final token = await _authService.getAccessToken();
    if (token == null || token.isEmpty) {
      throw const _AuthRequired();
    }
    return token;
  }

  Future<ClaimsResult<Map<String, dynamic>>> _request(
    Future<http.Response> Function() send, {
    Set<int> ok = const {200},
    bool retried = false,
  }) async {
    try {
      final response = await send();
      Map<String, dynamic>? decoded;
      try {
        if (response.body.isNotEmpty) {
          final body = jsonDecode(response.body);
          if (body is Map) decoded = Map<String, dynamic>.from(body);
        }
      } catch (_) {}

      if (ok.contains(response.statusCode)) {
        if (decoded == null) {
          return const ClaimsResult(success: true, data: {});
        }
        if (decoded['success'] == false) {
          return ClaimsResult(
            success: false,
            error: _errorMessage(decoded),
            fieldErrors: _fieldErrors(decoded),
            statusCode: response.statusCode,
          );
        }
        return ClaimsResult(success: true, data: decoded);
      }

      if (response.statusCode == 401 && !retried) {
        final refresh = await _authService.refreshAccessToken();
        if (refresh['success'] == true) {
          return await _request(send, ok: ok, retried: true);
        }
        return const ClaimsResult(
          success: false,
          error: 'Session expired. Please log in again.',
          needsLogin: true,
        );
      }

      return ClaimsResult(
        success: false,
        error: _errorMessage(decoded) ??
            'Could not complete the request (${response.statusCode}).',
        needsLogin: response.statusCode == 401,
        statusCode: response.statusCode,
        fieldErrors: _fieldErrors(decoded),
      );
    } on _AuthRequired {
      return const ClaimsResult(
        success: false,
        error: 'Please log in to continue.',
        needsLogin: true,
      );
    } on http.ClientException catch (e) {
      debugPrint('Claims request failed: $e');
      return const ClaimsResult(
        success: false,
        error:
            'We could not connect. Check your internet connection and try again.',
      );
    } catch (e) {
      debugPrint('Claims request failed: $e');
      return const ClaimsResult(
        success: false,
        error: 'Something went wrong. Please try again.',
      );
    }
  }

  Map<String, String> _fieldErrors(Map<String, dynamic>? body) {
    if (body == null) return const {};
    final errors = body['errors'];
    if (errors is Map) {
      return errors.map((k, v) => MapEntry('$k', v.toString()));
    }
    return const {};
  }

  String? _errorMessage(Map<String, dynamic>? body) {
    if (body == null) return null;
    final error = body['error'];
    if (error is String && error.isNotEmpty) return error;
    final details = body['details'];
    if (details is List && details.isNotEmpty) {
      return details.map((e) => e.toString()).join('\n');
    }
    final message = body['message'];
    if (message is String && message.isNotEmpty) return message;
    final errors = _fieldErrors(body);
    if (errors.isNotEmpty) {
      return errors.values.join('\n');
    }
    return null;
  }
}

extension on ClaimsResult<Map<String, dynamic>> {
  ClaimsResult<bool> copyWith({bool? data}) {
    return ClaimsResult(
      success: success,
      data: data,
      error: error,
      needsLogin: needsLogin,
      fieldErrors: fieldErrors,
    );
  }
}

class _AuthRequired implements Exception {
  const _AuthRequired();
}
