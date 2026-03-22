import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'services/attendance_service.dart';

class PunchDashboard extends StatefulWidget {
  const PunchDashboard({super.key});

  @override
  State<PunchDashboard> createState() => _PunchDashboardState();
}

class _PunchDashboardState extends State<PunchDashboard> {

  final ImagePicker _picker = ImagePicker();

  Future<void> _handlePunchIn() async {

    final XFile? photo =
        await _picker.pickImage(source: ImageSource.camera);

    if (photo == null) return;

    final file = File(photo.path);

    final url =
        await AttendanceService.uploadSelfie(file);

    await AttendanceService.punchIn(url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Punch Dashboard")),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [

            ElevatedButton(
              onPressed: _handlePunchIn,
              child: const Text("Punch In (Selfie Required)"),
            ),

            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: () async {
                await AttendanceService.punchOut();
              },
              child: const Text("Punch Out"),
            ),
          ],
        ),
      ),
    );
  }
}
