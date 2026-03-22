import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/error_codes.dart' as local_auth_error;
import 'package:local_auth/local_auth.dart';

import 'audit_log_service.dart';

class BiometricAuthResult {
  final bool authenticated;
  final bool skipped;
  final String message;

  const BiometricAuthResult({
    required this.authenticated,
    required this.skipped,
    required this.message,
  });
}

class BiometricAuthService {
  static final LocalAuthentication _auth = LocalAuthentication();

  static Future<BiometricAuthResult> authenticateForAppUnlock({
    bool enforceBiometric = true,
  }) async {
    if (kIsWeb) {
      return const BiometricAuthResult(
        authenticated: true,
        skipped: true,
        message: 'Web par biometric unlock skip kiya gaya.',
      );
    }

    try {
      final deviceSupported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;

      if (!deviceSupported || !canCheck) {
        await AuditLogService.logCurrentUserAction(
          module: 'SECURITY',
          action: 'BIOMETRIC_SKIPPED',
          entityType: 'SESSION_SECURITY',
          description: 'Biometric capability unavailable on device.',
        );

        return const BiometricAuthResult(
          authenticated: true,
          skipped: true,
          message: 'Device biometric support available nahi hai.',
        );
      }

      final available = await _auth.getAvailableBiometrics();
      if (available.isEmpty) {
        await AuditLogService.logCurrentUserAction(
          module: 'SECURITY',
          action: 'BIOMETRIC_SKIPPED',
          entityType: 'SESSION_SECURITY',
          description: 'No biometrics enrolled on device.',
        );

        return const BiometricAuthResult(
          authenticated: true,
          skipped: true,
          message: 'Device me biometric enrolled nahi hai.',
        );
      }

      final ok = await _auth.authenticate(
        localizedReason:
            'Attendance app unlock karne ke liye biometric verify karein.',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
          sensitiveTransaction: true,
        ),
      );

      if (ok) {
        await AuditLogService.logCurrentUserAction(
          module: 'SECURITY',
          action: 'BIOMETRIC_UNLOCK_SUCCESS',
          entityType: 'SESSION_SECURITY',
          description: 'Biometric verification successful.',
        );

        return const BiometricAuthResult(
          authenticated: true,
          skipped: false,
          message: 'Biometric verified.',
        );
      }

      await AuditLogService.logCurrentUserAction(
        module: 'SECURITY',
        action: 'BIOMETRIC_UNLOCK_FAILED',
        entityType: 'SESSION_SECURITY',
        status: 'FAILED',
        description: 'Biometric verification cancelled/failed.',
      );

      return BiometricAuthResult(
        authenticated: !enforceBiometric,
        skipped: false,
        message: 'Biometric verify nahi hua. Retry karein.',
      );
    } on PlatformException catch (e) {
      final isTemporaryUnavailable = e.code == local_auth_error.notAvailable ||
          e.code == local_auth_error.notEnrolled ||
          e.code == local_auth_error.passcodeNotSet;

      if (isTemporaryUnavailable) {
        await AuditLogService.logCurrentUserAction(
          module: 'SECURITY',
          action: 'BIOMETRIC_SKIPPED',
          entityType: 'SESSION_SECURITY',
          description: 'Biometric unavailable: ${e.code}.',
        );

        return BiometricAuthResult(
          authenticated: true,
          skipped: true,
          message: 'Biometric setup available nahi hai.',
        );
      }

      await AuditLogService.logCurrentUserAction(
        module: 'SECURITY',
        action: 'BIOMETRIC_UNLOCK_FAILED',
        entityType: 'SESSION_SECURITY',
        status: 'FAILED',
        description: 'Biometric exception: ${e.code}.',
      );

      return BiometricAuthResult(
        authenticated: !enforceBiometric,
        skipped: false,
        message: e.message ?? 'Biometric verification failed.',
      );
    } catch (e) {
      await AuditLogService.logCurrentUserAction(
        module: 'SECURITY',
        action: 'BIOMETRIC_UNLOCK_FAILED',
        entityType: 'SESSION_SECURITY',
        status: 'FAILED',
        description: 'Biometric verification error.',
        data: {
          'error': e.toString(),
        },
      );

      return BiometricAuthResult(
        authenticated: !enforceBiometric,
        skipped: false,
        message: 'Biometric verification failed.',
      );
    }
  }
}
