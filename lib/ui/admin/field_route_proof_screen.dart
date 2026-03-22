import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../dashboard/field_route_map_screen.dart';

class FieldRouteProofScreen extends StatefulWidget {
  const FieldRouteProofScreen({super.key});

  @override
  State<FieldRouteProofScreen> createState() => _FieldRouteProofScreenState();
}

class _FieldRouteProofScreenState extends State<FieldRouteProofScreen> {
  DateTime _selectedDate = DateTime.now();

  String _dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _dateLabel(DateTime date) {
    return _dateKey(date);
  }

  String _timeLabel(dynamic value) {
    if (value is! Timestamp) {
      return '-';
    }

    final d = value.toDate();
    final h = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    return '$h:$min';
  }

  double _toDouble(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }
    return 0;
  }

  int _checkpointCount(Map<String, dynamic> data) {
    final raw = data['routePoints'];
    if (raw is List) {
      return raw.length;
    }
    final fallback = data['routeCheckpointCount'];
    if (fallback is num) {
      return fallback.toInt();
    }
    return 0;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  @override
  Widget build(BuildContext context) {
    final selectedKey = _dateKey(_selectedDate);

    return Scaffold(
      appBar: AppBar(title: const Text('Field Route Proof')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Date: ${_dateLabel(_selectedDate)}'),
                      ),
                      TextButton(
                        onPressed: _pickDate,
                        child: const Text('Change'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('attendance')
                    .where('workMode', isEqualTo: 'FIELD')
                    .where('date', isEqualTo: selectedKey)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }

                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snapshot.data!.docs.toList();
                  docs.sort((a, b) {
                    final ad = _toDouble(a.data()['routeDistanceMeters']);
                    final bd = _toDouble(b.data()['routeDistanceMeters']);
                    return bd.compareTo(ad);
                  });

                  if (docs.isEmpty) {
                    return const Center(
                      child: Text(
                          'Selected date ke liye koi FIELD route data nahi mila.'),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final doc = docs[index];
                      final data = doc.data();
                      final uid = (data['uid'] as String?) ?? '-';
                      final distance = _toDouble(data['routeDistanceMeters']);
                      final checkpoints = _checkpointCount(data);

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Employee: $uid',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text('Date: ${data['date'] ?? '-'}'),
                              Text(
                                'Route Distance: ${distance.toStringAsFixed(1)} m',
                              ),
                              Text('Checkpoints: $checkpoints'),
                              Text('Punch In: ${_timeLabel(data['punchIn'])}'),
                              Text(
                                  'Punch Out: ${_timeLabel(data['punchOut'])}'),
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => FieldRouteMapScreen(
                                          attendanceDocId: doc.id,
                                          title: 'Route Map - $uid',
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.map_outlined),
                                  label: const Text('View Route Map'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
