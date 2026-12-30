import 'package:flutter_test/flutter_test.dart';

import 'package:arts_claims_app/models/claim.dart';

const roles = ['Passenger', 'Crew', 'Ground staff', 'Third party'];

void main() {
  test('no forms until counts; then one entry per injured/fatal', () {
    final d = ClaimDraft();
    d.syncAffected(roles);
    expect(d.affected, isEmpty);

    d.injuredCounts['Passenger'] = 2;
    d.fatalCounts['Crew'] = 1;
    d.syncAffected(roles);
    expect(d.affected.length, 3);
    expect(d.affected.where((a) => a.fatal).single.severity, 'Fatal');
    expect(d.injuredTotal, 2);
    expect(d.fatalTotal, 1);
  });

  test('changing counts keeps typed severity and drops surplus', () {
    final d = ClaimDraft()..injuredCounts['Passenger'] = 2;
    d.syncAffected(roles);
    d.affected[0].severity = 'Minor';
    d.affected[1].severity = 'Serious';

    d.injuredCounts['Passenger'] = 1;
    d.syncAffected(roles);
    expect(d.affected.single.severity, 'Minor');

    d.injuredCounts['Passenger'] = 3;
    d.syncAffected(roles);
    expect(d.affected.map((a) => a.severity), ['Minor', '', '']);

    d.injuredCounts.clear();
    d.syncAffected(roles);
    expect(d.affected, isEmpty);
  });

  test('required fields', () {
    final p = AffectedPerson(role: 'Crew', fatal: false);
    expect(p.isComplete, isFalse);
    p.severity = 'Minor';
    expect(p.isComplete, isTrue);
  });

  test('nationality rows add up to the people entered', () {
    final d = ClaimDraft()
      ..injuredCounts['Passenger'] = 3
      ..injuredNationalities.addAll([
        NationalityCount(nationality: 'Colombia', quantity: 2),
        NationalityCount(nationality: 'United States', quantity: 1),
      ]);
    expect(d.injuredNationalityTotal, d.injuredTotal);
    expect(d.injuredNationalities.every((x) => x.isComplete), isTrue);
    expect(NationalityCount().isComplete, isFalse);
  });
}
