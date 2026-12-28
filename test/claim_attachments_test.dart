import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/services/claims_service.dart';

/// B06: a rejected video must not drop the other attachments, and a video
/// must never be drawn as a broken image.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'accessToken': 'test-token',
      'userRole': 'VIEWER',
      'user': jsonEncode({'airlineId': 'test-airline'}),
    });
  });

  ClaimAttachment file(String name, {bool photo = true}) => ClaimAttachment(
        name: name,
        sizeLabel: '1 KB',
        isPhoto: photo,
        bytes: const [1, 2, 3, 4],
      );

  test('isVideo is true only for mp4 / mov', () {
    expect(file('clip.MP4').isVideo, isTrue);
    expect(file('clip.mov').isVideo, isTrue);
    expect(file('photo.jpg').isVideo, isFalse);
    expect(file('doc.pdf').isVideo, isFalse);
  });

  test('server rejecting the MP4 still saves the two images', () async {
    final uploadedNames = <String>[];
    var posts = 0;
    final client = MockClient((request) async {
      if (request.method == 'POST' && request.url.path.endsWith('/attachments')) {
        posts++;
        final body = request.body;
        if (body.contains('video.mp4')) {
          return http.Response(jsonEncode({'message': 'Unsupported format'}), 415);
        }
        if (body.contains('a.jpg')) uploadedNames.add('a.jpg');
        if (body.contains('b.png')) uploadedNames.add('b.png');
        return http.Response(jsonEncode({'data': {'id': 'c1', 'number': 'IN-2026-001'}}), 201);
      }
      return http.Response(jsonEncode({}), 200);
    });

    ClaimsResult<Claim>? result;
    await http.runWithClient(() async {
      for (final f in [file('a.jpg'), file('video.mp4'), file('b.png')]) {
        final r = await ClaimsService.instance.uploadFiles(claimId: 'c1', files: [f]);
        if (f.name == 'video.mp4') result = r;
      }
    }, () => client);

    expect(posts, 3, reason: 'one request per file');
    expect(uploadedNames, ['a.jpg', 'b.png']);
    expect(result!.success, isFalse);
  });

  test('videos may be up to 200 MB, other files stay at 10 MB', () {
    ClaimAttachment sized(String name, int bytes) => ClaimAttachment(
          name: name,
          sizeLabel: '',
          bytes: Uint8List(bytes),
        );
    final svc = ClaimsService.instance;
    const mb = 1024 * 1024;
    expect(svc.validateFiles([sized('clip.mp4', 50 * mb)]), isNull);
    expect(svc.validateFiles([sized('clip.mov', 200 * mb)]), isNull);
    expect(svc.validateFiles([sized('clip.mp4', 200 * mb + 1)]),
        contains('200 MB'));
    expect(svc.validateFiles([sized('photo.jpg', 11 * mb)]),
        contains('10 MB'));
    expect(svc.validateFiles([sized('doc.pdf', 11 * mb)]), contains('10 MB'));
  });
}
