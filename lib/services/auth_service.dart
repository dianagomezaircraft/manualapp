import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import 'push_registration_service.dart';

class AuthService {
  // Login
  Future<Map<String, dynamic>> login(String email, String password) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/login'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'email': email,
          'password': password,
        }),
      );

      // print('Response status: ${response.statusCode}');
      // print('Response body: ${response.body}');

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        if (responseData is! Map) {
          return {
            'success': false,
            'error': 'Invalid response: missing tokens',
          };
        }

        final root = Map<String, dynamic>.from(responseData);
        if (root['success'] == false) {
          return {
            'success': false,
            'error': root['error'] ?? 'Login failed',
          };
        }

        // Docs return tokens at the top level. Older responses wrap them in data.
        final data = root['data'] is Map
            ? Map<String, dynamic>.from(root['data'] as Map)
            : root;
        final accessToken = data['accessToken'];
        final refreshToken = data['refreshToken'];

        if (accessToken == null || refreshToken == null) {
          return {
            'success': false,
            'error': root['error'] ?? 'Invalid response: missing tokens',
          };
        }

        await _saveTokens(accessToken, refreshToken);

        var user = data['user'] ?? root['user'];
        user ??= await _fetchCurrentUser(accessToken.toString());
        if (user is Map) {
          await _saveUserData(Map<String, dynamic>.from(user));
        }

        unawaited(PushRegistrationService.instance.sessionStarted());

        return {
          'success': true,
          'data': {
            ...data,
            if (user is Map) 'user': user,
          },
        };
      } else {
        final error = jsonDecode(response.body);
        return {
          'success': false,
          'error': error['error'] ?? error['message'] ?? 'Login failed',
        };
      }
    } catch (e) {
      // print('Login error: $e');
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }

  // Save tokens to SharedPreferences
  Future<void> _saveTokens(String accessToken, String refreshToken) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('accessToken', accessToken);
    await prefs.setString('refreshToken', refreshToken);
  }

  // Save user data
  Future<void> _saveUserData(Map<String, dynamic> user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user', jsonEncode(user));

    // Build full name from firstName and lastName
    final firstName = user['firstName'] ?? '';
    final lastName = user['lastName'] ?? '';
    final fullName = '$firstName $lastName'.trim();

    await prefs.setString('userName', fullName.isNotEmpty ? fullName : 'User');
    await prefs.setString('userEmail', user['email'] ?? '');
    await prefs.setString('userId', user['id'] ?? '');
    await prefs.setString('userRole', user['role'] ?? '');
  }

  // Get access token
  Future<String?> getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('accessToken');
  }

  // Get refresh token
  Future<String?> getRefreshToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('refreshToken');
  }

  // Get user name
  Future<String> getUserName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('userName') ?? 'User';
  }

  // Get user email
  Future<String> getUserEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('userEmail') ?? '';
  }

  // Get user id
  Future<String> getUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('userId') ?? '';
  }

  // Get user role
  Future<String> getUserRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('userRole') ?? '';
  }

  // Check if logged in
  Future<bool> isLoggedIn() async {
    final token = await getAccessToken();
    return token != null && token.isNotEmpty;
  }

  // Logout. Biometric sessions keep the refresh token locally, so the
  // server session stays valid until the user signs out for real.
  //
  // The phone stops receiving notifications in both cases.
  Future<void> logout() async {
    await PushRegistrationService.instance.sessionEnded();
    final prefs = await SharedPreferences.getInstance();
    final biometricEnabled = prefs.getBool('biometric_enabled') ?? false;
    if (!biometricEnabled) {
      final token = prefs.getString('accessToken');
      if (token != null && token.isNotEmpty) {
        try {
          await http.post(
            Uri.parse('${ApiConfig.baseUrl}/auth/logout'),
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          );
        } catch (_) {}
      }
      await prefs.remove('accessToken');
      await prefs.remove('refreshToken');
    }
    await prefs.remove('user');
    await prefs.remove('userName');
    await prefs.remove('userEmail');
    await prefs.remove('userId');
    await prefs.remove('userRole');
  }

  /// Reloads the signed-in user from GET /api/auth/me and stores it locally.
  Future<Map<String, dynamic>?> refreshCurrentUser() async {
    final token = await getAccessToken();
    if (token == null || token.isEmpty) return null;
    final user = await _fetchCurrentUser(token);
    if (user != null) await _saveUserData(user);
    return user;
  }

  // Get user data
  Future<Map<String, dynamic>?> getUserData() async {
    final prefs = await SharedPreferences.getInstance();
    final userJson = prefs.getString('user');
    if (userJson != null) {
      return jsonDecode(userJson);
    }
    return null;
  }

  Future<Map<String, dynamic>> refreshSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final refreshToken = prefs.getString('refreshToken');

      if (refreshToken == null || refreshToken.isEmpty) {
        return {'success': false, 'error': 'No refresh token available'};
      }

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/refresh'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refreshToken': refreshToken}),
      );

      final responseData = jsonDecode(response.body);
      final data = _tokenPayload(responseData);

      if (response.statusCode == 200 && data != null && data['accessToken'] != null) {
        await prefs.setString('accessToken', data['accessToken'].toString());
        final rotated = data['refreshToken'];
        if (rotated is String && rotated.isNotEmpty) {
          await prefs.setString('refreshToken', rotated);
        }

        if (data['user'] is Map) {
          await _saveUserData(Map<String, dynamic>.from(data['user'] as Map));
        }

        unawaited(PushRegistrationService.instance.sessionStarted());
        return {'success': true};
      } else {
        await prefs.remove('refreshToken');
        await prefs.setBool('has_logged_in_before', false);
        final error = responseData is Map ? responseData['error'] : null;
        return {
          'success': false,
          'error': error ?? 'Session expired'
        };
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // Refresh access token
  Future<Map<String, dynamic>> refreshAccessToken() async {
    try {
      final refreshToken = await getRefreshToken();

      if (refreshToken == null) {
        return {
          'success': false,
          'error': 'No refresh token available',
        };
      }

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/refresh'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'refreshToken': refreshToken,
        }),
      );

      if (response.statusCode == 200) {
        final data = _tokenPayload(jsonDecode(response.body));
        final newAccessToken = data?['accessToken'];

        if (newAccessToken != null) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('accessToken', newAccessToken.toString());
          final rotated = data?['refreshToken'];
          if (rotated is String && rotated.isNotEmpty) {
            await prefs.setString('refreshToken', rotated);
          }

          return {
            'success': true,
            'data': data,
          };
        }
      }

      return {
        'success': false,
        'error': 'Failed to refresh token',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }

  // En lib/services/auth_service.dart, agregar estos métodos:

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/password-reset-request'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': email}),
      );

      final data = response.body.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(json.decode(response.body) as Map);

      if (response.statusCode == 200 && data['success'] != false) {
        return {
          'success': true,
          'message': data['message'],
          'devToken': data['devToken'],
        };
      } else {
        return {
          'success': false,
          'error': data['error'] ?? 'Failed to send reset email',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error. Please try again.',
      };
    }
  }

  Future<Map<String, dynamic>> resetPassword(
      String token, String newPassword) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/password-reset'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'token': token,
          'newPassword': newPassword,
        }),
      );

      final data = response.body.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(json.decode(response.body) as Map);

      if (response.statusCode == 200 && data['success'] != false) {
        return {
          'success': true,
          'message': data['message'],
        };
      } else {
        return {
          'success': false,
          'error': data['error'] ?? 'Failed to reset password',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error. Please try again.',
      };
    }
  }

  /// GET /api/auth/me — documented user payload, or the older {success, data} wrapper.
  Future<Map<String, dynamic>?> _fetchCurrentUser(String accessToken) async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/auth/me'),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Accept': 'application/json',
        },
      );
      if (response.statusCode != 200 || response.body.isEmpty) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      final root = Map<String, dynamic>.from(decoded);
      if (root['success'] == false) return null;
      if (root['data'] is Map) {
        return Map<String, dynamic>.from(root['data'] as Map);
      }
      if (root['id'] != null || root['email'] != null) return root;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Token body from POST /auth/login and POST /auth/refresh.
  Map<String, dynamic>? _tokenPayload(dynamic decoded) {
    if (decoded is! Map) return null;
    final root = Map<String, dynamic>.from(decoded);
    if (root['success'] == false) return null;
    if (root['data'] is Map) {
      return Map<String, dynamic>.from(root['data'] as Map);
    }
    if (root['accessToken'] != null) return root;
    return null;
  }
}
