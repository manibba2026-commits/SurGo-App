import 'package:flutter/material.dart';

import '../data/db_models.dart';
import '../services/routed_link.dart';
import '../theme/app_colors.dart';
import 'surgo_map.dart';

/// A compact, non-interactive map that shows the route for a booking.
///
/// The full-screen maps use the same [SurgoMap] surface. This wrapper exists so
/// every card — ride, rental, or Pasuyo — renders the same way: the passenger's
/// pickup → destination route stays blue, while a green line (when
/// [helperPoint] is supplied) connects the pickup to the rider or helper.
class SbRoutePreview extends StatefulWidget {
  const SbRoutePreview({
    super.key,
    required this.start,
    required this.end,
    this.route = const [],
    this.height = 136,
    this.startLabel = 'Pickup',
    this.endLabel = 'Drop-off',
    this.active = false,
    this.helperPoint,
    this.helperRoute = const [],
    this.routeHelper = true,
    this.helperLabel = 'Rider',
    this.helperSubtitle = 'Last shared position',
    this.lightweight,
  });

  final MapPoint start;
  final MapPoint end;

  /// Road geometry from [RideRouting]. When empty, the map draws a straight
  /// line and marks it as an estimate.
  final List<MapPoint> route;
  final double height;
  final String startLabel;
  final String endLabel;

  /// Reserved for screens that genuinely want the whole preview tinted green.
  /// The default blue is the passenger's trip route; provider links are drawn
  /// separately through [helperPoint].
  final bool active;

  /// Optional rider/helper position. When present, a green road link is drawn
  /// from [start] to this point without replacing the blue trip route.
  final MapPoint? helperPoint;

  /// Optional pre-computed road geometry for the helper link. Callers that
  /// already route the same link on their full-screen map can pass it here so
  /// the preview does not make a second request. When empty, this widget routes
  /// [helperPoint] itself.
  final List<MapPoint> helperRoute;

  /// Set to false when the caller already routes [helperPoint] on its
  /// full-screen map and will supply that geometry through [helperRoute].
  final bool routeHelper;
  final String helperLabel;
  final String helperSubtitle;

  /// Overrides the default. On phone-sized web builds this is normally true,
  /// so a card does not add a second MapLibre/WebGL surface next to the
  /// full-screen map.
  final bool? lightweight;

  @override
  State<SbRoutePreview> createState() => _SbRoutePreviewState();
}

class _SbRoutePreviewState extends State<SbRoutePreview> {
  final RoutedLink _helperLink = RoutedLink();
  String? _helperSignature;

  @override
  void initState() {
    super.initState();
    _helperLink.addListener(_onHelperLinkChanged);
  }

  @override
  void dispose() {
    _helperLink.removeListener(_onHelperLinkChanged);
    _helperLink.dispose();
    super.dispose();
  }

  void _onHelperLinkChanged() {
    if (mounted) setState(() {});
  }

  /// The preview can own the helper route when its caller does not already
  /// route that link. This keeps the Pasuyo card on the same road-following
  /// path as ride matching without duplicating requests there.
  void _syncHelperLink() {
    final helper = widget.helperPoint;
    final useLocalRoute = widget.routeHelper && widget.helperRoute.length < 2;
    final signature = !useLocalRoute || helper == null
        ? 'off'
        : '${widget.start.latitude},${widget.start.longitude}|'
              '${helper.latitude},${helper.longitude}';
    if (signature == _helperSignature) return;
    _helperSignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _helperLink.sync(
        start: widget.start,
        end: widget.helperPoint,
        enabled: useLocalRoute,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    _syncHelperLink();
    final color = widget.active
        ? AppColors.success
        : SurgoMap.defaultRouteColor;
    final points = widget.route.length >= 2
        ? widget.route
        : [widget.start, widget.end];
    final helperLine = widget.helperRoute.length >= 2
        ? widget.helperRoute
        : _helperLink.points;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SurgoMap(
        height: widget.height,
        borderRadius: BorderRadius.circular(14),
        interactive: false,
        showUserLocation: false,
        initialZoom: 13.5,
        cameraPadding: const EdgeInsets.fromLTRB(18, 26, 18, 26),
        lightweight: widget.lightweight ?? surgoUseLightweightPreviews,
        route: points,
        routeIsEstimate: widget.route.length < 2,
        routeColor: color,
        secondaryRoute: helperLine,
        secondaryRouteColor: AppColors.success,
        markers: [
          SurgoMapMarker(
            id: 'route-start',
            position: widget.start,
            icon: Icons.trip_origin,
            title: widget.startLabel,
            subtitle: 'Pickup point',
            color: color,
          ),
          SurgoMapMarker(
            id: 'route-end',
            position: widget.end,
            icon: Icons.place,
            title: widget.endLabel,
            subtitle: 'Destination',
            color: color,
          ),
          if (widget.helperPoint != null)
            SurgoMapMarker(
              id: 'route-helper',
              position: widget.helperPoint!,
              icon: Icons.two_wheeler,
              title: widget.helperLabel,
              subtitle: widget.helperSubtitle,
              color: AppColors.success,
            ),
        ],
      ),
    );
  }
}
