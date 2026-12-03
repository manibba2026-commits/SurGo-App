import 'package:flutter/widgets.dart';

/// Tracks the route on top of the root navigator so a live MapLibre surface can
/// release its WebGL context while a full-screen page completely covers it.
///
/// iOS Safari gives a tab a tight memory budget. Keeping the booking,
/// matching, and picker maps alive at the same time was enough to make the tab
/// reload. Only opaque page routes trigger this; dialogs, marker sheets, and
/// the location picker are non-opaque popup routes, so a map underneath them
/// keeps rendering.
class MapRouteObserver extends NavigatorObserver {
  MapRouteObserver._();

  static final MapRouteObserver instance = MapRouteObserver._();

  /// Incremented whenever [topRoute] changes. Maps listen to this instead of
  /// relying on widget lifecycle callbacks that do not run for an offstage
  /// route.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  Route<dynamic>? _topRoute;

  Route<dynamic>? get topRoute => _topRoute;

  /// True when [route] is hidden by an opaque page route on top of it.
  bool covers(Route<dynamic>? route) {
    final top = _topRoute;
    return top != null &&
        !identical(top, route) &&
        top is PageRoute<dynamic> &&
        top.opaque;
  }

  void _setTopRoute(Route<dynamic>? route) {
    if (identical(_topRoute, route)) return;
    _topRoute = route;
    revision.value++;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _setTopRoute(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _setTopRoute(previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (identical(route, _topRoute)) _setTopRoute(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (identical(oldRoute, _topRoute)) _setTopRoute(newRoute);
  }
}
