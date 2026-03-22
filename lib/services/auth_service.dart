import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'audit_log_service.dart';

class AuthService {
  static final _auth = FirebaseAuth.instance;
  static final _db = FirebaseFirestore.instance;

  static User? get currentUser => _auth.currentUser;

  static Future<void> register(
      String name, String email, String password) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    await _db.collection('users').doc(cred.user!.uid).set({
      'name': name,
      'email': email,
      'role': 'employee',
      'createdAt': FieldValue.serverTimestamp(),
    });

    await AuditLogService.log(
      module: 'AUTH',
      action: 'REGISTER',
      entityType: 'USER',
      entityId: cred.user!.uid,
      actorId: cred.user!.uid,
      actorRole: 'employee',
      actorName: name,
      actorEmail: email,
      description: 'New employee account registered.',
    );
  }

  static Future<void> login(String email, String password) async {
    await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );

    await AuditLogService.logCurrentUserAction(
      module: 'AUTH',
      action: 'LOGIN',
      entityType: 'SESSION',
      entityId: currentUser?.uid,
      description: 'User logged in.',
      data: {
        'email': email.trim(),
      },
    );
  }

  static Future<void> logout() async {
    final user = currentUser;
    if (user != null) {
      await AuditLogService.log(
        module: 'AUTH',
        action: 'LOGOUT',
        entityType: 'SESSION',
        entityId: user.uid,
        actorId: user.uid,
        actorEmail: user.email,
        description: 'User logged out.',
      );
    }

    await _auth.signOut();
  }
}
