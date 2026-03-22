import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'audit_log_service.dart';
import 'notification_service.dart';

class MonthlyPayrollSummary {
  final int presentDays;
  final double totalHours;
  final double overtimeHours;
  final double estimatedPay;
  final double hourlyRate;

  const MonthlyPayrollSummary({
    required this.presentDays,
    required this.totalHours,
    required this.overtimeHours,
    required this.estimatedPay,
    required this.hourlyRate,
  });
}

class PayrollService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _advanceCollection = 'salary_advance_requests';
  static const String _settlementCollection = 'salary_settlements';

  static User? get _user => FirebaseAuth.instance.currentUser;

  static String get _uid {
    final user = _user;
    if (user == null) {
      throw Exception('User not logged in.');
    }
    return user.uid;
  }

  static String monthKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  static DateTime _monthDateFromKey(String key) {
    final parts = key.split('-');
    if (parts.length != 2) {
      throw Exception('Month key invalid hai. Format YYYY-MM use karo.');
    }

    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);

    if (y == null || m == null || m < 1 || m > 12) {
      throw Exception('Month key invalid hai.');
    }

    return DateTime(y, m, 1);
  }

  static DateTime _monthStart(DateTime date) {
    return DateTime(date.year, date.month, 1);
  }

  static DateTime _nextMonthStart(DateTime date) {
    return DateTime(date.year, date.month + 1, 1);
  }

  static DateTime? _parseDate(String value) {
    final parts = value.split('-');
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

  static DateTime? _attendanceDateFromDoc(
    Map<String, dynamic> data,
    String docId,
    String uid,
  ) {
    final dateField = data['date'];
    if (dateField is String) {
      final parsed = _parseDate(dateField);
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

  static int _resolveTotalSeconds(Map<String, dynamic> data) {
    final totalSeconds = (data['totalSeconds'] as num?)?.toInt();
    if (totalSeconds != null && totalSeconds > 0) {
      return totalSeconds;
    }

    final punchIn = data['punchIn'];
    final punchOut = data['punchOut'];

    if (punchIn is Timestamp && punchOut is Timestamp) {
      final seconds = punchOut.toDate().difference(punchIn.toDate()).inSeconds;
      return seconds > 0 ? seconds : 0;
    }

    return 0;
  }

  static Future<MonthlyPayrollSummary> fetchMyMonthlySummary({
    DateTime? month,
    required double hourlyRate,
  }) async {
    return fetchEmployeeMonthlySummary(
      employeeId: _uid,
      month: month ?? DateTime.now(),
      hourlyRate: hourlyRate,
    );
  }

  static Future<MonthlyPayrollSummary> fetchEmployeeMonthlySummary({
    required String employeeId,
    required DateTime month,
    required double hourlyRate,
  }) async {
    if (hourlyRate <= 0) {
      throw Exception('Hourly rate 0 se zyada hona chahiye.');
    }

    final start = _monthStart(month);
    final end = _nextMonthStart(month);

    final snapshot = await _db
        .collection('attendance')
        .where('uid', isEqualTo: employeeId)
        .get();

    var presentDays = 0;
    var totalHours = 0.0;
    var overtimeHours = 0.0;

    for (final doc in snapshot.docs) {
      final data = doc.data();
      final attendanceDate = _attendanceDateFromDoc(data, doc.id, employeeId);

      if (attendanceDate == null ||
          attendanceDate.isBefore(start) ||
          !attendanceDate.isBefore(end)) {
        continue;
      }

      if (data['punchIn'] != null) {
        presentDays += 1;
      }

      final seconds = _resolveTotalSeconds(data);
      if (seconds <= 0) {
        continue;
      }

      final hours = seconds / 3600.0;
      totalHours += hours;

      final shiftOvertimeSeconds =
          (data['overtimeSeconds'] as num?)?.toInt() ?? 0;
      if (shiftOvertimeSeconds > 0) {
        overtimeHours += shiftOvertimeSeconds / 3600.0;
      } else if (hours > 8) {
        overtimeHours += (hours - 8);
      }
    }

    return MonthlyPayrollSummary(
      presentDays: presentDays,
      totalHours: totalHours,
      overtimeHours: overtimeHours,
      estimatedPay: totalHours * hourlyRate,
      hourlyRate: hourlyRate,
    );
  }

  static Future<String> _employeeDisplayName() async {
    final user = _user;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final doc = await _db.collection('users').doc(user.uid).get();
    final data = doc.data();

    final name = (data?['name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }

    final email = user.email?.trim();
    if (email != null && email.isNotEmpty) {
      return email;
    }

    final phone = user.phoneNumber?.trim();
    if (phone != null && phone.isNotEmpty) {
      return phone;
    }

    return user.uid;
  }

  static Future<String> _employeeDisplayNameById(String employeeId) async {
    final doc = await _db.collection('users').doc(employeeId).get();
    final data = doc.data();

    final name = (data?['name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }

    final email = (data?['email'] as String?)?.trim();
    if (email != null && email.isNotEmpty) {
      return email;
    }

    return employeeId;
  }

  static Future<void> submitAdvanceRequest({
    required double amount,
    required String reason,
  }) async {
    final user = _user;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    if (amount <= 0) {
      throw Exception('Amount 0 se zyada hona chahiye.');
    }

    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw Exception('Reason likhna zaroori hai.');
    }

    final pending = await _db
        .collection(_advanceCollection)
        .where('employeeId', isEqualTo: user.uid)
        .where('status', isEqualTo: 'PENDING')
        .limit(1)
        .get();

    if (pending.docs.isNotEmpty) {
      throw Exception('Aapki ek advance request pehle se pending hai.');
    }

    final employeeName = await _employeeDisplayName();

    final ref = await _db.collection(_advanceCollection).add({
      'employeeId': user.uid,
      'employeeName': employeeName,
      'amount': amount,
      'reason': cleanReason,
      'monthKey': monthKey(DateTime.now()),
      'status': 'PENDING',
      'managerId': null,
      'managerComment': '',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await AuditLogService.logCurrentUserAction(
      module: 'PAYROLL',
      action: 'ADVANCE_REQUEST_SUBMITTED',
      entityType: 'ADVANCE_REQUEST',
      entityId: ref.id,
      description: 'Salary advance request submitted.',
      data: {
        'amount': amount,
        'monthKey': monthKey(DateTime.now()),
      },
    );
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> myAdvanceRequestsStream() {
    final user = _user;
    if (user == null) {
      return const Stream.empty();
    }

    return _db
        .collection(_advanceCollection)
        .where('employeeId', isEqualTo: user.uid)
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>>
      pendingAdvanceRequestsStream() {
    return _db
        .collection(_advanceCollection)
        .where('status', isEqualTo: 'PENDING')
        .snapshots();
  }

  static Future<void> approveAdvanceRequest({
    required String requestId,
    required String managerComment,
  }) async {
    await _updateAdvanceStatus(
      requestId: requestId,
      status: 'APPROVED',
      managerComment: managerComment,
    );
  }

  static Future<void> rejectAdvanceRequest({
    required String requestId,
    required String managerComment,
  }) async {
    await _updateAdvanceStatus(
      requestId: requestId,
      status: 'REJECTED',
      managerComment: managerComment,
    );
  }

  static Future<void> _updateAdvanceStatus({
    required String requestId,
    required String status,
    required String managerComment,
  }) async {
    final manager = _user;
    if (manager == null) {
      throw Exception('Manager not logged in.');
    }

    final docRef = _db.collection(_advanceCollection).doc(requestId);
    String employeeId = '';
    double amount = 0;
    String monthKeyValue = '';

    await _db.runTransaction((tx) async {
      final snapshot = await tx.get(docRef);
      if (!snapshot.exists) {
        throw Exception('Advance request nahi mili.');
      }

      final data = snapshot.data()!;
      if ((data['status'] as String?) != 'PENDING') {
        throw Exception('Yeh request already processed hai.');
      }

      employeeId = (data['employeeId'] as String?) ?? '';
      amount = (data['amount'] as num?)?.toDouble() ?? 0;
      monthKeyValue = (data['monthKey'] as String?) ?? '';

      tx.update(docRef, {
        'status': status,
        'managerId': manager.uid,
        'managerComment': managerComment.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    await AuditLogService.logCurrentUserAction(
      module: 'PAYROLL',
      action: status == 'APPROVED'
          ? 'ADVANCE_REQUEST_APPROVED'
          : 'ADVANCE_REQUEST_REJECTED',
      entityType: 'ADVANCE_REQUEST',
      entityId: requestId,
      description: 'Salary advance request status updated to $status.',
      data: {
        'employeeId': employeeId,
        'amount': amount,
        'monthKey': monthKeyValue,
        'comment': managerComment.trim(),
      },
    );
  }

  static Future<double> _approvedAdvanceForMonth({
    required String employeeId,
    required String monthKeyValue,
  }) async {
    final snapshot = await _db
        .collection(_advanceCollection)
        .where('employeeId', isEqualTo: employeeId)
        .where('monthKey', isEqualTo: monthKeyValue)
        .where('status', isEqualTo: 'APPROVED')
        .get();

    var sum = 0.0;
    for (final doc in snapshot.docs) {
      final amount = (doc.data()['amount'] as num?)?.toDouble() ?? 0;
      sum += amount;
    }

    return sum;
  }

  static Future<double> finalizeMonthlySalary({
    required String employeeId,
    required String monthKeyValue,
    required double hourlyRate,
    double overtimeRateMultiplier = 1.5,
    double bonus = 0,
    double otherDeduction = 0,
    String notes = '',
  }) async {
    final manager = _user;
    if (manager == null) {
      throw Exception('Manager not logged in.');
    }

    if (hourlyRate <= 0) {
      throw Exception('Hourly rate 0 se zyada hona chahiye.');
    }

    if (overtimeRateMultiplier < 1) {
      throw Exception('Overtime multiplier kam se kam 1 hona chahiye.');
    }

    final monthDate = _monthDateFromKey(monthKeyValue);
    final settlementId = '${employeeId}_$monthKeyValue';
    final settlementRef =
        _db.collection(_settlementCollection).doc(settlementId);

    final existingSettlement = await settlementRef.get();
    if (existingSettlement.exists) {
      final existingData = existingSettlement.data();
      final alreadyLocked = existingData?['isLocked'] == true ||
          existingData?['status'] == 'FINALIZED';
      if (alreadyLocked) {
        throw Exception(
          'Is employee ka is month ka settlement already locked/finalized hai.',
        );
      }
    }

    final summary = await fetchEmployeeMonthlySummary(
      employeeId: employeeId,
      month: monthDate,
      hourlyRate: hourlyRate,
    );

    final approvedAdvance = await _approvedAdvanceForMonth(
      employeeId: employeeId,
      monthKeyValue: monthKeyValue,
    );

    final regularHours =
        (summary.totalHours - summary.overtimeHours).clamp(0.0, 10000.0);
    final safeBonus = bonus < 0 ? 0 : bonus;
    final safeOtherDeduction = otherDeduction < 0 ? 0 : otherDeduction;

    final regularPay = regularHours * hourlyRate;
    final overtimePay =
        summary.overtimeHours * hourlyRate * overtimeRateMultiplier;
    final grossPay = regularPay + overtimePay;

    final totalDeductions = approvedAdvance + safeOtherDeduction;
    final netPayRaw = grossPay + safeBonus - totalDeductions;
    final double netPay = netPayRaw < 0 ? 0.0 : netPayRaw;

    final employeeName = await _employeeDisplayNameById(employeeId);

    await settlementRef.set({
      'employeeId': employeeId,
      'employeeName': employeeName,
      'monthKey': monthKeyValue,
      'presentDays': summary.presentDays,
      'totalHours': summary.totalHours,
      'regularHours': regularHours,
      'overtimeHours': summary.overtimeHours,
      'hourlyRate': hourlyRate,
      'overtimeRateMultiplier': overtimeRateMultiplier,
      'regularPay': regularPay,
      'overtimePay': overtimePay,
      'grossPay': grossPay,
      'approvedAdvanceDeduction': approvedAdvance,
      'otherDeduction': safeOtherDeduction,
      'bonus': safeBonus,
      'totalDeductions': totalDeductions,
      'netPay': netPay,
      'status': 'FINALIZED',
      'isLocked': true,
      'notes': notes.trim(),
      'finalizedBy': manager.uid,
      'finalizedAt': FieldValue.serverTimestamp(),
      'lockedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await NotificationService.createUserNotification(
      userId: employeeId,
      type: 'SALARY_FINALIZED',
      title: 'Salary Finalized ($monthKeyValue)',
      body:
          'Aapki $monthKeyValue salary finalize ho gayi hai. Net Pay: ₹${netPay.toStringAsFixed(2)}',
      data: {
        'employeeId': employeeId,
        'monthKey': monthKeyValue,
        'netPay': netPay,
      },
    );

    await AuditLogService.logCurrentUserAction(
      module: 'PAYROLL',
      action: 'SALARY_FINALIZED',
      entityType: 'SALARY_SETTLEMENT',
      entityId: settlementId,
      description: 'Monthly salary finalized.',
      data: {
        'employeeId': employeeId,
        'monthKey': monthKeyValue,
        'netPay': netPay,
      },
    );

    return netPay;
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> mySettlementsStream() {
    final user = _user;
    if (user == null) {
      return const Stream.empty();
    }

    return _db
        .collection(_settlementCollection)
        .where('employeeId', isEqualTo: user.uid)
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> monthlySettlementsStream(
    String monthKeyValue,
  ) {
    return _db
        .collection(_settlementCollection)
        .where('monthKey', isEqualTo: monthKeyValue)
        .snapshots();
  }

  static Future<bool> isSettlementLocked({
    required String employeeId,
    required String monthKeyValue,
  }) async {
    final settlementId = '${employeeId}_$monthKeyValue';
    final snapshot =
        await _db.collection(_settlementCollection).doc(settlementId).get();

    if (!snapshot.exists || snapshot.data() == null) {
      return false;
    }

    final data = snapshot.data()!;
    return data['isLocked'] == true || data['status'] == 'FINALIZED';
  }

  static String _csvCell(dynamic value) {
    final raw = (value ?? '').toString();
    final escaped = raw.replaceAll('"', '""');
    final requiresWrap = escaped.contains(',') ||
        escaped.contains('\n') ||
        escaped.contains('"');
    return requiresWrap ? '"$escaped"' : escaped;
  }

  static Future<String> generateMonthlySettlementCsv({
    required String monthKeyValue,
  }) async {
    final snapshot = await _db
        .collection(_settlementCollection)
        .where('monthKey', isEqualTo: monthKeyValue)
        .get();

    if (snapshot.docs.isEmpty) {
      throw Exception('Is month ke liye koi settlement data nahi mila.');
    }

    final docs = snapshot.docs.toList();
    docs.sort((a, b) {
      final an = (a.data()['employeeName'] as String?) ?? '';
      final bn = (b.data()['employeeName'] as String?) ?? '';
      return an.compareTo(bn);
    });

    const headers = [
      'monthKey',
      'employeeId',
      'employeeName',
      'presentDays',
      'totalHours',
      'regularHours',
      'overtimeHours',
      'hourlyRate',
      'overtimeRateMultiplier',
      'regularPay',
      'overtimePay',
      'grossPay',
      'approvedAdvanceDeduction',
      'otherDeduction',
      'bonus',
      'totalDeductions',
      'netPay',
      'status',
      'isLocked',
      'notes',
    ];

    final buffer = StringBuffer();
    buffer.writeln(headers.map(_csvCell).join(','));

    for (final doc in docs) {
      final data = doc.data();

      final row = [
        data['monthKey'],
        data['employeeId'],
        data['employeeName'],
        data['presentDays'],
        data['totalHours'],
        data['regularHours'],
        data['overtimeHours'],
        data['hourlyRate'],
        data['overtimeRateMultiplier'],
        data['regularPay'],
        data['overtimePay'],
        data['grossPay'],
        data['approvedAdvanceDeduction'],
        data['otherDeduction'],
        data['bonus'],
        data['totalDeductions'],
        data['netPay'],
        data['status'],
        data['isLocked'],
        data['notes'],
      ];

      buffer.writeln(row.map(_csvCell).join(','));
    }

    final directory = await getTemporaryDirectory();
    final safeMonth = monthKeyValue.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final filePath = '${directory.path}/salary_settlement_$safeMonth.csv';
    final file = File(filePath);

    await file.writeAsString(buffer.toString(), flush: true);
    return file.path;
  }

  static Future<String> generatePayslipPdf({
    required String settlementId,
  }) async {
    final snapshot =
        await _db.collection(_settlementCollection).doc(settlementId).get();

    if (!snapshot.exists || snapshot.data() == null) {
      throw Exception('Settlement data nahi mili.');
    }

    final data = snapshot.data()!;

    final employeeName = (data['employeeName'] as String?) ?? 'Employee';
    final employeeId = (data['employeeId'] as String?) ?? '-';
    final month = (data['monthKey'] as String?) ?? '-';

    final presentDays = (data['presentDays'] as num?)?.toInt() ?? 0;
    final totalHours = (data['totalHours'] as num?)?.toDouble() ?? 0;
    final regularHours = (data['regularHours'] as num?)?.toDouble() ?? 0;
    final overtimeHours = (data['overtimeHours'] as num?)?.toDouble() ?? 0;

    final hourlyRate = (data['hourlyRate'] as num?)?.toDouble() ?? 0;
    final overtimeMultiplier =
        (data['overtimeRateMultiplier'] as num?)?.toDouble() ?? 1.5;

    final regularPay = (data['regularPay'] as num?)?.toDouble() ?? 0;
    final overtimePay = (data['overtimePay'] as num?)?.toDouble() ?? 0;
    final grossPay = (data['grossPay'] as num?)?.toDouble() ?? 0;

    final advanceDeduction =
        (data['approvedAdvanceDeduction'] as num?)?.toDouble() ?? 0;
    final otherDeduction = (data['otherDeduction'] as num?)?.toDouble() ?? 0;
    final bonus = (data['bonus'] as num?)?.toDouble() ?? 0;
    final totalDeductions = (data['totalDeductions'] as num?)?.toDouble() ?? 0;
    final netPay = (data['netPay'] as num?)?.toDouble() ?? 0;

    String money(double v) => 'Rs ${v.toStringAsFixed(2)}';

    final doc = pw.Document();

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Attendance App - Salary Payslip',
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Text('Employee: $employeeName'),
              pw.Text('Employee ID: $employeeId'),
              pw.Text('Month: $month'),
              pw.SizedBox(height: 16),
              pw.Text(
                'Attendance Summary',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
              pw.Text('Present Days: $presentDays'),
              pw.Text('Total Hours: ${totalHours.toStringAsFixed(2)}'),
              pw.Text('Regular Hours: ${regularHours.toStringAsFixed(2)}'),
              pw.Text('Overtime Hours: ${overtimeHours.toStringAsFixed(2)}'),
              pw.SizedBox(height: 14),
              pw.Text(
                'Earnings',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
              pw.Text('Hourly Rate: ${money(hourlyRate)}'),
              pw.Text(
                  'Overtime Multiplier: x${overtimeMultiplier.toStringAsFixed(2)}'),
              pw.Text('Regular Pay: ${money(regularPay)}'),
              pw.Text('Overtime Pay: ${money(overtimePay)}'),
              pw.Text('Bonus: ${money(bonus)}'),
              pw.Text('Gross Pay: ${money(grossPay)}'),
              pw.SizedBox(height: 14),
              pw.Text(
                'Deductions',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
              pw.Text('Advance Deduction: ${money(advanceDeduction)}'),
              pw.Text('Other Deduction: ${money(otherDeduction)}'),
              pw.Text('Total Deductions: ${money(totalDeductions)}'),
              pw.SizedBox(height: 16),
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                color: PdfColors.grey200,
                child: pw.Text(
                  'Net Pay: ${money(netPay)}',
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    final directory = await getTemporaryDirectory();
    final safeEmployee = employeeId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final safeMonth = month.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final filePath = '${directory.path}/payslip_${safeEmployee}_$safeMonth.pdf';

    final file = File(filePath);
    await file.writeAsBytes(await doc.save(), flush: true);

    return file.path;
  }
}
