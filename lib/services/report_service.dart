import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'audit_log_service.dart';
import 'branch_service.dart';
import 'holiday_service.dart';

class DailyAbsenceTrend {
  final String dateKey;
  final int presentCount;
  final int absentCount;
  final bool excluded;
  final String exclusionReason;

  const DailyAbsenceTrend({
    required this.dateKey,
    required this.presentCount,
    required this.absentCount,
    required this.excluded,
    required this.exclusionReason,
  });
}

class OvertimeEmployeeSummary {
  final String employeeId;
  final String employeeName;
  final double overtimeHours;
  final int overtimeDays;
  final int overtimeBreaches;

  const OvertimeEmployeeSummary({
    required this.employeeId,
    required this.employeeName,
    required this.overtimeHours,
    required this.overtimeDays,
    required this.overtimeBreaches,
  });
}

class ComplianceMonthlyReport {
  final String monthKey;
  final String branchId;
  final String branchName;
  final int workforceCount;
  final int workingDaysCount;
  final int attendanceRecords;
  final int uniquePresentEmployees;
  final int completePunchRecords;
  final int missingPunchOutRecords;
  final int suspiciousRecords;
  final int mockLocationFlags;
  final int lowLivenessFlags;
  final int lateInRecords;
  final int earlyOutRecords;
  final double overtimeHours;
  final int overtimeRecords;
  final int overtimeBreachRecords;
  final Map<String, int> auditModuleCounts;
  final List<DailyAbsenceTrend> absenceTrend;
  final List<OvertimeEmployeeSummary> overtimeEmployees;

  const ComplianceMonthlyReport({
    required this.monthKey,
    required this.branchId,
    required this.branchName,
    required this.workforceCount,
    required this.workingDaysCount,
    required this.attendanceRecords,
    required this.uniquePresentEmployees,
    required this.completePunchRecords,
    required this.missingPunchOutRecords,
    required this.suspiciousRecords,
    required this.mockLocationFlags,
    required this.lowLivenessFlags,
    required this.lateInRecords,
    required this.earlyOutRecords,
    required this.overtimeHours,
    required this.overtimeRecords,
    required this.overtimeBreachRecords,
    required this.auditModuleCounts,
    required this.absenceTrend,
    required this.overtimeEmployees,
  });

  int get totalAbsentAcrossWorkingDays {
    var total = 0;
    for (final item in absenceTrend) {
      if (!item.excluded) {
        total += item.absentCount;
      }
    }
    return total;
  }
}

class ReportService {
  static final _db = FirebaseFirestore.instance;
  static const double _livenessThreshold = 0.55;

  static String _uid() => FirebaseAuth.instance.currentUser!.uid;

