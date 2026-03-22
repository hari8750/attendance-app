import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'audit_log_service.dart';
import 'notification_service.dart';

class ExpenseService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _collection = 'expense_claims';

  static const List<String> categories = <String>[
    'TRAVEL',
    'FOOD',
    'OFFICE_SUPPLIES',
    'INTERNET',
    'MOBILE',
    'CLIENT_MEETING',
    'OTHER',
  ];

  static User? get _currentUser => FirebaseAuth.instance.currentUser;

  static String _normalizeRole(String? role) {
    return (role ?? '').trim().toLowerCase();
  }

  static String _normalizeCategory(String category) {
    return category.trim().toUpperCase();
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

      list.add({
        'fileName': _safeText(item['fileName']).isEmpty
            ? 'document'
            : _safeText(item['fileName']),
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

  static Future<String> _currentUserRole() async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final doc = await _db.collection('users').doc(user.uid).get();
    return _normalizeRole(doc.data()?['role'] as String?);
  }

  static Future<String> fetchMyRole() async {
    final role = await _currentUserRole();
    if (role.isEmpty) {
      return 'employee';
    }
    return role;
  }

  static Future<void> _ensureAdminRole() async {
    final role = await fetchMyRole();
    if (role != 'admin') {
      throw Exception('Expense approval sirf admin kar sakta hai.');
    }
  }

  static Future<String> _employeeDisplayName() async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final userDoc = await _db.collection('users').doc(user.uid).get();
    final data = userDoc.data();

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

  static Future<List<String>> _userIdsByRole(String role) async {
    final users = await _db.collection('users').get();
    final ids = <String>[];

    for (final doc in users.docs) {
      final userRole = _normalizeRole(doc.data()['role'] as String?);
      if (userRole == _normalizeRole(role)) {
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
    final ids = await _userIdsByRole(role);

    for (final userId in ids) {
      await NotificationService.createUserNotification(
        userId: userId,
        type: type,
        title: title,
        body: body,
        data: data,
      );
    }
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> myExpenseClaimsStream() {
    final user = _currentUser;
    if (user == null) {
      return const Stream.empty();
    }

    return _db
        .collection(_collection)
        .where('employeeId', isEqualTo: user.uid)
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> pendingClaimsStream() {
    return _db
        .collection(_collection)
        .where('status', isEqualTo: 'PENDING')
        .snapshots();
  }

  static Future<void> submitExpenseClaim({
    required DateTime expenseDate,
    required double amount,
    required String category,
    required String title,
    required String note,
    List<Map<String, dynamic>> attachments = const <Map<String, dynamic>>[],
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    if (amount <= 0) {
      throw Exception('Amount 0 se zyada hona chahiye.');
    }

    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw Exception('Expense title likhna zaroori hai.');
    }

    final cleanNote = note.trim();
    if (cleanNote.isEmpty) {
      throw Exception('Expense details likhna zaroori hai.');
    }

    final cleanCategory = _normalizeCategory(category);
    if (!categories.contains(cleanCategory)) {
      throw Exception('Invalid expense category.');
    }

    final sanitizedAttachments = _sanitizeAttachments(attachments);
    if (sanitizedAttachments.isEmpty) {
      throw Exception('Expense bill/ticket document attach karna zaroori hai.');
    }

    final today = _stripTime(DateTime.now());
    final claimDate = _stripTime(expenseDate);
    if (claimDate.isAfter(today)) {
      throw Exception('Future date ka expense claim submit nahi kar sakte.');
    }

    final employeeName = await _employeeDisplayName();

    final docRef = await _db.collection(_collection).add({
      'employeeId': user.uid,
      'employeeName': employeeName,
      'expenseDate': _dateKey(claimDate),
      'monthKey': _monthKey(claimDate),
      'amount': amount,
      'category': cleanCategory,
      'title': cleanTitle,
      'note': cleanNote,
      'attachments': sanitizedAttachments,
      'attachmentCount': sanitizedAttachments.length,
      'status': 'PENDING',
      'adminId': null,
      'adminComment': '',
      'approvedAt': null,
      'rejectedAt': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await _notifyRole(
      role: 'admin',
      type: 'expense_claim_submitted',
      title: 'New Expense Claim',
      body:
          '$employeeName ne ₹${amount.toStringAsFixed(0)} ka $cleanCategory claim submit kiya hai.',
      data: {
        'claimId': docRef.id,
        'employeeId': user.uid,
        'category': cleanCategory,
      },
    );

    await AuditLogService.logCurrentUserAction(
      module: 'EXPENSE',
      action: 'EXPENSE_CLAIM_SUBMITTED',
      entityType: 'EXPENSE_CLAIM',
      entityId: docRef.id,
      description: 'Expense reimbursement claim submitted.',
      data: {
        'expenseDate': _dateKey(claimDate),
        'amount': amount,
        'category': cleanCategory,
        'title': cleanTitle,
        'attachmentCount': sanitizedAttachments.length,
      },
    );
  }

  static Future<void> approveClaim({
    required String claimId,
    required String adminComment,
  }) async {
    await _processClaim(
      claimId: claimId,
      approve: true,
      adminComment: adminComment,
    );
  }

  static Future<void> rejectClaim({
    required String claimId,
    required String adminComment,
  }) async {
    if (adminComment.trim().isEmpty) {
      throw Exception('Reject karte waqt comment likhna zaroori hai.');
    }

    await _processClaim(
      claimId: claimId,
      approve: false,
      adminComment: adminComment,
    );
  }

  static Future<void> _processClaim({
    required String claimId,
    required bool approve,
    required String adminComment,
  }) async {
    final admin = _currentUser;
    if (admin == null) {
      throw Exception('Admin not logged in.');
    }

    await _ensureAdminRole();

    final claimRef = _db.collection(_collection).doc(claimId);

    String employeeId = '';
    String category = 'EXPENSE';
    String claimTitle = 'Expense';
    double amount = 0;

    await _db.runTransaction((tx) async {
      final snap = await tx.get(claimRef);
      if (!snap.exists) {
        throw Exception('Expense claim nahi mila.');
      }

      final data = snap.data()!;
      final status = (data['status'] as String?)?.trim().toUpperCase();
      if (status != 'PENDING') {
        throw Exception('Yeh expense claim already processed hai.');
      }

      employeeId = (data['employeeId'] as String?) ?? '';
      category = (data['category'] as String?) ?? 'EXPENSE';
      claimTitle = (data['title'] as String?) ?? 'Expense';
      amount = (data['amount'] as num?)?.toDouble() ?? 0;

      final update = <String, dynamic>{
        'status': approve ? 'APPROVED' : 'REJECTED',
        'adminId': admin.uid,
        'adminComment': adminComment.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (approve) {
        update['approvedAt'] = FieldValue.serverTimestamp();
      } else {
        update['rejectedAt'] = FieldValue.serverTimestamp();
      }

      tx.update(claimRef, update);
    });

    if (employeeId.isEmpty) {
      return;
    }

    if (approve) {
      await NotificationService.createUserNotification(
        userId: employeeId,
        type: 'expense_claim_approved',
        title: 'Expense Claim Approved',
        body:
            '$category claim (₹${amount.toStringAsFixed(0)}) "$claimTitle" approve ho gaya hai.',
        data: {
          'claimId': claimId,
          'status': 'APPROVED',
        },
      );

      await AuditLogService.logCurrentUserAction(
        module: 'EXPENSE',
        action: 'EXPENSE_CLAIM_APPROVED',
        entityType: 'EXPENSE_CLAIM',
        entityId: claimId,
        description: 'Expense claim approved.',
        data: {
          'employeeId': employeeId,
          'amount': amount,
          'category': category,
          'title': claimTitle,
          'comment': adminComment.trim(),
        },
      );
    } else {
      await NotificationService.createUserNotification(
        userId: employeeId,
        type: 'expense_claim_rejected',
        title: 'Expense Claim Rejected',
        body:
            '$category claim (₹${amount.toStringAsFixed(0)}) "$claimTitle" reject ho gaya hai.',
        data: {
          'claimId': claimId,
          'status': 'REJECTED',
        },
      );

      await AuditLogService.logCurrentUserAction(
        module: 'EXPENSE',
        action: 'EXPENSE_CLAIM_REJECTED',
        entityType: 'EXPENSE_CLAIM',
        entityId: claimId,
        description: 'Expense claim rejected.',
        data: {
          'employeeId': employeeId,
          'amount': amount,
          'category': category,
          'title': claimTitle,
          'comment': adminComment.trim(),
        },
      );
    }
  }
}
