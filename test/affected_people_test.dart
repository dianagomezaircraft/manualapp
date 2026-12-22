import 'package:flutter_test/flutter_test.dart';

import 'package:arts_claims_app/models/claim.dart';

const roles = ['Passenger', 'Crew', 'Ground staff', 'Third party'];

void main() {
  test('AC1/AC2: no forms until counts; then one form per injured/fatal', () {
    final d = ClaimDraft();
    d.syncAffected(roles);
    expect(d.affected, isEmpty); // counts come first, nothing to fill yet

    d.injuredCounts['Passenger'] = 2;
    d.fatalCounts['Crew'] = 1;
    d.syncAffected(roles);
    expect(d.affected.length, 3);
    expect(d.affected.where((a) => a.fatal).single.severity, 'Fatal');
  });

  test('changing counts keeps typed data and drops surplus forms', () {
    final d = ClaimDraft()..injuredCounts['Passenger'] = 2;
    d.syncAffected(roles);
    d.affected[0].nationality = 'CO';
    d.affected[1].nationality = 'US';

    d.injuredCounts['Passenger'] = 1;
    d.syncAffected(roles);
    expect(d.affected.single.nationality, 'CO');

    d.injuredCounts['Passenger'] = 3;
    d.syncAffected(roles);
    expect(d.affected.map((a) => a.nationality), ['CO', '', '']);

    d.injuredCounts.clear(); // back to 0
    d.syncAffected(roles);
    expect(d.affected, isEmpty);
  });

  test('required fields', () {
    final p = AffectedPerson(role: 'Crew', fatal: false);
    expect(p.isComplete, isFalse);
    p.nationality = 'CO';
    expect(p.isComplete, isFalse); // severity missing
    p.severity = 'Minor';
    expect(p.isComplete, isTrue);
  });
}
