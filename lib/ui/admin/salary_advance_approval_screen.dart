import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/payroll_service.dart';

class SalaryAdvanceApprovalScreen extends StatelessWidget {
  const SalaryAdvanceApprovalScreen({super.key});

  String _dateTimeLabel(Timestamp? ts) {
    if (ts == null) {
      return '-';
    }

    final d = ts.toDate();
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final h = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    return '$y-$m-$day $h:$min';
  }

  Future<void> _processRequest(
    BuildContext context, {
    required String requestId,
    required bool approve,
  }) async {
    final commentController = TextEditingController();

    final comment = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(approve ? 'Approve Advance' : 'Reject Advance'),
          content: TextField(
            controller: commentController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Manager Comment (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, commentController.text),
              child: Text(approve ? 'Approve' : 'Reject'),
            ),
          ],
        );
      },
    );

    if (comment == null) {
      return;
    }

    try {
      if (approve) {
        await PayrollService.approveAdvanceRequest(
          requestId: requestId,
          managerComment: comment,
        );
      } else {
        await PayrollService.rejectAdvanceRequest(
          requestId: requestId,
          managerComment: comment,
        );
      }

      if (!context.mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(approve
              ? 'Advance request approved.'
              : 'Advance request rejected.'),
        ),
      );
    } catch (e) {
      if (!context.mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Salary Advance Approval')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: PayrollService.pendingAdvanceRequestsStream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs.toList();
          docs.sort((a, b) {
            final aTs = a.data()['createdAt'];
            final bTs = b.data()['createdAt'];
            final aMs = aTs is Timestamp ? aTs.millisecondsSinceEpoch : 0;
            final bMs = bTs is Timestamp ? bTs.millisecondsSinceEpoch : 0;
            return bMs.compareTo(aMs);
          });

          if (docs.isEmpty) {
            return const Center(child: Text('No pending advance requests.'));
          }

          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data();
              final amount = (data['amount'] as num?)?.toDouble() ?? 0;

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Employee: ${data['employeeName'] ?? data['employeeId'] ?? '-'}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text('Amount: Rs ${amount.toStringAsFixed(0)}'),
                      Text('Month: ${data['monthKey'] ?? '-'}'),
                      Text(
                          'Submitted: ${_dateTimeLabel(data['createdAt'] as Timestamp?)}'),
                      const SizedBox(height: 6),
                      Text('Reason: ${data['reason'] ?? '-'}'),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _processRequest(
                                context,
                                requestId: doc.id,
                                approve: false,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red,
                              ),
                              child: const Text('Reject'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => _processRequest(
                                context,
                                requestId: doc.id,
                                approve: true,
                              ),
                              child: const Text('Approve'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
