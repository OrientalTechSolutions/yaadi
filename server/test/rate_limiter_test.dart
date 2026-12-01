import 'package:test/test.dart';
import 'package:yaadi_reader/yaadi_reader.dart';

void main() {
  test('allows the limit in a rolling hour, then frees up', () {
    var now = DateTime.utc(2026, 12, 1, 10);
    final limiter = RateLimiter(limit: 2, clock: () => now);

    expect(limiter.allow('a'), isTrue);
    now = now.add(const Duration(minutes: 30));
    expect(limiter.allow('a'), isTrue);
    expect(limiter.allow('a'), isFalse);

    // The first read leaves the window after an hour.
    now = now.add(const Duration(minutes: 31));
    expect(limiter.allow('a'), isTrue);
    expect(limiter.allow('a'), isFalse);
  });

  test('a refused read does not count', () {
    var now = DateTime.utc(2026, 12, 1, 10);
    final limiter = RateLimiter(limit: 1, clock: () => now);
    expect(limiter.allow('a'), isTrue);
    for (var i = 0; i < 5; i++) {
      expect(limiter.allow('a'), isFalse);
    }
    now = now.add(const Duration(hours: 1, seconds: 1));
    expect(limiter.allow('a'), isTrue);
  });

  test('clients are counted apart', () {
    final limiter = RateLimiter(limit: 1);
    expect(limiter.allow('a'), isTrue);
    expect(limiter.allow('b'), isTrue);
    expect(limiter.allow('a'), isFalse);
  });
}
