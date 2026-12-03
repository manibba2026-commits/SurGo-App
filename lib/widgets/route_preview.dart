import 'package:flutter/material.dart';

import '../data/db_models.dart';
import '../theme/app_colors.dart';
import 'surgo_map.dart';

/// A compact, non-interactive map that shows the route for a booking.
///
/// The full-screen maps use the same [SurgoMap] surface. This wrapper exists so
/// every card — ride, rental, or Pasuyo — renders the same way: the passenger's
/// pickup → destination route stays blue, while a green line (when
/// [helperPoint] is supplied) connects the pickup to the rider or helper.
class SbRoutePreview extends StatelessWidget {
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

  /// Optional rider/helper position. When present, a green line is drawn from
  /// [start] to this point without replacing the blue trip route.
  final MapPoint? helperPoint;
  final String helperLabel;
  final String helperSubtitle;

  /// Overrides the default. On phone-sized web builds this is normally true,
  /// so a card does not add a second MapLibre/WebGL surface next to the
  /// full-screen map.
  final bool? lightweight;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.success : SurgoMap.defaultRouteColor;
    final points = route.length >= 2 ? route : [start, end];
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SurgoMap(
        height: height,
        borderRadius: BorderRadius.circular(14),
        interactive: false,
        showUserLocation: false,
        initialZoom: 13.5,
        cameraPadding: const EdgeInsets.fromLTRB(18, 26, 18, 26),
        lightweight: lightweight ?? surgoUseLightweightPreviews,
        route: points,
        routeIsEstimate: route.length < 2,
        routeColor: color,
        secondaryRoute: helperPoint == null ? const [] : [start, helperPoint!],
        secondaryRouteColor: AppColors.success,
        markers: [
          SurgoMapMarker(
            id: 'route-start',
            position: start,
            icon: Icons.trip_origin,
            title: startLabel,
            subtitle: 'Pickup point',
            color: color,
          ),
          SurgoMapMarker(
            id: 'route-end',
            position: end,
            icon: Icons.place,
            title: endLabel,
            subtitle: 'Destination',
            color: color,
          ),
          if (helperPoint != null)
            SurgoMapMarker(
              id: 'route-helper',
              position: helperPoint!,
              icon: Icons.two_wheeler,
              title: helperLabel,
              subtitle: helperSubtitle,
              color: AppColors.success,
            ),
        ],
      ),
    );
  }
}
