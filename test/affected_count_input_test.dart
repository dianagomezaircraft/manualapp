import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/widgets/claims/claims_widgets.dart';

/// B02: the Injured / Fatal count only accepts whole numbers and is never
/// above the limit, so the field always matches the forms that are built.
void main() {
  const formatter = AffectedCountFormatter();
  String type(String text) => formatter
      .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text))
      .text;

  test('letters, signs and decimals are dropped', () {
    expect(type('2a'), '2');
    expect(type('-2'), '2');
    expect(type('-2a.5'), '25');
    expect(type('abc'), '');
    expect(type('1.5'), '15');
  });

  test('leading zeros are removed, 0 stays 0, empty stays empty', () {
    expect(type('007'), '7');
    expect(type('0'), '0');
    expect(type(''), '');
  });

  test('a value above the limit is cut to the limit', () {
    expect(type('99999'), '$kMaxAffectedPerRole');
    expect(type('$kMaxAffectedPerRole'), '$kMaxAffectedPerRole');
    expect(type('${kMaxAffectedPerRole - 1}'), '${kMaxAffectedPerRole - 1}');
    expect(type('123456789012345'), '$kMaxAffectedPerRole');
  });

  test('syncAffected builds one form per person up to the limit', () {
    final d = ClaimDraft()
      ..hasInjured = true
      ..injuredCounts['Passenger'] = 120
      ..hasFatal = true
      ..fatalCounts['Crew'] = 3;
    d.syncAffected(const ['Passenger', 'Crew']);
    expect(d.affected.where((a) => !a.fatal).length, 120);
    expect(d.affected.where((a) => a.fatal && a.role == 'Crew').length, 3);
  });
}
