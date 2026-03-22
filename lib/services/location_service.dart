import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';

import 'branch_service.dart';
import '../config/office_location.dart';

class LocationCheckResult {
  final Position position;
  final double distanceMeters;
  final bool isInsideOffice;
  final bool isMocked;
  final String branchId;
  final String branchName;
  final double officeLatitude;
  final double officeLongitude;
  final double officeRadiusMeters;

  const LocationCheckResult({
    required this.position,
    required this.distanceMeters,
    required this.isInsideOffice,
    required this.isMocked,
    required this.branchId,
    required this.branchName,
    required this.officeLatitude,
    required this.officeLongitude,
    required this.officeRadiusMeters,
  });
}

class LocationService {
  static Future<Position> _getCurrentPosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location service disabled. GPS on kijiye.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception('Location permission denied.');
    }

    return Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
      timeLimit: const Duration(seconds: 15),
    );
  }

  static Position _webFallbackPosition(BranchProfile branchProfile) {
    return Position(
      latitude: branchProfile.latitude,
      longitude: branchProfile.longitude,
      timestamp: DateTime.now(),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
      isMocked: false,
    );
  }

  static double distanceFromOfficeMeters({
    required double latitude,
    required double longitude,
    double officeLatitude = OfficeLocation.latitude,
    double officeLongitude = OfficeLocation.longitude,
  }) {
    return Geolocator.distanceBetween(
      latitude,
      longitude,
      officeLatitude,
      officeLongitude,
    );
  }

  static double distanceFromOfficeForPosition(
    Position position, {
    double officeLatitude = OfficeLocation.latitude,
    double officeLongitude = OfficeLocation.longitude,
  }) {
    return distanceFromOfficeMeters(
      latitude: position.latitude,
      longitude: position.longitude,
      officeLatitude: officeLatitude,
      officeLongitude: officeLongitude,
    );
  }

  static bool isInsideOfficeByDistance(
    double distanceMeters, {
    double radiusInMeters = OfficeLocation.radiusInMeters,
  }) {
    return distanceMeters <= radiusInMeters;
  }

  static Future<LocationCheckResult> captureCurrentLocation({
    bool blockMockLocation = true,
    BranchProfile? branch,
  }) async {
    final branchProfile = branch ?? await BranchService.fetchMyBranchProfile();

    Position position;
    final usedWebFallback = kIsWeb;
    if (kIsWeb) {
      position = _webFallbackPosition(branchProfile);
    } else {
      position = await _getCurrentPosition();
    }

    final mocked = usedWebFallback ? false : position.isMocked;
    if (blockMockLocation && mocked) {
      throw Exception(
        'Mock/Fake location detect hui hai. Real GPS enable karke try karein.',
      );
    }

    final distance = usedWebFallback
        ? 0.0
        : distanceFromOfficeForPosition(
            position,
            officeLatitude: branchProfile.latitude,
            officeLongitude: branchProfile.longitude,
          );

    return LocationCheckResult(
      position: position,
      distanceMeters: distance,
      isInsideOffice: usedWebFallback
          ? true
          : isInsideOfficeByDistance(
              distance,
              radiusInMeters: branchProfile.radiusInMeters,
            ),
      isMocked: mocked,
      branchId: branchProfile.branchId,
      branchName: branchProfile.name,
      officeLatitude: branchProfile.latitude,
      officeLongitude: branchProfile.longitude,
      officeRadiusMeters: branchProfile.radiusInMeters,
    );
  }

  static Future<LocationCheckResult> verifyOfficeRange({
    bool blockMockLocation = true,
    BranchProfile? branch,
  }) async {
    return captureCurrentLocation(
      blockMockLocation: blockMockLocation,
      branch: branch,
    );
  }

  static Future<bool> isInsideOffice() async {
    final check = await verifyOfficeRange();
    return check.isInsideOffice;
  }
}
