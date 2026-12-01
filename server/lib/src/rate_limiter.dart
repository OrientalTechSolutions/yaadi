/// Allows [limit] reads per client in any rolling [window].
///
/// Kept in memory, so each server instance counts on its own and a restart
/// forgets. That is enough to stop one phone or script from spending the API
/// credit; real per-user limits come with app attestation.
class RateLimiter {
  RateLimiter({
    required this.limit,
    this.window = const Duration(hours: 1),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int limit;
  final Duration window;
  final DateTime Function() _clock;
  final _hits = <String, List<DateTime>>{};

  /// Records a read for [client] and returns true, or returns false without
  /// recording when the client is over the limit.
  bool allow(String client) {
    final now = _clock();
    final cutoff = now.subtract(window);

    // Forget clients that have been quiet for a whole window, so the map
    // cannot grow without bound.
    _hits.removeWhere((_, times) => times.last.isBefore(cutoff));

    final times = _hits.putIfAbsent(client, () => []);
    times.removeWhere((time) => time.isBefore(cutoff));
    if (times.length >= limit) return false;
    times.add(now);
    return true;
  }
}
