import 'package:flutter_test/flutter_test.dart';

import 'package:surgo/data/db_models.dart';
import 'package:surgo/services/geoapify_service.dart';
import 'package:surgo/services/routed_link.dart';

void main() {
  test(
    'routed link throttles small moves and keeps the road geometry',
    () async {
      var calls = 0;
      final service = GeoapifyService(
        invoke: (_, _) async {
          calls++;
          return <String, dynamic>{
            'points': [
              {'latitude': 9.0, 'longitude': 126.0},
              {'latitude': 9.08, 'longitude': 126.2},
            ],
            'distanceMeters': 120.0,
            'durationSeconds': 60.0,
          };
        },
      );
      final link = RoutedLink(
        service: service,
        minMoveMeters: 60,
        refreshAfter: const Duration(hours: 1),
      );
      const start = MapPoint(9.0, 126.0);

      link.sync(start: start, end: const MapPoint(9.08, 126.2), enabled: true);
      await pumpEventQueue();
      expect(calls, 1);
      expect(link.points, hasLength(2));

      // ~33 m: below the movement threshold, so the cached road line stays.
      link.sync(
        start: start,
        end: const MapPoint(9.0803, 126.2),
        enabled: true,
      );
      await pumpEventQueue();
      expect(calls, 1);
      expect(link.points, hasLength(2));

      // ~111 m: enough movement to ask for a fresh road route.
      link.sync(start: start, end: const MapPoint(9.081, 126.2), enabled: true);
      await pumpEventQueue();
      expect(calls, 2);

      link.sync(start: start, end: null, enabled: false);
      await pumpEventQueue();
      expect(link.points, isEmpty);
      link.dispose();
    },
  );
}
