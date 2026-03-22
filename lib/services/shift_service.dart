import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'audit_log_service.dart';
import 'branch_service.dart';

class ShiftTimingEvaluation {
  final DateTime scheduledStart;
  final DateTime scheduledEnd;
  final int graceInMinutes;
  final int lateInMinutes;
  final int earlyOutMinutes;
  final int overtimeSeconds;

  const ShiftTimingEvaluation({
    required this.scheduledStart,
    required this.scheduledEnd,
    required this.graceInMinutes,
    required this.lateInMinutes,
    required this.earlyOutMinutes,
    required this.overtimeSeconds,
  });
}

class ShiftService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String _collection = 'shift_assignments';

  static User? get _currentUser => FirebaseAuth.instance.currentUser;

  static String get _uid {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }
    return user.uid;
  }

  static String dateKey(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    final y = day.year.toString().padLeft(4, '0');
    final m = day.month.toString().padLeft(2, '0');
    final d = day.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? tryParseDateKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) {
      return null;
    }

    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);

    if (y == null || m == null || d == null) {
      return null;
    }

    return DateTime(y, m, d);
  }

  static String assignmentDocId({
    required String employeeId,
    required DateTime date,
  }) {
    return '${employeeId}_${dateKey(date)}';
  }

  static DateTime _stripTime(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  static int _safeInt(dynamic value, {int fallback = 0}) {
    if (value is num) {
      return value.toInt();
    }
    return fallback;
  }

  static String _normalizeBranchId(String? branchId) {
    final clean = (branchId ?? '').trim().toLowerCase();
    if (clean.isEmpty) {
      return BranchService.defaultBranchId;
    }
    return clean;
  }

  static DateTime _scheduledStart({
    required DateTime shiftDate,
    required int startHour,
    required int startMinute,
  }) {
    final day = _stripTime(shiftDate);
    return DateTime(day.year, day.month, day.day, startHour, startMinute);
  }

  static DateTime _scheduledEnd({
    required DateTime shiftDate,
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
  }) {
    final day = _stripTime(shiftDate);
    var end = DateTime(day.year, day.month, day.day, endHour, endMinute);
    final start =
        DateTime(day.year, day.month, day.day, startHour, startMinute);

    if (!end.isAfter(start)) {
      end = end.add(const Duration(days: 1));
    }

    return end;
  }

  static ShiftTimingEvaluation evaluateShiftTiming({
    required DateTime shiftDate,
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
    int graceInMinutes = 0,
    DateTime? punchInTime,
    DateTime? punchOutTime,
  }) {
    final safeGrace = graceInMinutes < 0 ? 0 : graceInMinutes;
    final scheduledStart = _scheduledStart(
      shiftDate: shiftDate,
      startHour: startHour,
      startMinute: startMinute,
    );

    final scheduledEnd = _scheduledEnd(
      shiftDate: shiftDate,
      startHour: startHour,
      startMinute: startMinute,
      endHour: endHour,
      endMinute: endMinute,
    );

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

    if (punchOutTime != null) {
      if (punchOutTime.isBefore(scheduledEnd)) {
        earlyOutMinutes =
            scheduledEnd.difference(punchOutTime).inMinutes.clamp(0, 24 * 60);
      } else {
        overtimeSeconds =
            punchOutTime.difference(scheduledEnd).inSeconds.clamp(0, 48 * 3600);
      }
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

  static ShiftTimingEvaluation? evaluateFromAssignment({
    required Map<String, dynamic> assignment,
    DateTime? punchInTime,
    DateTime? punchOutTime,
  }) {
    final date = tryParseDateKey((assignment['date'] as String?) ?? '');
    if (date == null) {
      return null;
    }

    final startHour = _safeInt(assignment['startHour'], fallback: 9);
    final startMinute = _safeInt(assignment['startMinute'], fallback: 30);
    final endHour = _safeInt(assignment['endHour'], fallback: 18);
    final endMinute = _safeInt(assignment['endMinute'], fallback: 30);
    final grace = _safeInt(assignment['graceInMinutes']);

    return evaluateShiftTiming(
      shiftDate: date,
      startHour: startHour,
      startMinute: startMinute,
      endHour: endHour,
      endMinute: endMinute,
      graceInMinutes: grace,
      punchInTime: punchInTime,
      punchOutTime: punchOutTime,
    );
  }

  static Future<Map<String, dynamic>?> fetchShiftForDate({
    required String employeeId,
    required DateTime date,
  }) async {
    final doc = await _db
        .collection(_collection)
        .doc(assignmentDocId(employeeId: employeeId, date: date))
        .get();

    if (!doc.exists) {
      return null;
    }

    final data = doc.data();
    if (data == null) {
      return null;
    }

    return {
      'id': doc.id,
      ...data,
    };
  }

  static Future<Map<String, dynamic>?> fetchMyShiftForDate(DateTime date) {
    return fetchShiftForDate(employeeId: _uid, date: date);
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> myTodayShiftStream() {
    final id = assignmentDocId(employeeId: _uid, date: DateTime.now());
    return _db.collection(_collection).doc(id).snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> myShiftStream() {
    return _db
        .collection(_collection)
        .where('employeeId', isEqualTo: _uid)
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> upcomingAssignmentsStream({
    DateTime? fromDate,
    String? branchId,
  }) {
    final start = dateKey(fromDate ?? DateTime.now());
    var query = _db
        .collection(_collection)
        .where('date', isGreaterThanOrEqualTo: start);

    final safeBranch = (branchId ?? '').trim().toLowerCase();
    if (safeBranch.isNotEmpty) {
      query = query.where('branchId', isEqualTo: safeBranch);
    }

    return query.snapshots();
  }

  static Future<void> assignShiftRange({
    required String employeeId,
    required String employeeName,
    required DateTime fromDate,
    required DateTime toDate,
    required String shiftName,
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
    int graceInMinutes = 0,
    String? branchId,
    String? branchName,
  }) async {
    final manager = _currentUser;
    if (manager == null) {
      throw Exception('Manager not logged in.');
    }

    final from = _stripTime(fromDate);
    final to = _stripTime(toDate);

    if (to.isBefore(from)) {
      throw Exception('To date, from date se pehle nahi ho sakti.');
    }

    final cleanShiftName = shiftName.trim();
    if (cleanShiftName.isEmpty) {
      throw Exception('Shift name zaroori hai.');
    }

    final safeGrace = graceInMinutes.clamp(0, 120);
    final resolvedBranchId = _normalizeBranchId(
      branchId ?? await BranchService.fetchUserBranchId(employeeId),
    );
    final branchProfile = await BranchService.fetchBranchProfile(
      resolvedBranchId,
    );
    final resolvedBranchName = (branchName ?? '').trim().isEmpty
        ? branchProfile.name
        : branchName!.trim();

    final totalDays = to.difference(from).inDays + 1;
    if (totalDays > 45) {
      throw Exception('Ek baar me maximum 45 din ka roster assign karo.');
    }

    final batch = _db.batch();

    for (var i = 0; i < totalDays; i++) {
      final day = from.add(Duration(days: i));
      final docId = assignmentDocId(employeeId: employeeId, date: day);

      final ref = _db.collection(_collection).doc(docId);
      batch.set(
        ref,
        {
          'employeeId': employeeId,
          'employeeName': employeeName,
          'date': dateKey(day),
          'shiftName': cleanShiftName,
          'startHour': startHour,
          'startMinute': startMinute,
          'endHour': endHour,
          'endMinute': endMinute,
          'graceInMinutes': safeGrace,
          'branchId': resolvedBranchId,
          'branchName': resolvedBranchName,
          'assignedBy': manager.uid,
          'updatedAt': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    }

    await batch.commit();

    await AuditLogService.logCurrentUserAction(
      module: 'SHIFT',
      action: 'SHIFT_ASSIGNED',
      entityType: 'SHIFT_ASSIGNMENT',
      entityId: employeeId,
      description: 'Shift roster assigned for date range.',
      data: {
        'employeeId': employeeId,
        'employeeName': employeeName,
        'fromDate': dateKey(from),
        'toDate': dateKey(to),
        'totalDays': totalDays,
        'shiftName': cleanShiftName,
        'startHour': startHour,
        'startMinute': startMinute,
        'endHour': endHour,
        'endMinute': endMinute,
        'graceInMinutes': safeGrace,
        'branchId': resolvedBranchId,
        'branchName': resolvedBranchName,
      },
    );
  }

  static Future<void> deleteAssignment(String assignmentId) async {
    final ref = _db.collection(_collection).doc(assignmentId);
    final snapshot = await ref.get();
    final data = snapshot.data();

    await ref.delete();

    await AuditLogService.logCurrentUserAction(
      module: 'SHIFT',
      action: 'SHIFT_ASSIGNMENT_DELETED',
      entityType: 'SHIFT_ASSIGNMENT',
      entityId: assignmentId,
      description: 'Shift assignment deleted.',
      data: {
        'employeeId': data?['employeeId'],
        'employeeName': data?['employeeName'],
        'date': data?['date'],
        'shiftName': data?['shiftName'],
      },
    );
  }
}
