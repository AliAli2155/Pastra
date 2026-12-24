import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/online/room_session.dart';

void main() {
  const hour = 3600 * 1000;
  const now = 1000 * hour;

  test('a room more than a day old may be cleared away', () {
    expect(roomIsStale(<String, Object?>{'host': 'a', 'created': now - 26 * hour}, now), isTrue);
  });

  test('a room of today stays, also a closed one', () {
    expect(roomIsStale(<String, Object?>{'host': 'a', 'created': now - 23 * hour}, now), isFalse);
    expect(roomIsStale(<String, Object?>{'host': 'a', 'created': now, 'status': 'closed'}, now), isFalse);
  });

  test('never one whose age is not known (the database refuses it too)', () {
    expect(roomIsStale(<String, Object?>{'host': 'a'}, now), isFalse);
    expect(roomIsStale(<String, Object?>{'host': 'a', 'created': 'x'}, now), isFalse);
    expect(roomIsStale(null, now), isFalse);
  });
}
