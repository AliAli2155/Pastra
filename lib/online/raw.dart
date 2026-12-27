/// Reads values other players wrote into the database. Any of them can be
/// missing or of another type (an old version, or somebody trying to break
/// the game): then the fallback, never an exception that takes everybody's
/// list down with it.
library;

Map<String, dynamic>? rawMap(Object? v) => v is Map ? v.map((k, x) => MapEntry('$k', x)) : null;

int rawInt(Object? v, [int fallback = 0]) => v is num && v.isFinite ? v.toInt() : fallback;

String rawText(Object? v, [String fallback = '']) => v is String ? v : fallback;
