import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/document_upload_service.dart';
import '../../services/expense_service.dart';

class ExpenseClaimScreen extends StatefulWidget {
  const ExpenseClaimScreen({super.key});

  @override
  State<ExpenseClaimScreen> createState() => _ExpenseClaimScreenState();
}

class _ExpenseClaimScreenState extends State<ExpenseClaimScreen> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  DateTime _expenseDate = DateTime.now();
  String _category = ExpenseService.categories.first;
  bool _submitting = false;
  bool _uploadingAttachment = false;
  final List<Map<String, dynamic>> _selectedAttachments =
      <Map<String, dynamic>>[];

  @override
  void dispose() {
    _amountController.dispose();
    _titleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String _dateLabel(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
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

  String _money(double amount) {
    return 'Rs ${amount.toStringAsFixed(0)}';
  }

  String _categoryLabel(String value) {
    return value.replaceAll('_', ' ');
  }

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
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
        folder: 'expense_attachments',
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

  Future<void> _pickExpenseDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expenseDate,
      firstDate: DateTime(now.year - 2, 1, 1),
      lastDate: now,
    );

    if (picked == null) {
      return;
    }

    setState(() {
      _expenseDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _submitClaim() async {
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Valid expense amount enter karo.')),
      );
      return;
    }

    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Expense title likhna zaroori hai.')),
      );
      return;
    }

    if (_noteController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Expense detail likhna zaroori hai.')),
      );
      return;
    }

    if (_selectedAttachments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bill ya ticket document attach karna zaroori hai.'),
        ),
      );
      return;
    }

    setState(() {
      _submitting = true;
    });

    try {
      await ExpenseService.submitExpenseClaim(
        expenseDate: _expenseDate,
        amount: amount,
        category: _category,
        title: _titleController.text,
        note: _noteController.text,
        attachments: List<Map<String, dynamic>>.from(_selectedAttachments),
      );

      if (!mounted) {
        return;
      }

      _amountController.clear();
      _titleController.clear();
      _noteController.clear();
      _selectedAttachments.clear();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Expense claim submit ho gaya.')),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expense / Reimbursement')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Submit Expense Claim',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child:
                              Text('Expense Date: ${_dateLabel(_expenseDate)}'),
                        ),
                        TextButton(
                          onPressed: _pickExpenseDate,
                          child: const Text('Change'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: _category,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                      ),
                      items: ExpenseService.categories
                          .map(
                            (item) => DropdownMenuItem<String>(
                              value: item,
                              child: Text(_categoryLabel(item)),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }

                        setState(() {
                          _category = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _titleController,
                      decoration: const InputDecoration(
                        labelText: 'Expense Title',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _amountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Amount (Rs)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _noteController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Details / Bill Note',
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
                              : 'Attach Bill / Ticket',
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
                            : _submitClaim,
                        child: _submitting
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Submit Claim'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'My Expense Claims',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 380,
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: ExpenseService.myExpenseClaimsStream(),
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
                      child: Text(
                          'Aapne abhi tak koi expense claim submit nahi kiya.'),
                    );
                  }

                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final data = docs[index].data();
                      final status = (data['status'] as String?) ?? 'PENDING';
                      final amount = (data['amount'] as num?)?.toDouble() ?? 0;
                      final adminComment =
                          (data['adminComment'] as String?)?.trim() ?? '';
                      final attachments = _attachments(data['attachments']);

                      return Card(
                        child: ListTile(
                          title: Text(
                            '${_money(amount)} | ${_categoryLabel((data['category'] as String?) ?? 'OTHER')}',
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 6),
                              Text('Title: ${data['title'] ?? '-'}'),
                              Text('Date: ${data['expenseDate'] ?? '-'}'),
                              Text('Details: ${data['note'] ?? '-'}'),
                              Text(
                                'Submitted: ${_dateTimeLabel(data['createdAt'] as Timestamp?)}',
                              ),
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
                              if (adminComment.isNotEmpty)
                                Text('Admin Comment: $adminComment'),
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
