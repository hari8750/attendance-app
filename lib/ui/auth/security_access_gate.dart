import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../role_router.dart';
import '../../services/device_binding_service.dart';

class SecurityAccessGate extends StatefulWidget {
  final Widget child;

  const SecurityAccessGate({
    super.key,
    required this.child,
  });

  @override
  State<SecurityAccessGate> createState() => _SecurityAccessGateState();
}

class _SecurityAccessGateState extends State<SecurityAccessGate> {
  bool _loading = true;
  bool _unlocked = false;
  String _status = 'Security checks start ho rahe hain...';
  String? _error;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _deviceBindingWatcher;
  bool _forcedLogoutInProgress = false;

  String _safeText(dynamic value) {
    if (value == null) {
      return '';
    }
    final clean = value.toString().trim();
    if (clean.toLowerCase() == 'null') {
      return '';
    }
    return clean;
  }

  @override
  void initState() {
    super.initState();
    _runSecurityChecks();
  }

  @override
  void dispose() {
    _deviceBindingWatcher?.cancel();
    super.dispose();
  }

  Future<void> _watchDeviceBinding() async {
    await _deviceBindingWatcher?.cancel();

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return;
    }

    final currentDeviceId =
        await DeviceBindingService.currentInstallationDeviceId();
    _deviceBindingWatcher = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((snapshot) async {
      if (!mounted || _forcedLogoutInProgress) {
        return;
      }
      final data = snapshot.data() ?? <String, dynamic>{};
      final security = data['security'];
      if (security is! Map) {
        return;
      }
      final boundDeviceId = _safeText(security['boundDeviceId']);
      if (boundDeviceId.isEmpty) {
        return;
      }
      if (boundDeviceId == currentDeviceId) {
        return;
      }

      _forcedLogoutInProgress = true;
      await _deviceBindingWatcher?.cancel();
      _deviceBindingWatcher = null;

      if (FirebaseAuth.instance.currentUser != null) {
        await FirebaseAuth.instance.signOut();
      }
      if (!mounted) {
        return;
      }
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'Ye ID kisi aur device par login hui hai. Is device se auto logout kar diya gaya.',
          ),
        ),
      );
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RoleRouter()),
        (_) => false,
      );
    });
  }

  Future<void> _runSecurityChecks() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _status = 'Trusted device verify ho raha hai...';
      });
    }

    try {
      final binding = await DeviceBindingService.ensureCurrentDeviceBound();

      if (mounted) {
        setState(() {
          _status = binding.isFirstBinding
              ? 'Device bind ho gaya. Access unlock kiya ja raha hai...'
              : 'Security access unlock kiya ja raha hai...';
        });
      }

      if (!mounted) {
        return;
      }

      await _watchDeviceBinding();
      if (!mounted) {
        return;
      }

      setState(() {
        _loading = false;
        _unlocked = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _loading = false;
        _unlocked = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _logout() async {
    await _deviceBindingWatcher?.cancel();
    _deviceBindingWatcher = null;
    await FirebaseAuth.instance.signOut();
    if (!mounted) {
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const RoleRouter()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_unlocked) {
      return widget.child;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Secure Login')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_loading) ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 14),
                Text(
                  _status,
                  textAlign: TextAlign.center,
                ),
              ] else ...[
                Icon(
                  Icons.lock_outline,
                  color: Colors.orange.shade700,
                  size: 42,
                ),
                const SizedBox(height: 10),
                Text(
                  _error ?? 'Security verification required.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _runSecurityChecks,
                    child: const Text('Retry Verification'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _logout,
                    child: const Text('Logout'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
