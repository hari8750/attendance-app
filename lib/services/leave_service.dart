import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'audit_log_service.dart';
import 'branch_service.dart';
import 'holiday_service.dart';
import 'notification_service.dart';

class LeaveBalance {
  final String type;
  final int quota;
  final int used;

  const LeaveBalance({
    required this.type,
    required this.quota,
    required this.used,
  });

  int get remaining {
    final left = quota - used;
    return left < 0 ? 0 : left;
  }
}

class LeaveBalanceSummary {
  final int year;
  final Map<String, LeaveBalance> balances;
  final int unpaidUsed;

  const LeaveBalanceSummary({
    required this.year,
    required this.balances,
    required this.unpaidUsed,
  });
}

class LeaveService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String _collection = 'leave_requests';
  static const Map<String, int> _defaultYearlyQuota = {
    'CASUAL': 12,
    'SICK': 8,
  };
  static const List<String> _defaultApprovalPath = <String>[
    'MANAGER',
    'HR',
    'ADMIN',
  ];
  static const Map<String, String> _roleToStage = <String, String>{
    'manager': 'MANAGER',
    'hr': 'HR',
    'admin': 'ADMIN',
  };
  static const Map<String, String> _stageToRole = <String, String>{
    'MANAGER': 'manager',
    'HR': 'hr',
    'ADMIN': 'admin',
  };

  static User? get _currentUser => FirebaseAuth.instance.currentUser;

  static String _normalizeRole(String? role) {
    return (role ?? '').trim().toLowerCase();
  }

  static String _normalizeStage(String? stage) {
    return (stage ?? '').trim().toUpperCase();
  }

  static String _normalizeBranchId(String? branchId) {
    final clean = (branchId ?? '').trim().toLowerCase();
    if (clean.isEmpty) {
      return BranchService.defaultBranchId;
    }
    return clean;
  }

  static Map<String, int> _effectiveLeaveQuota(Map<String, int> source) {
    final casual = source['CASUAL'] ?? _defaultYearlyQuota['CASUAL'] ?? 12;
    final sick = source['SICK'] ?? _defaultYearlyQuota['SICK'] ?? 8;
    return <String, int>{
      'CASUAL': casual < 0 ? 0 : casual,
      'SICK': sick < 0 ? 0 : sick,
    };
  }

  static List<String> _normalizedApprovalPath(dynamic rawPath) {
    if (rawPath is! List) {
      return List<String>.from(_defaultApprovalPath);
    }

    final path = <String>[];
    for (final item in rawPath) {
      if (item is! String) {
        continue;
      }
      final stage = _normalizeStage(item);
      if (_stageToRole.containsKey(stage) && !path.contains(stage)) {
        path.add(stage);
      }
    }

    if (path.isEmpty) {
      return List<String>.from(_defaultApprovalPath);
    }

    return path;
  }

  static Future<String> _currentUserRole() async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final doc = await _db.collection('users').doc(user.uid).get();
    final role = _normalizeRole((doc.data()?['role'] as String?));
    if (role.isEmpty) {
      return 'employee';
    }
    return role;
  }

  static Future<String> fetchMyApprovalStage() async {
    final role = await _currentUserRole();
    final stage = _roleToStage[role];
    if (stage == null) {
      throw Exception('Aap manager/hr/admin approval role me nahi hain.');
    }
    return stage;
  }

  static Future<List<String>> _resolveApprovalPath() async {
    final users = await _db.collection('users').get();
    final roles = <String>{};

    for (final doc in users.docs) {
      final role = _normalizeRole((doc.data()['role'] as String?));
      if (role.isNotEmpty) {
        roles.add(role);
      }
    }

    final path = <String>[];
    if (roles.contains('manager')) {
      path.add('MANAGER');
    }
    if (roles.contains('hr')) {
      path.add('HR');
    }
    path.add('ADMIN');

    return path;
  }

  static Future<List<String>> _userIdsByRole(String role) async {
    final normalizedRole = _normalizeRole(role);
    final users = await _db.collection('users').get();

    final ids = <String>[];
    for (final doc in users.docs) {
      final userRole = _normalizeRole((doc.data()['role'] as String?));
      if (userRole == normalizedRole) {
        ids.add(doc.id);
      }
    }
    return ids;
  }

  static Future<void> _notifyRole({
    required String role,
    required String type,
    required String title,
    required String body,
    Map<String, dynamic>? data,
  }) async {
    final recipients = await _userIdsByRole(role);
    for (final uid in recipients) {
      await NotificationService.createUserNotification(
        userId: uid,
        type: type,
        title: title,
        body: body,
        data: data,
      );
    }
  }

  static String _dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime _stripTime(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  static String _safeText(dynamic value) {
    if (value is String) {
      return value.trim();
    }
    return '';
  }

  static int _safeInt(dynamic value) {
    if (value is num) {
      return value.toInt();
    }
    return 0;
  }

  static List<Map<String, dynamic>> _sanitizeAttachments(
    List<Map<String, dynamic>> attachments,
  ) {
    final list = <Map<String, dynamic>>[];

    for (final item in attachments) {
      final url = _safeText(item['url']);
      if (url.isEmpty) {
        continue;
      }

      final fileName = _safeText(item['fileName']);
      list.add({
        'fileName': fileName.isEmpty ? 'document' : fileName,
        'url': url,
        'extension': _safeText(item['extension']),
        'sizeBytes': _safeInt(item['sizeBytes']),
        'contentType': _safeText(item['contentType']),
        'storagePath': _safeText(item['storagePath']),
        'uploadedAt': _safeText(item['uploadedAt']),
        'uploadedBy': _safeText(item['uploadedBy']),
      });
    }

    return list;
  }

  static DateTime _parseDateKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) {
      throw Exception('Invalid date format in leave request.');
    }

    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);

    if (y == null || m == null || d == null) {
      throw Exception('Invalid date format in leave request.');
    }

    return DateTime(y, m, d);
  }

  static bool _rangesOverlap(
    DateTime aStart,
    DateTime aEnd,
    DateTime bStart,
    DateTime bEnd,
  ) {
    return !aEnd.isBefore(bStart) && !bEnd.isBefore(aStart);
  }

  static int dayCount(DateTime start, DateTime end) {
    final s = _stripTime(start);
    final e = _stripTime(end);
    return e.difference(s).inDays + 1;
  }

  static Future<LeaveDayCalculation> previewLeaveDayCalculation({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final branchId = await BranchService.fetchMyBranchId();
    return HolidayService.calculateLeaveDays(
      startDate: startDate,
      endDate: endDate,
      branchId: branchId,
    );
  }

  static Future<LeaveBalanceSummary> fetchMyLeaveBalanceSummary({
    int? year,
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final branchId = await BranchService.fetchMyBranchId();

    return fetchEmployeeLeaveBalanceSummary(
      employeeId: user.uid,
      year: year ?? DateTime.now().year,
      branchId: branchId,
    );
  }

  static Future<LeaveBalanceSummary> fetchEmployeeLeaveBalanceSummary({
    required String employeeId,
    required int year,
    String? branchId,
  }) async {
    final safeBranch = _normalizeBranchId(
      branchId ?? await BranchService.fetchUserBranchId(employeeId),
    );
    final yearStart = DateTime(year, 1, 1);
    final yearEnd = DateTime(year, 12, 31);
    final weeklyOffDays =
        await HolidayService.fetchWeeklyOffDays(branchId: safeBranch);
    final holidayDateKeys = await HolidayService.fetchHolidayDateKeysInRange(
      startDate: yearStart,
      endDate: yearEnd,
      branchId: safeBranch,
    );
    final leaveQuota = _effectiveLeaveQuota(
      await BranchService.fetchLeaveQuotaForBranch(
        branchId: safeBranch,
      ),
    );

    final usedByType = <String, int>{
      for (final entry in leaveQuota.entries) entry.key: 0,
    };
    var unpaidUsed = 0;

    final approved = await _db
        .collection(_collection)
        .where('employeeId', isEqualTo: employeeId)
        .where('status', isEqualTo: 'APPROVED')
        .get();

    for (final doc in approved.docs) {
      final data = doc.data();
      final requestBranch = _normalizeBranchId(data['branchId'] as String?);
      if (requestBranch != safeBranch) {
        continue;
      }

      final startKey = data['startDate'] as String?;
      final endKey = data['endDate'] as String?;
      if (startKey == null || endKey == null) {
        continue;
      }

      final start = _parseDateKey(startKey);
      final end = _parseDateKey(endKey);
      if (!_rangesOverlap(start, end, yearStart, yearEnd)) {
        continue;
      }

      final overlapStart = start.isAfter(yearStart) ? start : yearStart;
      final overlapEnd = end.isBefore(yearEnd) ? end : yearEnd;
      final daysInYear = HolidayService.computeLeaveDaysFromPolicy(
        startDate: overlapStart,
        endDate: overlapEnd,
        holidayDateKeys: holidayDateKeys,
        weeklyOffDays: weeklyOffDays,
      ).workingDays;

      if (daysInYear <= 0) {
        continue;
      }

      final type = (data['leaveType'] as String? ?? 'UNPAID').toUpperCase();
      if (usedByType.containsKey(type)) {
        usedByType[type] = (usedByType[type] ?? 0) + daysInYear;
      } else {
        unpaidUsed += daysInYear;
      }
    }

    final balances = <String, LeaveBalance>{};
    for (final entry in leaveQuota.entries) {
      balances[entry.key] = LeaveBalance(
        type: entry.key,
        quota: entry.value,
        used: usedByType[entry.key] ?? 0,
      );
    }

    return LeaveBalanceSummary(
      year: year,
      balances: balances,
      unpaidUsed: unpaidUsed,
    );
  }

  static Future<void> submitLeaveRequest({
    required DateTime startDate,
    required DateTime endDate,
    required String leaveType,
    required String reason,
    List<Map<String, dynamic>> attachments = const <Map<String, dynamic>>[],
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }
    final branchProfile = await BranchService.fetchMyBranchProfile();
    final leaveQuota = _effectiveLeaveQuota(branchProfile.leaveQuota);

    final start = _stripTime(startDate);
    final end = _stripTime(endDate);

    if (end.isBefore(start)) {
      throw Exception('End date, start date se pehle nahi ho sakti.');
    }

    final totalSelectedDays = dayCount(start, end);
    if (totalSelectedDays > 30) {
      throw Exception('Single leave request maximum 30 days tak allowed hai.');
    }

    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw Exception('Reason likhna zaroori hai.');
    }

    final cleanType = leaveType.trim().toUpperCase();
    if (cleanType.isEmpty) {
      throw Exception('Leave type select karo.');
    }

    final sanitizedAttachments = _sanitizeAttachments(attachments);
    if (cleanType == 'SICK' && sanitizedAttachments.isEmpty) {
      throw Exception(
        'SICK leave ke liye medical certificate/document attach karna zaroori hai.',
      );
    }

    final leaveDayCalculation = await HolidayService.calculateLeaveDays(
      startDate: start,
      endDate: end,
      branchId: branchProfile.branchId,
    );
    final days = leaveDayCalculation.workingDays;
    if (days <= 0) {
      throw Exception(
        'Selected range me sirf holiday/weekly off hai. Leave days 0 bane.',
      );
    }

    if (leaveQuota.containsKey(cleanType)) {
      if (start.year != end.year) {
        throw Exception(
          'Paid leave ke liye same year ki date range select karo.',
        );
      }

      final summary = await fetchEmployeeLeaveBalanceSummary(
        employeeId: user.uid,
        year: start.year,
        branchId: branchProfile.branchId,
      );
      final available = summary.balances[cleanType]?.remaining ??
          (leaveQuota[cleanType] ?? 0);

      if (days > available) {
        throw Exception(
          '$cleanType leave balance kam hai. Remaining: $available day(s).',
        );
      }
    }

    final existing = await _db
        .collection(_collection)
        .where('employeeId', isEqualTo: user.uid)
        .where('status', whereIn: ['PENDING', 'APPROVED']).get();

    for (final doc in existing.docs) {
      final data = doc.data();
      final existingStartKey = data['startDate'] as String?;
      final existingEndKey = data['endDate'] as String?;
      if (existingStartKey == null || existingEndKey == null) {
        continue;
      }

      final existingStart = _parseDateKey(existingStartKey);
      final existingEnd = _parseDateKey(existingEndKey);

      if (_rangesOverlap(start, end, existingStart, existingEnd)) {
        throw Exception(
            'Selected dates ke liye leave request already exist karti hai.');
      }
    }

    final approvalPath = await _resolveApprovalPath();
    final currentStage = approvalPath.first;

    final ref = await _db.collection(_collection).add({
      'employeeId': user.uid,
      'startDate': _dateKey(start),
      'endDate': _dateKey(end),
      'days': days,
      'totalSelectedDays': totalSelectedDays,
      'excludedHolidayDays': leaveDayCalculation.excludedHolidayDays,
      'excludedWeeklyOffDays': leaveDayCalculation.excludedWeeklyOffDays,
      'excludedDateKeys': leaveDayCalculation.excludedDateKeys,
      'leaveType': cleanType,
      'reason': cleanReason,
      'branchId': branchProfile.branchId,
      'branchName': branchProfile.name,
      'attachments': sanitizedAttachments,
      'attachmentCount': sanitizedAttachments.length,
      'status': 'PENDING',
      'approvalPath': approvalPath,
      'approvalStage': currentStage,
      'managerApprovalStatus': approvalPath.contains('MANAGER')
          ? (currentStage == 'MANAGER' ? 'PENDING' : 'WAITING')
          : 'SKIPPED',
      'hrApprovalStatus': approvalPath.contains('HR')
          ? (currentStage == 'HR' ? 'PENDING' : 'WAITING')
          : 'SKIPPED',
      'adminApprovalStatus': currentStage == 'ADMIN' ? 'PENDING' : 'WAITING',
      'managerId': null,
      'hrId': null,
      'adminId': null,
      'managerComment': '',
      'hrComment': '',
      'adminComment': '',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final targetRole = _stageToRole[currentStage];
    if (targetRole != null) {
      await _notifyRole(
        role: targetRole,
        type: 'LEAVE_APPROVAL_ACTION',
        title: 'Leave Approval Required ($currentStage)',
        body:
            '$cleanType leave request ${_dateKey(start)} to ${_dateKey(end)} approval ke liye pending hai.',
        data: {
          'requestId': ref.id,
          'stage': currentStage,
          'employeeId': user.uid,
        },
      );
    }

    await AuditLogService.logCurrentUserAction(
      module: 'LEAVE',
      action: 'LEAVE_REQUEST_SUBMITTED',
      entityType: 'LEAVE_REQUEST',
      entityId: ref.id,
      description: '$cleanType leave request submitted for approval.',
      data: {
        'startDate': _dateKey(start),
        'endDate': _dateKey(end),
        'leaveType': cleanType,
        'days': days,
        'approvalStage': currentStage,
        'branchId': branchProfile.branchId,
        'branchName': branchProfile.name,
        'attachmentCount': sanitizedAttachments.length,
      },
    );
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> myLeaveRequestsStream() {
    final user = _currentUser;
    if (user == null) {
      return const Stream.empty();
    }

    return _db
        .collection(_collection)
        .where('employeeId', isEqualTo: user.uid)
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>>
      pendingLeaveRequestsStream() {
    return _pendingLeaveRequestsByRole();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>>
      _pendingLeaveRequestsByRole() async* {
    final stage = await fetchMyApprovalStage();
    yield* _db
        .collection(_collection)
        .where('status', isEqualTo: 'PENDING')
        .where('approvalStage', isEqualTo: stage)
        .snapshots();
  }

  static Future<void> approveLeaveRequest({
    required String requestId,
    required String managerComment,
  }) async {
    await _updateLeaveStatus(
      requestId: requestId,
      status: 'APPROVED',
      managerComment: managerComment,
    );
  }

  static Future<void> rejectLeaveRequest({
    required String requestId,
    required String managerComment,
  }) async {
    await _updateLeaveStatus(
      requestId: requestId,
      status: 'REJECTED',
      managerComment: managerComment,
    );
  }

  static Future<void> _updateLeaveStatus({
    required String requestId,
    required String status,
    required String managerComment,
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Approver not logged in.');
    }
    final actorRole = await _currentUserRole();
    final actorStage = _roleToStage[actorRole];
    if (actorStage == null) {
      throw Exception('Aap manager/hr/admin approval role me nahi hain.');
    }

    final isApprove = status == 'APPROVED';
    final isReject = status == 'REJECTED';
    if (!isApprove && !isReject) {
      throw Exception('Invalid leave action.');
    }

    final docRef = _db.collection(_collection).doc(requestId);
    String? employeeId;
    String? startDate;
    String? endDate;
    String? leaveType;
    String? nextStage;

    await _db.runTransaction((tx) async {
      final snapshot = await tx.get(docRef);
      if (!snapshot.exists) {
        throw Exception('Leave request nahi mili.');
      }

      final data = snapshot.data()!;
      if ((data['status'] as String?) != 'PENDING') {
        throw Exception('Yeh request already processed hai.');
      }

      final approvalPath = _normalizedApprovalPath(data['approvalPath']);
      var currentStage = _normalizeStage(data['approvalStage']);
      if (currentStage.isEmpty) {
        currentStage = approvalPath.first;
      }

      if (currentStage != actorStage) {
        throw Exception(
          'Yeh request abhi $currentStage stage par hai. Aap $actorStage action nahi kar sakte.',
        );
      }

      employeeId = data['employeeId'] as String?;
      startDate = data['startDate'] as String?;
      endDate = data['endDate'] as String?;
      leaveType = data['leaveType'] as String?;

      final roleStatusField = '${actorRole}ApprovalStatus';
      final roleCommentField = '${actorRole}Comment';
      final roleIdField = '${actorRole}Id';
      final roleActionAtField = '${actorRole}ActionAt';

      final update = <String, dynamic>{
        roleStatusField: isApprove ? 'APPROVED' : 'REJECTED',
        roleCommentField: managerComment.trim(),
        roleIdField: actor.uid,
        roleActionAtField: FieldValue.serverTimestamp(),
        // Backward-compat fields for old UI/data.
        'managerId': actor.uid,
        'managerComment': managerComment.trim(),
        'lastActionBy': actor.uid,
        'lastActionByRole': actorStage,
        'lastActionAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (isReject) {
        update['status'] = 'REJECTED';
        update['approvalStage'] = 'REJECTED';
      } else {
        final index = approvalPath.indexOf(currentStage);
        if (index < 0) {
          throw Exception('Approval path invalid hai.');
        }

        if (index < approvalPath.length - 1) {
          nextStage = approvalPath[index + 1];
          update['approvalStage'] = nextStage;
          final nextRole = _stageToRole[nextStage!];
          if (nextRole != null) {
            update['${nextRole}ApprovalStatus'] = 'PENDING';
          }
        } else {
          update['status'] = 'APPROVED';
          update['approvalStage'] = 'COMPLETED';
          nextStage = null;
        }
      }

      tx.update(docRef, update);
    });

    final recipientId = employeeId;
    if (recipientId == null || recipientId.isEmpty) {
      return;
    }

    final range = '${startDate ?? '-'} to ${endDate ?? '-'}';
    final type = (leaveType ?? 'LEAVE').toUpperCase();

    if (isReject) {
      await NotificationService.createUserNotification(
        userId: recipientId,
        type: 'LEAVE_STATUS',
        title: 'Leave Request Rejected',
        body: '$type leave ($range) $actorStage stage par reject ho gayi hai.',
        data: {
          'requestId': requestId,
          'status': status,
          'stage': actorStage,
          'startDate': startDate,
          'endDate': endDate,
        },
      );

      await AuditLogService.logCurrentUserAction(
        module: 'LEAVE',
        action: 'LEAVE_REQUEST_REJECTED',
        entityType: 'LEAVE_REQUEST',
        entityId: requestId,
        description: '$actorStage rejected leave request.',
        data: {
          'employeeId': recipientId,
          'leaveType': type,
          'range': range,
          'stage': actorStage,
          'comment': managerComment.trim(),
        },
      );
      return;
    }

    final upcomingStage = nextStage;
    if (upcomingStage == null) {
      await NotificationService.createUserNotification(
        userId: recipientId,
        type: 'LEAVE_STATUS',
        title: 'Leave Request Approved',
        body:
            '$type leave ($range) final approval ke saath approve ho gayi hai.',
        data: {
          'requestId': requestId,
          'status': 'APPROVED',
          'stage': 'COMPLETED',
          'startDate': startDate,
          'endDate': endDate,
        },
      );

      await AuditLogService.logCurrentUserAction(
        module: 'LEAVE',
        action: 'LEAVE_REQUEST_APPROVED',
        entityType: 'LEAVE_REQUEST',
        entityId: requestId,
        description: '$actorStage approved leave request (final stage).',
        data: {
          'employeeId': recipientId,
          'leaveType': type,
          'range': range,
          'stage': actorStage,
          'comment': managerComment.trim(),
          'isFinalApproval': true,
        },
      );
      return;
    }

    final nextRole = _stageToRole[upcomingStage];
    if (nextRole != null) {
      await _notifyRole(
        role: nextRole,
        type: 'LEAVE_APPROVAL_ACTION',
        title: 'Leave Approval Required ($upcomingStage)',
        body:
            '$type leave request ($range) ab $upcomingStage stage ke approval ke liye pending hai.',
        data: {
          'requestId': requestId,
          'stage': upcomingStage,
          'employeeId': recipientId,
        },
      );
    }

    await NotificationService.createUserNotification(
      userId: recipientId,
      type: 'LEAVE_STATUS',
      title: 'Leave Request Forwarded',
      body:
          '$type leave ($range) $actorStage se approve hokar $upcomingStage stage par chali gayi hai.',
      data: {
        'requestId': requestId,
        'status': 'PENDING',
        'stage': upcomingStage,
        'startDate': startDate,
        'endDate': endDate,
      },
    );

    await AuditLogService.logCurrentUserAction(
      module: 'LEAVE',
      action: 'LEAVE_REQUEST_FORWARDED',
      entityType: 'LEAVE_REQUEST',
      entityId: requestId,
      description: '$actorStage approved and forwarded leave request.',
      data: {
        'employeeId': recipientId,
        'leaveType': type,
        'range': range,
        'fromStage': actorStage,
        'toStage': upcomingStage,
        'comment': managerComment.trim(),
      },
    );
  }
}
