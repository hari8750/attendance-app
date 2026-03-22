import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../role_router.dart';
import '../../services/branch_service.dart';
import '../../services/user_profile_cache_service.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  String? _verificationId;
  bool otpSent = false;
  bool _loading = false;
  bool _obscurePassword = true;
  String _selectedRole = 'employee';
  String _loginMethod = 'phone';

  @override
  void initState() {
    super.initState();
    final raw = (Uri.base.queryParameters['as'] ??
            Uri.base.queryParameters['role'] ??
            '')
        .trim()
        .toLowerCase();
    if (raw == 'admin' || raw == 'employer' || raw == 'owner') {
      _selectedRole = 'admin';
    }
  }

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

  String _normalizeRole(dynamic value) {
    final role = _safeText(value).toLowerCase();
    if (role.isEmpty) {
      return 'employee';
    }
    return role;
  }

  bool _isEmployerRole(String role) {
    final clean = role.trim().toLowerCase();
    if (clean.isEmpty) {
      return false;
    }
    return clean == 'admin' ||
        clean == 'employer' ||
        clean == 'owner' ||
        clean == 'superadmin' ||
        clean.contains('admin') ||
        clean.contains('employer') ||
        clean.contains('owner');
  }

  bool _hasEmployerAccessFlag(Map<String, dynamic> data) {
    return data['isAdmin'] == true || data['canManageAll'] == true;
  }

  Future<void> _validateRoleAccessAndSyncProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return;
    }

    final wantsEmployerSection = _selectedRole == 'admin';
    final userDocRef =
        FirebaseFirestore.instance.collection('users').doc(user.uid);
    final existingDoc = await userDocRef.get();
    final existingData = existingDoc.data() ?? const <String, dynamic>{};
    final storedRole = _normalizeRole(existingData['role']);
    final hasEmployerFlag = _hasEmployerAccessFlag(existingData);
    final isStoredEmployerRole = _isEmployerRole(storedRole) || hasEmployerFlag;

    if (wantsEmployerSection && !isStoredEmployerRole) {
      await FirebaseAuth.instance.signOut();
      throw Exception(
        'यह Employee ID है। Employer section में login allowed नहीं है।',
      );
    }
    if (!wantsEmployerSection && isStoredEmployerRole) {
      await FirebaseAuth.instance.signOut();
      throw Exception(
        'यह Employer/Admin ID है। कृपया Employer section से login करें।',
      );
    }

    final effectiveRole = isStoredEmployerRole
        ? (_isEmployerRole(storedRole) ? storedRole : 'admin')
        : 'employee';
    final typedPhone = _phoneController.text.trim();
    final typedEmail = _emailController.text.trim().toLowerCase();
    final effectivePhone =
        typedPhone.isNotEmpty ? typedPhone : (user.phoneNumber ?? '').trim();
    final effectiveEmail =
        typedEmail.isNotEmpty ? typedEmail : (user.email ?? '').trim();
    final effectiveName = (() {
      if (effectivePhone.isNotEmpty) {
        return effectivePhone;
      }
      if (effectiveEmail.isNotEmpty) {
        return effectiveEmail;
      }
      return user.uid;
    })();

    final payload = <String, dynamic>{
      'uid': user.uid,
      'name': effectiveName,
      'role': effectiveRole,
      'branchId': BranchService.defaultBranchId,
      'branchName': BranchProfile.fallback().name,
      'updatedAt': FieldValue.serverTimestamp(),
      if (!existingDoc.exists) 'createdAt': FieldValue.serverTimestamp(),
    };

    if (effectivePhone.isNotEmpty) {
      payload['phone'] = effectivePhone;
    }
    if (effectiveEmail.isNotEmpty) {
      payload['email'] = effectiveEmail;
    }
    if (isStoredEmployerRole) {
      payload['isAdmin'] = true;
      payload['canManageAll'] = true;
    }

    await userDocRef.set(payload, SetOptions(merge: true));
    await UserProfileCacheService.save(payload);
  }

  Future<void> sendOTP() async {
    setState(() {
      _loading = true;
    });
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: _phoneController.text.trim(),
        verificationCompleted: (PhoneAuthCredential credential) async {
          await FirebaseAuth.instance.signInWithCredential(credential);
          await _validateRoleAccessAndSyncProfile();
          goToDashboard();
        },
        verificationFailed: (FirebaseAuthException e) {
          if (!mounted) {
            return;
          }
          setState(() {
            _loading = false;
          });
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(e.message ?? 'Error')));
        },
        codeSent: (String verificationId, int? resendToken) {
          if (!mounted) {
            return;
          }
          setState(() {
            _verificationId = verificationId;
            otpSent = true;
            _loading = false;
          });
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          if (!mounted) {
            return;
          }
          setState(() {
            _loading = false;
          });
        },
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> verifyOTP() async {
    if (_verificationId == null || _verificationId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Verification ID missing. OTP resend karein.')),
      );
      return;
    }

    setState(() {
      _loading = true;
    });

    final credential = PhoneAuthProvider.credential(
      verificationId: _verificationId!,
      smsCode: _otpController.text.trim(),
    );

    try {
      await FirebaseAuth.instance.signInWithCredential(credential);
      await _validateRoleAccessAndSyncProfile();
      goToDashboard();
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> loginWithEmailPassword() async {
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Valid email dalein.')),
      );
      return;
    }

    if (password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password dalein.')),
      );
      return;
    }

    setState(() {
      _loading = true;
    });

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      await _validateRoleAccessAndSyncProfile();
      goToDashboard();
    } on FirebaseAuthException catch (e) {
      if (!mounted) {
        return;
      }
      final message = switch (e.code) {
        'user-not-found' => 'User nahi mila.',
        'wrong-password' => 'Password galat hai.',
        'invalid-credential' => 'Email ya password galat hai.',
        'invalid-email' => 'Email format sahi nahi hai.',
        'too-many-requests' => 'Zyada attempts hue. Thodi der baad try karein.',
        _ => e.message ?? 'Login failed',
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
      });
    }
  }

  void goToDashboard() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const RoleRouter()),
    );
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Employee / Employer Login')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Login As',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment<String>(
                  value: 'employee',
                  icon: Icon(Icons.badge_outlined),
                  label: Text('Employee'),
                ),
                ButtonSegment<String>(
                  value: 'admin',
                  icon: Icon(Icons.business_center_outlined),
                  label: Text('Employer'),
                ),
              ],
              selected: <String>{_selectedRole},
              onSelectionChanged: (value) {
                setState(() {
                  _selectedRole = value.first;
                });
              },
            ),
            const SizedBox(height: 18),
            const Text(
              'Login Method',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment<String>(
                  value: 'phone',
                  icon: Icon(Icons.phone_android_outlined),
                  label: Text('Mobile Number'),
                ),
                ButtonSegment<String>(
                  value: 'email',
                  icon: Icon(Icons.alternate_email_outlined),
                  label: Text('Email + Password'),
                ),
              ],
              selected: <String>{_loginMethod},
              onSelectionChanged: (value) {
                setState(() {
                  _loginMethod = value.first;
                  otpSent = false;
                  _verificationId = null;
                  _otpController.clear();
                });
              },
            ),
            const SizedBox(height: 18),
            if (_loginMethod == 'phone') ...[
              TextField(
                controller: _phoneController,
                decoration:
                    const InputDecoration(labelText: 'Phone (+91xxxxxxxxxx)'),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 20),
              if (otpSent)
                TextField(
                  controller: _otpController,
                  decoration: const InputDecoration(labelText: 'Enter OTP'),
                  keyboardType: TextInputType.number,
                ),
            ] else ...[
              TextField(
                controller: _emailController,
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                decoration: InputDecoration(
                  labelText: 'Password',
                  suffixIcon: IconButton(
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                obscureText: _obscurePassword,
                autofillHints: const [AutofillHints.password],
              ),
            ],
            const SizedBox(height: 30),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _loading
                    ? null
                    : _loginMethod == 'phone'
                        ? (otpSent ? verifyOTP : sendOTP)
                        : loginWithEmailPassword,
                child: _loading
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        _loginMethod == 'phone'
                            ? (otpSent ? 'Log In with OTP' : 'Send OTP')
                            : 'Log In',
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
