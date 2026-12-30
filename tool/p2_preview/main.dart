// Herramienta de evidencia (NO es parte del app). Arranca el app real con un
// backend simulado para poder capturar pantallas sin tocar producción:
//   flutter build web -t tool/p2_preview/main.dart
import 'dart:convert';

import 'package:arts_claims_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _claim(String id, String number, String type,
        {String status = 'OPEN'}) =>
    {
      'id': id,
      'number': number,
      'type': type,
      'status': status,
      'reportedAt': '2026-12-21T15:00:00Z',
      'lossDate': '2026-12-20',
      'registration': 'N123AB',
      'aircraftType': 'Airbus A320',
      'location': 'Bogota, Colombia',
      'description': 'Ground collision during pushback.',
      'reporterName': 'Noah Smith',
      'reporterEmail': 'noah@example.com',
      'events': [
        {'status': 'OPEN', 'title': 'Claim received', 'createdAt': '2026-12-21T15:00:00Z'},
      ],
      'attachments': [],
    };

Future<http.Response> _handle(http.BaseRequest r) async {
  final p = r.url.path;
  debugPrint('MOCK ${r.method} ${r.url}');
  http.Response j(Object body, [int code = 200]) => http.Response(
      jsonEncode(body), code,
      headers: {'content-type': 'application/json'});
  if (p.endsWith('/feature-flags/claims')) {
    return j({'success': true, 'data': {'enabled': true}});
  }
  if (p.endsWith('/claims/types')) {
    // Orden intencionalmente alterado: el app debe ordenarlo.
    return j({'success': true, 'data': ['incident', 'majorLoss', 'injuries', 'liability']});
  }
  if (r.method == 'POST' && p.endsWith('/claims')) {
    return j({'success': true, 'data': _claim('c6', 'ARTS-000006', 'liability')}, 201);
  }
  if (r.method == 'GET' && p.endsWith('/claims')) {
    return j({
      'success': true,
      'data': [
        _claim('c1', 'ARTS-000001', 'liability'),
        _claim('c2', 'ARTS-000002', 'incident', status: 'IN_REVIEW'),
        _claim('c3', 'ARTS-000003', 'majorLoss', status: 'RESOLVED'),
      ],
    });
  }
  final m = RegExp(r'/claims/([^/]+)$').firstMatch(p);
  if (r.method == 'GET' && m != null) {
    return j({'success': true, 'data': _claim(m.group(1)!, 'ARTS-000001', 'liability')});
  }
  if (p.contains('/attachments')) {
    return j({'success': true, 'data': _claim('c6', 'ARTS-000006', 'liability')});
  }
  if (p.endsWith('/airlines')) return j({'success': true, 'data': []});
  return j({'success': false, 'message': 'not mocked: $p'}, 404);
}

Future<void> main() async {
  // Todo (incluido el binding) dentro de la zona del cliente falso, para que
  // también los eventos de toque usen el backend simulado.
  debugPrint('PREVIEW main start');
  await http.runWithClient(() async {
   try {
    WidgetsFlutterBinding.ensureInitialized();
    SemanticsBinding.instance.ensureSemantics();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('accessToken', 'preview-token');
    await prefs.setString('userName', 'Noah Smith');
    await prefs.setString('userEmail', 'noah@example.com');
    await prefs.setString('userRole', 'USER');
    await prefs.setString(
        'user',
        jsonEncode({
          'id': 'u1',
          'firstName': 'Noah',
          'lastName': 'Smith',
          'email': 'noah@example.com',
          'airlineId': 'a1',
          'airline': {'id': 'a1', 'name': 'Demo Air', 'code': 'DA'},
        }));
    runApp(const ARTSClaimsApp());
   } catch (e, st) { debugPrint('PREVIEW ERR $e $st'); }
  }, () => MockClient((r) => _handle(r)));
}
