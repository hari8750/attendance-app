import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/payroll_service.dart';

class PayrollAdvanceScreen extends StatefulWidget {
  const PayrollAdvanceScreen({super.key});

  @override
  State<PayrollAdvanceScreen> createState() => _PayrollAdvanceScreenState();
}

class _PayrollAdvanceScreenState extends State<PayrollAdvanceScreen> {
  final TextEditingController _hourlyRateController =
      TextEditingController(text: '80');
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _reasonController = TextEditingController();

  DateTime _selectedMonth = DateTime.now();
  Future<MonthlyPayrollSummary>? _summaryFuture;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  @override
  void dispose() {
    _hourlyRateController.dispose();
    _amountController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  String _monthLabel(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  String _money(double amount) {
    return 'Rs ${amount.toStringAsFixed(0)}';
  }

  void _loadSummary() {
    final rate = double.tryParse(_hourlyRateController.text.trim()) ?? 80;

    setState(() {
      _summaryFuture = PayrollService.fetchMyMonthlySummary(
        month: _selectedMonth,
        hourlyRate: rate,
      );
    });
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
    _loadSummary();
  }

  Future<void> _submitAdvanceRequest() async {
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter valid advance amount.')),
      );
      return;
    }

    if (_reasonController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reason likhna zaroori hai.')),
      );
      return;
    }

    setState(() {
      _submitting = true;
    });

    try {
      await PayrollService.submitAdvanceRequest(
        amount: amount,
        reason: _reasonController.text,
      );

      if (!mounted) {
        return;
      }

      _amountController.clear();
      _reasonController.clear();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Salary advance request submit ho gayi.')),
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
          _submitting = false;
        });
      }
    }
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

  Widget _summaryCard(MonthlyPayrollSummary summary) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Month: ${_monthLabel(_selectedMonth)}'),
            const SizedBox(height: 8),
            Text('Present Days: ${summary.presentDays}'),
            Text('Total Hours: ${summary.totalHours.toStringAsFixed(1)} h'),
            Text('Overtime: ${summary.overtimeHours.toStringAsFixed(1)} h'),
            Text('Hourly Rate: ${_money(summary.hourlyRate)}'),
            const SizedBox(height: 8),
            Text(
              'Estimated Salary: ${_money(summary.estimatedPay)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payroll & Advance')),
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
                        Expanded(
                          child: Text('Month: ${_monthLabel(_selectedMonth)}'),
                        ),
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
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _loadSummary,
                        child: const Text('Refresh Summary'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            FutureBuilder<MonthlyPayrollSummary>(
              future: _summaryFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  );
                }

                if (snapshot.hasError) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text('Error: ${snapshot.error}'),
                    ),
                  );
                }

                final summary = snapshot.data;
                if (summary == null) {
                  return const SizedBox.shrink();
                }

                return _summaryCard(summary);
              },
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Request Salary Advance',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Amount (Rs)',
                        border: OutlineInputBorder(),
                      ),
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
                      child: ElevatedButton(
                        onPressed: _submitting ? null : _submitAdvanceRequest,
                        child: _submitting
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Submit Advance Request'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'My Advance Requests',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 300,
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: PayrollService.myAdvanceRequestsStream(),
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
                    return const Center(
                      child: Text('No advance requests yet.'),
                    );
                  }

                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = docs[index].data();
                      final status = (item['status'] as String?) ?? 'PENDING';
                      final amount = (item['amount'] as num?)?.toDouble() ?? 0;
                      final managerComment =
                          (item['managerComment'] as String?)?.trim() ?? '';

                      return Card(
                        child: ListTile(
                          title: Text(
                              '${_money(amount)} | ${item['monthKey'] ?? '-'}'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 6),
                              Text('Reason: ${item['reason'] ?? '-'}'),
                              if (managerComment.isNotEmpty)
                                Text('Manager Comment: $managerComment'),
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
