import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/calling_crm_service.dart';

class DatabaseDashboardScreen extends StatefulWidget {
  const DatabaseDashboardScreen({super.key});

  @override
  State<DatabaseDashboardScreen> createState() =>
      _DatabaseDashboardScreenState();
}

class _DatabaseDashboardScreenState extends State<DatabaseDashboardScreen> {
  bool _loadingAssignees = true;
  bool _uploading = false;
  String _maintenanceAction = '';

  List<CrmAssigneeOption> _assignees = const <CrmAssigneeOption>[];
  String _selectedAssigneeUid = '';
  String _selectedObType = 'AUTO';
  bool _keepAssignmentAndStoreUnassigned = true;
  int _chunkSize = 5000;

  int _estimatedRows = 0;
  int _processedRows = 0;
  int _createdRows = 0;
  int _updatedRows = 0;
  int _skippedRows = 0;
  String _phaseLabel = 'Ready';

  bool get _maintenanceBusy => _maintenanceAction.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadAssignees();
  }

  Future<void> _loadAssignees() async {
    setState(() {
      _loadingAssignees = true;
    });
    try {
      final options = await CallingCrmService.fetchAssigneeOptions(
        includeAdminLike: false,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _assignees = options;
      });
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
          _loadingAssignees = false;
        });
      }
    }
  }

  String _safeText(dynamic value, {String fallback = ''}) {
    if (value is String) {
      final clean = value.trim();
      if (clean.isNotEmpty) {
        return clean;
      }
    } else if (value is num || value is bool) {
      final clean = value.toString().trim();
      if (clean.isNotEmpty) {
        return clean;
      }
    }
    return fallback;
  }

  String _normalizeFieldKey(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll('\ufeff', '')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
  }

  String _safePriorityText(String raw) {
    final normalized = raw.trim().toUpperCase();
    if (normalized == 'LOW' || normalized == 'MEDIUM' || normalized == 'HIGH') {
      return normalized;
    }
    return 'MEDIUM';
  }

  String _safeStatusText(String raw) {
    final normalized = raw
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (normalized.isEmpty) {
      return 'NEW';
    }
    if (normalized == 'NEW') {
      return 'NEW';
    }
    if (normalized == 'IN PROGRESS') {
      return 'IN_PROGRESS';
    }
    if (normalized == 'CONNECTED') {
      return 'CONNECTED';
    }
    if (normalized == 'NO ANSWER') {
      return 'NO_ANSWER';
    }
    if (normalized == 'CALLBACK' || normalized == 'CALL BACK') {
      return 'CALLBACK';
    }
    if (normalized == 'FOLLOW UP') {
      return 'FOLLOW_UP';
    }
    if (normalized == 'INTERESTED' ||
        normalized == 'INTRESTED' ||
        normalized == 'INTERSTED' ||
        normalized == 'NTRESTED') {
      return 'INTERESTED';
    }
    if (normalized == 'NOT INTERESTED' ||
        normalized == 'NOT INTRESTED' ||
        normalized == 'NOT INTERSTED') {
      return 'NOT_INTERESTED';
    }
    if (normalized == 'CLOSED WON') {
      return 'CLOSED_WON';
    }
    if (normalized == 'CLOSED LOST') {
      return 'CLOSED_LOST';
    }
    return 'NEW';
  }

  String _safeObType(String raw) {
    final normalized = raw.trim().toUpperCase();
    if (normalized == 'PRE_OB' ||
        normalized == 'POST_OB' ||
        normalized == 'FOD_TRACKER') {
      return normalized;
    }
    return 'ALL';
  }

  String _detectObType(Map<String, String> normalizedData) {
    final keys = normalizedData.keys.toSet();

    const preObMarkers = <String>{
      'intersted',
      'id',
      'lead_expire_date',
      'store_selected',
      'not_intrested',
      'ob_done',
      'city_name',
    };

    const postObMarkers = <String>{
      'driver_phone_number',
      'onboarding_date',
      'blinkit_store_name',
      'lifecycle_status',
      'first_order_date',
      'lifetime_orders',
    };

    const fodMarkers = <String>{
      'performance_status',
      'expected_orders_till_today',
      'pending_orders',
      'fod_order_tracker',
      'runnr_city',
    };

    final preCount = keys.where(preObMarkers.contains).length;
    final postCount = keys.where(postObMarkers.contains).length;
    final fodCount = keys.where(fodMarkers.contains).length;

    if (preCount >= postCount && preCount >= fodCount && preCount >= 2) {
      return 'PRE_OB';
    }
    if (postCount >= preCount && postCount >= fodCount && postCount >= 2) {
      return 'POST_OB';
    }
    if (fodCount >= 2) {
      return 'FOD_TRACKER';
    }
    return 'ALL';
  }

  List<String> _splitCsvRow(String row) {
    final values = <String>[];
    final buffer = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < row.length; i++) {
      final ch = row[i];
      if (ch == '"') {
        final hasEscapedQuote =
            inQuotes && i + 1 < row.length && row[i + 1] == '"';
        if (hasEscapedQuote) {
          buffer.write('"');
          i++;
          continue;
        }
        inQuotes = !inQuotes;
        continue;
      }

      if (ch == ',' && !inQuotes) {
        values.add(buffer.toString().trim());
        buffer.clear();
        continue;
      }

      buffer.write(ch);
    }

    values.add(buffer.toString().trim());

    return values.map((raw) {
      var value = raw.trim();
      if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
        value = value.substring(1, value.length - 1).trim();
      }
      return value;
    }).toList();
  }

  bool _looksLikeHeaderRow(List<String> cells) {
    if (cells.isEmpty) {
      return false;
    }

    final normalized =
        cells.map(_normalizeFieldKey).where((item) => item.isNotEmpty).toList();

    if (normalized.isEmpty) {
      return false;
    }

    final knownHeaders = <String>{
      'customername',
      'customer_name',
      'customer',
      'phone',
      'phone_number',
      'mobile',
      'mobile_number',
      'driver_phone_number',
      'name',
      'source',
      'data_source',
      'priority',
      'reffer_status',
      'refer_status',
      'reffer_code',
      'refer_code',
      'referrer_code',
      'reference_code',
      'assignedtouid',
      'assigned_to_uid',
      'lead_date',
      'user_id',
      'creator',
      'runnr_city',
      'driver_id',
      'blinkit_store_name',
      'lifecycle_status',
      'onboarding_date',
      'first_order_date',
      'g_200_order_date',
      'lifetime_orders',
      'id',
      'lead_expire_date',
      'store_selected',
      'city_name',
      'calling_priority',
    };

    final matched = normalized.where(knownHeaders.contains).length;
    if (matched >= 2) {
      return true;
    }

    final first = normalized.first;
    return first == 'customername' ||
        first == 'customer_name' ||
        first == 'lead_date' ||
        first == 'name' ||
        first == 'driver_phone_number';
  }

  Map<String, String> _csvRowToNormalizedMap({
    required List<String> headers,
    required List<String> cells,
  }) {
    final mapped = <String, String>{};
    for (var idx = 0; idx < headers.length; idx++) {
      final normalizedKey = _normalizeFieldKey(headers[idx]);
      if (normalizedKey.isEmpty) {
        continue;
      }
      final value = idx < cells.length ? cells[idx].trim() : '';
      if (value.isEmpty) {
        continue;
      }
      mapped.putIfAbsent(normalizedKey, () => value);
    }
    return mapped;
  }

  String _pickFirstCsvValue(Map<String, String> rowData, List<String> keys) {
    for (final key in keys) {
      final normalizedKey = _normalizeFieldKey(key);
      final value = rowData[normalizedKey]?.trim() ?? '';
      if (value.isNotEmpty) {
        return value;
      }
    }
    return '';
  }

  CrmAssigneeOption _resolveAssignee(String uid) {
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty) {
      return const CrmAssigneeOption(
        uid: '',
        name: 'Unassigned',
        role: 'unassigned',
        phone: '',
      );
    }
    for (final item in _assignees) {
      if (item.uid == cleanUid) {
        return item;
      }
    }
    return const CrmAssigneeOption(
      uid: '',
      name: 'Unassigned',
      role: 'unassigned',
      phone: '',
    );
  }

  int _estimateRows(String csvText) {
    final lines = csvText.split(RegExp(r'\r?\n'));
    var nonEmpty = 0;
    for (final raw in lines) {
      if (raw.trim().isNotEmpty) {
        nonEmpty += 1;
      }
    }
    if (nonEmpty <= 0) {
      return 0;
    }
    return math.max(0, nonEmpty - 1);
  }

  Future<void> _pickAndUploadCsv() async {
    if (_uploading) {
      return;
    }

    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv', 'txt'],
        withData: true,
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('File pick failed: $e')),
      );
      return;
    }

    if (picked == null || picked.files.isEmpty) {
      return;
    }

    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File bytes read nahi ho paaye.')),
      );
      return;
    }

    final csvText = utf8.decode(bytes, allowMalformed: true);
    await _runLargeUpload(csvText: csvText);
  }

  Future<void> _runLargeUpload({required String csvText}) async {
    final defaultAssignee = _resolveAssignee(_selectedAssigneeUid);

    final estimatedRows = _estimateRows(csvText);
    if (estimatedRows <= 0) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Upload ke liye valid rows nahi mili.')),
      );
      return;
    }

    setState(() {
      _uploading = true;
      _estimatedRows = estimatedRows;
      _processedRows = 0;
      _createdRows = 0;
      _updatedRows = 0;
      _skippedRows = 0;
      _phaseLabel = 'Parsing CSV';
    });

    final notices = <String>[];
    final lines = csvText.split(RegExp(r'\r?\n'));
    final assigneeByUid = <String, CrmAssigneeOption>{
      for (final item in _assignees) item.uid: item,
    };

    var headerChecked = false;
    List<String>? headerCells;
    var lastUiSync = DateTime.now();
    var scannedRows = 0;

    final chunk = <Map<String, dynamic>>[];

    Future<void> flushChunk() async {
      if (chunk.isEmpty) {
        return;
      }

      final baseProcessed = _processedRows;
      setState(() {
        _phaseLabel = 'Uploading chunk (${chunk.length} rows)';
      });

      final result = await CallingCrmService.createLeadsBulk(
        leads: List<Map<String, dynamic>>.from(chunk),
        keepAssignmentAndStoreUnassigned: _keepAssignmentAndStoreUnassigned,
        onProgress: (processedInChunk, totalInChunk) {
          if (!mounted) {
            return;
          }
          final safeTotalChunk =
              totalInChunk <= 0 ? chunk.length : totalInChunk;
          final safeProcessedChunk = processedInChunk.clamp(0, safeTotalChunk);
          final globalProcessed = math.min(
            _estimatedRows,
            baseProcessed + safeProcessedChunk,
          );
          setState(() {
            _processedRows = globalProcessed;
          });
        },
      );

      if (!mounted) {
        return;
      }

      final processedChunk = result.createdCount + result.updatedCount;
      setState(() {
        _createdRows += result.createdCount;
        _updatedRows += result.updatedCount;
        _processedRows =
            math.min(_estimatedRows, baseProcessed + processedChunk);
        _skippedRows += result.skippedRows.length;
      });
      notices.addAll(result.skippedRows);
      chunk.clear();
    }

    try {
      for (var i = 0; i < lines.length; i++) {
        final rawLine = lines[i].trim();
        if (rawLine.isEmpty) {
          continue;
        }

        scannedRows += 1;
        final rowNo = i + 1;
        final cells = _splitCsvRow(rawLine);
        if (cells.isNotEmpty) {
          cells[0] = cells[0].replaceFirst('\ufeff', '').trim();
        }

        if (!headerChecked) {
          headerChecked = true;
          if (_looksLikeHeaderRow(cells)) {
            headerCells = cells;
            continue;
          }
        }

        Map<String, String> normalizedData;
        if (headerCells != null) {
          normalizedData = _csvRowToNormalizedMap(
            headers: headerCells,
            cells: cells,
          );
        } else {
          normalizedData = <String, String>{
            'customername': cells.isNotEmpty ? cells[0].trim() : '',
            'phone': cells.length > 1 ? cells[1].trim() : '',
            'company': cells.length > 2 ? cells[2].trim() : '',
            'source': cells.length > 3 ? cells[3].trim() : '',
            'priority': cells.length > 4 ? cells[4].trim() : '',
            'assignedtouid': cells.length > 5 ? cells[5].trim() : '',
            'notes': cells.length > 6 ? cells.sublist(6).join(',').trim() : '',
          };
        }

        final phone = _pickFirstCsvValue(normalizedData, const [
          'phone',
          'phone_number',
          'mobile',
          'mobile_number',
          'contact_number',
          'number',
          'driver_phone_number',
        ]);

        if (phone.isEmpty) {
          notices.add('Row $rowNo skipped: Phone missing.');
          continue;
        }

        var customerName = _pickFirstCsvValue(normalizedData, const [
          'customername',
          'customer_name',
          'customer',
          'name',
          'id',
          'company_name',
          'company',
          'driver_name',
          'candidate_name',
          'driver_id',
        ]);
        if (customerName.isEmpty) {
          customerName = 'Lead Row $rowNo';
        }

        final company = _pickFirstCsvValue(normalizedData, const [
          'company',
          'company_name',
          'reffer_company_name',
          'refer_company_name',
          'referrer_company_name',
          'blinkit_store_name',
          'store_selected',
          'runnr_city',
          'city_name',
        ]);

        final source = _pickFirstCsvValue(normalizedData, const [
          'source',
          'data_source',
          'lead_source',
          'creator',
          'user_id',
        ]);

        final priority = _safePriorityText(
          _pickFirstCsvValue(normalizedData, const [
            'priority',
            'calling_priority',
          ]),
        );
        final status = _safeStatusText(
          _pickFirstCsvValue(normalizedData, const [
            'status',
            'reffer_status',
            'refer_status',
            'lead_status',
          ]),
        );
        final refferCode = _pickFirstCsvValue(normalizedData, const [
          'reffer_code',
          'refer_code',
          'referrer_code',
          'reference_code',
        ]);

        final assigneeUid = _pickFirstCsvValue(normalizedData, const [
          'assignedtouid',
          'assigned_to_uid',
          'assignedto',
          'assigned_to',
          'assignee_uid',
          'owner_uid',
        ]);

        final assignee = assigneeUid.isNotEmpty
            ? (assigneeByUid[assigneeUid] ?? defaultAssignee)
            : defaultAssignee;

        if (assigneeUid.isNotEmpty && assigneeByUid[assigneeUid] == null) {
          notices.add(
            'Row $rowNo: assignee "$assigneeUid" nahi mila, default assignee use hua.',
          );
        }

        final notes = _pickFirstCsvValue(normalizedData, const [
          'notes',
          'note',
          'remark',
          'comments',
        ]);

        final extraFields = <String, dynamic>{
          for (final entry in normalizedData.entries)
            if (entry.value.trim().isNotEmpty) entry.key: entry.value.trim(),
        };

        final forcedObType =
            _safeObType(_selectedObType == 'AUTO' ? '' : _selectedObType);
        if (forcedObType != 'ALL') {
          extraFields['ob_type'] = forcedObType;
        } else {
          final inferredObType = _detectObType(normalizedData);
          if (inferredObType != 'ALL') {
            extraFields['ob_type'] = inferredObType;
          }
        }

        chunk.add({
          'customerName': customerName,
          'phone': phone,
          'company': company,
          'source': source.isEmpty ? 'Bulk Upload' : source,
          if (refferCode.isNotEmpty) 'reffer_code': refferCode,
          'status': status,
          'priority': priority,
          'assignedTo': assignee.uid,
          'assignedToName':
              assignee.uid.trim().isEmpty ? 'Unassigned' : assignee.name,
          'notes': notes,
          ...extraFields,
        });

        if (chunk.length >= _chunkSize) {
          await flushChunk();
        }

        final now = DateTime.now();
        if (now.difference(lastUiSync).inMilliseconds > 250) {
          lastUiSync = now;
          if (mounted) {
            setState(() {
              _phaseLabel = 'Parsing & queuing rows ($scannedRows scanned)';
            });
          }
        }
      }

      await flushChunk();

      if (!mounted) {
        return;
      }

      final totalProcessed = _createdRows + _updatedRows;
      setState(() {
        _phaseLabel = 'Completed';
        _processedRows = math.min(_estimatedRows, totalProcessed);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Upload complete: $_createdRows created, $_updatedRows updated, $_skippedRows skipped.',
          ),
        ),
      );

      if (notices.isNotEmpty) {
        final showNotices = notices.take(180).toList();
        await showDialog<void>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('Upload Notes'),
              content: SizedBox(
                width: 600,
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: showNotices.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(showNotices[index]),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      }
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
          _uploading = false;
        });
      }
    }
  }

  Future<void> _deleteDuplicateNumbers() async {
    if (_uploading || _maintenanceBusy) {
      return;
    }

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Duplicate Numbers'),
          content: const Text(
            'Same phone + OB type ke duplicate leads remove honge. Har group me latest lead rakhi jayegi. Continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.cleaning_services_outlined),
              label: const Text('Delete Duplicates'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) {
      return;
    }

    setState(() {
      _maintenanceAction = 'deduplicate';
    });

    try {
      final result =
          await CallingCrmService.deleteDuplicateNumbersAcrossLeads();
      if (!mounted) {
        return;
      }
      if (result.deletedLeadsCount <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Duplicate numbers nahi mile. Scanned: ${result.scannedCount}',
            ),
          ),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Duplicate cleanup done: ${result.deletedLeadsCount} leads removed (${result.duplicateBuckets} groups).',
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
    } finally {
      if (mounted) {
        setState(() {
          _maintenanceAction = '';
        });
      }
    }
  }

  double get _progressValue {
    if (_estimatedRows <= 0) {
      return 0;
    }
    final clamped = _processedRows.clamp(0, _estimatedRows);
    return clamped / _estimatedRows;
  }

  int get _progressPercent => (_progressValue * 100).round();

  Widget _metricTile({
    required String label,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.26)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF475569),
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _dateLabel(DateTime? value) {
    if (value == null) {
      return '-';
    }
    final y = value.year.toString().padLeft(4, '0');
    final m = value.month.toString().padLeft(2, '0');
    final d = value.day.toString().padLeft(2, '0');
    final h = value.hour.toString().padLeft(2, '0');
    final min = value.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
  }

  Widget _recentRunsPanel() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('crm_bulk_upload_runs')
          .orderBy('createdAt', descending: true)
          .limit(10)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Recent runs load failed.');
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 88,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final docs = snapshot.data?.docs ??
            const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        if (docs.isEmpty) {
          return const Text(
            'Abhi tak koi bulk run record nahi hai.',
            style: TextStyle(color: Color(0xFF64748B)),
          );
        }

        return Column(
          children: docs.map((doc) {
            final data = doc.data();
            final status = _safeText(data['status'], fallback: '-');
            final requested = _safeText(data['requestedCount'], fallback: '0');
            final created = _safeText(data['createdCount'], fallback: '0');
            final updated = _safeText(data['updatedCount'], fallback: '0');
            final skipped = _safeText(data['skippedCount'], fallback: '0');
            final createdAt = data['createdAt'] is Timestamp
                ? (data['createdAt'] as Timestamp).toDate()
                : null;

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFDCE6F5)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Run: ${doc.id}',
                          style: const TextStyle(
                            color: Color(0xFF0F172A),
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Status: $status • Time: ${_dateLabel(createdAt)}',
                          style: const TextStyle(
                            color: Color(0xFF475569),
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'Req $requested | C $created | U $updated | S $skipped',
                    style: const TextStyle(
                      color: Color(0xFF334155),
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final chunkOptions = <int>[1000, 2000, 3000, 5000, 8000, 10000];
    final assigneeOptions = <CrmAssigneeOption>[
      const CrmAssigneeOption(
        uid: '',
        name: 'Unassigned',
        role: 'unassigned',
        phone: '',
      ),
      ..._assignees,
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Database Dashboard'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F172A), Color(0xFF1D4ED8)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'High Volume Database Upload',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Target scale: ~5,00,000 records. CSV ko chunk mode me upload karein.',
                  style: TextStyle(
                    color: Color(0xFFDCE6F5),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFDCE6F5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Upload Config',
                  style: TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 10),
                if (_loadingAssignees)
                  const LinearProgressIndicator(minHeight: 3),
                if (!_loadingAssignees)
                  DropdownButtonFormField<String>(
                    initialValue: _selectedAssigneeUid,
                    decoration: const InputDecoration(
                      labelText: 'Default Assignee',
                    ),
                    items: assigneeOptions
                        .map(
                          (item) => DropdownMenuItem<String>(
                            value: item.uid,
                            child: Text('${item.name} (${item.role})'),
                          ),
                        )
                        .toList(),
                    onChanged: _uploading
                        ? null
                        : (value) {
                            if (value == null) {
                              return;
                            }
                            setState(() {
                              _selectedAssigneeUid = value;
                            });
                          },
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _selectedObType,
                        decoration: const InputDecoration(labelText: 'OB Type'),
                        items: const [
                          DropdownMenuItem(
                            value: 'AUTO',
                            child: Text('AUTO'),
                          ),
                          DropdownMenuItem(
                            value: 'PRE_OB',
                            child: Text('PRE OB'),
                          ),
                          DropdownMenuItem(
                            value: 'POST_OB',
                            child: Text('POST OB'),
                          ),
                          DropdownMenuItem(
                            value: 'FOD_TRACKER',
                            child: Text('FOD TRACKER'),
                          ),
                        ],
                        onChanged: _uploading
                            ? null
                            : (value) {
                                if (value == null) {
                                  return;
                                }
                                setState(() {
                                  _selectedObType = value;
                                });
                              },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _chunkSize,
                        decoration:
                            const InputDecoration(labelText: 'Chunk Size'),
                        items: chunkOptions
                            .map(
                              (value) => DropdownMenuItem<int>(
                                value: value,
                                child: Text('$value rows'),
                              ),
                            )
                            .toList(),
                        onChanged: _uploading
                            ? null
                            : (value) {
                                if (value == null) {
                                  return;
                                }
                                setState(() {
                                  _chunkSize = value;
                                });
                              },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SwitchListTile.adaptive(
                  value: _keepAssignmentAndStoreUnassigned,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Upload only, assignment same rahe'),
                  subtitle: const Text(
                    'ON: existing assignment preserve hoga, new data unassigned me store hoga.',
                  ),
                  onChanged: _uploading
                      ? null
                      : (value) {
                          setState(() {
                            _keepAssignmentAndStoreUnassigned = value;
                          });
                        },
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: (_uploading || _maintenanceBusy)
                          ? null
                          : _pickAndUploadCsv,
                      icon: _uploading
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_file_rounded),
                      label: Text(
                          _uploading ? 'Uploading...' : 'Pick CSV & Upload'),
                    ),
                    OutlinedButton.icon(
                      onPressed: (_uploading || _maintenanceBusy)
                          ? null
                          : _deleteDuplicateNumbers,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFD97706),
                        side: const BorderSide(color: Color(0xFFFCD34D)),
                      ),
                      icon: _maintenanceAction == 'deduplicate'
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cleaning_services_outlined),
                      label: const Text('Delete Duplicate Numbers'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFDCE6F5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Upload Progress',
                        style: TextStyle(
                          color: Color(0xFF0F172A),
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Text(
                      '$_progressPercent%',
                      style: const TextStyle(
                        color: Color(0xFF1D4ED8),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: _progressValue,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(999),
                ),
                const SizedBox(height: 6),
                Text(
                  'Phase: $_phaseLabel',
                  style: const TextStyle(
                    color: Color(0xFF475569),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: 200,
                      child: _metricTile(
                        label: 'Estimated',
                        value: '$_estimatedRows',
                        color: const Color(0xFF334155),
                        icon: Icons.dataset_outlined,
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: _metricTile(
                        label: 'Processed',
                        value: '$_processedRows',
                        color: const Color(0xFF1D4ED8),
                        icon: Icons.sync_outlined,
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: _metricTile(
                        label: 'Created',
                        value: '$_createdRows',
                        color: const Color(0xFF15803D),
                        icon: Icons.add_circle_outline,
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: _metricTile(
                        label: 'Updated',
                        value: '$_updatedRows',
                        color: const Color(0xFF0F766E),
                        icon: Icons.update_outlined,
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: _metricTile(
                        label: 'Skipped',
                        value: '$_skippedRows',
                        color: const Color(0xFFB91C1C),
                        icon: Icons.report_problem_outlined,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFDCE6F5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Recent Bulk Upload Runs',
                  style: TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 8),
                _recentRunsPanel(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
