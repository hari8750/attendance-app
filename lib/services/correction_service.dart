import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'audit_log_service.dart';

class CorrectionService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String _collection = 'correction_requests';

  static User? get _currentUser => FirebaseAuth.instance.currentUser;

  static String _dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static int _minutes(TimeOfDay t) => (t.hour * 60) + t.minute;

  static String _displayTime(TimeOfDay t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String _attendanceDocId(String uid, DateTime date) {
    return '$uid-${_dateKey(date)}';
  }

  static DateTime _atTime(DateTime day, int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    return DateTime(day.year, day.month, day.day, h, m);
  }

  static Future<void> submitCorrectionRequest({
    required DateTime attendanceDate,
    required TimeOfDay requestedCheckIn,
    required TimeOfDay requestedCheckOut,
    required String reason,
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User is not logged in.');
    }

    final dateOnly = DateTime(
      attendanceDate.year,
      attendanceDate.month,
      attendanceDate.day,
    );

    final todayOnly = DateTime.now();
    final todayDate = DateTime(todayOnly.year, todayOnly.month, todayOnly.day);
    final oldestAllowed = todayDate.subtract(const Duration(days: 7));

    if (dateOnly.isAfter(todayDate)) {
      throw Exception(
          'Future date ke liye correction request nahi bhej sakte.');
    }

    if (dateOnly.isBefore(oldestAllowed)) {
      throw Exception('Sirf pichhle 7 din ki correction request allowed hai.');
    }

    final inMinutes = _minutes(requestedCheckIn);
    final outMinutes = _minutes(requestedCheckOut);

    if (outMinutes <= inMinutes) {
      throw Exception('Check-out time, check-in time se bada hona chahiye.');
    }

    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw Exception('Reason likhna zaroori hai.');
    }

    final existing = await _db
        .collection(_collection)
        .where('employeeId', isEqualTo: user.uid)
        .where('attendanceDate', isEqualTo: _dateKey(dateOnly))
        .where('status', isEqualTo: 'PENDING')
        .limit(1)
        .get();

    if (existing.docs.isNotEmpty) {
      throw Exception(
          'Is date ke liye pending correction request pehle se hai.');
    }

    final requestData = <String, dynamic>{
      'employeeId': user.uid,
      'attendanceDate': _dateKey(dateOnly),
      'requestedCheckInMinutes': inMinutes,
      'requestedCheckOutMinutes': outMinutes,
      'requestedCheckIn': _displayTime(requestedCheckIn),
      'requestedCheckOut': _displayTime(requestedCheckOut),
      'reason': trimmedReason,
      'status': 'PENDING',
      'managerId': null,
      'managerComment': '',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    final ref = await _db.collection(_collection).add(requestData);

    await AuditLogService.logCurrentUserAction(
      module: 'CORRECTION',
      action: 'CORRECTION_REQUEST_SUBMITTED',
      entityType: 'CORRECTION_REQUEST',
      entityId: ref.id,
      description: 'Attendance correction request submitted.',
      data: {
        'attendanceDate': _dateKey(dateOnly),
        'requestedCheckIn': _displayTime(requestedCheckIn),
        'requestedCheckOut': _displayTime(requestedCheckOut),
      },
    );
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> myRequestsStream() {
    final user = _currentUser;
    if (user == null) {
      return const Stream.empty();
    }

    return _db
        .collection(_collection)
        .where('employeeId', isEqualTo: user.uid)
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> pendingRequestsStream() {
    return _db
        .collection(_collection)
        .where('status', isEqualTo: 'PENDING')
        .snapshots();
  }

  static Future<void> approveRequest({
    required String requestId,
    required String managerComment,
  }) async {
    final manager = _currentUser;
    if (manager == null) {
      throw Exception('Manager not logged in.');
    }

    final requestRef = _db.collection(_collection).doc(requestId);
    String employeeIdValue = '';
    String attendanceDateValue = '';

    await _db.runTransaction((tx) async {
      final reqSnap = await tx.get(requestRef);
      if (!reqSnap.exists) {
        throw Exception('Correction request nahi mili.');
      }

      final data = reqSnap.data()!;
      final status = data['status'] as String?;
      if (status != 'PENDING') {
        throw Exception('Yeh request already processed hai.');
      }

      final employeeId = data['employeeId'] as String?;
      final attendanceDate = data['attendanceDate'] as String?;
      final inMinutes = (data['requestedCheckInMinutes'] as num?)?.toInt();
      final outMinutes = (data['requestedCheckOutMinutes'] as num?)?.toInt();

      if (employeeId == null ||
          attendanceDate == null ||
          inMinutes == null ||
          outMinutes == null) {
        throw Exception('Correction request data incomplete hai.');
      }

      employeeIdValue = employeeId;
      attendanceDateValue = attendanceDate;

      final parts = attendanceDate.split('-');
      if (parts.length != 3) {
        throw Exception('Attendance date format invalid hai.');
      }

      final day = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );

      final punchInTime = _atTime(day, inMinutes);
      final punchOutTime = _atTime(day, outMinutes);
      final totalSeconds = punchOutTime.difference(punchInTime).inSeconds;

      if (totalSeconds <= 0) {
        throw Exception('Correction time duration invalid hai.');
      }

      final attendanceRef =
          _db.collection('attendance').doc(_attendanceDocId(employeeId, day));

      tx.set(
        attendanceRef,
        {
          'uid': employeeId,
          'punchIn': Timestamp.fromDate(punchInTime),
          'punchOut': Timestamp.fromDate(punchOutTime),
          'totalSeconds': totalSeconds,
          'isActive': false,
          'isCorrected': true,
          'correctedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      tx.update(requestRef, {
        'status': 'APPROVED',
        'managerId': manager.uid,
        'managerComment': managerComment.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    await AuditLogService.logCurrentUserAction(
      module: 'CORRECTION',
      action: 'CORRECTION_REQUEST_APPROVED',
      entityType: 'CORRECTION_REQUEST',
      entityId: requestId,
      description: 'Attendance correction request approved.',
      data: {
        'employeeId': employeeIdValue,
        'attendanceDate': attendanceDateValue,
        'comment': managerComment.trim(),
      },
    );
  }

  static Future<void> rejectRequest({
    required String requestId,
    required String managerComment,
  }) async {
    final manager = _currentUser;
    if (manager == null) {
      throw Exception('Manager not logged in.');
    }

    final requestRef = _db.collection(_collection).doc(requestId);
    String employeeIdValue = '';
    String attendanceDateValue = '';

    await _db.runTransaction((tx) async {
      final reqSnap = await tx.get(requestRef);
      if (!reqSnap.exists) {
        throw Exception('Correction request nahi mili.');
      }

      final data = reqSnap.data()!;
      final status = data['status'] as String?;
      if (status != 'PENDING') {
        throw Exception('Yeh request already processed hai.');
      }

      employeeIdValue = (data['employeeId'] as String?) ?? '';
      attendanceDateValue = (data['attendanceDate'] as String?) ?? '';

      tx.update(requestRef, {
        'status': 'REJECTED',
        'managerId': manager.uid,
        'managerComment': managerComment.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    await AuditLogService.logCurrentUserAction(
      module: 'CORRECTION',
      action: 'CORRECTION_REQUEST_REJECTED',
      entityType: 'CORRECTION_REQUEST',
      entityId: requestId,
      description: 'Attendance correction request rejected.',
      data: {
        'employeeId': employeeIdValue,
        'attendanceDate': attendanceDateValue,
        'comment': managerComment.trim(),
      },
    );
  }
}
