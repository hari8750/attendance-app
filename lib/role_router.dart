import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'services/branch_service.dart';
import 'services/user_profile_cache_service.dart';
import 'ui/dashboard/advanced_punch_screen.dart';
import 'ui/admin/admin_dashboard.dart';
import 'ui/auth/phone_login.dart';
import 'ui/auth/security_access_gate.dart';

class RoleRouter extends StatefulWidget {
  const RoleRouter({super.key});

  @override
  State<RoleRouter> createState() => _RoleRouterState();
}

class _RoleRouterState extends State<RoleRouter> {
  Map<String, dynamic>? _cachedProfile;
  Map<String, dynamic>? _resolvedProfile;
  Object? _loadError;
  bool _loadingProfile = false;

  @override
  void initState() {
    super.initState();
    unawaited(_primeProfile());
  }

  Future<void> _primeProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cachedProfile = null;
        _resolvedProfile = null;
        _loadError = null;
        _loadingProfile = false;
      });
      return;
    }

    if (mounted) {
      setState(() {
        _loadingProfile = true;
        _loadError = null;
      });
    }

    final cached = await UserProfileCacheService.loadForUser(user.uid);
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != user.uid) {
      return;
    }
    if (cached != null) {
      setState(() {
        _cachedProfile = cached;
      });
    }

    try {
      final resolved = await _resolveUserProfile(user);
      await UserProfileCacheService.save(resolved);

      if (!mounted || FirebaseAuth.instance.currentUser?.uid != user.uid) {
        return;
      }

      setState(() {
        _cachedProfile = resolved;
        _resolvedProfile = resolved;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != user.uid) {
        return;
      }

      setState(() {
        _loadError = error;
      });
    } finally {
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != user.uid) {
        return;
      }
      setState(() {
        _loadingProfile = false;
      });
    }
  }

  static String _cleanText(dynamic value) {
    if (value == null) {
      return '';
    }
    final clean = value.toString().trim();
    if (clean.toLowerCase() == 'null') {
      return '';
    }
    return clean;
  }

  static bool _isAdminLikeRole(String roleRaw) {
    final role = roleRaw.trim().toLowerCase();
    if (role.isEmpty) {
      return false;
    }
    return role == 'admin' ||
        role == 'employer' ||
        role == 'owner' ||
        role == 'superadmin' ||
        role.contains('admin') ||
        role.contains('employer') ||
        role.contains('owner');
  }

  static String _defaultName(User user) {
    final displayName = _cleanText(user.displayName);
    if (displayName.isNotEmpty) {
      return displayName;
    }

    final phone = _cleanText(user.phoneNumber);
    if (phone.isNotEmpty) {
      return phone;
    }

    final email = _cleanText(user.email);
    if (email.isNotEmpty) {
      return email;
    }

    return user.uid;
  }

  static Future<Map<String, dynamic>> _resolveUserProfile(User user) async {
    final ref = FirebaseFirestore.instance.collection('users').doc(user.uid);
    final defaultBranch = BranchProfile.fallback();

    final defaultProfile = <String, dynamic>{
      'uid': user.uid,
      'name': _defaultName(user),
      'email': _cleanText(user.email),
      'phone': _cleanText(user.phoneNumber),
      'role': 'employee',
      'branchId': BranchService.defaultBranchId,
      'branchName': defaultBranch.name,
    };

    try {
      final snap = await ref.get();
      final data = snap.data();

      if (data == null) {
        await ref.set(
          {
            ...defaultProfile,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        return defaultProfile;
      }

      final updates = <String, dynamic>{
        'updatedAt': FieldValue.serverTimestamp(),
      };

      final role = _cleanText(data['role']);
      final hasAdminFlag =
          data['isAdmin'] == true || data['canManageAll'] == true;
      if (role.isEmpty) {
        updates['role'] = hasAdminFlag ? 'admin' : 'employee';
      } else if (hasAdminFlag && !_isAdminLikeRole(role)) {
        updates['role'] = 'admin';
      }

      final branchId = _cleanText(data['branchId']);
      if (branchId.isEmpty) {
        updates['branchId'] = BranchService.defaultBranchId;
      }

      final branchName = _cleanText(data['branchName']);
      if (branchName.isEmpty) {
        updates['branchName'] = defaultBranch.name;
      }

      final existingName = _cleanText(data['name']);
      if (existingName.isEmpty) {
        updates['name'] = _defaultName(user);
      }

      final existingPhone = _cleanText(data['phone']);
      if (existingPhone.isEmpty && _cleanText(user.phoneNumber).isNotEmpty) {
        updates['phone'] = _cleanText(user.phoneNumber);
      }

      final existingEmail = _cleanText(data['email']);
      if (existingEmail.isEmpty && _cleanText(user.email).isNotEmpty) {
        updates['email'] = _cleanText(user.email);
      }

      if (updates.length > 1) {
        await ref.set(updates, SetOptions(merge: true));
      }

      return {
        ...defaultProfile,
        ...data,
        ...updates,
      };
    } catch (error) {
      throw Exception('Profile sync failed: $error');
    }
  }

  static String? _debugRolePreview() {
    if (!kDebugMode || !kIsWeb) {
      return null;
    }

    final value = (Uri.base.queryParameters['as'] ??
            Uri.base.queryParameters['role'] ??
            '')
        .trim()
        .toLowerCase();

    if (value == 'employee') {
      return 'employee';
    }
    if (value == 'admin' || value == 'employer' || value == 'owner') {
      return 'admin';
    }
    return null;
  }

  static bool _forceLoginView() {
    if (!kIsWeb) {
      return false;
    }
    final raw = (Uri.base.queryParameters['login'] ?? '').trim().toLowerCase();
    return raw == '1' || raw == 'true' || raw == 'yes';
  }

  Widget _buildLoadingState({
    required String message,
    bool canRetry = false,
  }) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  message,
                  textAlign: TextAlign.center,
                ),
                if (canRetry) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () {
                        unawaited(_primeProfile());
                      },
                      child: const Text('Retry'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final forceLoginView = _forceLoginView();

    if (forceLoginView) {
      if (user == null) {
        return const PhoneLoginScreen();
      }
      return FutureBuilder<void>(
        future: FirebaseAuth.instance.signOut(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return const PhoneLoginScreen();
        },
      );
    }

    if (user == null) {
      return const PhoneLoginScreen();
    }

    final activeProfile = (_resolvedProfile != null &&
            _cleanText(_resolvedProfile!['uid']) == user.uid)
        ? _resolvedProfile
        : (_cachedProfile != null &&
                _cleanText(_cachedProfile!['uid']) == user.uid)
            ? _cachedProfile
            : null;

    if (activeProfile == null && _loadingProfile) {
      return _buildLoadingState(message: 'User profile sync ho raha hai...');
    }

    if (activeProfile == null && _loadError != null) {
      return _buildLoadingState(
        message: 'User profile load failed.',
        canRetry: true,
      );
    }

    final data = activeProfile ?? const <String, dynamic>{};
    final hasAdminFlag =
        data['isAdmin'] == true || data['canManageAll'] == true;
    final rawRole = _cleanText(data['role']);
    final role =
        rawRole.isEmpty ? (hasAdminFlag ? 'admin' : 'employee') : rawRole;
    final previewRole = _debugRolePreview();
    final effectiveRole = (previewRole ?? role).toLowerCase();
    final isEmployerRole = _isAdminLikeRole(effectiveRole) ||
        (previewRole == null && hasAdminFlag);
    final home =
        isEmployerRole ? const AdminDashboard() : const AdvancedPunchScreen();

    return SecurityAccessGate(child: home);
  }
}
