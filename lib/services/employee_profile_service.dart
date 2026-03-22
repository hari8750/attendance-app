import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'audit_log_service.dart';

class EmployeeProfile {
  final String userId;
  final String email;
  final String role;
  final String name;
  final String phone;
  final String employeeCode;
  final String department;
  final String designation;
  final String address;
  final String emergencyContactName;
  final String emergencyContactPhone;
  final String emergencyContactRelation;
  final String bankAccountHolder;
  final String bankAccountNumber;
  final String bankIfsc;
  final String upiId;

  const EmployeeProfile({
    required this.userId,
    required this.email,
    required this.role,
    required this.name,
    required this.phone,
    required this.employeeCode,
    required this.department,
    required this.designation,
    required this.address,
    required this.emergencyContactName,
    required this.emergencyContactPhone,
    required this.emergencyContactRelation,
    required this.bankAccountHolder,
    required this.bankAccountNumber,
    required this.bankIfsc,
    required this.upiId,
  });
}

class EmployeeProfileService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static User? get _currentUser => FirebaseAuth.instance.currentUser;

  static String _normalize(String? value) {
    return (value ?? '').trim();
  }

  static String _normalizeUpper(String? value) {
    return _normalize(value).toUpperCase();
  }

  static String _normalizeRole(String? value) {
    final role = _normalize(value).toLowerCase();
    return role.isEmpty ? 'employee' : role;
  }

  static String _maskAccountNumber(String value) {
    final clean = _normalize(value).replaceAll(' ', '');
    if (clean.length <= 4) {
      return clean;
    }

    final last4 = clean.substring(clean.length - 4);
    return '****$last4';
  }

  static DocumentReference<Map<String, dynamic>> _myProfileRef() {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }
    return _db.collection('users').doc(user.uid);
  }

  static EmployeeProfile _profileFromData(
    String uid,
    User? firebaseUser,
    Map<String, dynamic>? data,
  ) {
    return EmployeeProfile(
      userId: uid,
      email: _normalize((data?['email'] as String?) ?? firebaseUser?.email),
      role: _normalizeRole(data?['role'] as String?),
      name: _normalize(data?['name'] as String?),
      phone: _normalize(
        (data?['phone'] as String?) ??
            (data?['mobile'] as String?) ??
            firebaseUser?.phoneNumber,
      ),
      employeeCode: _normalize(data?['employeeCode'] as String?),
      department: _normalize(data?['department'] as String?),
      designation: _normalize(data?['designation'] as String?),
      address: _normalize(data?['address'] as String?),
      emergencyContactName:
          _normalize(data?['emergencyContactName'] as String?),
      emergencyContactPhone:
          _normalize(data?['emergencyContactPhone'] as String?),
      emergencyContactRelation:
          _normalize(data?['emergencyContactRelation'] as String?),
      bankAccountHolder: _normalize(data?['bankAccountHolder'] as String?),
      bankAccountNumber: _normalize(data?['bankAccountNumber'] as String?),
      bankIfsc: _normalizeUpper(data?['bankIfsc'] as String?),
      upiId: _normalize(data?['upiId'] as String?),
    );
  }

  static Future<EmployeeProfile> fetchMyProfile() async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final snap = await _myProfileRef().get();
    return _profileFromData(user.uid, user, snap.data());
  }

  static Stream<EmployeeProfile> myProfileStream() {
    final user = _currentUser;
    if (user == null) {
      return const Stream.empty();
    }

    return _myProfileRef().snapshots().map(
          (doc) => _profileFromData(user.uid, user, doc.data()),
        );
  }

  static bool _looksLikePhone(String value) {
    if (value.isEmpty) {
      return true;
    }

    final clean = value.replaceAll(' ', '');
    return RegExp(r'^[0-9+()-]{7,16}$').hasMatch(clean);
  }

  static bool _looksLikeIfsc(String value) {
    if (value.isEmpty) {
      return true;
    }

    return RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(value);
  }

  static bool _looksLikeUpi(String value) {
    if (value.isEmpty) {
      return true;
    }

    return RegExp(r'^[a-zA-Z0-9._-]{2,256}@[a-zA-Z]{2,64}$').hasMatch(value);
  }

  static Future<void> upsertMyProfile({
    required String name,
    required String phone,
    required String employeeCode,
    required String department,
    required String designation,
    required String address,
    required String emergencyContactName,
    required String emergencyContactPhone,
    required String emergencyContactRelation,
    required String bankAccountHolder,
    required String bankAccountNumber,
    required String bankIfsc,
    required String upiId,
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final cleanName = _normalize(name);
    if (cleanName.isEmpty) {
      throw Exception('Full name zaroori hai.');
    }

    final cleanPhone = _normalize(phone);
    if (!_looksLikePhone(cleanPhone)) {
      throw Exception('Phone number format sahi nahi hai.');
    }

    final cleanEmergencyPhone = _normalize(emergencyContactPhone);
    if (!_looksLikePhone(cleanEmergencyPhone)) {
      throw Exception('Emergency contact phone format sahi nahi hai.');
    }

    final cleanIfsc = _normalizeUpper(bankIfsc);
    if (!_looksLikeIfsc(cleanIfsc)) {
      throw Exception('IFSC format invalid hai. Example: HDFC0123456');
    }

    final cleanUpiId = _normalize(upiId);
    if (!_looksLikeUpi(cleanUpiId)) {
      throw Exception('UPI ID format invalid hai. Example: name@bank');
    }

    final cleanAccount = _normalize(bankAccountNumber).replaceAll(' ', '');
    if (cleanAccount.isNotEmpty &&
        (cleanAccount.length < 6 || cleanAccount.length > 24)) {
      throw Exception(
          'Bank account number 6 se 24 digits ke beech hona chahiye.');
    }

    final ref = _myProfileRef();
    final existing = await ref.get();
    final payload = <String, dynamic>{
      'name': cleanName,
      'email': _normalize(user.email),
      'phone': cleanPhone,
      'employeeCode': _normalize(employeeCode),
      'department': _normalize(department),
      'designation': _normalize(designation),
      'address': _normalize(address),
      'emergencyContactName': _normalize(emergencyContactName),
      'emergencyContactPhone': cleanEmergencyPhone,
      'emergencyContactRelation': _normalize(emergencyContactRelation),
      'bankAccountHolder': _normalize(bankAccountHolder),
      'bankAccountNumber': cleanAccount,
      'bankIfsc': cleanIfsc,
      'upiId': cleanUpiId,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (!existing.exists) {
      payload['role'] = 'employee';
      payload['createdAt'] = FieldValue.serverTimestamp();
    }

    await ref.set(payload, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'PROFILE',
      action: 'PROFILE_UPDATED',
      entityType: 'USER_PROFILE',
      entityId: user.uid,
      description: 'Employee self-service profile updated.',
      data: {
        'employeeCode': _normalize(employeeCode),
        'department': _normalize(department),
        'designation': _normalize(designation),
        'hasEmergencyContact': _normalize(emergencyContactName).isNotEmpty,
        'hasBankDetails': cleanAccount.isNotEmpty,
        'bankAccountMasked': _maskAccountNumber(cleanAccount),
      },
    );
  }
}
