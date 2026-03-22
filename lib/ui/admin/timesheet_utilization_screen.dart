import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/timesheet_service.dart';

class TimesheetUtilizationScreen extends StatefulWidget {
  const TimesheetUtilizationScreen({super.key});

  @override
  State<TimesheetUtilizationScreen> createState() =>
      _TimesheetUtilizationScreenState();
}

class _TimesheetUtilizationScreenState
    extends State<TimesheetUtilizationScreen> {
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 6));
  DateTime _endDate = DateTime.now();

  String _dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _hoursLabel(double value) {
    return value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1);
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime.now().subtract(const Duration(days: 180)),
      lastDate: _endDate,
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _startDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: _startDate,
      lastDate: DateTime.now(),
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _endDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _showRecordEntries(
    Map<String, dynamic> data, {
    String title = 'Timesheet Entries',
  }) async {
    final entries = TimesheetService.normalizeEntries(data['entries']);
    if (entries.isEmpty) {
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
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final project = (entry['project'] as String?) ?? '-';
                      final task = (entry['task'] as String?) ?? '-';
                      final note = (entry['note'] as String?) ?? '';
                      final hours = (entry['hours'] as num?)?.toDouble() ?? 0;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('$project | ${_hoursLabel(hours)}h'),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(task),
                            if (note.trim().isNotEmpty) Text('Note: $note'),
                          ],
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

  Widget _summaryCard(TimesheetUtilizationSummary summary) {
    final avgPerDay = summary.dateRangeDays <= 0
        ? 0.0
        : summary.totalHours / summary.dateRangeDays;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Range Summary',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text('Range Days: ${summary.dateRangeDays}'),
            Text('Timesheet Records: ${summary.recordCount}'),
            Text('Employees Submitted: ${summary.uniqueEmployees}'),
            Text('Total Hours: ${_hoursLabel(summary.totalHours)}h'),
            Text('Average Hours/Day (team): ${_hoursLabel(avgPerDay)}h'),
          ],
        ),
      ),
    );
  }

  Widget _employeeCard(TimesheetUtilizationSummary summary) {
    if (summary.employees.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Employee Utilization',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            ...summary.employees.map((item) {
              final expectedHours = summary.dateRangeDays * 8;
              final percent = expectedHours <= 0
                  ? 0.0
                  : (item.totalHours / expectedHours) * 100;
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(item.employeeName),
                subtitle: Text(
                  'Total: ${_hoursLabel(item.totalHours)}h | Days: ${item.daysSubmitted} | Avg: ${_hoursLabel(item.averageHoursPerDay)}h/day',
                ),
                trailing: Text(
                  '${percent.toStringAsFixed(0)}%',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _projectCard(TimesheetUtilizationSummary summary) {
    if (summary.projects.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Project-wise Hours',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            ...summary.projects.map((item) {
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(item.project),
                subtitle: Text('Tasks: ${item.taskCount}'),
                trailing: Text(
                  '${_hoursLabel(item.totalHours)}h',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: TimesheetService.fetchMyRole(),
      builder: (context, roleSnapshot) {
        if (roleSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (roleSnapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Utilization Reports')),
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

        final role = (roleSnapshot.data ?? 'employee').toLowerCase();
        if (role != 'manager' && role != 'hr' && role != 'admin') {
          return Scaffold(
            appBar: AppBar(title: const Text('Utilization Reports')),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Timesheet utilization report access sirf manager/hr/admin ke liye hai.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Manager Utilization Reports')),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('From: ${_dateKey(_startDate)}'),
                              ),
                              TextButton(
                                onPressed: _pickStartDate,
                                child: const Text('Change'),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Text('To: ${_dateKey(_endDate)}'),
                              ),
                              TextButton(
                                onPressed: _pickEndDate,
                                child: const Text('Change'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: TimesheetService.timesheetsRangeStream(
                      startDate: _startDate,
                      endDate: _endDate,
                    ),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Center(child: Text('Error: ${snapshot.error}'));
                      }

                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final docs = snapshot.data!.docs.toList();
                      docs.sort((a, b) {
                        final ad = (a.data()['date'] as String?) ?? '';
                        final bd = (b.data()['date'] as String?) ?? '';
                        final byDate = bd.compareTo(ad);
                        if (byDate != 0) {
                          return byDate;
                        }
                        final ah =
                            (a.data()['totalHours'] as num?)?.toDouble() ?? 0;
                        final bh =
                            (b.data()['totalHours'] as num?)?.toDouble() ?? 0;
                        return bh.compareTo(ah);
                      });

                      final summary = TimesheetService.summarizeTimesheets(
                        docs: docs,
                        startDate: _startDate,
                        endDate: _endDate,
                      );

                      return ListView(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        children: [
                          _summaryCard(summary),
                          const SizedBox(height: 8),
                          _employeeCard(summary),
                          const SizedBox(height: 8),
                          _projectCard(summary),
                          const SizedBox(height: 8),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Timesheet Records',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 8),
                                  if (docs.isEmpty)
                                    const Text(
                                      'Selected range me koi timesheet record nahi mila.',
                                    ),
                                  if (docs.isNotEmpty)
                                    ...docs.map((doc) {
                                      final data = doc.data();
                                      final employeeName =
                                          (data['employeeName'] as String?) ??
                                              (data['employeeId'] as String?) ??
                                              '-';
                                      final date =
                                          (data['date'] as String?) ?? '-';
                                      final totalHours =
                                          (data['totalHours'] as num?)
                                                  ?.toDouble() ??
                                              0;
                                      final entries =
                                          TimesheetService.normalizeEntries(
                                        data['entries'],
                                      );
                                      return ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        title: Text(
                                          '$employeeName | ${_hoursLabel(totalHours)}h',
                                        ),
                                        subtitle: Text(
                                          '$date | Entries: ${entries.length}',
                                        ),
                                        trailing: TextButton(
                                          onPressed: () => _showRecordEntries(
                                            data,
                                            title:
                                                'Entries - $employeeName ($date)',
                                          ),
                                          child: const Text('View'),
                                        ),
                                      );
                                    }),
                                ],
                              ),
                            ),
                          ),
                        ],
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
}
