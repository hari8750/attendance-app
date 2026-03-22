import 'package:cloud_firestore/cloud_firestore.dart';

import 'audit_log_service.dart';
import 'branch_service.dart';

class LeaveDayCalculation {
  final int totalDays;
  final int workingDays;
  final int excludedHolidayDays;
  final int excludedWeeklyOffDays;
  final List<String> excludedDateKeys;

  const LeaveDayCalculation({
    required this.totalDays,
    required this.workingDays,
    required this.excludedHolidayDays,
    required this.excludedWeeklyOffDays,
    required this.excludedDateKeys,
  });
}

class HolidayService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _holidayCollection = 'holiday_calendar';
  static const String _policyCollection = 'attendance_policies';
  static const String _legacyPolicyDocId = 'weekly_off_policy';

  static DateTime _stripTime(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  static String _normalize(String? value) {
    return (value ?? '').trim();
  }

  static String _normalizeBranchId(String? value) {
    final clean = _normalize(value).toLowerCase();
    if (clean.isEmpty) {
      return BranchService.defaultBranchId;
    }
    return clean;
  }

  static Future<String> _resolveBranchId(String? branchId) async {
    final clean = _normalize(branchId);
    if (clean.isNotEmpty) {
      return _normalizeBranchId(clean);
    }
    return BranchService.fetchMyBranchId();
  }

  static String _policyDocIdForBranch(String branchId) {
    return 'weekly_off_policy_$branchId';
  }

  static String _holidayDocId({
    required String branchId,
    required String date,
  }) {
    return '$branchId-$date';
  }

  static String dateKey(DateTime date) {
    final day = _stripTime(date);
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

  static Set<int> _normalizeWeekdays(dynamic raw) {
    final result = <int>{};

    if (raw is List) {
      for (final item in raw) {
        if (item is num) {
          final day = item.toInt();
          if (day >= DateTime.monday && day <= DateTime.sunday) {
            result.add(day);
          }
        }
      }
    }

    if (result.isEmpty) {
      result.add(DateTime.sunday);
    }

    return result;
  }

  static String _branchIdFromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final fieldValue = _normalizeBranchId(data['branchId'] as String?);
    if (fieldValue.isNotEmpty) {
      return fieldValue;
    }

    final id = doc.id;
    final parts = id.split('-');
    if (parts.length >= 4) {
      final maybeYear = int.tryParse(parts[0]);
      if (maybeYear == null) {
        return _normalizeBranchId(parts.first);
      }
    }

    return BranchService.defaultBranchId;
  }

  static bool _isHolidayDocForBranch(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    String branchId,
  ) {
    final docBranch = _branchIdFromDoc(doc);
    return docBranch == _normalizeBranchId(branchId);
  }

  static Future<String> _resolveBranchName(String branchId) async {
    final profile = await BranchService.fetchBranchProfile(branchId);
    return profile.name;
  }

  static Future<Set<int>> fetchWeeklyOffDays({
    String? branchId,
  }) async {
    final safeBranch = await _resolveBranchId(branchId);
    final docId = _policyDocIdForBranch(safeBranch);
    final branchPolicyDoc = await _db.collection(_policyCollection).doc(docId).get();

    if (branchPolicyDoc.exists) {
      final data = branchPolicyDoc.data();
      return _normalizeWeekdays(data?['weeklyOffDays']);
    }

    if (safeBranch == BranchService.defaultBranchId) {
      final legacyDoc =
          await _db.collection(_policyCollection).doc(_legacyPolicyDocId).get();
      if (legacyDoc.exists) {
        return _normalizeWeekdays(legacyDoc.data()?['weeklyOffDays']);
      }
    }

    final profile = await BranchService.fetchBranchProfile(safeBranch);
    return profile.weeklyOffDays;
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> weeklyOffPolicyStream({
    String? branchId,
  }) async* {
    final safeBranch = await _resolveBranchId(branchId);
    final docId = _policyDocIdForBranch(safeBranch);
    yield* _db.collection(_policyCollection).doc(docId).snapshots();
  }

  static Future<void> updateWeeklyOffDays(
    Set<int> weeklyOffDays, {
    String? branchId,
    String? branchName,
  }) async {
    final safeBranch = await _resolveBranchId(branchId);
    final normalized = _normalizeWeekdays(weeklyOffDays.toList());
    final sortedDays = normalized.toList()..sort();
    final safeBranchName = _normalize(branchName).isEmpty
        ? await _resolveBranchName(safeBranch)
        : _normalize(branchName);

    await _db.collection(_policyCollection).doc(_policyDocIdForBranch(safeBranch)).set({
      'branchId': safeBranch,
      'branchName': safeBranchName,
      'weeklyOffDays': sortedDays,
      'updatedAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'HOLIDAY',
      action: 'WEEKLY_OFF_UPDATED',
      entityType: 'ATTENDANCE_POLICY',
      entityId: _policyDocIdForBranch(safeBranch),
      description: 'Weekly off days updated for branch.',
      data: {
        'branchId': safeBranch,
        'branchName': safeBranchName,
        'weeklyOffDays': sortedDays,
      },
    );
  }

  static Future<void> upsertHoliday({
    required DateTime date,
    required String name,
    bool isOptional = false,
    String? branchId,
    String? branchName,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw Exception('Holiday name zaroori hai.');
    }

    final safeBranch = await _resolveBranchId(branchId);
    final safeBranchName = _normalize(branchName).isEmpty
        ? await _resolveBranchName(safeBranch)
        : _normalize(branchName);

    final key = dateKey(date);
    final docId = _holidayDocId(branchId: safeBranch, date: key);

    await _db.collection(_holidayCollection).doc(docId).set({
      'date': key,
      'name': cleanName,
      'branchId': safeBranch,
      'branchName': safeBranchName,
      'isOptional': isOptional,
      'updatedAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'HOLIDAY',
      action: 'HOLIDAY_UPSERTED',
      entityType: 'HOLIDAY_CALENDAR',
      entityId: docId,
      description: 'Holiday added/updated in branch calendar.',
      data: {
        'date': key,
        'name': cleanName,
        'branchId': safeBranch,
        'branchName': safeBranchName,
        'isOptional': isOptional,
      },
    );
  }

  static Future<void> deleteHoliday(
    String dateKeyOrDocId, {
    String? branchId,
  }) async {
    final safeBranch = await _resolveBranchId(branchId);
    final clean = _normalize(dateKeyOrDocId);
    if (clean.isEmpty) {
      throw Exception('Holiday id/date required hai.');
    }

    final parsedDate = tryParseDateKey(clean);
    final docId = parsedDate == null
        ? clean
        : _holidayDocId(branchId: safeBranch, date: clean);

    final ref = _db.collection(_holidayCollection).doc(docId);
    final snapshot = await ref.get();
    final oldName = snapshot.data()?['name'];

    await ref.delete();

    await AuditLogService.logCurrentUserAction(
      module: 'HOLIDAY',
      action: 'HOLIDAY_DELETED',
      entityType: 'HOLIDAY_CALENDAR',
      entityId: docId,
      description: 'Holiday removed from branch calendar.',
      data: {
        'date': clean,
        'name': oldName,
        'branchId': safeBranch,
      },
    );
  }

  static Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> holidaysStream({
    DateTime? fromDate,
    String? branchId,
  }) async* {
    final safeBranch = await _resolveBranchId(branchId);
    final fromKey = dateKey(fromDate ?? DateTime.now());

    yield* _db
        .collection(_holidayCollection)
        .where('date', isGreaterThanOrEqualTo: fromKey)
        .snapshots()
        .map((snapshot) {
      final docs = snapshot.docs.where(
        (doc) => _isHolidayDocForBranch(doc, safeBranch),
      );

      final list = docs.toList();
      list.sort((a, b) {
        final ad = (a.data()['date'] as String?) ?? '';
        final bd = (b.data()['date'] as String?) ?? '';
        return ad.compareTo(bd);
      });
      return list;
    });
  }

  static Future<Set<String>> fetchHolidayDateKeysInRange({
    required DateTime startDate,
    required DateTime endDate,
    String? branchId,
  }) async {
    final start = _stripTime(startDate);
    final end = _stripTime(endDate);

    if (end.isBefore(start)) {
      return <String>{};
    }

    final safeBranch = await _resolveBranchId(branchId);

    final snapshot = await _db
        .collection(_holidayCollection)
        .where('date', isGreaterThanOrEqualTo: dateKey(start))
        .where('date', isLessThanOrEqualTo: dateKey(end))
        .get();

    final keys = <String>{};

    for (final doc in snapshot.docs) {
      if (!_isHolidayDocForBranch(doc, safeBranch)) {
        continue;
      }

      final key = doc.data()['date'] as String?;
      if (key != null && key.isNotEmpty) {
        keys.add(key);
      }
    }

    return keys;
  }

  static LeaveDayCalculation computeLeaveDaysFromPolicy({
    required DateTime startDate,
    required DateTime endDate,
    required Set<String> holidayDateKeys,
    required Set<int> weeklyOffDays,
  }) {
    final start = _stripTime(startDate);
    final end = _stripTime(endDate);

    if (end.isBefore(start)) {
      return const LeaveDayCalculation(
        totalDays: 0,
        workingDays: 0,
        excludedHolidayDays: 0,
        excludedWeeklyOffDays: 0,
        excludedDateKeys: <String>[],
      );
    }

    var totalDays = 0;
    var workingDays = 0;
    var excludedHolidayDays = 0;
    var excludedWeeklyOffDays = 0;
    final excludedDateKeys = <String>[];

    for (var day = start;
        !day.isAfter(end);
        day = day.add(const Duration(days: 1))) {
      totalDays += 1;
      final key = dateKey(day);

      if (holidayDateKeys.contains(key)) {
        excludedHolidayDays += 1;
        excludedDateKeys.add(key);
        continue;
      }

      if (weeklyOffDays.contains(day.weekday)) {
        excludedWeeklyOffDays += 1;
        excludedDateKeys.add(key);
        continue;
      }

      workingDays += 1;
    }

    return LeaveDayCalculation(
      totalDays: totalDays,
      workingDays: workingDays,
      excludedHolidayDays: excludedHolidayDays,
      excludedWeeklyOffDays: excludedWeeklyOffDays,
      excludedDateKeys: excludedDateKeys,
    );
  }

  static Future<LeaveDayCalculation> calculateLeaveDays({
    required DateTime startDate,
    required DateTime endDate,
    String? branchId,
  }) async {
    final start = _stripTime(startDate);
    final end = _stripTime(endDate);

    if (end.isBefore(start)) {
      throw Exception('End date, start date se pehle nahi ho sakti.');
    }

    final results = await Future.wait([
      fetchWeeklyOffDays(branchId: branchId),
      fetchHolidayDateKeysInRange(
        startDate: start,
        endDate: end,
        branchId: branchId,
      ),
    ]);

    final weeklyOffDays = results[0] as Set<int>;
    final holidayDateKeys = results[1] as Set<String>;

    return computeLeaveDaysFromPolicy(
      startDate: start,
      endDate: end,
      holidayDateKeys: holidayDateKeys,
      weeklyOffDays: weeklyOffDays,
    );
  }
}
