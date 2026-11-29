import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

@immutable
class NearbyHospital {
  final String name;
  final String type;
  final double lat;
  final double lng;
  final double distanceKm;
  final String? address;
  final String? phone;
  final bool emergency;

  const NearbyHospital({
    required this.name,
    required this.type,
    required this.lat,
    required this.lng,
    required this.distanceKm,
    this.address,
    this.phone,
    this.emergency = false,
  });
}

@immutable
class HospitalSearchResult {
  final Position position;
  final List<NearbyHospital> hospitals;
  final String? warning;

  const HospitalSearchResult({
    required this.position,
    required this.hospitals,
    this.warning,
  });
}

/// Real-time GPS + OpenStreetMap Overpass emergency hospital & clinic finder,
/// with Google Maps fallback for instant turn-by-turn directions.
class HospitalLocatorService {
  HospitalLocatorService._();

  static Future<Position> getCurrentPosition() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      throw Exception('Location services are disabled. Please enable GPS.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception('Location permission denied. Allow location access or open Google Maps.');
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 10),
      ),
    );
  }

  static Future<HospitalSearchResult> findNearbyHospitals({
    int radiusMeters = 10000,
  }) async {
    final pos = await getCurrentPosition();
    final query = '[out:json][timeout:10];('
        'node["amenity"="hospital"](around:$radiusMeters,${pos.latitude},${pos.longitude});'
        'way["amenity"="hospital"](around:$radiusMeters,${pos.latitude},${pos.longitude});'
        'node["amenity"="clinic"](around:$radiusMeters,${pos.latitude},${pos.longitude});'
        ');out center 25;';

    try {
      final resp = await http
          .post(
            Uri.parse('https://overpass-api.de/api/interpreter'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {'data': query},
          )
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode != 200) {
        return HospitalSearchResult(
          position: pos,
          hospitals: const [],
          warning: 'Live directory unavailable (HTTP ${resp.statusCode}). Use Google Maps below.',
        );
      }

      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final elements = (decoded['elements'] as List?) ?? const [];
      final seen = <String>{};
      final results = <NearbyHospital>[];

      for (final raw in elements) {
        if (raw is! Map<String, dynamic>) continue;
        final tags = (raw['tags'] as Map?)?.cast<String, dynamic>() ?? const {};
        final name = (tags['name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final center = raw['center'] as Map?;
        final lat = _toDouble(raw['lat'] ?? center?['lat']);
        final lng = _toDouble(raw['lon'] ?? center?['lon']);
        if (lat == null || lng == null) continue;

        final key = '${name.toLowerCase()}_${lat.toStringAsFixed(3)}';
        if (!seen.add(key)) continue;

        final dist = _haversineKm(pos.latitude, pos.longitude, lat, lng);
        final street = [
          tags['addr:street']?.toString(),
          tags['addr:city']?.toString(),
        ].where((s) => s != null && s.isNotEmpty).join(', ');
        final phone = (tags['phone'] ?? tags['contact:phone'])?.toString().trim();
        final amenity = (tags['amenity'] ?? 'hospital').toString();
        final isEmergency = tags['emergency']?.toString().toLowerCase() == 'yes' ||
            amenity == 'hospital';

        results.add(NearbyHospital(
          name: name,
          type: amenity == 'hospital' ? 'Hospital' : 'Clinic',
          lat: lat,
          lng: lng,
          distanceKm: dist,
          address: street.isEmpty ? null : street,
          phone: (phone != null && phone.isNotEmpty) ? phone : null,
          emergency: isEmergency,
        ));
      }

      results.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      return HospitalSearchResult(
        position: pos,
        hospitals: results.take(15).toList(),
      );
    } catch (e) {
      debugPrint('[HospitalLocator] Overpass failed: $e');
      return HospitalSearchResult(
        position: pos,
        hospitals: const [],
        warning: 'Could not load live hospital directory. Tap "Open in Google Maps" below.',
      );
    }
  }

  static Future<bool> openDirections(double lat, double lng, {String? label}) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<bool> openGoogleMapsSearch({Position? position}) async {
    final uri = position != null
        ? Uri.parse(
            'https://www.google.com/maps/search/emergency+hospital/@${position.latitude},${position.longitude},14z',
          )
        : Uri.parse('https://www.google.com/maps/search/emergency+hospital+near+me');
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static double? _toDouble(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

  static double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) * math.cos(_deg2rad(lat2)) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _deg2rad(double deg) => deg * (math.pi / 180.0);
}
