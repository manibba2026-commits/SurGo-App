import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/db_models.dart';
import '../repositories/repository_failure.dart';
import 'geoapify_service.dart';

/// A secondary road link on a map, such as the rider/helper connection to the
/// pickup point.
///
/// [RideRouting] already owns the request lifecycle. This wrapper adds the two
/// things a live link needs: a movement threshold so GPS updates do not turn
/// into a request storm, and a short cache so the old road geometry stays on
/// screen while the next one is loading.
class RoutedLink extends ChangeNotifier {
  RoutedLink({
    GeoapifyService? service,
    this.minMoveMeters = 60,
    this.refreshAfter = const Duration(minutes: 2),
  }) : _routing = RideRouting(service: service) {
    _routing.addListener(_forward);
  }

  final RideRouting _routing;

  /// Re-route only after the start or end has moved at least this far.
  final double minMoveMeters;

  /// Re-route at least this often while the link is active.
  final Duration refreshAfter;

  MapPoint? _start;
  MapPoint? _end;
  DateTime? _requestedAt;
  List<MapPoint> _points = const [];
  RepositoryFailure? _failure;

  /// The latest road geometry. The previous geometry is kept while a new route
  /// is loading, so the green line does not blink on every rider update.
  List<MapPoint> get points => _points;

  bool get hasRoute => _points.length >= 2;
  bool get loading => _routing.loading;
  RepositoryFailure? get failure => _failure;

  /// Updates the link target, throttled by [minMoveMeters] and [refreshAfter].
  void sync({
    required MapPoint? start,
    required MapPoint? end,
    required bool enabled,
  }) {
    if (!enabled ||
        start == null ||
        end == null ||
        _distance(start, end) < 12) {
      _clear();
      return;
    }

    final moved =
        _start == null ||
        _end == null ||
        _distance(_start!, start) >= minMoveMeters ||
        _distance(_end!, end) >= minMoveMeters;
    final stale =
        _requestedAt == null ||
        DateTime.now().difference(_requestedAt!) >= refreshAfter;
    // A failed first/refresh attempt is retried after a short pause rather than
    // waiting for the rider to move another 60 m.
    final retryAfterFailure =
        _failure != null &&
        !_routing.loading &&
        (_requestedAt == null ||
            DateTime.now().difference(_requestedAt!) >=
                const Duration(seconds: 20));
    if (!moved && !stale && !retryAfterFailure) return;

    _start = start;
    _end = end;
    _requestedAt = DateTime.now();
    _failure = null;
    _routing.sync(
      start: start,
      end: end,
      enabled: true,
      retry: stale || retryAfterFailure,
    );
  }

  void _clear() {
    if (_start == null && _end == null && _points.isEmpty) return;
    _start = null;
    _end = null;
    _requestedAt = null;
    _points = const [];
    _failure = null;
    _routing.sync(start: null, end: null, enabled: false);
    notifyListeners();
  }

  void _forward() {
    final route = _routing.route;
    if (route != null) _points = route.points;
    _failure = _routing.failure;
    notifyListeners();
  }

  @override
  void dispose() {
    _routing.removeListener(_forward);
    _routing.dispose();
    super.dispose();
  }

  static double _distance(MapPoint a, MapPoint b) {
    const radius = 6371000.0;
    const toRadians = math.pi / 180;
    final dLat = (b.latitude - a.latitude) * toRadians;
    final dLng = (b.longitude - a.longitude) * toRadians;
    final h =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(a.latitude * toRadians) *
            math.cos(b.latitude * toRadians) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return 2 * radius * math.asin(math.min(1, math.sqrt(h)));
  }
}
