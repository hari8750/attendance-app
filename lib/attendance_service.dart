import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AttendanceService {
  static Future<void> markAttendance() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception("User not logged in");
    }

    final now = DateTime.now();

    await FirebaseFirestore.instance.collection('attendance').add({
      'uid': user.uid,
      'phone': user.phoneNumber,
      'date': "${now.year}-${now.month}-${now.day}",
      'time': "${now.hour}:${now.minute}",
      'timestamp': FieldValue.serverTimestamp(),
      'status': 'present',
    });
  }
}
