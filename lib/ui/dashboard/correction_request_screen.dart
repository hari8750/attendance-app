import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/correction_service.dart';

class CorrectionRequestScreen extends StatefulWidget {
  const CorrectionRequestScreen({super.key});

  @override
  State<CorrectionRequestScreen> createState() =>
      _CorrectionRequestScreenState();
}

class _CorrectionRequestScreenState extends State<CorrectionRequestScreen> {
  DateTime _selectedDate = DateTime.now().subtract(const Duration(days: 1));
  TimeOfDay _checkIn = const TimeOfDay(hour: 9, minute: 30);
  TimeOfDay _checkOut = const TimeOfDay(hour: 18, minute: 0);
  final TextEditingController _reasonController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  String _dateLabel(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String _timeLabel(TimeOfDay t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final firstDate = now.subtract(const Duration(days: 7));
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: firstDate,
      lastDate: now,
    );

    if (picked != null) {
      setState(() {
        _selectedDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<void> _pickInTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _checkIn,
    );

    if (picked != null) {
      setState(() {
        _checkIn = picked;
      });
    }
  }

  Future<void> _pickOutTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _checkOut,
    );

    if (picked != null) {
      setState(() {
        _checkOut = picked;
      });
    }
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
    });

    try {
      await CorrectionService.submitCorrectionRequest(
        attendanceDate: _selectedDate,
        requestedCheckIn: _checkIn,
        requestedCheckOut: _checkOut,
        reason: _reasonController.text,
      );

      if (!mounted) {
        return;
      }

      _reasonController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Correction request submit ho gayi.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'APPROVED':
        return Colors.green;
      case 'REJECTED':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Attendance Correction')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              flex: 5,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Attendance Date'),
                    subtitle: Text(_dateLabel(_selectedDate)),
                    trailing: TextButton(
                      onPressed: _pickDate,
                      child: const Text('Change'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Requested Check-in'),
                          subtitle: Text(_timeLabel(_checkIn)),
                          trailing: IconButton(
                            onPressed: _pickInTime,
                            icon: const Icon(Icons.access_time),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Requested Check-out'),
                          subtitle: Text(_timeLabel(_checkOut)),
                          trailing: IconButton(
                            onPressed: _pickOutTime,
                            icon: const Icon(Icons.access_time),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _reasonController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Reason',
                      hintText: 'Example: Fingerprint sensor issue',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Submit Correction Request'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              flex: 4,
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: CorrectionService.myRequestsStream(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text('Error: ${snapshot.error}'),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snapshot.data!.docs.toList();
                  docs.sort((a, b) {
                    final aTs = a.data()['createdAt'];
                    final bTs = b.data()['createdAt'];
                    final aMs =
                        aTs is Timestamp ? aTs.millisecondsSinceEpoch : 0;
                    final bMs =
                        bTs is Timestamp ? bTs.millisecondsSinceEpoch : 0;
                    return bMs.compareTo(aMs);
                  });

                  if (docs.isEmpty) {
                    return const Center(
                        child: Text('No correction requests yet.'));
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = docs[index].data();
                      final status = (item['status'] as String?) ?? 'PENDING';
                      final managerComment =
                          (item['managerComment'] as String?)?.trim() ?? '';

                      return Card(
                        child: ListTile(
                          title: Text(
                            '${item['attendanceDate'] ?? '-'} | ${item['requestedCheckIn'] ?? '--:--'} - ${item['requestedCheckOut'] ?? '--:--'}',
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 6),
                              Text('Reason: ${item['reason'] ?? '-'}'),
                              if (managerComment.isNotEmpty)
                                Text('Manager Comment: $managerComment'),
                            ],
                          ),
                          trailing: Text(
                            status,
                            style: TextStyle(
                              color: _statusColor(status),
                              fontWeight: FontWeight.w700,
                            ),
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
