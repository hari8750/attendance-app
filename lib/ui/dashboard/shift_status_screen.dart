import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../role_router.dart';
import '../../services/attendance_service.dart';
import '../../services/shift_service.dart';

class ShiftStatusScreen extends StatelessWidget {
  const ShiftStatusScreen({super.key});

  String _two(int value) => value.toString().padLeft(2, '0');

  String _dateLabel(String raw) {
    final parsed = ShiftService.tryParseDateKey(raw);
    if (parsed == null) {
      return raw;
    }

    final y = parsed.year.toString().padLeft(4, '0');
    final m = parsed.month.toString().padLeft(2, '0');
    final d = parsed.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  int _safeInt(dynamic value, {int fallback = 0}) {
    if (value is num) {
      return value.toInt();
    }
    return fallback;
  }

  String _shiftTimeLabel(Map<String, dynamic>? data) {
    if (data == null) {
      return '--:-- to --:--';
    }

    final sh = _safeInt(data['startHour'], fallback: 9);
    final sm = _safeInt(data['startMinute'], fallback: 30);
    final eh = _safeInt(data['endHour'], fallback: 18);
    final em = _safeInt(data['endMinute'], fallback: 30);
    return '${_two(sh)}:${_two(sm)} to ${_two(eh)}:${_two(em)}';
  }

  String _durationLabel(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final h = safe ~/ 3600;
    final m = (safe % 3600) ~/ 60;
    return '${_two(h)}h ${_two(m)}m';
  }

  Widget _loginRequiredView(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_outline,
                  color: Color(0xFFB45309),
                  size: 36,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Please login first to view shift status.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Session expire ya logout hone par ye screen access nahi hoti.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const RoleRouter()),
                        (_) => false,
                      );
                    },
                    icon: const Icon(Icons.login),
                    label: const Text('Go to Login'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _todayShiftCard() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ShiftService.myTodayShiftStream(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final data = snapshot.data!.data();
        if (data == null) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Aaj ke liye shift assigned nahi hai.'),
            ),
          );
        }

        final name = (data['shiftName'] as String?)?.trim();
        final grace = _safeInt(data['graceInMinutes']);
        final branchName = (data['branchName'] as String?)?.trim();

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Today Shift',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                    'Name: ${name == null || name.isEmpty ? 'General' : name}'),
                Text('Time: ${_shiftTimeLabel(data)}'),
                Text('Grace: $grace min'),
                if (branchName != null && branchName.isNotEmpty)
                  Text('Branch: $branchName'),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _todayComplianceCard() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: AttendanceService.todayStream(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final data = snapshot.data!.data();
        if (data == null || data['punchIn'] == null) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Aaj abhi punch in nahi hua hai.'),
            ),
          );
        }

        final late = _safeInt(data['lateInMinutes']);
        final early = _safeInt(data['earlyOutMinutes']);
        final overtime = _safeInt(data['overtimeSeconds']);
        final shiftName = (data['shiftName'] as String?)?.trim();
        final branchName = (data['branchName'] as String?)?.trim();
        final isActive = data['isActive'] == true && data['punchOut'] == null;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Today Compliance',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                if (shiftName != null && shiftName.isNotEmpty)
                  Text('Shift: $shiftName'),
                if (branchName != null && branchName.isNotEmpty)
                  Text('Branch: $branchName'),
                Text('Late In: $late min'),
                Text('Early Out: $early min'),
                Text('Overtime: ${_durationLabel(overtime)}'),
                const SizedBox(height: 4),
                Text(
                  isActive ? 'Status: Shift in progress' : 'Status: Day closed',
                  style: TextStyle(
                    color: isActive ? Colors.green : Colors.blueGrey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _upcomingRosterCard() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: ShiftService.myShiftStream(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Roster load failed: ${snapshot.error}'),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final today = DateTime.now();
        final start = DateTime(today.year, today.month, today.day);
        final end = start.add(const Duration(days: 14));

        final filtered = snapshot.data!.docs.where((doc) {
          final dateKey = doc.data()['date'] as String?;
          if (dateKey == null) {
            return false;
          }

          final date = ShiftService.tryParseDateKey(dateKey);
          if (date == null) {
            return false;
          }

          return !date.isBefore(start) && !date.isAfter(end);
        }).toList();

        filtered.sort((a, b) {
          final aDate = (a.data()['date'] as String?) ?? '';
          final bDate = (b.data()['date'] as String?) ?? '';
          return aDate.compareTo(bDate);
        });

        if (filtered.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Agle 14 din ka koi roster assigned nahi hai.'),
            ),
          );
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Upcoming Roster (14 days)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                ...filtered.map((doc) {
                  final data = doc.data();
                  final shiftName = (data['shiftName'] as String?)?.trim();
                  final dateKey = (data['date'] as String?) ?? '-';
                  final branchName = (data['branchName'] as String?)?.trim();
                  final branchLabel = (branchName == null || branchName.isEmpty)
                      ? 'Branch: -'
                      : 'Branch: $branchName';

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.event_available, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_dateLabel(dateKey)} | $branchLabel | ${shiftName == null || shiftName.isEmpty ? 'General' : shiftName} | ${_shiftTimeLabel(data)}',
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (FirebaseAuth.instance.currentUser == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Shift Status & Roster')),
        body: _loginRequiredView(context),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Shift Status & Roster')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _todayShiftCard(),
          const SizedBox(height: 12),
          _todayComplianceCard(),
          const SizedBox(height: 12),
          _upcomingRosterCard(),
        ],
      ),
    );
  }
}
