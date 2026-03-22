import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuditLogService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _collection = 'audit_logs';

  static User? get _currentUser => FirebaseAuth.instance.currentUser;

  static String _normalize(String? value) {
    return (value ?? '').trim();
  }

  static String _normalizeUpper(String? value) {
    return _normalize(value).toUpperCase();
  }

  static String _normalizeRole(String? role) {
    final normalized = _normalize(role).toLowerCase();
    return normalized.isEmpty ? 'unknown' : normalized;
  }

  static dynamic _safeValue(dynamic value) {
    if (value == null || value is num || value is bool || value is String) {
      return value;
    }

    if (value is DateTime) {
      return value.toIso8601String();
    }

    if (value is Timestamp) {
      return value.toDate().toIso8601String();
    }

    if (value is List) {
      return value.map(_safeValue).toList();
    }

    if (value is Map) {
      final map = <String, dynamic>{};
      value.forEach((key, raw) {
        map[key.toString()] = _safeValue(raw);
      });
      return map;
    }

    return value.toString();
  }

  static Map<String, dynamic> _safeData(Map<String, dynamic>? data) {
    if (data == null || data.isEmpty) {
      return <String, dynamic>{};
    }

    final safe = <String, dynamic>{};
    data.forEach((key, value) {
      safe[key] = _safeValue(value);
    });
    return safe;
  }

  static Future<Map<String, String>> _fetchUserIdentity(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    final data = doc.data();

    return {
      'role': _normalizeRole(data?['role'] as String?),
      'name': _normalize(data?['name'] as String?),
      'email': _normalize(data?['email'] as String?),
    };
  }

  static Future<void> log({
    required String module,
    required String action,
    required String entityType,
    String? entityId,
    String status = 'SUCCESS',
    String description = '',
    String? actorId,
    String? actorRole,
    String? actorName,
    String? actorEmail,
    Map<String, dynamic>? data,
  }) async {
    try {
      final current = _currentUser;
      final effectiveActorId =
          _normalize(actorId).isNotEmpty ? _normalize(actorId) : current?.uid;

      var effectiveRole = _normalizeRole(actorRole);
      var effectiveName = _normalize(actorName);
      var effectiveEmail = _normalize(actorEmail);

      if (effectiveActorId != null && effectiveActorId.isNotEmpty) {
        final identity = await _fetchUserIdentity(effectiveActorId);

        if (effectiveRole == 'unknown') {
          effectiveRole = identity['role'] ?? 'unknown';
        }

        if (effectiveName.isEmpty) {
          effectiveName = identity['name'] ?? '';
        }

        if (effectiveEmail.isEmpty) {
          effectiveEmail = identity['email'] ?? '';
        }

        if (effectiveEmail.isEmpty &&
            current != null &&
            current.uid == effectiveActorId) {
          effectiveEmail = _normalize(current.email);
        }
      }

      await _db.collection(_collection).add({
        'module': _normalizeUpper(module),
        'action': _normalizeUpper(action),
        'entityType': _normalizeUpper(entityType),
        'entityId': _normalize(entityId),
        'status': _normalizeUpper(status),
        'description': _normalize(description),
        'actorId': effectiveActorId,
        'actorRole': effectiveRole,
        'actorName': effectiveName,
        'actorEmail': effectiveEmail,
        'data': _safeData(data),
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Audit logging should never block user actions.
    }
  }

  static Future<void> logCurrentUserAction({
    required String module,
    required String action,
    required String entityType,
    String? entityId,
    String status = 'SUCCESS',
    String description = '',
    Map<String, dynamic>? data,
  }) {
    return log(
      module: module,
      action: action,
      entityType: entityType,
      entityId: entityId,
      status: status,
      description: description,
      data: data,
    );
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> latestLogsStream({
    int limit = 500,
  }) {
    final safeLimit = limit.clamp(50, 1000).toInt();
    return _db
        .collection(_collection)
        .orderBy('createdAt', descending: true)
        .limit(safeLimit)
        .snapshots();
  }
}
