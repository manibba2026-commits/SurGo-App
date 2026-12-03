import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../data/db_models.dart';
import 'geoapify_service.dart';

/// Reverse geocoding through the public OpenStreetMap Nominatim endpoint.
///
/// The hosted Geoapify function authenticates the caller through Supabase, so
/// demo and other non-hosted builds have no address lookup at all. This service
/// fills that gap: dropping a pin or using the device location should describe
/// the spot with a real address, not only a pair of coordinates.
///
/// Nominatim is a shared community service, so callers should treat a null
/// result as normal and keep the coordinate label as the fallback.
typedef OsmReverseCall = Future<Object?> Function(Uri uri);

class OsmGeocodingService {
  OsmGeocodingService({OsmReverseCall? get}) : _get = get ?? _httpGet;

  final OsmReverseCall _get;

  static const _host = 'nominatim.openstreetmap.org';
  static const _timeout = Duration(seconds: 8);

  /// Nominatim's usage policy asks for an identifying User-Agent. Browsers
  /// forbid scripts from setting it, so it is only sent from native builds.
  static Map<String, String> get _headers => {
    'Accept': 'application/json',
    'Accept-Language': 'en',
    if (!kIsWeb) 'User-Agent': 'SurGo/1.0 (Tandag City mobility app)',
  };

  static Future<Object?> _httpGet(Uri uri) async {
    final response = await http
        .get(uri, headers: _headers)
        .timeout(_timeout);
    if (response.statusCode != 200) return null;
    return jsonDecode(response.body);
  }

  /// The nearest street address to [point], or null when Nominatim has no
  /// match (open water, a newly built road, or a failed request).
  Future<GeoPlace?> reverseGeocode(MapPoint point) async {
    final uri = Uri.https(_host, '/reverse', {
      'format': 'jsonv2',
      'lat': point.latitude.toStringAsFixed(6),
      'lon': point.longitude.toStringAsFixed(6),
      'zoom': '18',
      'addressdetails': '1',
      'accept-language': 'en',
    });
    final data = await _get(uri);
    if (data is! Map) return null;
    final label = data['display_name'];
    if (label is! String || label.trim().isEmpty) return null;
    return GeoPlace(
      id: 'osm:${point.latitude},${point.longitude}',
      label: label.trim(),
      point: point,
    );
  }
}
