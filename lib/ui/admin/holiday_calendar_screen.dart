import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/branch_service.dart';
import '../../services/holiday_service.dart';

class HolidayCalendarScreen extends StatefulWidget {
  const HolidayCalendarScreen({super.key});

  @override
  State<HolidayCalendarScreen> createState() => _HolidayCalendarScreenState();
}

class _HolidayCalendarScreenState extends State<HolidayCalendarScreen> {
  static const List<int> _weekdayOrder = <int>[
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
    DateTime.saturday,
    DateTime.sunday,
  ];

  DateTime _holidayDate = DateTime.now();
  Set<int> _weeklyOffDays = <int>{DateTime.sunday};
  String _selectedBranchId = BranchService.defaultBranchId;
  String _selectedBranchName = BranchProfile.fallback().name;

  final TextEditingController _holidayNameController = TextEditingController();

  bool _loadingWeeklyOff = true;
  bool _savingWeeklyOff = false;
  bool _savingHoliday = false;

  @override
  void initState() {
    super.initState();
    _loadWeeklyOff();
  }

  @override
  void dispose() {
    _holidayNameController.dispose();
    super.dispose();
  }

  String _two(int value) => value.toString().padLeft(2, '0');
  String get _branchId => _selectedBranchId.trim().toLowerCase();
  String get _branchName => _selectedBranchName.trim().isEmpty
      ? BranchProfile.fallback(branchId: _branchId).name
      : _selectedBranchName.trim();

  String _dateLabel(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _weekdayLabel(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'Mon';
      case DateTime.tuesday:
        return 'Tue';
      case DateTime.wednesday:
        return 'Wed';
      case DateTime.thursday:
        return 'Thu';
      case DateTime.friday:
        return 'Fri';
      case DateTime.saturday:
        return 'Sat';
      case DateTime.sunday:
        return 'Sun';
      default:
        return weekday.toString();
    }
  }

