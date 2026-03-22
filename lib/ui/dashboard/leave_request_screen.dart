import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/document_upload_service.dart';
import '../../services/holiday_service.dart';
import '../../services/leave_service.dart';

class LeaveRequestScreen extends StatefulWidget {
  const LeaveRequestScreen({super.key});

  @override
  State<LeaveRequestScreen> createState() => _LeaveRequestScreenState();
}

class _LeaveRequestScreenState extends State<LeaveRequestScreen> {
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();
  String _leaveType = 'CASUAL';
  int _balanceYear = DateTime.now().year;
  Future<LeaveBalanceSummary>? _balanceFuture;
  Future<LeaveDayCalculation>? _dayCalculationFuture;
  final TextEditingController _reasonController = TextEditingController();
  bool _submitting = false;
  bool _uploadingAttachment = false;
  final List<Map<String, dynamic>> _selectedAttachments =
      <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    _reloadBalance(_balanceYear);
    _reloadLeaveDayCalculation();
  }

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

  void _reloadBalance([int? year]) {
    final selectedYear = year ?? _startDate.year;
    setState(() {
      _balanceYear = selectedYear;
      _balanceFuture = LeaveService.fetchMyLeaveBalanceSummary(
        year: selectedYear,
      );
    });
  }

  void _reloadLeaveDayCalculation() {
    setState(() {
      _dayCalculationFuture = LeaveService.previewLeaveDayCalculation(
        startDate: _startDate,
        endDate: _endDate,
      );
    });
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _startDate = DateTime(picked.year, picked.month, picked.day);
      if (_endDate.isBefore(_startDate)) {
        _endDate = _startDate;
      }
    });
    _reloadBalance(_startDate.year);
    _reloadLeaveDayCalculation();
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: _startDate,
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _endDate = DateTime(picked.year, picked.month, picked.day);
    });
    _reloadLeaveDayCalculation();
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

  Future<void> _openAttachmentUrl(String rawUrl) async {
    final url = rawUrl.trim();
    final uri = Uri.tryParse(url);
    if (uri == null) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Document URL invalid hai.')),
      );
      return;
    }

    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Document open nahi hua.')),
      );
    }
  }

  Future<void> _showAttachmentsDialog(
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
                  'Attached Documents',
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
                              : () => _openAttachmentUrl(url),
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

  Future<void> _pickAndUploadAttachment() async {
    if (_uploadingAttachment || _submitting) {
      return;
    }

    setState(() {
      _uploadingAttachment = true;
    });

    try {
      final doc = await DocumentUploadService.pickAndUploadDocument(
        folder: 'leave_attachments',
      );

      if (doc == null) {
        return;
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _selectedAttachments.add(doc);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Document upload ho gaya.')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _uploadingAttachment = false;
        });
      }
    }
  }

  Future<void> _submitLeaveRequest() async {
    if (_leaveType == 'SICK' && _selectedAttachments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'SICK leave ke liye medical certificate/document attach karo.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _submitting = true;
    });

    try {
      await LeaveService.submitLeaveRequest(
        startDate: _startDate,
        endDate: _endDate,
        leaveType: _leaveType,
        reason: _reasonController.text,
        attachments: List<Map<String, dynamic>>.from(_selectedAttachments),
      );

      if (!mounted) {
        return;
      }

      _reasonController.clear();
      _selectedAttachments.clear();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Leave request submit ho gayi.')),
      );
      _reloadBalance(_startDate.year);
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

  Widget _leaveBalanceCard() {
    return FutureBuilder<LeaveDayCalculation>(
      future: _dayCalculationFuture,
      builder: (context, daySnapshot) {
        if (daySnapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        if (daySnapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Leave day calculation failed: ${daySnapshot.error}'),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _reloadLeaveDayCalculation,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }

        final dayCalculation = daySnapshot.data;
        if (dayCalculation == null) {
          return const SizedBox.shrink();
        }

        final requestedDays = dayCalculation.workingDays;

        return FutureBuilder<LeaveBalanceSummary>(
          future: _balanceFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            }

            if (snapshot.hasError) {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Leave balance load failed: ${snapshot.error}'),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () => _reloadBalance(_balanceYear),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              );
            }

            final summary = snapshot.data;
            if (summary == null) {
              return const SizedBox.shrink();
            }

            final casual = summary.balances['CASUAL'];
            final sick = summary.balances['SICK'];
            final selected = summary.balances[_leaveType];
            final remaining = selected?.remaining;
            final isPaidType = _leaveType != 'UNPAID';
            final insufficient =
                isPaidType && remaining != null && requestedDays > remaining;

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Leave Balance (${summary.year})',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            _reloadBalance(summary.year);
                            _reloadLeaveDayCalculation();
                          },
                          child: const Text('Refresh'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'CASUAL: ${casual?.used ?? 0}/${casual?.quota ?? 0} used | Remaining: ${casual?.remaining ?? 0}',
                    ),
                    Text(
                      'SICK: ${sick?.used ?? 0}/${sick?.quota ?? 0} used | Remaining: ${sick?.remaining ?? 0}',
                    ),
                    Text('UNPAID used: ${summary.unpaidUsed} day(s)'),
                    const SizedBox(height: 6),
                    Text('Selected calendar days: ${dayCalculation.totalDays}'),
                    Text(
                      'Auto-excluded: ${dayCalculation.excludedHolidayDays} holiday + ${dayCalculation.excludedWeeklyOffDays} weekly off',
                    ),
                    Text('Chargeable leave days: $requestedDays'),
                    if (isPaidType && remaining != null)
                      Text(
                        'Selected ($_leaveType) remaining: $remaining day(s)',
                      ),
                    if (requestedDays <= 0)
                      const Text(
                        'Is range me koi chargeable leave day nahi hai.',
                        style: TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    if (insufficient)
                      const Text(
                        'Requested days selected leave balance se zyada hain.',
                        style: TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Apply Leave')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _leaveBalanceCard(),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                            child: Text('Start: ${_dateLabel(_startDate)}')),
                        TextButton(
                          onPressed: _pickStartDate,
                          child: const Text('Change'),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(child: Text('End: ${_dateLabel(_endDate)}')),
                        TextButton(
                          onPressed: _pickEndDate,
                          child: const Text('Change'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: _leaveType,
                      decoration: const InputDecoration(
                        labelText: 'Leave Type',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'CASUAL', child: Text('CASUAL')),
                        DropdownMenuItem(value: 'SICK', child: Text('SICK')),
                        DropdownMenuItem(
                            value: 'UNPAID', child: Text('UNPAID')),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() {
                          _leaveType = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _reasonController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Reason',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _uploadingAttachment || _submitting
                            ? null
                            : _pickAndUploadAttachment,
                        icon: _uploadingAttachment
                            ? const SizedBox(
                                height: 16,
                                width: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.attach_file),
                        label: Text(
                          _uploadingAttachment
                              ? 'Uploading...'
                              : 'Attach Certificate / Ticket / Document',
                        ),
                      ),
                    ),
                    if (_leaveType == 'SICK')
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          'SICK leave me medical certificate attach mandatory hai.',
                          style: TextStyle(
                            color: Colors.orange,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (_selectedAttachments.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Attached: ${_selectedAttachments.length} file(s)',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      ..._selectedAttachments.asMap().entries.map((entry) {
                        final index = entry.key;
                        final doc = entry.value;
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
                          trailing: Wrap(
                            spacing: 4,
                            children: [
                              IconButton(
                                tooltip: 'Open',
                                onPressed: url.trim().isEmpty
                                    ? null
                                    : () => _openAttachmentUrl(url),
                                icon: const Icon(Icons.open_in_new),
                              ),
                              IconButton(
                                tooltip: 'Remove',
                                onPressed: () {
                                  setState(() {
                                    _selectedAttachments.removeAt(index);
                                  });
                                },
                                icon: const Icon(Icons.close),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _submitting || _uploadingAttachment
                            ? null
                            : _submitLeaveRequest,
                        child: _submitting
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Submit Leave Request'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'My Leave Requests',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 380,
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: LeaveService.myLeaveRequestsStream(),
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
                    final aMs =
                        aTs is Timestamp ? aTs.millisecondsSinceEpoch : 0;
                    final bMs =
                        bTs is Timestamp ? bTs.millisecondsSinceEpoch : 0;
                    return bMs.compareTo(aMs);
                  });

                  if (docs.isEmpty) {
                    return const Center(child: Text('No leave requests yet.'));
                  }

                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final data = docs[index].data();
                      final status = (data['status'] as String?) ?? 'PENDING';
                      final comment =
                          (data['managerComment'] as String?)?.trim() ?? '';
                      final days = (data['days'] as num?)?.toInt() ?? 0;
                      final holidayExcluded =
                          (data['excludedHolidayDays'] as num?)?.toInt() ?? 0;
                      final weeklyOffExcluded =
                          (data['excludedWeeklyOffDays'] as num?)?.toInt() ?? 0;
                      final totalSelected =
                          (data['totalSelectedDays'] as num?)?.toInt() ??
                              (days + holidayExcluded + weeklyOffExcluded);
                      final approvalStage =
                          (data['approvalStage'] as String?)?.toUpperCase() ??
                              '-';
                      final managerStatus =
                          (data['managerApprovalStatus'] as String?) ?? '-';
                      final hrStatus =
                          (data['hrApprovalStatus'] as String?) ?? '-';
                      final adminStatus =
                          (data['adminApprovalStatus'] as String?) ?? '-';
                      final attachments = _attachments(data['attachments']);

                      return Card(
                        child: ListTile(
                          title: Text(
                            '${data['startDate'] ?? '-'} to ${data['endDate'] ?? '-'} ($days chargeable day(s))',
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 6),
                              Text('Selected range: $totalSelected day(s)'),
                              if (holidayExcluded > 0 || weeklyOffExcluded > 0)
                                Text(
                                  'Auto-excluded: $holidayExcluded holiday + $weeklyOffExcluded weekly off',
                                ),
                              Text('Current Stage: $approvalStage'),
                              Text(
                                'Approvals: Manager($managerStatus) | HR($hrStatus) | Admin($adminStatus)',
                              ),
                              Text('Type: ${data['leaveType'] ?? '-'}'),
                              Text('Reason: ${data['reason'] ?? '-'}'),
                              if (attachments.isNotEmpty)
                                Text(
                                  'Documents: ${attachments.length} file(s)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              if (attachments.isNotEmpty)
                                TextButton(
                                  onPressed: () =>
                                      _showAttachmentsDialog(attachments),
                                  child: const Text('View Documents'),
                                ),
                              if (comment.isNotEmpty)
                                Text('Manager Comment: $comment'),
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
