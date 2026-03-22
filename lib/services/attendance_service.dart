import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:geolocator/geolocator.dart';

import 'audit_log_service.dart';
import 'branch_service.dart';
import 'location_service.dart';
import 'selfie_service.dart';
import 'shift_service.dart';

class AttendanceService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static String get _uid => FirebaseAuth.instance.currentUser!.uid;

  static String _todayKey() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DocumentReference<Map<String, dynamic>> get _todayRef {
    return _db.collection('attendance').doc('$_uid-${_todayKey()}');
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> todayStream() {
    return _todayRef.snapshots();
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>>
      todayAttendanceStream() {
    return todayStream();
  }

  static Future<String> uploadSelfie(File file) async {
    final ref = FirebaseStorage.instance
        .ref()
        .child('selfies')
        .child(_uid)
        .child('${DateTime.now().millisecondsSinceEpoch}.jpg');

    await ref.putFile(file);
    return ref.getDownloadURL();
  }

  static Future<void> punchIn([String? legacySelfieUrl]) async {
    if (legacySelfieUrl != null && legacySelfieUrl.isNotEmpty) {
      await _todayRef.set(
        {
          'uid': _uid,
          'date': _todayKey(),
          'punchIn': FieldValue.serverTimestamp(),
          'isActive': true,
          'punchInSelfieUrl': legacySelfieUrl,
          'verificationMode': 'SELFIE',
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      await AuditLogService.logCurrentUserAction(
        module: 'ATTENDANCE',
        action: 'PUNCH_IN',
        entityType: 'ATTENDANCE',
        entityId: '$_uid-${_todayKey()}',
        description: 'Legacy selfie punch in recorded.',
        data: {
          'verificationMode': 'SELFIE',
        },
      );
      return;
    }

    await punchInWithVerification();
  }

  static Future<void> punchOut([Duration? worked]) async {
    final effectiveWorked = await _resolveWorkedDuration(worked);
    await punchOutWithVerification(effectiveWorked);
  }

  static Future<Duration> _resolveWorkedDuration(Duration? worked) async {
    if (worked != null && worked.inSeconds > 0) {
      return worked;
    }

    final snap = await _todayRef.get();
    final data = snap.data();
    if (data == null) {
      return Duration.zero;
    }

    final punchIn = data['punchIn'];
    if (punchIn is Timestamp) {
      final diff = DateTime.now().difference(punchIn.toDate());
      if (diff.inSeconds > 0) {
        return diff;
      }
    }

    return Duration.zero;
  }

  static int _safeInt(dynamic value, {int fallback = 0}) {
    if (value is num) {
      return value.toInt();
    }
    return fallback;
  }

  static DateTime? _timestampToDate(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    return null;
  }

  static double _safeDouble(dynamic value, {double fallback = 0.0}) {
    if (value is num) {
      return value.toDouble();
    }
    return fallback;
  }

  static String normalizeWorkMode(String? raw) {
    final mode = (raw ?? '').trim().toUpperCase();
    return mode == 'FIELD' ? 'FIELD' : 'OFFICE';
  }

  static bool isFieldWorkMode(String? raw) {
    return normalizeWorkMode(raw) == 'FIELD';
  }

  static List<Map<String, dynamic>> _normalizedRoutePoints(dynamic raw) {
    if (raw is! List) {
      return <Map<String, dynamic>>[];
    }

    final points = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) {
        continue;
      }

      final lat = _safeDouble(item['lat'], fallback: double.nan);
      final lng = _safeDouble(item['lng'], fallback: double.nan);
      if (lat.isNaN || lng.isNaN) {
        continue;
      }

      points.add({
        'lat': lat,
        'lng': lng,
        'accuracy': _safeDouble(item['accuracy']),
        'distanceFromOfficeMeters':
            _safeDouble(item['distanceFromOfficeMeters']),
        'isMocked': item['isMocked'] == true,
        'source': (item['source'] as String? ?? 'UNKNOWN').toUpperCase(),
        'capturedAt': item['capturedAt'],
      });
    }

    return points;
  }

  static Map<String, dynamic> _routePointFromLocationCheck({
    required LocationCheckResult check,
    required String source,
  }) {
    return {
      'lat': check.position.latitude,
      'lng': check.position.longitude,
      'accuracy': check.position.accuracy,
      'distanceFromOfficeMeters': check.distanceMeters,
      'isMocked': check.isMocked,
      'source': source.trim().toUpperCase(),
      'capturedAt': Timestamp.now(),
    };
  }

  static double _calculateRouteDistanceMeters(
      List<Map<String, dynamic>> points) {
    if (points.length < 2) {
      return 0;
    }

    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      final prev = points[i - 1];
      final curr = points[i];

      total += Geolocator.distanceBetween(
        _safeDouble(prev['lat']),
        _safeDouble(prev['lng']),
        _safeDouble(curr['lat']),
        _safeDouble(curr['lng']),
      );
    }

    return total;
  }

  static List<Map<String, dynamic>> routePointsFromData(
    Map<String, dynamic>? data,
  ) {
    return _normalizedRoutePoints(data?['routePoints']);
  }

  static int routeCheckpointCount(Map<String, dynamic>? data) {
    final points = routePointsFromData(data);
    if (points.isNotEmpty) {
      return points.length;
    }
    return _safeInt(data?['routeCheckpointCount']);
  }

  static double routeDistanceMeters(Map<String, dynamic>? data) {
    final points = routePointsFromData(data);
    if (points.isNotEmpty) {
      return _calculateRouteDistanceMeters(points);
    }
    return _safeDouble(data?['routeDistanceMeters']);
  }

  static ShiftTimingEvaluation _evaluateFromScheduleWindow({
    required DateTime scheduledStart,
    required DateTime scheduledEnd,
    required int graceInMinutes,
    DateTime? punchInTime,
    required DateTime punchOutTime,
  }) {
    final safeGrace = graceInMinutes < 0 ? 0 : graceInMinutes;

    var lateInMinutes = 0;
    if (punchInTime != null) {
      final allowedIn = scheduledStart.add(Duration(minutes: safeGrace));
      if (punchInTime.isAfter(allowedIn)) {
        lateInMinutes =
            punchInTime.difference(allowedIn).inMinutes.clamp(0, 24 * 60);
      }
    }

    var earlyOutMinutes = 0;
    var overtimeSeconds = 0;

    if (punchOutTime.isBefore(scheduledEnd)) {
      earlyOutMinutes =
          scheduledEnd.difference(punchOutTime).inMinutes.clamp(0, 24 * 60);
    } else {
      overtimeSeconds =
          punchOutTime.difference(scheduledEnd).inSeconds.clamp(0, 48 * 3600);
    }

    return ShiftTimingEvaluation(
      scheduledStart: scheduledStart,
      scheduledEnd: scheduledEnd,
      graceInMinutes: safeGrace,
      lateInMinutes: lateInMinutes,
      earlyOutMinutes: earlyOutMinutes,
      overtimeSeconds: overtimeSeconds,
    );
  }

  static Future<void> punchInWithVerification({
    String workMode = 'OFFICE',
  }) async {
    final selectedMode = normalizeWorkMode(workMode);
    final geofenceRequired = false;

    final geoCheck = await LocationService.verifyOfficeRange();

    final selfieResult = await SelfieService.captureAndUploadVerifiedSelfie();
    if (selfieResult == null) {
      throw Exception('Selfie required hai.');
    }

    final now = DateTime.now();
    final shiftAssignment = await ShiftService.fetchMyShiftForDate(now);
    final shiftEval = shiftAssignment == null
        ? null
        : ShiftService.evaluateFromAssignment(
            assignment: shiftAssignment,
            punchInTime: now,
          );

    final payload = <String, dynamic>{
      'uid': _uid,
      'date': _todayKey(),
      'punchIn': FieldValue.serverTimestamp(),
      'isActive': true,
      'punchInSelfieUrl': selfieResult.selfieUrl,
      'punchInLocation': {
        'lat': geoCheck.position.latitude,
        'lng': geoCheck.position.longitude,
        'accuracy': geoCheck.position.accuracy,
        'distanceFromOfficeMeters': geoCheck.distanceMeters,
        'isMocked': geoCheck.isMocked,
      },
      'antiFraudLocationMockDetected': geoCheck.isMocked,
      'punchInLivenessPassed': true,
      'punchInLivenessScore': selfieResult.livenessScore,
      'punchInLivenessReason': selfieResult.livenessReason,
      'punchInDetectedFaceCount': selfieResult.detectedFaceCount,
      'verificationMode': 'GPS_SELFIE',
      'workMode': selectedMode,
      'officeGeofenceRequired': geofenceRequired,
      'branchId': geoCheck.branchId,
      'branchName': geoCheck.branchName,
      'officeLocation': {
        'lat': geoCheck.officeLatitude,
        'lng': geoCheck.officeLongitude,
        'radiusInMeters': geoCheck.officeRadiusMeters,
      },
      'lateInMinutes': shiftEval?.lateInMinutes ?? 0,
      'earlyOutMinutes': 0,
      'overtimeSeconds': 0,
      'overtimeHours': 0.0,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (selectedMode == 'FIELD') {
      payload['routePoints'] = <Map<String, dynamic>>[
        _routePointFromLocationCheck(
          check: geoCheck,
          source: 'PUNCH_IN',
        ),
      ];
      payload['routeDistanceMeters'] = 0.0;
      payload['routeCheckpointCount'] = 1;
      payload['routeLastUpdatedAt'] = FieldValue.serverTimestamp();
    }

    if (shiftAssignment != null) {
      final shiftName = (shiftAssignment['shiftName'] as String?)?.trim();
      final shiftDate = shiftAssignment['date'] as String?;
      payload.addAll({
        'shiftId': shiftAssignment['id'],
        'shiftDate': shiftDate,
        'shiftName': shiftName,
        'shiftStartHour': _safeInt(shiftAssignment['startHour'], fallback: 9),
        'shiftStartMinute':
            _safeInt(shiftAssignment['startMinute'], fallback: 30),
        'shiftEndHour': _safeInt(shiftAssignment['endHour'], fallback: 18),
        'shiftEndMinute': _safeInt(shiftAssignment['endMinute'], fallback: 30),
        'graceInMinutes':
            _safeInt(shiftAssignment['graceInMinutes'], fallback: 0),
      });
    }

    if (shiftEval != null) {
      payload.addAll({
        'scheduledStart': Timestamp.fromDate(shiftEval.scheduledStart),
        'scheduledEnd': Timestamp.fromDate(shiftEval.scheduledEnd),
      });
    }

    await _todayRef.set(payload, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'ATTENDANCE',
      action: 'PUNCH_IN',
      entityType: 'ATTENDANCE',
      entityId: '$_uid-${_todayKey()}',
      description: 'Punch in with GPS + selfie verification.',
      data: {
        'verificationMode': 'GPS_SELFIE',
        'workMode': selectedMode,
        'distanceFromOfficeMeters': geoCheck.distanceMeters,
        'isMockedLocation': geoCheck.isMocked,
        'branchId': geoCheck.branchId,
        'branchName': geoCheck.branchName,
        'livenessScore': selfieResult.livenessScore,
        'detectedFaceCount': selfieResult.detectedFaceCount,
      },
    );
  }

  static Future<void> punchOutWithVerification(
    Duration worked, {
    String? workModeOverride,
  }) async {
    final selfieResult = await SelfieService.captureAndUploadVerifiedSelfie();
    if (selfieResult == null) {
      throw Exception('Punch out ke liye selfie required hai.');
    }

    final now = DateTime.now();
    final todaySnap = await _todayRef.get();
    final todayData = todaySnap.data() ?? <String, dynamic>{};
    final assignedBranchId = (todayData['branchId'] as String?)?.trim();
    BranchProfile? branchForCheck;
    if (assignedBranchId != null && assignedBranchId.isNotEmpty) {
      branchForCheck = await BranchService.fetchBranchProfile(assignedBranchId);
    }

    final geoCheck = await LocationService.verifyOfficeRange(
      branch: branchForCheck,
    );
    final effectiveMode = normalizeWorkMode(
      workModeOverride ?? (todayData['workMode'] as String?),
    );
    final geofenceRequired = false;

    final punchInTime = _timestampToDate(todayData['punchIn']);

    var scheduledStart = _timestampToDate(todayData['scheduledStart']);
    var scheduledEnd = _timestampToDate(todayData['scheduledEnd']);

    var graceInMinutes = _safeInt(todayData['graceInMinutes']);
    var lateInMinutes = _safeInt(todayData['lateInMinutes']);
    var earlyOutMinutes = _safeInt(todayData['earlyOutMinutes']);
    var overtimeSeconds = _safeInt(todayData['overtimeSeconds']);

    final shiftAssignment = await ShiftService.fetchMyShiftForDate(now);
    ShiftTimingEvaluation? shiftEval;

    if (shiftAssignment != null) {
      shiftEval = ShiftService.evaluateFromAssignment(
        assignment: shiftAssignment,
        punchInTime: punchInTime,
        punchOutTime: now,
      );
    }

    if (shiftEval != null) {
      scheduledStart = shiftEval.scheduledStart;
      scheduledEnd = shiftEval.scheduledEnd;
      graceInMinutes = shiftEval.graceInMinutes;
      lateInMinutes = shiftEval.lateInMinutes;
      earlyOutMinutes = shiftEval.earlyOutMinutes;
      overtimeSeconds = shiftEval.overtimeSeconds;
    } else if (scheduledStart != null && scheduledEnd != null) {
      final eval = _evaluateFromScheduleWindow(
        scheduledStart: scheduledStart,
        scheduledEnd: scheduledEnd,
        graceInMinutes: graceInMinutes,
        punchInTime: punchInTime,
        punchOutTime: now,
      );
      lateInMinutes = eval.lateInMinutes;
      earlyOutMinutes = eval.earlyOutMinutes;
      overtimeSeconds = eval.overtimeSeconds;
    }

    final payload = <String, dynamic>{
      'uid': _uid,
      'date': _todayKey(),
      'punchOut': FieldValue.serverTimestamp(),
      'totalSeconds': worked.inSeconds,
      'isActive': false,
      'onBreak': false,
      'punchOutSelfieUrl': selfieResult.selfieUrl,
      'punchOutLocation': {
        'lat': geoCheck.position.latitude,
        'lng': geoCheck.position.longitude,
        'accuracy': geoCheck.position.accuracy,
        'distanceFromOfficeMeters': geoCheck.distanceMeters,
        'isMocked': geoCheck.isMocked,
      },
      'antiFraudLocationMockDetected': geoCheck.isMocked,
      'punchOutLivenessPassed': true,
      'punchOutLivenessScore': selfieResult.livenessScore,
      'punchOutLivenessReason': selfieResult.livenessReason,
      'punchOutDetectedFaceCount': selfieResult.detectedFaceCount,
      'workMode': effectiveMode,
      'officeGeofenceRequired': geofenceRequired,
      'branchId': geoCheck.branchId,
      'branchName': geoCheck.branchName,
      'officeLocation': {
        'lat': geoCheck.officeLatitude,
        'lng': geoCheck.officeLongitude,
        'radiusInMeters': geoCheck.officeRadiusMeters,
      },
      'lateInMinutes': lateInMinutes,
      'earlyOutMinutes': earlyOutMinutes,
      'overtimeSeconds': overtimeSeconds,
      'overtimeHours': overtimeSeconds / 3600.0,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (scheduledStart != null) {
      payload['scheduledStart'] = Timestamp.fromDate(scheduledStart);
    }

    if (scheduledEnd != null) {
      payload['scheduledEnd'] = Timestamp.fromDate(scheduledEnd);
    }

    if (shiftAssignment != null) {
      payload['shiftId'] = shiftAssignment['id'];
      payload['shiftDate'] = shiftAssignment['date'];
      payload['shiftName'] = shiftAssignment['shiftName'];
      payload['shiftStartHour'] = _safeInt(shiftAssignment['startHour']);
      payload['shiftStartMinute'] = _safeInt(shiftAssignment['startMinute']);
      payload['shiftEndHour'] = _safeInt(shiftAssignment['endHour']);
      payload['shiftEndMinute'] = _safeInt(shiftAssignment['endMinute']);
      payload['graceInMinutes'] =
          _safeInt(shiftAssignment['graceInMinutes'], fallback: graceInMinutes);
    }

    if (effectiveMode == 'FIELD') {
      final routePoints = _normalizedRoutePoints(todayData['routePoints']);
      final endPoint = _routePointFromLocationCheck(
        check: geoCheck,
        source: 'PUNCH_OUT',
      );

      if (routePoints.isEmpty) {
        routePoints.add(endPoint);
      } else {
        final last = routePoints.last;
        final gap = Geolocator.distanceBetween(
          _safeDouble(last['lat']),
          _safeDouble(last['lng']),
          _safeDouble(endPoint['lat']),
          _safeDouble(endPoint['lng']),
        );
        if (gap >= 2) {
          routePoints.add(endPoint);
        } else {
          routePoints[routePoints.length - 1] = endPoint;
        }
      }

      payload['routePoints'] = routePoints;
      payload['routeDistanceMeters'] =
          _calculateRouteDistanceMeters(routePoints);
      payload['routeCheckpointCount'] = routePoints.length;
      payload['routeLastUpdatedAt'] = FieldValue.serverTimestamp();
    }

    await _todayRef.set(payload, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'ATTENDANCE',
      action: 'PUNCH_OUT',
      entityType: 'ATTENDANCE',
      entityId: '$_uid-${_todayKey()}',
      description: 'Punch out with GPS + selfie verification.',
      data: {
        'totalSeconds': worked.inSeconds,
        'workMode': effectiveMode,
        'distanceFromOfficeMeters': geoCheck.distanceMeters,
        'isMockedLocation': geoCheck.isMocked,
        'branchId': geoCheck.branchId,
        'branchName': geoCheck.branchName,
        'livenessScore': selfieResult.livenessScore,
        'detectedFaceCount': selfieResult.detectedFaceCount,
        'lateInMinutes': lateInMinutes,
        'earlyOutMinutes': earlyOutMinutes,
        'overtimeSeconds': overtimeSeconds,
        if (effectiveMode == 'FIELD')
          'routeDistanceMeters': payload['routeDistanceMeters'],
        if (effectiveMode == 'FIELD')
          'routeCheckpointCount': payload['routeCheckpointCount'],
      },
    );
  }

  static Future<void> addRouteCheckpoint({
    String source = 'MANUAL',
  }) async {
    final safeSource =
        source.trim().isEmpty ? 'MANUAL' : source.trim().toUpperCase();
    final todaySnap = await _todayRef.get();
    final todayData = todaySnap.data();
    if (todayData == null) {
      throw Exception('Aaj ka attendance record nahi mila.');
    }

    final isActive =
        todayData['isActive'] == true && todayData['punchOut'] == null;
    if (!isActive) {
      throw Exception('Route checkpoint sirf active shift ke dauran add hoga.');
    }

    final workMode = normalizeWorkMode(todayData['workMode'] as String?);
    if (workMode != 'FIELD') {
      throw Exception('Route checkpoint sirf FIELD mode me available hai.');
    }

    final assignedBranchId = (todayData['branchId'] as String?)?.trim();
    BranchProfile? branchForCheck;
    if (assignedBranchId != null && assignedBranchId.isNotEmpty) {
      branchForCheck = await BranchService.fetchBranchProfile(assignedBranchId);
    }

    final geoCheck = await LocationService.captureCurrentLocation(
      branch: branchForCheck,
    );
    final routePoints = _normalizedRoutePoints(todayData['routePoints']);
    final newPoint = _routePointFromLocationCheck(
      check: geoCheck,
      source: safeSource,
    );

    if (routePoints.isNotEmpty) {
      final last = routePoints.last;
      final movement = Geolocator.distanceBetween(
        _safeDouble(last['lat']),
        _safeDouble(last['lng']),
        _safeDouble(newPoint['lat']),
        _safeDouble(newPoint['lng']),
      );

      if (safeSource == 'AUTO' && movement < 10) {
        return;
      }
    }

    routePoints.add(newPoint);
    final routeDistance = _calculateRouteDistanceMeters(routePoints);

    await _todayRef.set(
      {
        'routePoints': routePoints,
        'routeDistanceMeters': routeDistance,
        'routeCheckpointCount': routePoints.length,
        'routeLastUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    if (safeSource != 'AUTO') {
      await AuditLogService.logCurrentUserAction(
        module: 'ATTENDANCE',
        action: 'ROUTE_CHECKPOINT_ADDED',
        entityType: 'ATTENDANCE',
        entityId: '$_uid-${_todayKey()}',
        description: 'Field route checkpoint added.',
        data: {
          'workMode': 'FIELD',
          'source': safeSource,
          'routeCheckpointCount': routePoints.length,
          'routeDistanceMeters': routeDistance,
          'distanceFromOfficeMeters': geoCheck.distanceMeters,
        },
      );
    }
  }

  static Future<void> startBreak() async {
    await _todayRef.set(
      {
        'onBreak': true,
        'breakStartedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    await AuditLogService.logCurrentUserAction(
      module: 'ATTENDANCE',
      action: 'BREAK_START',
      entityType: 'ATTENDANCE',
      entityId: '$_uid-${_todayKey()}',
      description: 'Break started.',
    );
  }

  static Future<void> endBreak() async {
    final snap = await _todayRef.get();
    final data = snap.data();

    var breakSeconds = 0;
    final startedAt = data?['breakStartedAt'];
    if (startedAt is Timestamp) {
      final diff = DateTime.now().difference(startedAt.toDate());
      breakSeconds = diff.inSeconds.clamp(0, 24 * 3600);
    }

    await _todayRef.set(
      {
        'onBreak': false,
        'breakStartedAt': null,
        'totalBreakSeconds': FieldValue.increment(breakSeconds),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    await AuditLogService.logCurrentUserAction(
      module: 'ATTENDANCE',
      action: 'BREAK_END',
      entityType: 'ATTENDANCE',
      entityId: '$_uid-${_todayKey()}',
      description: 'Break ended.',
      data: {
        'breakSecondsAdded': breakSeconds,
      },
    );
  }
}