  Future<void> _loadWeeklyOff() async {
    final requestBranchId = _branchId;
    setState(() {
      _loadingWeeklyOff = true;
    });

    try {
      final days = await HolidayService.fetchWeeklyOffDays(
        branchId: requestBranchId,
      );
      if (!mounted) {
        return;
      }

      if (requestBranchId != _branchId) {
        return;
      }

      setState(() {
        _weeklyOffDays = days;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
          ),
        );
      }
    } finally {
      if (mounted) {
        if (requestBranchId != _branchId) {
          return;
        }
        setState(() {
          _loadingWeeklyOff = false;
        });
      }
    }
  }

  void _toggleWeeklyOff(int weekday, bool selected) {
    setState(() {
      if (selected) {
        _weeklyOffDays.add(weekday);
      } else {
        _weeklyOffDays.remove(weekday);
      }

      if (_weeklyOffDays.isEmpty) {
        _weeklyOffDays.add(DateTime.sunday);
      }
    });
  }

  Future<void> _saveWeeklyOffPolicy() async {
    setState(() {
      _savingWeeklyOff = true;
    });

    try {
      await HolidayService.updateWeeklyOffDays(
        _weeklyOffDays,
        branchId: _branchId,
        branchName: _branchName,
      );
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Weekly off policy update ho gayi.')),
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
          _savingWeeklyOff = false;
        });
      }
    }
  }

  Future<void> _pickHolidayDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _holidayDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _holidayDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _saveHoliday() async {
    final name = _holidayNameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Holiday name likhna zaroori hai.')),
      );
      return;
    }

    setState(() {
      _savingHoliday = true;
    });

    try {
      await HolidayService.upsertHoliday(
        date: _holidayDate,
        name: name,
        branchId: _branchId,
        branchName: _branchName,
      );

      if (!mounted) {
        return;
      }

      _holidayNameController.clear();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Holiday save ho gayi.')),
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
          _savingHoliday = false;
        });
      }
    }
  }

  Future<void> _deleteHoliday({
    required String docId,
    required String dateKeyValue,
  }) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Holiday'),
          content:
              Text('Kya aap $dateKeyValue holiday delete karna chahte hain?'),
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
      await HolidayService.deleteHoliday(
        docId,
        branchId: _branchId,
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Holiday delete ho gayi.')),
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

  Widget _weeklyOffCard() {
    if (_loadingWeeklyOff) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Weekly Off Policy',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  _branchName,
                  style: const TextStyle(
                    color: Colors.blueGrey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                TextButton(
                  onPressed: _loadWeeklyOff,
                  child: const Text('Reload'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _weekdayOrder.map((day) {
                final selected = _weeklyOffDays.contains(day);
                return FilterChip(
                  label: Text(_weekdayLabel(day)),
                  selected: selected,
                  onSelected: (value) => _toggleWeeklyOff(day, value),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _savingWeeklyOff ? null : _saveWeeklyOffPolicy,
                icon: const Icon(Icons.save_outlined),
                label: _savingWeeklyOff
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save Weekly Off Policy'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addHolidayCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add Holiday',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Branch: $_branchName',
              style: const TextStyle(
                color: Colors.blueGrey,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: Text('Date: ${_dateLabel(_holidayDate)}')),
                TextButton(
                  onPressed: _pickHolidayDate,
                  child: const Text('Change'),
                ),
              ],
            ),
            TextField(
              controller: _holidayNameController,
              decoration: const InputDecoration(
                labelText: 'Holiday Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _savingHoliday ? null : _saveHoliday,
                icon: const Icon(Icons.event_available),
                label: _savingHoliday
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save Holiday'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _holidayListCard() {
    return StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      stream: HolidayService.holidaysStream(
        fromDate: DateTime.now().subtract(const Duration(days: 45)),
        branchId: _branchId,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Holiday list load failed: ${snapshot.error}'),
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

        final docs = snapshot.data!;

        if (docs.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Holiday calendar abhi empty hai.'),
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
                  'Holiday Calendar',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Branch: $_branchName',
                  style: const TextStyle(
                    color: Colors.blueGrey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data();
                    final dateKey = (data['date'] as String?) ?? doc.id;
                    final parsed = HolidayService.tryParseDateKey(dateKey);
                    final labelDate = parsed == null
                        ? dateKey
                        : '${parsed.year}-${_two(parsed.month)}-${_two(parsed.day)}';
                    final name = (data['name'] as String?) ?? 'Holiday';

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(labelDate),
                      subtitle: Text(name),
                      trailing: IconButton(
                        icon:
                            const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => _deleteHoliday(
                          docId: doc.id,
                          dateKeyValue: labelDate,
                        ),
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

  Widget _branchSelectorCard() {
    return StreamBuilder<List<BranchProfile>>(
      stream: BranchService.branchesStream(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Branch load failed: ${snapshot.error}'),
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

        final branches = snapshot.data!;
        if (branches.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Branch list empty hai.'),
            ),
          );
        }

        final selected = branches.any((b) => b.branchId == _branchId)
            ? branches.firstWhere((b) => b.branchId == _branchId)
            : branches.first;

        if (selected.branchId != _branchId ||
            selected.name != _selectedBranchName) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) {
              return;
            }
            setState(() {
              _selectedBranchId = selected.branchId;
              _selectedBranchName = selected.name;
            });
            _loadWeeklyOff();
          });
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Branch Selection',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _branchId,
                  decoration: const InputDecoration(
                    labelText: 'Branch',
                    border: OutlineInputBorder(),
                  ),
                  items: branches
                      .map(
                        (b) => DropdownMenuItem<String>(
                          value: b.branchId,
                          child: Text('${b.name} (${b.code})'),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null || value == _branchId) {
                      return;
                    }

                    final profile = branches.firstWhere(
                      (b) => b.branchId == value,
                      orElse: BranchProfile.fallback,
                    );

                    setState(() {
                      _selectedBranchId = profile.branchId;
                      _selectedBranchName = profile.name;
                    });
                    _loadWeeklyOff();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Holiday Calendar & Weekly Off')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _branchSelectorCard(),
          const SizedBox(height: 12),
          _weeklyOffCard(),
          const SizedBox(height: 12),
          _addHolidayCard(),
          const SizedBox(height: 12),
          _holidayListCard(),
        ],
      ),
    );
  }
}
