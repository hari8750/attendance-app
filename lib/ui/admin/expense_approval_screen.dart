import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/document_upload_service.dart';
import '../../services/expense_service.dart';

class ExpenseApprovalScreen extends StatelessWidget {
  const ExpenseApprovalScreen({super.key});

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

  String _money(double amount) {
    return 'Rs ${amount.toStringAsFixed(0)}';
  }

  String _categoryLabel(String value) {
    return value.replaceAll('_', ' ');
  }

  List<Map<String, dynamic>> _attachments(dynamic raw) {
    return DocumentUploadService.normalizeAttachmentList(raw);
  }

  String _sizeLabel(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _openAttachmentUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Document URL invalid hai.')),
      );
      return;
    }

    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Document open nahi hua.')),
      );
    }
  }

  Future<void> _showAttachmentsDialog(
    BuildContext context,
    List<Map<String, dynamic>> attachments,
  ) async {
    if (attachments.isEmpty) {
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Claim Documents',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: attachments.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final doc = attachments[index];
                      final name =
                          (doc['fileName'] as String?)?.trim().isNotEmpty ==
                                  true
                              ? (doc['fileName'] as String).trim()
                              : 'document';
                      final size = (doc['sizeBytes'] as num?)?.toInt() ?? 0;
                      final url = (doc['url'] as String?) ?? '';
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(name),
                        subtitle: size > 0 ? Text(_sizeLabel(size)) : null,
                        trailing: TextButton(
                          onPressed: url.trim().isEmpty
                              ? null
                              : () => _openAttachmentUrl(context, url),
                          child: const Text('Open'),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _processClaim(
    BuildContext context, {
    required String claimId,
    required bool approve,
  }) async {
    final commentController = TextEditingController();

    final comment = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title:
              Text(approve ? 'Approve Expense Claim' : 'Reject Expense Claim'),
          content: TextField(
            controller: commentController,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: approve
                  ? 'Admin Comment (optional)'
                  : 'Rejection Reason (required)',
              border: const OutlineInputBorder(),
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

    if (!approve && comment.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reject karne ke liye reason likho.')),
      );
      return;
    }

    try {
      if (approve) {
        await ExpenseService.approveClaim(
          claimId: claimId,
          adminComment: comment,
        );
      } else {
        await ExpenseService.rejectClaim(
          claimId: claimId,
          adminComment: comment,
        );
      }

      if (!context.mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(approve
              ? 'Expense claim approve ho gaya.'
              : 'Expense claim reject ho gaya.'),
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
    return FutureBuilder<String>(
      future: ExpenseService.fetchMyRole(),
      builder: (context, roleSnapshot) {
        if (roleSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (roleSnapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Expense Claim Approval')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  roleSnapshot.error.toString().replaceFirst('Exception: ', ''),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        final role = roleSnapshot.data ?? 'employee';
        if (role != 'admin') {
          return Scaffold(
            appBar: AppBar(title: const Text('Expense Claim Approval')),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('Expense approval access sirf admin ke liye hai.'),
              ),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Expense Claim Approval')),
          body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: ExpenseService.pendingClaimsStream(),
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
                return const Center(child: Text('No pending expense claims.'));
              }

              return ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: docs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final doc = docs[index];
                  final data = doc.data();
                  final amount = (data['amount'] as num?)?.toDouble() ?? 0;
                  final category =
                      (data['category'] as String?)?.trim().toUpperCase() ??
                          'OTHER';
                  final attachments = _attachments(data['attachments']);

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
                          Text('Amount: ${_money(amount)}'),
                          Text('Category: ${_categoryLabel(category)}'),
                          Text('Expense Date: ${data['expenseDate'] ?? '-'}'),
                          Text(
                              'Submitted: ${_dateTimeLabel(data['createdAt'] as Timestamp?)}'),
                          const SizedBox(height: 6),
                          Text('Title: ${data['title'] ?? '-'}'),
                          Text('Details: ${data['note'] ?? '-'}'),
                          if (attachments.isNotEmpty)
                            Text(
                              'Documents: ${attachments.length} file(s)',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          if (attachments.isNotEmpty)
                            TextButton.icon(
                              onPressed: () =>
                                  _showAttachmentsDialog(context, attachments),
                              icon: const Icon(Icons.attach_file),
                              label: const Text('View Documents'),
                            ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _processClaim(
                                    context,
                                    claimId: doc.id,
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
                                  onPressed: () => _processClaim(
                                    context,
                                    claimId: doc.id,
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
      },
    );
  }
}
