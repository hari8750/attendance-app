import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/audit_log_service.dart';

enum AuditModuleFilter {
  all,
  attendance,
  leave,
  payroll,
  expense,
  correction,
  shift,
  holiday,
  auth,
  security,
  profile,
}

class AuditLogsScreen extends StatefulWidget {
  const AuditLogsScreen({super.key});

  @override
  State<AuditLogsScreen> createState() => _AuditLogsScreenState();
}

class _AuditLogsScreenState extends State<AuditLogsScreen> {
  final TextEditingController _searchController = TextEditingController();

  AuditModuleFilter _moduleFilter = AuditModuleFilter.all;
  String _roleFilter = 'all';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _moduleLabel(AuditModuleFilter filter) {
    switch (filter) {
      case AuditModuleFilter.all:
        return 'All';
      case AuditModuleFilter.attendance:
        return 'Attendance';
      case AuditModuleFilter.leave:
        return 'Leave';
      case AuditModuleFilter.payroll:
        return 'Payroll';
      case AuditModuleFilter.expense:
        return 'Expense';
      case AuditModuleFilter.correction:
        return 'Correction';
      case AuditModuleFilter.shift:
        return 'Shift';
      case AuditModuleFilter.holiday:
        return 'Holiday';
      case AuditModuleFilter.auth:
        return 'Auth';
      case AuditModuleFilter.security:
        return 'Security';
      case AuditModuleFilter.profile:
        return 'Profile';
    }
  }

  String _moduleCode(AuditModuleFilter filter) {
    switch (filter) {
      case AuditModuleFilter.all:
        return '';
      case AuditModuleFilter.attendance:
        return 'ATTENDANCE';
      case AuditModuleFilter.leave:
        return 'LEAVE';
      case AuditModuleFilter.payroll:
        return 'PAYROLL';
      case AuditModuleFilter.expense:
        return 'EXPENSE';
      case AuditModuleFilter.correction:
        return 'CORRECTION';
      case AuditModuleFilter.shift:
        return 'SHIFT';
      case AuditModuleFilter.holiday:
        return 'HOLIDAY';
      case AuditModuleFilter.auth:
        return 'AUTH';
      case AuditModuleFilter.security:
        return 'SECURITY';
      case AuditModuleFilter.profile:
        return 'PROFILE';
    }
  }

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

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'SUCCESS':
        return Colors.green;
      case 'FAILED':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  String _dataPreview(dynamic raw) {
    if (raw is! Map || raw.isEmpty) {
      return '';
    }

    final entries = raw.entries.toList();
    final preview = entries
        .take(3)
        .map((entry) => '${entry.key}: ${entry.value}')
        .join(' | ');

    if (entries.length > 3) {
      return '$preview | ...';
    }

    return preview;
  }

  bool _matches(Map<String, dynamic> data) {
    final moduleCode = _moduleCode(_moduleFilter);
    final module = ((data['module'] as String?) ?? '').trim().toUpperCase();
    if (moduleCode.isNotEmpty && module != moduleCode) {
      return false;
    }

    final role = ((data['actorRole'] as String?) ?? '').trim().toLowerCase();
    if (_roleFilter != 'all' && role != _roleFilter) {
      return false;
    }

    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) {
      return true;
    }

    final haystack = [
      data['action'],
      data['entityType'],
      data['entityId'],
      data['actorName'],
      data['actorEmail'],
      data['actorId'],
      data['description'],
      data['module'],
      data['status'],
    ].join(' ').toLowerCase();

    return haystack.contains(query);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Audit Logs')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: AuditModuleFilter.values.map((filter) {
                          return ChoiceChip(
                            label: Text(_moduleLabel(filter)),
                            selected: _moduleFilter == filter,
                            onSelected: (_) {
                              setState(() {
                                _moduleFilter = filter;
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Text('Role:'),
                          const SizedBox(width: 8),
                          DropdownButton<String>(
                            value: _roleFilter,
                            items: const [
                              DropdownMenuItem(
                                value: 'all',
                                child: Text('All'),
                              ),
                              DropdownMenuItem(
                                value: 'employee',
                                child: Text('Employee'),
                              ),
                              DropdownMenuItem(
                                value: 'manager',
                                child: Text('Manager'),
                              ),
                              DropdownMenuItem(value: 'hr', child: Text('HR')),
                              DropdownMenuItem(
                                value: 'admin',
                                child: Text('Admin'),
                              ),
                              DropdownMenuItem(
                                value: 'unknown',
                                child: Text('Unknown'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value == null) {
                                return;
                              }
                              setState(() {
                                _roleFilter = value;
                              });
                            },
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Clear Search',
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.clear),
                          ),
                        ],
                      ),
                      TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          labelText: 'Search action/user/entity',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: AuditLogService.latestLogsStream(limit: 500),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }

                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snapshot.data!.docs
                      .where((doc) => _matches(doc.data()))
                      .toList();

                  if (docs.isEmpty) {
                    return const Center(
                      child: Text('Selected filter me audit logs nahi mile.'),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final data = docs[index].data();
                      final action =
                          ((data['action'] as String?) ?? '-').toUpperCase();
                      final module =
                          ((data['module'] as String?) ?? '-').toUpperCase();
                      final entityType =
                          ((data['entityType'] as String?) ?? '-')
                              .toUpperCase();
                      final entityId = (data['entityId'] as String?) ?? '';
                      final status = ((data['status'] as String?) ?? 'SUCCESS')
                          .toUpperCase();
                      final actorName =
                          ((data['actorName'] as String?) ?? '').trim();
                      final actorRole =
                          ((data['actorRole'] as String?) ?? 'unknown').trim();
                      final actorEmail =
                          ((data['actorEmail'] as String?) ?? '').trim();
                      final actorId =
                          ((data['actorId'] as String?) ?? '-').trim();
                      final description =
                          ((data['description'] as String?) ?? '').trim();
                      final dataPreview = _dataPreview(data['data']);

                      final actorPrimary =
                          actorName.isNotEmpty ? actorName : actorId;
                      final actorSecondary = actorEmail.isNotEmpty
                          ? '$actorRole | $actorEmail'
                          : actorRole;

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
                                      '$action • $entityType',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _statusColor(status)
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      status,
                                      style: TextStyle(
                                        color: _statusColor(status),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text('Module: $module'),
                              Text('Actor: $actorPrimary'),
                              Text('Actor Info: $actorSecondary'),
                              if (entityId.trim().isNotEmpty)
                                Text('Entity ID: $entityId'),
                              if (description.isNotEmpty)
                                Text('Note: $description'),
                              if (dataPreview.isNotEmpty)
                                Text('Data: $dataPreview'),
                              Text(
                                'Time: ${_dateTimeLabel(data['createdAt'] as Timestamp?)}',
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
