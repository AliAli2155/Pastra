import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/online/claims.dart';

/// A player holds at most two rooms and two player codes at a time (the
/// database refuses more: nobody can take all the four-digit codes).
void main() {
  const slots = <String>['r1', 'r2'];

  test('a new player takes the first slot', () {
    expect(Claims.pick(slots, const <String, Held>{}), (slot: 'r1', drop: null));
  });

  test('a slot whose room is gone (or somebody else\'s) is free', () {
    expect(
      Claims.pick(slots, const <String, Held>{'r1': Held('1111', since: 5), 'r2': Held('2222')}),
      (slot: 'r2', drop: null),
    );
    expect(Claims.pick(slots, const <String, Held>{'r1': Held('1111'), 'r2': Held('2222', since: 5)}), (slot: 'r1', drop: null));
  });

  test('with both taken the older one goes (a rematch still needs the newer one)', () {
    expect(
      Claims.pick(slots, const <String, Held>{'r1': Held('1111', since: 9), 'r2': Held('2222', since: 5)}),
      (slot: 'r2', drop: '2222'),
    );
  });
}
