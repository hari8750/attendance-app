import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/payroll_service.dart';

class SalarySettlementScreen extends StatefulWidget {
  const SalarySettlementScreen({super.key});

  @override
  State<SalarySettlementScreen> createState() => _SalarySettlementScreenState();
}

class _SalarySettlementScreenState extends State<SalarySettlementScreen> {
  final TextEditingController _hourlyRateController =
      TextEditingController(text: '80');
  final TextEditingController _overtimeMultiplierController =
      TextEditingController(text: '1.5');

  DateTime _selectedMonth = DateTime.now();
  final Set<String> _exportingMonths = <String>{};
  final Set<String> _openingMonths = <String>{};
  final Set<String> _sharingMonths = <String>{};
  final Map<String, String> _csvPathByMonth = <String, String>{};

  @override
  void dispose() {
    _hourlyRateController.dispose();
    _overtimeMultiplierController.dispose();
    super.dispose();
  }

  String _monthKey(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  String _money(double amount) {
    return 'Rs ${amount.toStringAsFixed(0)}';
  }

  bool _isLockedSettlement(Map<String, dynamic> data) {
    return data['isLocked'] == true || data['status'] == 'FINALIZED';
  }

  Future<String?> _generateCsvIfNeeded(
    String monthKey, {
    bool showSavedMessage = false,
  }) async {
    final existingPath = _csvPathByMonth[monthKey];
    if (existingPath != null && await File(existingPath).exists()) {
      return existingPath;
    }

    if (_exportingMonths.contains(monthKey)) {
      return null;
    }

    setState(() {
      _exportingMonths.add(monthKey);
    });

    try {
      final filePath = await PayrollService.generateMonthlySettlementCsv(
        monthKeyValue: monthKey,
      );

      if (!mounted) {
        return null;
      }

      setState(() {
        _csvPathByMonth[monthKey] = filePath;
      });

      if (showSavedMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('CSV saved: $filePath')),
        );
      }

      return filePath;
    } catch (e) {
      if (!mounted) {
        return null;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _exportingMonths.remove(monthKey);
        });
      }
    }
  }

  Future<void> _exportCsv(String monthKey) async {
    await _generateCsvIfNeeded(monthKey, showSavedMessage: true);
  }

  Future<void> _openCsv(String monthKey) async {
    if (_openingMonths.contains(monthKey)) {
      return;
    }

    setState(() {
      _openingMonths.add(monthKey);
    });

    try {
      final filePath = await _generateCsvIfNeeded(monthKey);
      if (filePath == null || !mounted) {
        return;
      }

      final result = await OpenFilex.open(filePath);
      if (!mounted) {
        return;
      }

      if (result.type != ResultType.done) {
        final message =
            result.message.isNotEmpty ? result.message : 'CSV open nahi hui.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) {
        setState(() {
          _openingMonths.remove(monthKey);
        });
      }
    }
  }

  Future<void> _shareCsv(String monthKey) async {
    if (_sharingMonths.contains(monthKey)) {
      return;
    }

    setState(() {
      _sharingMonths.add(monthKey);
    });

    try {
      final filePath = await _generateCsvIfNeeded(monthKey);
      if (filePath == null || !mounted) {
        return;
      }

      await Share.shareXFiles(
        [XFile(filePath)],
        text: 'Salary settlements CSV for month $monthKey',
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) {
        setState(() {
          _sharingMonths.remove(monthKey);
        });
      }
    }
  }

  Widget _actionButton({
    required String label,
    required bool loading,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      height: 34,
      child: OutlinedButton(
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(
                height: 14,
                width: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label),
      ),
    );
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();

    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedMonth,
      firstDate: DateTime(now.year - 2, 1, 1),
      lastDate: now,
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _selectedMonth = DateTime(picked.year, picked.month, 1);
    });
  }

  Future<void> _finalizeForEmployee({
    required String employeeId,
    required String employeeLabel,
  }) async {
    final selectedMonthKey = _monthKey(_selectedMonth);
    final isLocked = await PayrollService.isSettlementLocked(
      employeeId: employeeId,
      monthKeyValue: selectedMonthKey,
    );

    if (isLocked) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Yeh settlement already finalized aur locked hai.'),
          ),
        );
      }
      return;
    }

    final bonusController = TextEditingController(text: '0');
    final deductionController = TextEditingController(text: '0');
    final notesController = TextEditingController();

    final shouldProceed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Finalize Salary: $employeeLabel'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: bonusController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Bonus (Rs)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: deductionController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Other Deduction (Rs)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Finalize'),
            ),
          ],
        );
      },
    );

    if (shouldProceed != true) {
      return;
    }

    final hourlyRate = double.tryParse(_hourlyRateController.text.trim());
    final overtimeMultiplier =
        double.tryParse(_overtimeMultiplierController.text.trim()) ?? 1.5;
    final bonus = double.tryParse(bonusController.text.trim()) ?? 0;
    final deduction = double.tryParse(deductionController.text.trim()) ?? 0;

    if (hourlyRate == null || hourlyRate <= 0) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter valid hourly rate.')),
      );
      return;
    }

    try {
      final netPay = await PayrollService.finalizeMonthlySalary(
        employeeId: employeeId,
        monthKeyValue: selectedMonthKey,
        hourlyRate: hourlyRate,
        overtimeRateMultiplier: overtimeMultiplier,
        bonus: bonus,
        otherDeduction: deduction,
        notes: notesController.text,
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Salary finalized for $employeeLabel. Net: ${_money(netPay)}',
          ),
        ),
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

  @override
  Widget build(BuildContext context) {
    final monthKey = _monthKey(_selectedMonth);
    final exporting = _exportingMonths.contains(monthKey);
    final opening = _openingMonths.contains(monthKey);
    final sharing = _sharingMonths.contains(monthKey);

    return Scaffold(
      appBar: AppBar(title: const Text('Monthly Salary Settlement')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('Month: $monthKey')),
                        TextButton(
                          onPressed: _pickMonth,
                          child: const Text('Change'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _hourlyRateController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Hourly Rate (Rs)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _overtimeMultiplierController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Overtime Multiplier',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _actionButton(
                          label: 'Export CSV',
                          loading: exporting,
                          onPressed: () => _exportCsv(monthKey),
                        ),
                        _actionButton(
                          label: 'Open CSV',
                          loading: opening,
                          onPressed: () => _openCsv(monthKey),
                        ),
                        _actionButton(
                          label: 'Share CSV',
                          loading: sharing,
                          onPressed: () => _shareCsv(monthKey),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Employees',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: PayrollService.monthlySettlementsStream(monthKey),
              builder: (context, settlementSnapshot) {
                if (settlementSnapshot.hasError) {
                  return Text('Error: ${settlementSnapshot.error}');
                }

                if (!settlementSnapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final lockedEmployeeIds = <String>{};
                for (final doc in settlementSnapshot.data!.docs) {
                  final data = doc.data();
                  final employeeId = data['employeeId'] as String?;
                  if (employeeId != null && _isLockedSettlement(data)) {
                    lockedEmployeeIds.add(employeeId);
                  }
                }

                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('users')
                      .where('role', isEqualTo: 'employee')
                      .snapshots(),
                  builder: (context, userSnapshot) {
                    if (userSnapshot.hasError) {
                      return Text('Error: ${userSnapshot.error}');
                    }

                    if (!userSnapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final docs = userSnapshot.data!.docs;
                    if (docs.isEmpty) {
                      return const Text(
                          'No employees found in users collection.');
                    }

                    return Column(
                      children: docs.map((doc) {
                        final data = doc.data();
                        final name = (data['name'] as String?)?.trim();
                        final email = (data['email'] as String?)?.trim();

                        final label = (name != null && name.isNotEmpty)
                            ? name
                            : (email ?? doc.id);
                        final isLocked = lockedEmployeeIds.contains(doc.id);

                        return Card(
                          child: ListTile(
                            title: Text(label),
                            subtitle: Text('UID: ${doc.id}'),
                            trailing: isLocked
                                ? const Text(
                                    'LOCKED',
                                    style: TextStyle(
                                      color: Colors.green,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : ElevatedButton(
                                    onPressed: () => _finalizeForEmployee(
                                      employeeId: doc.id,
                                      employeeLabel: label,
                                    ),
                                    child: const Text('Finalize'),
                                  ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 16),
            Text(
              'Finalized Settlements ($monthKey)',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 280,
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: PayrollService.monthlySettlementsStream(monthKey),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }

                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snapshot.data!.docs;
                  if (docs.isEmpty) {
                    return const Center(
                      child: Text('Is month ke liye abhi settlement nahi hua.'),
                    );
                  }

                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final data = docs[index].data();
                      final employeeName = (data['employeeName'] as String?) ??
                          data['employeeId'];
                      final net = (data['netPay'] as num?)?.toDouble() ?? 0;
                      final gross = (data['grossPay'] as num?)?.toDouble() ?? 0;
                      final locked = _isLockedSettlement(data);

                      return Card(
                        child: ListTile(
                          title: Text(employeeName.toString()),
                          subtitle: Text(
                            'Gross: ${_money(gross)} | Net: ${_money(net)}',
                          ),
                          trailing: Text(
                            locked ? 'LOCKED' : 'FINALIZED',
                            style: TextStyle(
                              color: locked ? Colors.green : Colors.orange,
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
