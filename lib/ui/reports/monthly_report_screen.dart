import 'package:flutter/material.dart';
import '../../services/report_service.dart';

class MonthlyReportScreen extends StatelessWidget {
  const MonthlyReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monthKey =
        "${now.year}-${now.month.toString().padLeft(2, '0')}";

    return Scaffold(
      appBar: AppBar(title: const Text("Monthly Summary")),
      body: StreamBuilder(
        stream: ReportService.monthlyAttendance(monthKey),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          int totalMinutes = 0;

          for (var d in docs) {
            totalMinutes += (d['workingMinutes'] ?? 0) as int;
          }

          final hours = totalMinutes ~/ 60;
          final minutes = totalMinutes % 60;

          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  "This Month Working Time",
                  style: TextStyle(fontSize: 18),
                ),
                const SizedBox(height: 12),
                Text(
                  "${hours}h ${minutes}m",
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
