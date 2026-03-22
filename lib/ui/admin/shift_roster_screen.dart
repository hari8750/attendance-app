import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/branch_service.dart';
import '../../services/shift_service.dart';

class ShiftRosterScreen extends StatefulWidget {
  const ShiftRosterScreen({super.key});

  @override
  State<ShiftRosterScreen> createState() => _ShiftRosterScreenState();
}

class _ShiftRosterScreenState extends State<ShiftRosterScreen> {
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 30);
  TimeOfDay _endTime = const TimeOfDay(hour: 18, minute: 30);

  final TextEditingController _shiftNameController =
      TextEditingController(text: 'General Shift');
  final TextEditingController _graceController =
      TextEditingController(text: '10');

  String? _selectedEmployeeId;
  String _assignmentFilterBranchId = '';
  bool _assigning = false;

  @override
  void dispose() {
    _shiftNameController.dispose();
    _graceController.dispose();
    super.dispose();
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  String _dateLabel(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _timeLabel(TimeOfDay time) {
    return '${_two(time.hour)}:${_two(time.minute)}';
  }

  String _shiftTimeLabel(Map<String, dynamic> data) {
    final startHour = (data['startHour'] as num?)?.toInt() ?? 9;
    final startMinute = (data['startMinute'] as num?)?.toInt() ?? 30;
    final endHour = (data['endHour'] as num?)?.toInt() ?? 18;
    final endMinute = (data['endMinute'] as num?)?.toInt() ?? 30;

    return '${_two(startHour)}:${_two(startMinute)} to ${_two(endHour)}:${_two(endMinute)}';
  }

  String _employeeLabel(String id, Map<String, dynamic> data) {
    final name = (data['name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }

    final email = (data['email'] as String?)?.trim();
    if (email != null && email.isNotEmpty) {
      return email;
    }

    return id;
  }

  String _normalizeBranchId(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    if (clean.isEmpty) {
      return BranchService.defaultBranchId;
    }
    return clean;
  }

  String _employeeBranchName(Map<String, dynamic> data) {
    final branchName = (data['branchName'] as String?)?.trim();
    if (branchName != null && branchName.isNotEmpty) {
      return branchName;
    }

    final branchId = _normalizeBranchId(data['branchId'] as String?);
    if (branchId == BranchService.defaultBranchId) {
      return BranchProfile.fallback().name;
    }
    return branchId.toUpperCase();
  }

  Future<void> _pickFromDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fromDate,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _fromDate = DateTime(picked.year, picked.month, picked.day);
      if (_toDate.isBefore(_fromDate)) {
        _toDate = _fromDate;
      }
    });
  }

  Future<void> _pickToDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _toDate,
      firstDate: _fromDate,
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _toDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _startTime = picked;
    });
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _endTime,
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _endTime = picked;
    });
  }

  Future<void> _assignShift({
    required String employeeName,
    required Map<String, dynamic> employeeData,
  }) async {
    final employeeId = _selectedEmployeeId;
    if (employeeId == null || employeeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Employee select karo.')),
      );
      return;
    }

    final grace = int.tryParse(_graceController.text.trim()) ?? -1;
    if (grace < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Grace minutes valid number rakho.')),
      );
      return;
    }

    setState(() {
      _assigning = true;
    });

    try {
      await ShiftService.assignShiftRange(
        employeeId: employeeId,
        employeeName: employeeName,
        fromDate: _fromDate,
        toDate: _toDate,
        shiftName: _shiftNameController.text,
        startHour: _startTime.hour,
        startMinute: _startTime.minute,
        endHour: _endTime.hour,
        endMinute: _endTime.minute,
        graceInMinutes: grace,
        branchId: _normalizeBranchId(employeeData['branchId'] as String?),
        branchName: _employeeBranchName(employeeData),
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Shift roster assign ho gaya.')),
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
          _assigning = false;
        });
      }
    }
  }

  Future<void> _deleteAssignment(String assignmentId) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Shift Assignment'),
          content: const Text(
              'Kya aap yeh shift assignment delete karna chahte hain?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) {
      return;
    }

    try {
      await ShiftService.deleteAssignment(assignmentId);

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Shift assignment delete ho gayi.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Widget _assignmentForm() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final employees = snapshot.data!.docs.where((doc) {
          final role = (doc.data()['role'] as String?)?.toLowerCase();
          return role != 'admin';
        }).toList();

        if (_selectedEmployeeId == null && employees.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _selectedEmployeeId != null) {
              return;
            }
            setState(() {
              _selectedEmployeeId = employees.first.id;
            });
          });
        }

        if (employees.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Employee users nahi mile.'),
            ),
          );
        }

        final selectedEmployeeIndex = employees.indexWhere(
          (doc) => doc.id == _selectedEmployeeId,
        );
        final selectedDoc = selectedEmployeeIndex >= 0
            ? employees[selectedEmployeeIndex]
            : employees.first;

        final selectedData = selectedDoc.data();
        final selectedName = _employeeLabel(selectedDoc.id, selectedData);
        final selectedBranchName = _employeeBranchName(selectedData);

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Assign Shift',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _selectedEmployeeId,
                  decoration: const InputDecoration(
                    labelText: 'Employee',
                    border: OutlineInputBorder(),
                  ),
                  items: employees
                      .map(
                        (doc) => DropdownMenuItem<String>(
                          value: doc.id,
                          child: Text(_employeeLabel(doc.id, doc.data())),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedEmployeeId = value;
                    });
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'Employee Branch: $selectedBranchName',
                  style: const TextStyle(
                    color: Colors.blueGrey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _shiftNameController,
                  decoration: const InputDecoration(
                    labelText: 'Shift Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: Text('From: ${_dateLabel(_fromDate)}')),
                    TextButton(
                      onPressed: _pickFromDate,
                      child: const Text('Change'),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(child: Text('To: ${_dateLabel(_toDate)}')),
                    TextButton(
                      onPressed: _pickToDate,
                      child: const Text('Change'),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(child: Text('Start: ${_timeLabel(_startTime)}')),
                    TextButton(
                      onPressed: _pickStartTime,
                      child: const Text('Change'),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(child: Text('End: ${_timeLabel(_endTime)}')),
                    TextButton(
                      onPressed: _pickEndTime,
                      child: const Text('Change'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _graceController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Late Grace (minutes)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _assigning
                        ? null
                        : () => _assignShift(
                              employeeName: selectedName,
                              employeeData: selectedData,
                            ),
                    icon: const Icon(Icons.calendar_month),
                    label: _assigning
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Assign Shift Range'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _upcomingAssignmentsList() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: ShiftService.upcomingAssignmentsStream(
        branchId: _assignmentFilterBranchId.trim().isEmpty
            ? null
            : _assignmentFilterBranchId,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Roster load failed: ${snapshot.error}'),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final docs = snapshot.data!.docs.toList();
        docs.sort((a, b) {
          final aDate = (a.data()['date'] as String?) ?? '';
          final bDate = (b.data()['date'] as String?) ?? '';
          if (aDate != bDate) {
            return aDate.compareTo(bDate);
          }

          final aName = (a.data()['employeeName'] as String?) ?? '';
          final bName = (b.data()['employeeName'] as String?) ?? '';
          return aName.compareTo(bName);
        });

        if (docs.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Upcoming shift assignments nahi mile.'),
            ),
          );
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Upcoming Shift Assignments',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data();
                    final employeeName = (data['employeeName'] as String?) ??
                        (data['employeeId'] as String?) ??
                        '-';
                    final shiftName =
                        (data['shiftName'] as String?) ?? 'General';
                    final dateKey = (data['date'] as String?) ?? '-';
                    final grace =
                        (data['graceInMinutes'] as num?)?.toInt() ?? 0;
                    final branchName = (data['branchName'] as String?)?.trim();

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('$dateKey | $employeeName'),
                      subtitle: Text(
                        '${branchName == null || branchName.isEmpty ? 'Branch: - | ' : 'Branch: $branchName | '}$shiftName | ${_shiftTimeLabel(data)} | Grace: $grace min',
                      ),
                      trailing: IconButton(
                        icon:
                            const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => _deleteAssignment(doc.id),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _assignmentFilterCard() {
    return StreamBuilder<List<BranchProfile>>(
      stream: BranchService.branchesStream(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final branches = snapshot.data!;
        final hasSelected = _assignmentFilterBranchId.isEmpty ||
            branches.any((b) => b.branchId == _assignmentFilterBranchId);

        if (!hasSelected) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) {
              return;
            }
            setState(() {
              _assignmentFilterBranchId = '';
            });
          });
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField<String>(
              initialValue: hasSelected ? _assignmentFilterBranchId : '',
              decoration: const InputDecoration(
                labelText: 'Assignment Branch Filter',
                border: OutlineInputBorder(),
              ),
              items: <DropdownMenuItem<String>>[
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text('All Branches'),
                ),
                ...branches.map(
                  (b) => DropdownMenuItem<String>(
                    value: b.branchId,
                    child: Text('${b.name} (${b.code})'),
                  ),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  _assignmentFilterBranchId =
                      (value ?? '').trim().toLowerCase();
                });
              },
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Shift Roster')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _assignmentForm(),
          const SizedBox(height: 12),
          _assignmentFilterCard(),
          const SizedBox(height: 12),
          _upcomingAssignmentsList(),
        ],
      ),
    );
  }
}
