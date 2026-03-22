import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/payroll_service.dart';

class PayslipHistoryScreen extends StatefulWidget {
  const PayslipHistoryScreen({super.key});

  @override
  State<PayslipHistoryScreen> createState() => _PayslipHistoryScreenState();
}

class _PayslipHistoryScreenState extends State<PayslipHistoryScreen> {
  final Set<String> _generating = <String>{};
  final Set<String> _opening = <String>{};
  final Set<String> _sharing = <String>{};

  final Map<String, String> _pdfPathBySettlement = <String, String>{};

  String _money(double amount) {
    return 'Rs ${amount.toStringAsFixed(0)}';
  }

  Future<String?> _createPdfIfNeeded(
    String settlementId, {
    bool showSavedMessage = false,
  }) async {
    final cachedPath = _pdfPathBySettlement[settlementId];
    if (cachedPath != null && await File(cachedPath).exists()) {
      return cachedPath;
    }

    if (_generating.contains(settlementId)) {
      return null;
    }

    setState(() {
      _generating.add(settlementId);
    });

    try {
      final filePath = await PayrollService.generatePayslipPdf(
        settlementId: settlementId,
      );

      if (!mounted) {
        return null;
      }

      setState(() {
        _pdfPathBySettlement[settlementId] = filePath;
      });

      if (showSavedMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Payslip PDF saved: $filePath')),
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
          _generating.remove(settlementId);
        });
      }
    }
  }

  Future<void> _generatePdf(String settlementId) async {
    await _createPdfIfNeeded(
      settlementId,
      showSavedMessage: true,
    );
  }

  Future<void> _openPdf(String settlementId) async {
    if (_opening.contains(settlementId)) {
      return;
    }

    setState(() {
      _opening.add(settlementId);
    });

    try {
      final filePath = await _createPdfIfNeeded(settlementId);
      if (filePath == null || !mounted) {
        return;
      }

      final result = await OpenFilex.open(filePath);
      if (!mounted) {
        return;
      }

      if (result.type != ResultType.done) {
        final message = result.message.isNotEmpty
            ? result.message
            : 'PDF open nahi ho payi.';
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
          _opening.remove(settlementId);
        });
      }
    }
  }

  Future<void> _sharePdf(String settlementId, String month) async {
    if (_sharing.contains(settlementId)) {
      return;
    }

    setState(() {
      _sharing.add(settlementId);
    });

    try {
      final filePath = await _createPdfIfNeeded(settlementId);
      if (filePath == null || !mounted) {
        return;
      }

      await Share.shareXFiles(
        [XFile(filePath)],
        text: 'Payslip for month $month',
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
          _sharing.remove(settlementId);
        });
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'FINALIZED':
        return Colors.green;
      default:
        return Colors.orange;
    }
  }

  Widget _actionButton({
    required String label,
    required bool loading,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      height: 32,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payslip History')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: PayrollService.mySettlementsStream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs.toList();
          docs.sort((a, b) {
            final am = (a.data()['monthKey'] as String?) ?? '';
            final bm = (b.data()['monthKey'] as String?) ?? '';
            return bm.compareTo(am);
          });

          if (docs.isEmpty) {
            return const Center(
              child: Text('Abhi tak koi finalized payslip nahi hai.'),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data();

              final month = (data['monthKey'] as String?) ?? '-';
              final netPay = (data['netPay'] as num?)?.toDouble() ?? 0;
              final grossPay = (data['grossPay'] as num?)?.toDouble() ?? 0;
              final deduction =
                  (data['totalDeductions'] as num?)?.toDouble() ?? 0;
              final status = (data['status'] as String?) ?? 'PENDING';

              final generating = _generating.contains(doc.id);
              final opening = _opening.contains(doc.id);
              final sharing = _sharing.contains(doc.id);

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Month: $month',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text('Gross: ${_money(grossPay)}'),
                      Text('Deductions: ${_money(deduction)}'),
                      Text(
                        'Net: ${_money(netPay)}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            status,
                            style: TextStyle(
                              color: _statusColor(status),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          _actionButton(
                            label: 'PDF',
                            loading: generating,
                            onPressed: () => _generatePdf(doc.id),
                          ),
                          const SizedBox(width: 8),
                          _actionButton(
                            label: 'Open',
                            loading: opening,
                            onPressed: () => _openPdf(doc.id),
                          ),
                          const SizedBox(width: 8),
                          _actionButton(
                            label: 'Share',
                            loading: sharing,
                            onPressed: () => _sharePdf(doc.id, month),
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
  }
}
