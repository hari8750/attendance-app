import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audit_log_service.dart';
import 'notification_service.dart';

class DeviceBindingState {
  final bool isFirstBinding;
  final bool biometricRequired;
  final String deviceId;
  final String platform;

  const DeviceBindingState({
    required this.isFirstBinding,
    required this.biometricRequired,
    required this.deviceId,
    required this.platform,
  });
}

class DeviceBindingService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _localDeviceIdKey = 'security_device_id_v1';

  static User? get _currentUser => FirebaseAuth.instance.currentUser;

  static String _normalize(dynamic value) {
    if (value is String) {
      return value.trim();
    }
    return '';
  }

  static String _normalizeRole(dynamic role) {
    final value = _normalize(role).toLowerCase();
    return value.isEmpty ? 'employee' : value;
  }

  static String _platformLabel() {
    if (kIsWeb) {
      return 'WEB';
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'ANDROID';
      case TargetPlatform.iOS:
        return 'IOS';
      case TargetPlatform.macOS:
        return 'MACOS';
      case TargetPlatform.windows:
        return 'WINDOWS';
      case TargetPlatform.linux:
        return 'LINUX';
      case TargetPlatform.fuchsia:
        return 'FUCHSIA';
    }
  }

  static String _randomHex(Random random, int length) {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  static String _generateDeviceId() {
    final random = Random.secure();
    final now = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    return 'dev_${now}_${_randomHex(random, 20)}';
  }

  static Future<String> currentInstallationDeviceId() async {
    return _installationDeviceId();
  }

  static Future<String> _installationDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_localDeviceIdKey);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing.trim();
    }

    final generated = _generateDeviceId();
    await prefs.setString(_localDeviceIdKey, generated);
    return generated;
  }

  static Map<String, dynamic> _safeMap(dynamic raw) {
    if (raw is! Map) {
      return <String, dynamic>{};
    }

    final map = <String, dynamic>{};
    raw.forEach((key, value) {
      map[key.toString()] = value;
    });
    return map;
  }

  static Future<String> fetchMyRole() async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final snapshot = await _db.collection('users').doc(user.uid).get();
    final role = _normalizeRole(snapshot.data()?['role']);
    return role;
  }

  static Future<void> _ensureAdminRole() async {
    final role = await fetchMyRole();
    if (role != 'admin') {
      throw Exception('Device reset access sirf admin ke liye hai.');
    }
  }

  static Future<DeviceBindingState> ensureCurrentDeviceBound() async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('User not logged in.');
    }

    final platform = _platformLabel();
    final currentDeviceId = await _installationDeviceId();
    final userRef = _db.collection('users').doc(user.uid);

    final snapshot = await userRef.get();
    final userData = snapshot.data() ?? <String, dynamic>{};
    final security = _safeMap(userData['security']);

    final boundDeviceId = _normalize(security['boundDeviceId']);
    const biometricRequired = false;

    // Dev-only web bypass: unblock local browser testing without weakening
    // production mobile/device-binding controls.
    if (kIsWeb && kDebugMode) {
      if (boundDeviceId.isEmpty) {
        await userRef.set({
          'security': {
            'boundDeviceId': currentDeviceId,
            'boundPlatform': platform,
            'boundAt': FieldValue.serverTimestamp(),
            'lastSeenAt': FieldValue.serverTimestamp(),
            'biometricRequired': false,
          },
        }, SetOptions(merge: true));

        await AuditLogService.logCurrentUserAction(
          module: 'SECURITY',
          action: 'DEVICE_BOUND_WEB_DEBUG',
          entityType: 'USER_SECURITY',
          entityId: user.uid,
          description: 'Trusted device bound in web debug mode.',
          data: {
            'platform': platform,
            'isFirstBinding': true,
          },
        );

        return DeviceBindingState(
          isFirstBinding: true,
          biometricRequired: false,
          deviceId: currentDeviceId,
          platform: platform,
        );
      }

      await userRef.set({
        'security': {
          'lastSeenAt': FieldValue.serverTimestamp(),
          'boundPlatform': platform,
        },
      }, SetOptions(merge: true));

      if (boundDeviceId != currentDeviceId) {
        await AuditLogService.logCurrentUserAction(
          module: 'SECURITY',
          action: 'DEVICE_BINDING_BYPASS_WEB_DEBUG',
          entityType: 'USER_SECURITY',
          entityId: user.uid,
          description: 'Device mismatch bypassed for web debug testing.',
          data: {
            'platform': platform,
            'boundDeviceIdPresent': true,
          },
        );
      }

      return DeviceBindingState(
        isFirstBinding: false,
        biometricRequired: false,
        deviceId: currentDeviceId,
        platform: platform,
      );
    }

    if (boundDeviceId.isEmpty) {
      await userRef.set({
        'security': {
          'boundDeviceId': currentDeviceId,
          'boundPlatform': platform,
          'boundAt': FieldValue.serverTimestamp(),
          'lastSeenAt': FieldValue.serverTimestamp(),
          'biometricRequired': false,
        },
      }, SetOptions(merge: true));

      await AuditLogService.logCurrentUserAction(
        module: 'SECURITY',
        action: 'DEVICE_BOUND',
        entityType: 'USER_SECURITY',
        entityId: user.uid,
        description: 'Trusted device bound for the account.',
        data: {
          'platform': platform,
          'isFirstBinding': true,
        },
      );

      return DeviceBindingState(
        isFirstBinding: true,
        biometricRequired: true,
        deviceId: currentDeviceId,
        platform: platform,
      );
    }

    if (boundDeviceId != currentDeviceId) {
      await userRef.set({
        'security': {
          'boundDeviceId': currentDeviceId,
          'boundPlatform': platform,
          'boundAt': FieldValue.serverTimestamp(),
          'lastSeenAt': FieldValue.serverTimestamp(),
          'biometricRequired': false,
        },
      }, SetOptions(merge: true));

      await AuditLogService.logCurrentUserAction(
        module: 'SECURITY',
        action: 'DEVICE_REBOUND',
        entityType: 'USER_SECURITY',
        entityId: user.uid,
        description: 'Trusted device updated automatically on login.',
        data: {
          'platform': platform,
          'previousBindingPresent': true,
        },
      );

      return DeviceBindingState(
        isFirstBinding: false,
        biometricRequired: biometricRequired,
        deviceId: currentDeviceId,
        platform: platform,
      );
    }

    await userRef.set({
      'security': {
        'lastSeenAt': FieldValue.serverTimestamp(),
        'boundPlatform': platform,
      },
    }, SetOptions(merge: true));

    return DeviceBindingState(
      isFirstBinding: false,
      biometricRequired: biometricRequired,
      deviceId: currentDeviceId,
      platform: platform,
    );
  }

  static Future<void> adminResetUserDeviceBinding({
    required String userId,
    required String reason,
  }) async {
    final admin = _currentUser;
    if (admin == null) {
      throw Exception('Admin not logged in.');
    }

    await _ensureAdminRole();

    final targetUserId = _normalize(userId);
    if (targetUserId.isEmpty) {
      throw Exception('User id required hai.');
    }

    if (targetUserId == admin.uid) {
      throw Exception('Apna device reset admin screen se allowed nahi hai.');
    }

    final ref = _db.collection('users').doc(targetUserId);
    final snapshot = await ref.get();
    if (!snapshot.exists) {
      throw Exception('Target user nahi mila.');
    }

    final data = snapshot.data() ?? <String, dynamic>{};
    final security = _safeMap(data['security']);

    final targetName = _normalize(data['name']);
    final targetEmail = _normalize(data['email']);
    final targetRole = _normalizeRole(data['role']);
    final previousBoundDevice = _normalize(security['boundDeviceId']);
    final previousPlatform = _normalize(security['boundPlatform']);
    final cleanReason = _normalize(reason);

    await ref.set({
      'security': {
        'boundDeviceId': '',
        'boundPlatform': '',
        'boundAt': null,
        'lastSeenAt': FieldValue.serverTimestamp(),
        'resetAt': FieldValue.serverTimestamp(),
        'resetBy': admin.uid,
        'resetReason': cleanReason,
        'biometricRequired': false,
      },
    }, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'SECURITY',
      action: 'DEVICE_BINDING_RESET',
      entityType: 'USER_SECURITY',
      entityId: targetUserId,
      description: 'Admin ne trusted device binding reset ki.',
      data: {
        'targetRole': targetRole,
        'targetName': targetName,
        'targetEmail': targetEmail,
        'previousBoundPlatform': previousPlatform,
        'previousBindingPresent': previousBoundDevice.isNotEmpty,
        'reason': cleanReason,
      },
    );

    await NotificationService.createUserNotification(
      userId: targetUserId,
      type: 'SECURITY_ALERT',
      title: 'Device Access Reset',
      body:
          'Admin ne aapka trusted device reset kiya hai. Next login par naya device bind hoga.',
      data: {
        'resetBy': admin.uid,
        'reason': cleanReason,
      },
    );
  }
}
