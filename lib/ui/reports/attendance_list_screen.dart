import 'package:flutter/material.dart';
import '../../services/report_service.dart';

class AttendanceListScreen extends StatelessWidget {
  const AttendanceListScreen({super.key});

  String _format(int m) {
    final h = m ~/ 60;
    final min = m % 60;
    return "${h}h ${min}m";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Attendance Report")),
      body: StreamBuilder(
        stream: ReportService.dailyAttendance(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;

          if (docs.isEmpty) {
            return const Center(child: Text("No attendance found"));
          }

          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final d = docs[i].data();
              final date = d['date'];
              final minutes = d['workingMinutes'] ?? 0;

              return Card(
                margin: const EdgeInsets.all(8),
                child: ListTile(
                  leading: const Icon(Icons.calendar_today),
                  title: Text(date),
                  subtitle: Text("Working: ${_format(minutes)}"),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
