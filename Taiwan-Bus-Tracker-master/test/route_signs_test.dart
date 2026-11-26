import 'package:flutter_test/flutter_test.dart';
import 'package:taiwan_bus_tracker/services/trip_planner.dart';
import 'package:taiwan_bus_tracker/sign/route_signs.dart';
import 'package:taiwan_bus_tracker/sign/sign_lexicon.dart';
import 'package:taiwan_bus_tracker/sign/vrm_avatar_view.dart';
import 'package:taiwan_bus_tracker/utils/app_strings.dart';

void main() {
  test('destination is pulled out of a request', () {
    expect(RouteSigns.destinationFrom('how do i get to fengjia night market'),
        'fengjia night market');
    expect(RouteSigns.destinationFrom('i wanna go 2 taichung station plz'),
        'taichung station');
    expect(RouteSigns.destinationFrom('我要去逢甲夜市'), '逢甲夜市');
    expect(RouteSigns.destinationFrom('台中車站怎麼去？'), '台中車站');
  });

  test('a trip becomes walk / take bus / get off steps with signs', () {
    const plan = TripPlan(
      destination: '逢甲大學',
      address: '',
      distanceKm: 3,
      totalMinutes: 25,
      steps: [
        TripStep.walk(meters: 189, minutes: 3, toStop: '福星路'),
        TripStep.bus(
            line: '25', headsign: '愛買', fromStop: '福星路', toStop: '逢甲',
            numStops: 6, minutes: 12, liveEtaMins: 4),
        TripStep.walk(meters: 120, minutes: 2),
      ],
    );
    final steps = RouteSigns.steps(plan, AppLanguage.en);
    expect(steps.map((s) => s.title),
        ['Walk 189 m → 福星路', 'Take bus 25', 'Get off at 逢甲', 'Walk 120 m → 逢甲大學']);
    expect(steps[0].tokens.map((t) => t.gloss),
        ['WALK', 'D3', 'MINUTE', 'WRITE', 'STOP']);
    expect(steps[1].tokens.map((t) => t.gloss),
        ['BUS', 'ARRIVE', 'D4', 'MINUTE', 'GET-ON', 'BUS', 'D2', 'D5']);
    expect(steps[2].tokens.map((t) => t.gloss), ['D6', 'STOP', 'GET-OFF', 'WRITE']);
    // Every sign exists, so the 3D avatar can play all of them.
    for (final s in steps) {
      for (final t in s.tokens) {
        expect(kSigns.containsKey(t.gloss), isTrue, reason: t.gloss);
      }
    }
  });

  test('3D avatar timeline: 26 numbers per hand, one span per sign', () {
    final json = vrmTimeline(const [SignToken('HELLO', 'Hello'), SignToken('BUS', 'Bus')]);
    final keys = json['keys'] as List;
    for (final k in keys) {
      expect((k['r'] as List).length, 26);
      expect((k['l'] as List).length, 26);
      expect((k['r'] as List).every((v) => (v as double).isFinite), isTrue);
    }
    expect((json['spans'] as List).map((s) => (s as List)[2]), ['HELLO', 'BUS']);
  });
}
