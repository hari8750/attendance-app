import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/correction_service.dart';

class CorrectionApprovalScreen extends StatelessWidget {
  const CorrectionApprovalScreen({super.key});

  Future<void> _processRequest(
    BuildContext context, {
    required String requestId,
    required bool approve,
  }) async {
    final controller = TextEditingController();

    final comment = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(approve ? 'Approve Request' : 'Reject Request'),
          content: TextField(
            controller: controller,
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
              onPressed: () => Navigator.pop(context, controller.text.trim()),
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
        await CorrectionService.approveRequest(
          requestId: requestId,
          managerComment: comment,
        );
      } else {
        await CorrectionService.rejectRequest(
          requestId: requestId,
          managerComment: comment,
        );
      }

      if (!context.mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve
                ? 'Request approved and attendance updated.'
                : 'Request rejected.',
          ),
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
      appBar: AppBar(title: const Text('Correction Approval')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: CorrectionService.pendingRequestsStream(),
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
            return const Center(child: Text('No pending correction requests.'));
          }

          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data();

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Employee: ${data['employeeId'] ?? '-'}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      Text('Date: ${data['attendanceDate'] ?? '-'}'),
                      Text(
                        'Requested Time: ${data['requestedCheckIn'] ?? '--:--'} - ${data['requestedCheckOut'] ?? '--:--'}',
                      ),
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
