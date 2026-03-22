import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/attendance_service.dart';

class PunchDashboard extends StatefulWidget {
  const PunchDashboard({super.key});

  @override
  State<PunchDashboard> createState() => _PunchDashboardState();
}

class _PunchDashboardState extends State<PunchDashboard> {
  Timer? _timer;
  int _seconds = 0;
  DateTime? _punchInTime;

  String _formatTime(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    return "${h.toString().padLeft(2,'0')}:"
        "${m.toString().padLeft(2,'0')}:"
        "${s.toString().padLeft(2,'0')}";
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_punchInTime != null) {
        final now = DateTime.now();
        setState(() {
          _seconds = now.difference(_punchInTime!).inSeconds;
        });
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    setState(() {
      _seconds = 0;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Advanced Punch System")),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: AttendanceService.todayStream(),
        builder: (context, snapshot) {
          final data = snapshot.data?.data();
          final punchInTS = data?['punchIn'];
          final punchOutTS = data?['punchOut'];
          final onBreak = data?['onBreak'] ?? false;

          if (punchInTS != null && punchInTS is Timestamp) {
            final newPunchInTime = punchInTS.toDate();

            if (_punchInTime != newPunchInTime &&
                punchOutTS == null) {
              _punchInTime = newPunchInTime;
              _startTimer();
            }
          } else {
            if (_punchInTime != null) {
              _punchInTime = null;
              _stopTimer();
            }
          }

          return Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Live Working Timer",
                  style: TextStyle(fontSize: 18),
                ),
                const SizedBox(height: 12),
                Text(
                  _formatTime(_seconds),
                  style: const TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 30),

                ElevatedButton(
                  onPressed: _punchInTime == null
                      ? () async {
                          await AttendanceService.punchIn();
                        }
                      : null,
                  child: const Text("Punch In"),
                ),

                const SizedBox(height: 12),

                ElevatedButton(
                  onPressed: _punchInTime != null &&
                          !onBreak &&
                          punchOutTS == null
                      ? () async {
                          await AttendanceService.startBreak();
                        }
                      : null,
                  child: const Text("Start Break"),
                ),

                const SizedBox(height: 12),

                ElevatedButton(
                  onPressed: onBreak
                      ? () async {
                          await AttendanceService.endBreak();
                        }
                      : null,
                  child: const Text("End Break"),
                ),

                const SizedBox(height: 12),

                ElevatedButton(
                  onPressed: _punchInTime != null && punchOutTS == null
                      ? () async {
                          await AttendanceService.punchOut();
                        }
                      : null,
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
