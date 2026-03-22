import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'audit_log_service.dart';

class TimesheetProjectUtilization {
  final String project;
  final double totalHours;
  final int taskCount;

  const TimesheetProjectUtilization({
    required this.project,
    required this.totalHours,
    required this.taskCount,
  });
}

class TimesheetEmployeeUtilization {
  final String employeeId;
  final String employeeName;
  final double totalHours;
  final int daysSubmitted;

  const TimesheetEmployeeUtilization({
    required this.employeeId,
    required this.employeeName,
    required this.totalHours,
    required this.daysSubmitted,
  });

  double get averageHoursPerDay {
    if (daysSubmitted <= 0) {
      return 0;
    }
    return totalHours / daysSubmitted;
  }
}

class TimesheetUtilizationSummary {
  final int dateRangeDays;
  final int recordCount;
  final int uniqueEmployees;
  final double totalHours;
  final List<TimesheetEmployeeUtilization> employees;
  final List<TimesheetProjectUtilization> projects;

  const TimesheetUtilizationSummary({
    required this.dateRangeDays,
    required this.recordCount,
    required this.uniqueEmployees,
    required this.totalHours,
    required this.employees,
    required this.projects,
  });
}

class TimesheetService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String _collection = 'timesheets';

  static User? get _currentUser => FirebaseAuth.instance.currentUser;

  static String _normalize(String? value) {
    return (value ?? '').trim();
  }

  static String _normalizeUpper(String? value) {
    return _normalize(value).toUpperCase();
  }

  static String _normalizeRole(String? role) {
    final clean = _normalize(role).toLowerCase();
    return clean.isEmpty ? 'employee' : clean;
  }

  static double _safeDouble(dynamic value, {double fallback = 0}) {
    if (value is num) {
      return value.toDouble();
    }
    return fallback;
  }

  static String _dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _monthKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  static DateTime _stripTime(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  static String _docId(String userId, String dateKey) {
    return '$userId-$dateKey';
  }

  static Future<String> _currentUserRole() async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final doc = await _db.collection('users').doc(user.uid).get();
    return _normalizeRole(doc.data()?['role'] as String?);
  }

  static Future<String> fetchMyRole() async {
    return _currentUserRole();
  }

  static Future<void> ensureManagerReportAccess() async {
    final role = await _currentUserRole();
    if (role != 'manager' && role != 'hr' && role != 'admin') {
      throw Exception(
          'Utilization report access sirf manager/hr/admin ke liye hai.');
    }
  }

  static Future<String> _currentUserName() async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final userDoc = await _db.collection('users').doc(user.uid).get();
    final data = userDoc.data();

    final name = _normalize(data?['name'] as String?);
    if (name.isNotEmpty) {
      return name;
    }

    final email = _normalize(user.email);
    if (email.isNotEmpty) {
      return email;
    }

    final phone = _normalize(user.phoneNumber);
    if (phone.isNotEmpty) {
      return phone;
    }

    return user.uid;
  }

  static List<Map<String, dynamic>> normalizeEntries(dynamic rawEntries) {
    if (rawEntries is! List) {
      return <Map<String, dynamic>>[];
    }

    final list = <Map<String, dynamic>>[];
    for (final item in rawEntries) {
      if (item is! Map) {
        continue;
      }

      final project = _normalize(item['project'] as String?);
      final task = _normalize(item['task'] as String?);
      final note = _normalize(item['note'] as String?);
      final hours = _safeDouble(item['hours'], fallback: double.nan);

      if (project.isEmpty || task.isEmpty || hours.isNaN || hours <= 0) {
        continue;
      }

      list.add({
        'project': project,
        'task': task,
        'hours': hours,
        'note': note,
      });
    }

    return list;
  }

  static Future<void> submitDailyTimesheet({
    required DateTime date,
    required List<Map<String, dynamic>> entries,
    String notes = '',
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final cleanEntries = normalizeEntries(entries);
    if (cleanEntries.isEmpty) {
      throw Exception('Kam se kam 1 valid project/task entry add karo.');
    }

    if (cleanEntries.length > 30) {
      throw Exception('Single day me maximum 30 task entries allowed hain.');
    }

    final day = _stripTime(date);
    final today = _stripTime(DateTime.now());
    if (day.isAfter(today)) {
      throw Exception('Future date ke liye timesheet submit nahi kar sakte.');
    }

    var totalHours = 0.0;
    final projects = <String>{};

    for (final item in cleanEntries) {
      final hours = _safeDouble(item['hours']);
      if (hours <= 0) {
        throw Exception('Hours 0 se zyada hone chahiye.');
      }

      if (hours > 24) {
        throw Exception('Single task hours 24 se zyada nahi ho sakte.');
      }

      totalHours += hours;
      projects.add(_normalizeUpper(item['project'] as String?));
    }

    if (totalHours > 24) {
      throw Exception('Daily total hours 24 se zyada nahi ho sakte.');
    }

    final employeeName = await _currentUserName();
    final dateKey = _dateKey(day);
    final docRef = _db.collection(_collection).doc(_docId(user.uid, dateKey));

    await docRef.set(
      {
        'employeeId': user.uid,
        'employeeName': employeeName,
        'date': dateKey,
        'monthKey': _monthKey(day),
        'entries': cleanEntries,
        'entryCount': cleanEntries.length,
        'projectCount': projects.length,
        'totalHours': totalHours,
        'notes': _normalize(notes),
        'status': 'SUBMITTED',
        'submittedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    await AuditLogService.logCurrentUserAction(
      module: 'TIMESHEET',
      action: 'TIMESHEET_SUBMITTED',
      entityType: 'TIMESHEET',
      entityId: _docId(user.uid, dateKey),
      description: 'Daily project-hour timesheet submitted.',
      data: {
        'date': dateKey,
        'entryCount': cleanEntries.length,
        'projectCount': projects.length,
        'totalHours': totalHours,
      },
    );
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> myTimesheetsStream() {
    final user = _currentUser;
    if (user == null) {
      return const Stream.empty();
    }

    return _db
        .collection(_collection)
        .where('employeeId', isEqualTo: user.uid)
        .snapshots();
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> myTimesheetByDateStream(
    DateTime date,
  ) {
    final user = _currentUser;
    if (user == null) {
      return const Stream.empty();
    }

    final day = _stripTime(date);
    final dateKey = _dateKey(day);
    final id = _docId(user.uid, dateKey);

    return _db.collection(_collection).doc(id).snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> timesheetsRangeStream({
    required DateTime startDate,
    required DateTime endDate,
  }) async* {
    await ensureManagerReportAccess();

    final start = _stripTime(startDate);
    final end = _stripTime(endDate);

    if (end.isBefore(start)) {
      throw Exception('End date start date se pehle nahi ho sakti.');
    }

    yield* _db
        .collection(_collection)
        .where('date', isGreaterThanOrEqualTo: _dateKey(start))
        .where('date', isLessThanOrEqualTo: _dateKey(end))
        .snapshots();
  }

  static TimesheetUtilizationSummary summarizeTimesheets({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    required DateTime startDate,
    required DateTime endDate,
  }) {
    final start = _stripTime(startDate);
    final end = _stripTime(endDate);
    final rangeDays = end.difference(start).inDays + 1;

    final employeeAgg = <String, Map<String, dynamic>>{};
    final projectAgg = <String, Map<String, dynamic>>{};
    var totalHours = 0.0;

    for (final doc in docs) {
      final data = doc.data();
      final employeeId = _normalize(data['employeeId'] as String?);
      if (employeeId.isEmpty) {
        continue;
      }

      final employeeName = _normalize(data['employeeName'] as String?);
      final date = _normalize(data['date'] as String?);
      final entries = normalizeEntries(data['entries']);
      final recordHours = _safeDouble(data['totalHours']);

      totalHours += recordHours;

      final employee = employeeAgg.putIfAbsent(employeeId, () {
        return <String, dynamic>{
          'employeeName': employeeName.isEmpty ? employeeId : employeeName,
          'totalHours': 0.0,
          'dates': <String>{},
        };
      });

      employee['totalHours'] =
          (_safeDouble(employee['totalHours']) + recordHours);
      if (date.isNotEmpty) {
        final set = employee['dates'] as Set<String>;
        set.add(date);
      }

      for (final entry in entries) {
        final project = _normalizeUpper(entry['project'] as String?);
        if (project.isEmpty) {
          continue;
        }

        final item = projectAgg.putIfAbsent(project, () {
          return <String, dynamic>{
            'totalHours': 0.0,
            'taskCount': 0,
          };
        });

        item['totalHours'] =
            (_safeDouble(item['totalHours']) + _safeDouble(entry['hours']));
        item['taskCount'] = ((item['taskCount'] as int?) ?? 0) + 1;
      }
    }

    final employees = employeeAgg.entries.map((entry) {
      final map = entry.value;
      final dates = map['dates'] as Set<String>;
      return TimesheetEmployeeUtilization(
        employeeId: entry.key,
        employeeName: map['employeeName'] as String? ?? entry.key,
        totalHours: _safeDouble(map['totalHours']),
        daysSubmitted: dates.length,
      );
    }).toList()
      ..sort((a, b) => b.totalHours.compareTo(a.totalHours));

    final projects = projectAgg.entries.map((entry) {
      final map = entry.value;
      return TimesheetProjectUtilization(
        project: entry.key,
        totalHours: _safeDouble(map['totalHours']),
        taskCount: (map['taskCount'] as int?) ?? 0,
      );
    }).toList()
      ..sort((a, b) => b.totalHours.compareTo(a.totalHours));

    return TimesheetUtilizationSummary(
      dateRangeDays: rangeDays < 1 ? 1 : rangeDays,
      recordCount: docs.length,
      uniqueEmployees: employees.length,
      totalHours: totalHours,
      employees: employees,
      projects: projects,
    );
  }
}