  static String _monthKey(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  static String _dateKey(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static DateTime _stripTime(DateTime d) {
    return DateTime(d.year, d.month, d.day);
  }

  static DateTime? _parseDate(String key) {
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

  static int _safeInt(dynamic value, {int fallback = 0}) {
    if (value is num) {
      return value.toInt();
    }
    return fallback;
  }

  static double _safeDouble(dynamic value, {double fallback = 0.0}) {
    if (value is num) {
      return value.toDouble();
    }
    return fallback;
  }

  static String _normalizeRole(String? role) {
    final clean = (role ?? '').trim().toLowerCase();
    if (clean.isEmpty) {
      return 'employee';
    }
    return clean;
  }

  static String _normalizeBranchId(String? branchId) {
    final clean = (branchId ?? '').trim().toLowerCase();
    if (clean.isEmpty) {
      return BranchService.defaultBranchId;
    }
    return clean;
  }

  static String _branchFromAttendance(
    Map<String, dynamic> data, {
    String fallback = BranchService.defaultBranchId,
  }) {
    final branchId = _normalizeBranchId(data['branchId'] as String?);
    if (branchId.isNotEmpty) {
      return branchId;
    }
    return fallback;
  }

  static bool _isMockFlag(Map<String, dynamic> data) {
    if (data['antiFraudLocationMockDetected'] == true) {
      return true;
    }

    final inLoc = data['punchInLocation'];
    if (inLoc is Map && inLoc['isMocked'] == true) {
      return true;
    }

    final outLoc = data['punchOutLocation'];
    if (outLoc is Map && outLoc['isMocked'] == true) {
      return true;
    }
    return false;
  }

  static bool _isLowLiveness(Map<String, dynamic> data) {
    final inScore = _safeDouble(data['punchInLivenessScore'], fallback: -1);
    final outScore = _safeDouble(data['punchOutLivenessScore'], fallback: -1);

    final inLow = inScore >= 0 && inScore < _livenessThreshold;
    final outLow = outScore >= 0 && outScore < _livenessThreshold;
    return inLow || outLow;
  }

  static int _resolveOvertimeSeconds(Map<String, dynamic> data) {
    final overtime = _safeInt(data['overtimeSeconds']);
    if (overtime > 0) {
      return overtime;
    }

    final totalSeconds = _safeInt(data['totalSeconds']);
    if (totalSeconds > 8 * 3600) {
      return totalSeconds - (8 * 3600);
    }
    return 0;
  }

  static String _employeeNameFromUser(Map<String, dynamic>? data, String uid) {
    final name = (data?['name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }

    final email = (data?['email'] as String?)?.trim();
    if (email != null && email.isNotEmpty) {
      return email;
    }

    return uid;
  }

  static DateTime? _attendanceDate(
    Map<String, dynamic> data,
    String docId,
    String uid,
  ) {
    final field = data['date'];
    if (field is String) {
      final parsed = _parseDate(field);
      if (parsed != null) {
        return parsed;
      }
    }

    final prefix = '$uid-';
    if (docId.startsWith(prefix)) {
      return _parseDate(docId.substring(prefix.length));
    }
    return null;
  }

  static Future<Set<String>> _holidayDateKeysForAllBranches({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final snapshot = await _db
        .collection('holiday_calendar')
        .where('date', isGreaterThanOrEqualTo: _dateKey(startDate))
        .where('date', isLessThanOrEqualTo: _dateKey(endDate))
        .get();

    final keys = <String>{};
    final pattern = RegExp(r'(\d{4}-\d{2}-\d{2})$');

    for (final doc in snapshot.docs) {
      final data = doc.data();
      final date = data['date'] as String?;
      if (date != null && date.isNotEmpty) {
        keys.add(date);
        continue;
      }

      final match = pattern.firstMatch(doc.id);
      if (match != null) {
        keys.add(match.group(1)!);
      }
    }
    return keys;
  }

  static Future<Map<String, int>> _auditModuleCounts({
    required DateTime monthStart,
    required DateTime nextMonthStart,
    String? branchId,
  }) async {
    final snapshot = await _db
        .collection('audit_logs')
        .where(
          'createdAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(monthStart),
        )
        .where(
          'createdAt',
          isLessThan: Timestamp.fromDate(nextMonthStart),
        )
        .get();

    final counts = <String, int>{};
    final safeBranch = (branchId ?? '').trim().toLowerCase();

    for (final doc in snapshot.docs) {
      final data = doc.data();
      if (safeBranch.isNotEmpty) {
        final payload = data['data'];
        final payloadBranch = payload is Map
            ? _normalizeBranchId(payload['branchId'] as String?)
            : '';
        if (payloadBranch != safeBranch) {
          continue;
        }
      }

      final module = ((data['module'] as String?) ?? 'UNKNOWN').trim();
      final key = module.isEmpty ? 'UNKNOWN' : module.toUpperCase();
      counts[key] = (counts[key] ?? 0) + 1;
    }

    return counts;
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> dailyAttendance() {
    return _db
        .collection('attendance')
        .where('uid', isEqualTo: _uid())
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> monthlyAttendance(
      String monthKey) {
    return _db
        .collection('attendance')
        .where('uid', isEqualTo: _uid())
        .where('date', isGreaterThanOrEqualTo: "$monthKey-01")
        .where('date', isLessThanOrEqualTo: "$monthKey-31")
        .snapshots();
  }

  static Future<ComplianceMonthlyReport> buildMonthlyComplianceReport({
    required DateTime month,
    String? branchId,
    double overtimeBreachHours = 2.0,
  }) async {
    final monthStart = DateTime(month.year, month.month, 1);
    final nextMonthStart = DateTime(month.year, month.month + 1, 1);
    final monthEnd = DateTime(month.year, month.month + 1, 0);
    final today = _stripTime(DateTime.now());
    final reportEnd = monthEnd.isBefore(today) ? monthEnd : today;

    final safeBranchFilter = (branchId ?? '').trim().toLowerCase();
    final branchName = safeBranchFilter.isEmpty
        ? 'All Branches'
        : (await BranchService.fetchBranchProfile(safeBranchFilter)).name;

    final attendanceSnapshot = await _db
        .collection('attendance')
        .where('date', isGreaterThanOrEqualTo: _dateKey(monthStart))
        .where('date', isLessThanOrEqualTo: _dateKey(monthEnd))
        .get();

    final usersSnapshot = await _db.collection('users').get();
    final usersById = <String, Map<String, dynamic>>{};
    var workforceCount = 0;

    for (final doc in usersSnapshot.docs) {
      final data = doc.data();
      usersById[doc.id] = data;

      final role = _normalizeRole(data['role'] as String?);
      if (role == 'admin') {
        continue;
      }

      if (safeBranchFilter.isNotEmpty) {
        final userBranch = _normalizeBranchId(data['branchId'] as String?);
        if (userBranch != safeBranchFilter) {
          continue;
        }
      }
      workforceCount += 1;
    }

    Set<int> weeklyOffDays;
    Set<String> holidayDateKeys;
    if (safeBranchFilter.isNotEmpty) {
      final list = await Future.wait([
        HolidayService.fetchWeeklyOffDays(branchId: safeBranchFilter),
        HolidayService.fetchHolidayDateKeysInRange(
          startDate: monthStart,
          endDate: reportEnd,
          branchId: safeBranchFilter,
        ),
      ]);
      weeklyOffDays = list[0] as Set<int>;
      holidayDateKeys = list[1] as Set<String>;
    } else {
      weeklyOffDays = <int>{DateTime.sunday};
      holidayDateKeys = await _holidayDateKeysForAllBranches(
        startDate: monthStart,
        endDate: reportEnd,
      );
    }

    final attendanceRecordsByDate = <String, Set<String>>{};
    final uniquePresent = <String>{};

    var attendanceRecords = 0;
    var completePunchRecords = 0;
    var missingPunchOutRecords = 0;
    var suspiciousRecords = 0;
    var mockLocationFlags = 0;
    var lowLivenessFlags = 0;
    var lateInRecords = 0;
    var earlyOutRecords = 0;
    var overtimeHours = 0.0;
    var overtimeRecords = 0;
    var overtimeBreachRecords = 0;

    final overtimeByEmployee = <String, OvertimeEmployeeSummary>{};
    final breachThresholdSeconds =
        (overtimeBreachHours * 3600).clamp(0, 24 * 3600).toInt();

    for (final doc in attendanceSnapshot.docs) {
      final data = doc.data();
      final uid = (data['uid'] as String?)?.trim();
      if (uid == null || uid.isEmpty) {
        continue;
      }

      final docBranch = _branchFromAttendance(data);
      if (safeBranchFilter.isNotEmpty && docBranch != safeBranchFilter) {
        continue;
      }

      final date = _attendanceDate(data, doc.id, uid);
      if (date == null) {
        continue;
      }

      final day = _stripTime(date);
      if (day.isBefore(monthStart) || day.isAfter(monthEnd)) {
        continue;
      }

      attendanceRecords += 1;

      final hasPunchIn = data['punchIn'] != null;
      final hasPunchOut = data['punchOut'] != null;

      if (hasPunchIn) {
        uniquePresent.add(uid);
        final key = _dateKey(day);
        final daySet =
            attendanceRecordsByDate.putIfAbsent(key, () => <String>{});
        daySet.add(uid);
      }

      if (hasPunchIn && hasPunchOut) {
        completePunchRecords += 1;
      } else if (hasPunchIn && !hasPunchOut) {
        missingPunchOutRecords += 1;
      }

      final mock = _isMockFlag(data);
      final lowLiveness = _isLowLiveness(data);
      if (mock) {
        mockLocationFlags += 1;
      }
      if (lowLiveness) {
        lowLivenessFlags += 1;
      }
      if (mock || lowLiveness) {
        suspiciousRecords += 1;
      }

      if (_safeInt(data['lateInMinutes']) > 0) {
        lateInRecords += 1;
      }
      if (_safeInt(data['earlyOutMinutes']) > 0) {
        earlyOutRecords += 1;
      }

      final overtime = _resolveOvertimeSeconds(data);
      if (overtime > 0) {
        overtimeRecords += 1;
        overtimeHours += overtime / 3600.0;

        var employee = overtimeByEmployee[uid];
        employee ??= OvertimeEmployeeSummary(
          employeeId: uid,
          employeeName: _employeeNameFromUser(usersById[uid], uid),
          overtimeHours: 0,
          overtimeDays: 0,
          overtimeBreaches: 0,
        );

        overtimeByEmployee[uid] = OvertimeEmployeeSummary(
          employeeId: employee.employeeId,
          employeeName: employee.employeeName,
          overtimeHours: employee.overtimeHours + (overtime / 3600.0),
          overtimeDays: employee.overtimeDays + 1,
          overtimeBreaches: employee.overtimeBreaches +
              (overtime >= breachThresholdSeconds ? 1 : 0),
        );
      }

      if (overtime >= breachThresholdSeconds) {
        overtimeBreachRecords += 1;
      }
    }

    final absenceTrend = <DailyAbsenceTrend>[];
    var workingDaysCount = 0;

    if (!reportEnd.isBefore(monthStart)) {
      for (var day = monthStart;
          !day.isAfter(reportEnd);
          day = day.add(const Duration(days: 1))) {
        final key = _dateKey(day);
        final presentCount = attendanceRecordsByDate[key]?.length ?? 0;
        final isWeeklyOff = weeklyOffDays.contains(day.weekday);
        final isHoliday = holidayDateKeys.contains(key);

        if (isHoliday || isWeeklyOff) {
          absenceTrend.add(
            DailyAbsenceTrend(
              dateKey: key,
              presentCount: presentCount,
              absentCount: 0,
              excluded: true,
              exclusionReason: isHoliday ? 'Holiday' : 'Weekly Off',
            ),
          );
          continue;
        }

        workingDaysCount += 1;
        final absent =
            workforceCount > presentCount ? workforceCount - presentCount : 0;

        absenceTrend.add(
          DailyAbsenceTrend(
            dateKey: key,
            presentCount: presentCount,
            absentCount: absent,
            excluded: false,
            exclusionReason: '',
          ),
        );
      }
    }

    final auditCounts = await _auditModuleCounts(
      monthStart: monthStart,
      nextMonthStart: nextMonthStart,
      branchId: safeBranchFilter.isEmpty ? null : safeBranchFilter,
    );

    final overtimeEmployees = overtimeByEmployee.values.toList()
      ..sort((a, b) {
        final byHours = b.overtimeHours.compareTo(a.overtimeHours);
        if (byHours != 0) {
          return byHours;
        }
        return b.overtimeDays.compareTo(a.overtimeDays);
      });

    return ComplianceMonthlyReport(
      monthKey: _monthKey(monthStart),
      branchId: safeBranchFilter,
      branchName: branchName,
      workforceCount: workforceCount,
      workingDaysCount: workingDaysCount,
      attendanceRecords: attendanceRecords,
      uniquePresentEmployees: uniquePresent.length,
      completePunchRecords: completePunchRecords,
      missingPunchOutRecords: missingPunchOutRecords,
      suspiciousRecords: suspiciousRecords,
      mockLocationFlags: mockLocationFlags,
      lowLivenessFlags: lowLivenessFlags,
      lateInRecords: lateInRecords,
      earlyOutRecords: earlyOutRecords,
      overtimeHours: overtimeHours,
      overtimeRecords: overtimeRecords,
      overtimeBreachRecords: overtimeBreachRecords,
      auditModuleCounts: auditCounts,
      absenceTrend: absenceTrend,
      overtimeEmployees: overtimeEmployees,
    );
  }

  static Future<String> generateCompliancePdf({
    required ComplianceMonthlyReport report,
  }) async {
    if (kIsWeb) {
      throw Exception(
        'Web preview me PDF export supported nahi hai. Android/macOS app se export karein.',
      );
    }

    final doc = pw.Document();
    final generatedAt = DateTime.now();

    final sortedModules = report.auditModuleCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    doc.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
        ),
        build: (context) {
          return [
            pw.Text(
              'Compliance Report',
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text('Month: ${report.monthKey}'),
            pw.Text('Branch: ${report.branchName}'),
            pw.Text('Generated: ${generatedAt.toIso8601String()}'),
            pw.SizedBox(height: 14),
            pw.Text(
              'Monthly Audit Summary',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Bullet(text: 'Workforce: ${report.workforceCount}'),
            pw.Bullet(text: 'Working days counted: ${report.workingDaysCount}'),
            pw.Bullet(text: 'Attendance records: ${report.attendanceRecords}'),
            pw.Bullet(
              text:
                  'Unique present employees: ${report.uniquePresentEmployees}',
            ),
            pw.Bullet(
              text: 'Complete punch records: ${report.completePunchRecords}',
            ),
            pw.Bullet(
              text:
                  'Missing punch-out records: ${report.missingPunchOutRecords}',
            ),
            pw.Bullet(text: 'Suspicious records: ${report.suspiciousRecords}'),
            pw.Bullet(text: 'Mock location flags: ${report.mockLocationFlags}'),
            pw.Bullet(text: 'Low liveness flags: ${report.lowLivenessFlags}'),
            pw.SizedBox(height: 14),
            pw.Text(
              'Overtime Compliance',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Bullet(
              text:
                  'Total overtime: ${report.overtimeHours.toStringAsFixed(1)} h',
            ),
            pw.Bullet(text: 'Overtime records: ${report.overtimeRecords}'),
            pw.Bullet(
              text: 'Overtime breach records: ${report.overtimeBreachRecords}',
            ),
            pw.Bullet(text: 'Late-in records: ${report.lateInRecords}'),
            pw.Bullet(text: 'Early-out records: ${report.earlyOutRecords}'),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              headers: const [
                'Employee',
                'OT Hours',
                'OT Days',
                'Breaches',
              ],
              data: report.overtimeEmployees.take(12).map((item) {
                return [
                  item.employeeName,
                  item.overtimeHours.toStringAsFixed(1),
                  item.overtimeDays.toString(),
                  item.overtimeBreaches.toString(),
                ];
              }).toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              cellAlignment: pw.Alignment.centerLeft,
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColors.grey300),
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Audit Module Activity',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: const ['Module', 'Count'],
              data: sortedModules
                  .map((entry) => [entry.key, entry.value.toString()])
                  .toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              cellAlignment: pw.Alignment.centerLeft,
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColors.grey300),
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Absence Trend',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: const ['Date', 'Present', 'Absent', 'Type'],
              data: report.absenceTrend.map((point) {
                return [
                  point.dateKey,
                  point.presentCount.toString(),
                  point.absentCount.toString(),
                  point.excluded ? point.exclusionReason : 'Working Day',
                ];
              }).toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              cellAlignment: pw.Alignment.centerLeft,
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColors.grey300),
            ),
          ];
        },
      ),
    );

    final tempDir = await getTemporaryDirectory();
    final safeBranch =
        report.branchName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final filePath =
        '${tempDir.path}/compliance_${report.monthKey}_${safeBranch}_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final file = File(filePath);
    await file.writeAsBytes(await doc.save(), flush: true);

    await AuditLogService.logCurrentUserAction(
      module: 'REPORT',
      action: 'COMPLIANCE_PDF_EXPORTED',
      entityType: 'COMPLIANCE_REPORT',
      entityId: report.monthKey,
      description: 'Compliance report PDF exported.',
      data: {
        'monthKey': report.monthKey,
        'branchId': report.branchId,
        'branchName': report.branchName,
        'filePath': filePath,
      },
    );

    return filePath;
  }
}
