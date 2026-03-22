import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/timesheet_service.dart';

class TimesheetEntryScreen extends StatefulWidget {
  const TimesheetEntryScreen({super.key});

  @override
  State<TimesheetEntryScreen> createState() => _TimesheetEntryScreenState();
}

class _TimesheetEntryScreenState extends State<TimesheetEntryScreen> {
  DateTime _selectedDate = DateTime.now();
  final TextEditingController _projectController = TextEditingController();
  final TextEditingController _taskController = TextEditingController();
  final TextEditingController _hoursController = TextEditingController();
  final TextEditingController _entryNoteController = TextEditingController();
  final TextEditingController _dayNoteController = TextEditingController();

  final List<Map<String, dynamic>> _draftEntries = <Map<String, dynamic>>[];
  bool _submitting = false;

  @override
  void dispose() {
    _projectController.dispose();
    _taskController.dispose();
    _hoursController.dispose();
    _entryNoteController.dispose();
    _dayNoteController.dispose();
    super.dispose();
  }

  String _dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _hoursLabel(double value) {
    return value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1);
  }

  double get _draftTotalHours {
    var total = 0.0;
    for (final item in _draftEntries) {
      if (item['hours'] is num) {
        total += (item['hours'] as num).toDouble();
      }
    }
    return total;
  }

  int get _draftProjectCount {
    final set = <String>{};
    for (final item in _draftEntries) {
      final project = (item['project'] as String?)?.trim().toUpperCase();
      if (project != null && project.isNotEmpty) {
        set.add(project);
      }
    }
    return set.length;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 180)),
      lastDate: DateTime.now(),
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day);
      _draftEntries.clear();
      _dayNoteController.clear();
    });
  }

  Future<void> _addDraftEntry() async {
    final project = _projectController.text.trim();
    final task = _taskController.text.trim();
    final note = _entryNoteController.text.trim();
    final hours = double.tryParse(_hoursController.text.trim());

    if (project.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Project name/code likho.')),
      );
      return;
    }

    if (task.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Task description likho.')),
      );
      return;
    }

    if (hours == null || hours <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Valid hours enter karo (example: 2.5).')),
      );
      return;
    }

    if (hours > 24) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Single task hours 24 se zyada nahi.')),
      );
      return;
    }

    final projectedTotal = _draftTotalHours + hours;
    if (projectedTotal > 24) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Daily total hours 24 se zyada ho rahe hain.')),
      );
      return;
    }

    setState(() {
      _draftEntries.add({
        'project': project,
        'task': task,
        'hours': hours,
        'note': note,
      });
      _taskController.clear();
      _hoursController.clear();
      _entryNoteController.clear();
    });
  }

  Future<void> _showEntriesSheet(
    List<Map<String, dynamic>> entries, {
    String title = 'Timesheet Entries',
  }) async {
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

  void _loadSavedEntriesAsDraft(
      List<Map<String, dynamic>> entries, String note) {
    setState(() {
      _draftEntries
        ..clear()
        ..addAll(entries.map((item) => Map<String, dynamic>.from(item)));
      _dayNoteController.text = note;
    });
  }

  Future<void> _submitTimesheet() async {
    if (_submitting) {
      return;
    }

    if (_draftEntries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kam se kam 1 task entry add karo.')),
      );
      return;
    }

    setState(() {
      _submitting = true;
    });

    try {
      await TimesheetService.submitDailyTimesheet(
        date: _selectedDate,
        entries: List<Map<String, dynamic>>.from(_draftEntries),
        notes: _dayNoteController.text,
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Timesheet submit ho gaya.')),
      );
      setState(() {
        _draftEntries.clear();
        _dayNoteController.clear();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Timesheet + Project Hours')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Date: ${_dateKey(_selectedDate)}'),
                    ),
                    TextButton(
                      onPressed: _pickDate,
                      child: const Text('Change'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: TimesheetService.myTimesheetByDateStream(_selectedDate),
              builder: (context, snapshot) {
                final saved = snapshot.data?.data();
                if (saved == null) {
                  return const SizedBox.shrink();
                }

                final savedEntries =
                    TimesheetService.normalizeEntries(saved['entries']);
                final savedHours =
                    (saved['totalHours'] as num?)?.toDouble() ?? 0;
                final savedNote = (saved['notes'] as String?)?.trim() ?? '';

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Saved Timesheet (selected date)',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text('Entries: ${savedEntries.length}'),
                        Text('Total Hours: ${_hoursLabel(savedHours)}h'),
                        if (savedNote.isNotEmpty) Text('Note: $savedNote'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () => _showEntriesSheet(
                                savedEntries,
                                title:
                                    'Saved Entries (${_dateKey(_selectedDate)})',
                              ),
                              child: const Text('View Saved Entries'),
                            ),
                            OutlinedButton(
                              onPressed: () => _loadSavedEntriesAsDraft(
                                savedEntries,
                                savedNote,
                              ),
                              child: const Text('Load As Draft'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Add Task Entry',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _projectController,
                      decoration: const InputDecoration(
                        labelText: 'Project Name / Code',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _taskController,
                      decoration: const InputDecoration(
                        labelText: 'Task Description',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _hoursController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Hours (example: 2.5)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _entryNoteController,
                      decoration: const InputDecoration(
                        labelText: 'Task Note (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _submitting ? null : _addDraftEntry,
                        icon: const Icon(Icons.add_task),
                        label: const Text('Add Entry'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Draft Summary',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text('Entries: ${_draftEntries.length}'),
                    Text('Projects: $_draftProjectCount'),
                    Text('Total Hours: ${_hoursLabel(_draftTotalHours)}h'),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _dayNoteController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Day Summary Note (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_draftEntries.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ..._draftEntries.asMap().entries.map((entry) {
                        final index = entry.key;
                        final item = entry.value;
                        final project = (item['project'] as String?) ?? '-';
                        final task = (item['task'] as String?) ?? '-';
                        final note = (item['note'] as String?) ?? '';
                        final hours = (item['hours'] as num?)?.toDouble() ?? 0;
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
                          trailing: IconButton(
                            tooltip: 'Remove',
                            onPressed: _submitting
                                ? null
                                : () {
                                    setState(() {
                                      _draftEntries.removeAt(index);
                                    });
                                  },
                            icon: const Icon(Icons.delete_outline),
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _submitting ? null : _submitTimesheet,
                        child: _submitting
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Submit Daily Timesheet'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'My Recent Timesheets',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 360,
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: TimesheetService.myTimesheetsStream(),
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
                    return bd.compareTo(ad);
                  });

                  if (docs.isEmpty) {
                    return const Center(
                      child: Text('Abhi tak koi timesheet submit nahi hui.'),
                    );
                  }

                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final data = docs[index].data();
                      final entries =
                          TimesheetService.normalizeEntries(data['entries']);
                      final totalHours =
                          (data['totalHours'] as num?)?.toDouble() ?? 0;
                      final date = (data['date'] as String?) ?? '-';

                      return Card(
                        child: ListTile(
                          title: Text('$date | ${_hoursLabel(totalHours)}h'),
                          subtitle: Text(
                            'Entries: ${entries.length}, Projects: ${(data['projectCount'] as num?)?.toInt() ?? 0}',
                          ),
                          trailing: TextButton(
                            onPressed: () => _showEntriesSheet(
                              entries,
                              title: 'Timesheet Entries ($date)',
                            ),
                            child: const Text('View'),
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
