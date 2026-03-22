import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'services/attendance_service.dart';

class Dashboard extends StatelessWidget {
  const Dashboard({super.key});

  String _formatMinutes(int? minutes) {
    if (minutes == null) return "--";
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return "${h}h ${m}m";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Punch Dashboard")),
      body: StreamBuilder<DocumentSnapshot>(
        stream: AttendanceService.todayAttendanceStream(),
        builder: (context, snapshot) {
          final data = snapshot.data?.data() as Map<String, dynamic>?;

          final punchIn = data?['punchIn'];
          final punchOut = data?['punchOut'];
          final totalMinutes = data?['totalMinutes'];

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  "Today's Working Time",
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                Text(
                  _formatMinutes(totalMinutes),
                  style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 30),

                /// 🔵 Punch In
                ElevatedButton(
                  onPressed: punchIn == null
                      ? () async {
                          await AttendanceService.punchIn();
                        }
                      : null,
                  child: const Text("Punch In"),
                ),

                const SizedBox(height: 12),

                /// 🔴 Punch Out
                ElevatedButton(
                  onPressed: punchIn != null && punchOut == null
                      ? () async {
                          await AttendanceService.punchOut();
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                  ),
                  child: const Text("Punch Out"),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
