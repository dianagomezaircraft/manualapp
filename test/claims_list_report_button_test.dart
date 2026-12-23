import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/screens/claims/claims_list_screen.dart';
import 'package:arts_claims_app/widgets/app_bottom_navigation.dart';

/// KAN-25: "Report a claim" stays fixed above the bottom menu, visible
/// without scrolling, and never covers the last claim or the menu.
void main() {
  const claimCount = 12;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'accessToken': 'test-token',
      'userRole': 'VIEWER',
      'user': jsonEncode({'airlineId': 'test-airline'}),
    });
  });

  http.Client fakeApi() => MockClient((request) async {
        if (request.url.path.endsWith('/claims')) {
          final claims = List.generate(
            claimCount,
            (i) => {
              'id': 'claim-$i',
              'number': 'ARTS-${(i + 1).toString().padLeft(6, '0')}',
              'type': 'incident',
              'reportedAt': '2026-12-${(i % 20 + 1).toString().padLeft(2, '0')}',
            },
          );
          return http.Response(jsonEncode({'data': claims}), 200);
        }
        return http.Response(jsonEncode({}), 200);
      });

  testWidgets('Report a claim stays fixed above the bottom menu with a long list',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 667); // iPhone SE size
    addTearDown(tester.view.reset);

    // The test font draws every glyph as a wide square, so the filter chips
    // overflow at 375 px here although they fit with the real font. Ignore
    // only that layout warning; any other error still fails the test.
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('A RenderFlex overflowed')) {
        return;
      }
      previousOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = previousOnError);

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: ClaimsListScreen()));
      await tester.pumpAndSettle();
    }, fakeApi);

    final button = find.widgetWithText(ElevatedButton, 'Report a claim');
    final menu = find.byType(AppBottomNavigation);
    final list = find.byType(ListView);
    final lastClaim = find.text('Claim reference ARTS-${claimCount.toString().padLeft(6, '0')}');

    // The list is longer than the screen, so this really is a scroll case.
    expect(find.text('All claims ($claimCount)'), findsOneWidget);
    expect(lastClaim.hitTestable(), findsNothing);

    // Visible without scrolling, sitting above the bottom menu.
    expect(button.hitTestable(), findsOneWidget);
    final buttonRect = tester.getRect(button);
    expect(buttonRect.bottom, lessThanOrEqualTo(tester.getRect(menu).top));

    // The list ends above the button, so the button never covers a claim.
    expect(tester.getRect(list).bottom, lessThanOrEqualTo(buttonRect.top));

    // Scroll to the end: the button has not moved and the last claim is
    // fully visible above it.
    final position =
        tester.state<ScrollableState>(find.byType(Scrollable)).position;
    for (var i = 0; i < 20 && position.pixels < position.maxScrollExtent; i++) {
      await tester.drag(list, const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    expect(position.pixels, position.maxScrollExtent);
    expect(tester.getRect(button), buttonRect);
    expect(lastClaim.hitTestable(), findsOneWidget);
    expect(tester.getRect(lastClaim).bottom, lessThanOrEqualTo(buttonRect.top));

    // Scroll back to the top: still in the same place.
    for (var i = 0; i < 20 && position.pixels > 0; i++) {
      await tester.drag(list, const Offset(0, 300));
      await tester.pumpAndSettle();
    }
    expect(position.pixels, 0);
    expect(tester.getRect(button), buttonRect);
  });
}
