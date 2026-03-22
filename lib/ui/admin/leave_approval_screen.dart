import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/document_upload_service.dart';
import '../../services/leave_service.dart';

class LeaveApprovalScreen extends StatelessWidget {
  const LeaveApprovalScreen({super.key});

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
                  'Leave Documents',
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
          title: Text(approve ? 'Approve Leave' : 'Reject Leave'),
          content: TextField(
            controller: commentController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Approval Comment (optional)',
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
        await LeaveService.approveLeaveRequest(
          requestId: requestId,
          managerComment: comment,
        );
      } else {
        await LeaveService.rejectLeaveRequest(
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
                ? 'Leave request next level par forward ho gayi.'
                : 'Leave request reject ho gayi.',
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

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'APPROVED':
        return Colors.green;
      case 'REJECTED':
        return Colors.red;
      case 'PENDING':
        return Colors.orange;
      case 'WAITING':
        return Colors.blueGrey;
      case 'SKIPPED':
        return Colors.grey;
      default:
        return Colors.black54;
    }
  }

  Widget _statusChip(String label, String value) {
    return Chip(
      label: Text('$label: $value'),
      visualDensity: VisualDensity.compact,
      backgroundColor: _statusColor(value).withValues(alpha: 0.12),
      side: BorderSide(color: _statusColor(value).withValues(alpha: 0.3)),
      labelStyle: TextStyle(
        color: _statusColor(value),
        fontWeight: FontWeight.w600,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: LeaveService.fetchMyApprovalStage(),
      builder: (context, roleSnapshot) {
        if (roleSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (roleSnapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Leave Approval')),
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

        final myStage = roleSnapshot.data ?? 'APPROVAL';

        return Scaffold(
          appBar: AppBar(title: Text('Leave Approval ($myStage)')),
          body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: LeaveService.pendingLeaveRequestsStream(),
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
                return Center(
                  child: Text(
                    'No pending leave requests for $myStage stage.',
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: docs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final doc = docs[index];
                  final data = doc.data();
                  final days = (data['days'] as num?)?.toInt() ?? 0;
                  final totalSelected =
                      (data['totalSelectedDays'] as num?)?.toInt() ?? days;
                  final holidayExcluded =
                      (data['excludedHolidayDays'] as num?)?.toInt() ?? 0;
                  final weeklyOffExcluded =
                      (data['excludedWeeklyOffDays'] as num?)?.toInt() ?? 0;
                  final stage =
                      (data['approvalStage'] as String?)?.toUpperCase() ?? '-';
                  final managerStatus =
                      (data['managerApprovalStatus'] as String?) ?? '-';
                  final hrStatus = (data['hrApprovalStatus'] as String?) ?? '-';
                  final adminStatus =
                      (data['adminApprovalStatus'] as String?) ?? '-';
                  final attachments = _attachments(data['attachments']);

                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Employee: ${data['employeeId'] ?? '-'}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Dates: ${data['startDate'] ?? '-'} to ${data['endDate'] ?? '-'} ($days chargeable days)',
                          ),
                          Text('Selected range: $totalSelected day(s)'),
                          if (holidayExcluded > 0 || weeklyOffExcluded > 0)
                            Text(
                              'Auto-excluded: $holidayExcluded holiday + $weeklyOffExcluded weekly off',
                            ),
                          Text('Type: ${data['leaveType'] ?? '-'}'),
                          const SizedBox(height: 6),
                          Text('Reason: ${data['reason'] ?? '-'}'),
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
                          const SizedBox(height: 8),
                          Text(
                            'Current Stage: $stage',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: -8,
                            children: [
                              _statusChip('Manager', managerStatus),
                              _statusChip('HR', hrStatus),
                              _statusChip('Admin', adminStatus),
                            ],
                          ),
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
      },
    );
  }
}
