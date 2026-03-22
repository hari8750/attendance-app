import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../config/office_location.dart';
import 'audit_log_service.dart';

class BranchProfile {
  final String branchId;
  final String name;
  final String code;
  final double latitude;
  final double longitude;
  final double radiusInMeters;
  final Set<int> weeklyOffDays;
  final Map<String, int> leaveQuota;

  const BranchProfile({
    required this.branchId,
    required this.name,
    required this.code,
    required this.latitude,
    required this.longitude,
    required this.radiusInMeters,
    required this.weeklyOffDays,
    required this.leaveQuota,
  });

  static BranchProfile fallback({String branchId = BranchService.defaultBranchId}) {
    return BranchProfile(
      branchId: branchId,
      name: 'Main Office',
      code: 'MAIN',
      latitude: OfficeLocation.latitude,
      longitude: OfficeLocation.longitude,
      radiusInMeters: OfficeLocation.radiusInMeters,
      weeklyOffDays: <int>{DateTime.sunday},
      leaveQuota: const <String, int>{
        'CASUAL': 12,
        'SICK': 8,
      },
    );
  }
}

class BranchService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String _branchCollection = 'branches';
  static const String defaultBranchId = 'default';

  static User? get _currentUser => FirebaseAuth.instance.currentUser;

  static String _normalize(String? value) {
    return (value ?? '').trim();
  }

  static String _normalizeUpper(String? value) {
    return _normalize(value).toUpperCase();
  }

  static int _safeInt(dynamic value, {int fallback = 0}) {
    if (value is num) {
      return value.toInt();
    }
    return fallback;
  }

  static double _safeDouble(dynamic value, {double fallback = 0}) {
    if (value is num) {
      return value.toDouble();
    }
    return fallback;
  }

  static Set<int> _normalizeWeekdays(dynamic raw) {
    final days = <int>{};
    if (raw is List) {
      for (final item in raw) {
        if (item is num) {
          final day = item.toInt();
          if (day >= DateTime.monday && day <= DateTime.sunday) {
            days.add(day);
          }
        }
      }
    }
    if (days.isEmpty) {
      days.add(DateTime.sunday);
    }
    return days;
  }

  static Map<String, int> _normalizeLeaveQuota(dynamic raw) {
    final defaultQuota = Map<String, int>.from(
      BranchProfile.fallback().leaveQuota,
    );

    if (raw is Map) {
      final copy = Map<String, dynamic>.from(raw);
      final casual = _safeInt(copy['CASUAL'], fallback: defaultQuota['CASUAL']!);
      final sick = _safeInt(copy['SICK'], fallback: defaultQuota['SICK']!);
      return <String, int>{
        'CASUAL': casual < 0 ? 0 : casual,
        'SICK': sick < 0 ? 0 : sick,
      };
    }

    return defaultQuota;
  }

  static String _effectiveBranchId(String? branchId) {
    final clean = _normalize(branchId);
    if (clean.isEmpty) {
      return defaultBranchId;
    }
    return clean.toLowerCase();
  }

  static String _toBranchName(Map<String, dynamic>? data, String branchId) {
    final name = _normalize(data?['name'] as String?);
    if (name.isNotEmpty) {
      return name;
    }
    if (branchId == defaultBranchId) {
      return BranchProfile.fallback().name;
    }
    return branchId.toUpperCase();
  }

  static String _toBranchCode(Map<String, dynamic>? data) {
    final code = _normalizeUpper(data?['code'] as String?);
    if (code.isNotEmpty) {
      return code;
    }
    return 'BRANCH';
  }

  static BranchProfile _fromData({
    required String branchId,
    required Map<String, dynamic>? data,
  }) {
    final fallback = BranchProfile.fallback(branchId: branchId);
    final leaveQuotaRaw = data?['leaveQuota'];
    final leaveQuota = _normalizeLeaveQuota(leaveQuotaRaw);

    // Backward compatibility: flat quota keys if map not used.
    final casualFlat = _safeInt(data?['leaveQuotaCasual']);
    final sickFlat = _safeInt(data?['leaveQuotaSick']);
    if (casualFlat > 0) {
      leaveQuota['CASUAL'] = casualFlat;
    }
    if (sickFlat > 0) {
      leaveQuota['SICK'] = sickFlat;
    }

    return BranchProfile(
      branchId: branchId,
      name: _toBranchName(data, branchId),
      code: _toBranchCode(data),
      latitude: _safeDouble(data?['latitude'], fallback: fallback.latitude),
      longitude: _safeDouble(data?['longitude'], fallback: fallback.longitude),
      radiusInMeters: _safeDouble(
        data?['radiusInMeters'],
        fallback: fallback.radiusInMeters,
      ),
      weeklyOffDays: _normalizeWeekdays(data?['weeklyOffDays']),
      leaveQuota: leaveQuota,
    );
  }

  static Future<String> fetchUserBranchId(String userId) async {
    final uid = _normalize(userId);
    if (uid.isEmpty) {
      return defaultBranchId;
    }

    final userDoc = await _db.collection('users').doc(uid).get();
    return _effectiveBranchId(userDoc.data()?['branchId'] as String?);
  }

  static Future<String> fetchMyBranchId() async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }
    return fetchUserBranchId(user.uid);
  }

  static Future<BranchProfile> fetchBranchProfile(String branchId) async {
    final id = _effectiveBranchId(branchId);
    if (id == defaultBranchId) {
      final doc = await _db.collection(_branchCollection).doc(id).get();
      return _fromData(branchId: id, data: doc.data());
    }

    final doc = await _db.collection(_branchCollection).doc(id).get();
    return _fromData(branchId: id, data: doc.data());
  }

  static Future<BranchProfile> fetchMyBranchProfile() async {
    final branchId = await fetchMyBranchId();
    return fetchBranchProfile(branchId);
  }

  static Future<Map<String, int>> fetchLeaveQuotaForBranch({
    String? branchId,
  }) async {
    final id = branchId == null ? await fetchMyBranchId() : _effectiveBranchId(branchId);
    final profile = await fetchBranchProfile(id);
    return Map<String, int>.from(profile.leaveQuota);
  }

  static Stream<List<BranchProfile>> branchesStream() {
    return _db.collection(_branchCollection).snapshots().map((snapshot) {
      final items = <BranchProfile>[];
      for (final doc in snapshot.docs) {
        items.add(
          _fromData(
            branchId: _effectiveBranchId(doc.id),
            data: doc.data(),
          ),
        );
      }

      final hasDefault =
          items.any((item) => item.branchId == defaultBranchId);
      if (!hasDefault) {
        items.add(BranchProfile.fallback());
      }

      items.sort((a, b) {
        if (a.branchId == defaultBranchId && b.branchId != defaultBranchId) {
          return -1;
        }
        if (b.branchId == defaultBranchId && a.branchId != defaultBranchId) {
          return 1;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      return items;
    });
  }

  static Future<List<BranchProfile>> fetchBranches() async {
    final snapshot = await _db.collection(_branchCollection).get();
    final items = snapshot.docs
        .map(
          (doc) => _fromData(
            branchId: _effectiveBranchId(doc.id),
            data: doc.data(),
          ),
        )
        .toList();

    if (!items.any((b) => b.branchId == defaultBranchId)) {
      items.add(BranchProfile.fallback());
    }

    items.sort((a, b) {
      if (a.branchId == defaultBranchId && b.branchId != defaultBranchId) {
        return -1;
      }
      if (b.branchId == defaultBranchId && a.branchId != defaultBranchId) {
        return 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return items;
  }

  static Future<void> upsertBranch({
    required String branchId,
    required String name,
    required String code,
    required double latitude,
    required double longitude,
    required double radiusInMeters,
    required Set<int> weeklyOffDays,
    required int casualLeaveQuota,
    required int sickLeaveQuota,
  }) async {
    final id = _effectiveBranchId(branchId);
    final cleanName = _normalize(name);
    if (cleanName.isEmpty) {
      throw Exception('Branch name zaroori hai.');
    }

    final cleanCode = _normalizeUpper(code);
    if (cleanCode.isEmpty) {
      throw Exception('Branch code zaroori hai.');
    }

    if (radiusInMeters <= 0) {
      throw Exception('Geofence radius 0 se zyada hona chahiye.');
    }

    final normalizedWeekdays = _normalizeWeekdays(weeklyOffDays.toList());
    final quota = <String, int>{
      'CASUAL': casualLeaveQuota < 0 ? 0 : casualLeaveQuota,
      'SICK': sickLeaveQuota < 0 ? 0 : sickLeaveQuota,
    };

    await _db.collection(_branchCollection).doc(id).set(
      {
        'branchId': id,
        'name': cleanName,
        'code': cleanCode,
        'latitude': latitude,
        'longitude': longitude,
        'radiusInMeters': radiusInMeters,
        'weeklyOffDays': normalizedWeekdays.toList()..sort(),
        'leaveQuota': quota,
        'updatedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    await AuditLogService.logCurrentUserAction(
      module: 'BRANCH',
      action: 'BRANCH_UPSERTED',
      entityType: 'BRANCH',
      entityId: id,
      description: 'Branch profile/policies updated.',
      data: {
        'branchId': id,
        'name': cleanName,
        'code': cleanCode,
        'radiusInMeters': radiusInMeters,
        'weeklyOffDays': normalizedWeekdays.toList()..sort(),
        'leaveQuota': quota,
      },
    );
  }

  static Future<void> deleteBranch(String branchId) async {
    final id = _effectiveBranchId(branchId);
    if (id == defaultBranchId) {
      throw Exception('Default branch delete nahi kar sakte.');
    }

    await _db.collection(_branchCollection).doc(id).delete();

    await AuditLogService.logCurrentUserAction(
      module: 'BRANCH',
      action: 'BRANCH_DELETED',
      entityType: 'BRANCH',
      entityId: id,
      description: 'Branch deleted by admin.',
    );
  }

  static Future<void> assignUserBranch({
    required String userId,
    required String branchId,
  }) async {
    final uid = _normalize(userId);
    if (uid.isEmpty) {
      throw Exception('User id required hai.');
    }

    final id = _effectiveBranchId(branchId);
    final profile = await fetchBranchProfile(id);

    await _db.collection('users').doc(uid).set(
      {
        'branchId': profile.branchId,
        'branchName': profile.name,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    await AuditLogService.logCurrentUserAction(
      module: 'BRANCH',
      action: 'USER_BRANCH_ASSIGNED',
      entityType: 'USER',
      entityId: uid,
      description: 'User mapped to branch.',
      data: {
        'userId': uid,
        'branchId': profile.branchId,
        'branchName': profile.name,
      },
    );
  }
}
