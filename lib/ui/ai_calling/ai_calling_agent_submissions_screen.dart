import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class AiCallingAgentSubmissionsScreen extends StatefulWidget {
  const AiCallingAgentSubmissionsScreen({super.key});

  @override
  State<AiCallingAgentSubmissionsScreen> createState() =>
      _AiCallingAgentSubmissionsScreenState();
}

class _AiCallingAgentSubmissionsScreenState
    extends State<AiCallingAgentSubmissionsScreen> {
  final TextEditingController _searchController = TextEditingController();

  static const List<String> _statusOptions = <String>[
    'ALL',
    'NEW',
    'IN_PROGRESS',
    'CONNECTED',
    'NO_ANSWER',
    'CALLBACK',
    'FOLLOW_UP',
    'INTERESTED',
    'NOT_INTERESTED',
  ];
  static const List<String> _projectOptions = <String>[
    'ALL',
    'PRE_OB',
    'POST_OB',
    'FOD_TRACKER',
  ];
  static const List<String> _priorityOptions = <String>[
    'ALL',
    'LOW',
    'MEDIUM',
    'HIGH',
  ];

  static const List<String> _overdueTags = <String>[
    'NO_ANSWER',
    'FOLLOW_UP',
    'CALLBACK'
  ];

  String _selectedStatus = 'ALL';
  String _selectedProject = 'ALL';
  String _selectedPriority = 'ALL';

  String get _query => _searchController.text.trim().toLowerCase();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _text(dynamic value, {String fallback = ''}) {
    if (value is String) {
      final clean = value.trim();
      if (clean.isNotEmpty) {
        return clean;
      }
    }
    return fallback;
  }

  int _safeInt(dynamic value, {int fallback = 0}) {
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value.trim()) ?? fallback;
    }
    return fallback;
  }

  double _safeDouble(dynamic value, {double fallback = 0}) {
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      return double.tryParse(value.trim()) ?? fallback;
    }
    return fallback;
  }

  DateTime? _toDate(dynamic raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    }
    if (raw is DateTime) {
      return raw;
    }
    if (raw is String) {
      try {
        return DateTime.parse(raw);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  String _formatDateTime(dynamic raw) {
    final date = _toDate(raw);
    if (date == null) {
      return ' - ';
    }
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final h = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
  }

  String _safeStatus(dynamic value) {
    if (value is String) {
      final status = value.trim().toUpperCase().replaceAll('-', '_');
      if (status.isNotEmpty) {
        return status;
      }
    }
    return 'NEW';
  }

  Color _statusColor(String status) {
    final safe = _safeStatus(status);
    switch (safe) {
      case 'CONNECTED':
      case 'INTERESTED':
      case 'COMPLETED':
        return const Color(0xFF15803D);
      case 'CALLBACK':
      case 'FOLLOW_UP':
      case 'NO_ANSWER':
        return const Color(0xFFB45309);
      case 'NOT_INTERESTED':
        return const Color(0xFFB91C1C);
      default:
        return const Color(0xFF334155);
    }
  }

  Widget _statusChip(String status) {
    final safe = _safeStatus(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: _statusColor(safe).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        safe,
        style: TextStyle(
          color: _statusColor(safe),
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _chip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          color: Color(0xFF334155),
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
    );
  }

  bool _matchesFilters(Map<String, dynamic> data) {
    final queryMatch = _query.isEmpty
        ? true
        : [
            _text(data['customerName']),
            _text(data['customerNumber']),
            _text(data['leadId']),
            _text(data['agentUid']),
            _text(data['agentName']),
            _text(data['notes']),
          ].join(' ').toLowerCase().contains(_query);

    if (!queryMatch) {
      return false;
    }

    if (_selectedStatus != 'ALL' &&
        _safeStatus(data['status']) != _selectedStatus) {
      return false;
    }
    final project = _text(data['project'], fallback: 'ALL');
    if (_selectedProject != 'ALL' && project != _selectedProject) {
      return false;
    }
    final priority = _text(data['priority'], fallback: 'MEDIUM');
    if (_selectedPriority != 'ALL' && priority != _selectedPriority) {
      return false;
    }

    return true;
  }

  Map<String, _AgentPerformance> _computeTeamStats(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    String Function(QueryDocumentSnapshot<Map<String, dynamic>>) idByDoc,
  ) {
    final map = <String, _AgentPerformance>{};

    for (final doc in docs) {
      final data = doc.data();
      final uid = idByDoc(doc);
      final agentName = _text(data['agentName'], fallback: uid);
      final status = _safeStatus(data['status']);
      final quality = _safeInt(data['qualityScore'], fallback: 0);
      final revenue = _safeDouble(data['estimatedRevenue'], fallback: 0);
      final record = map.putIfAbsent(
        uid,
        () => _AgentPerformance(
          uid: uid,
          name: agentName,
        ),
      );
      record.total += 1;
      record.totalRevenue += revenue;
      if (quality > 0) {
        record.qualityTotal += quality;
        record.qualityCount += 1;
      }
      if (status == 'CONNECTED' || status == 'INTERESTED') {
        record.success += 1;
      }
      if (status == 'NO_ANSWER' ||
          status == 'CALLBACK' ||
          status == 'FOLLOW_UP') {
        record.followUps += 1;
      }
      final qualityRatio = record.qualityCount == 0
          ? 0.0
          : record.qualityTotal / record.qualityCount;
      record.avgQuality = qualityRatio;
    }
    return map;
  }

  List<_AgentPerformance> _topAgents(Map<String, _AgentPerformance> stats) {
    final list = stats.values.toList();
    list.sort((a, b) => b.total.compareTo(a.total));
    return list.take(8).toList();
  }

  void _openDetail(BuildContext context, String id, Map<String, dynamic> data) {
    final result = data['result'];
    final safeResult = result is Map ? result : const {};
    final nextActionAt = data['nextActionAt'];
    final overDue = _isOverdue(nextActionAt);

    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(_text(data['customerName'], fallback: 'Submission')),
          content: SizedBox(
            width: 620,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Reference: ${_text(data['leadId'], fallback: 'N/A')}',
                    style: const TextStyle(
                      color: Color(0xFF334155),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _chip('Submission ID', id),
                  const SizedBox(height: 8),
                  _chip('Agent', _text(data['agentName'], fallback: 'Unknown')),
                  const SizedBox(height: 8),
                  _chip('Status', _safeStatus(data['status'])),
                  const SizedBox(height: 8),
                  _chip('Project', _text(data['project'], fallback: 'ALL')),
                  const SizedBox(height: 8),
                  _chip(
                      'Priority', _text(data['priority'], fallback: 'MEDIUM')),
                  const SizedBox(height: 8),
                  _chip(
                    'Created',
                    _formatDateTime(data['createdAt']),
                  ),
                  if (nextActionAt != null) ...[
                    const SizedBox(height: 8),
                    _chip(
                      overDue ? 'Overdue Follow-up' : 'Next Follow-up',
                      _formatDateTime(nextActionAt),
                    ),
                  ],
                  const SizedBox(height: 8),
                  _chip(
                    'Estimated Revenue',
                    _currency(
                        _safeDouble(data['estimatedRevenue'], fallback: 0)),
                  ),
                  const SizedBox(height: 8),
                  _chip(
                    'Quality',
                    '${_safeInt(data['qualityScore'], fallback: 0)}',
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Notes',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    _text(data['notes'], fallback: '-'),
                    style: const TextStyle(color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Follow-up Plan',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    _text(data['followUpNote'], fallback: '-'),
                    style: const TextStyle(color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Call Script',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    _text(data['script'], fallback: '-'),
                    style: const TextStyle(color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Result Meta',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Success: ${safeResult['success'] == true ? 'Yes' : 'No'}, '
                    'Message: ${_text(safeResult['message'], fallback: '-')}\n'
                    'Attempts: ${_safeInt(safeResult['attempts'], fallback: 0)}\n'
                    'Session: ${_text(safeResult['sessionId'], fallback: '-')}\n'
                    'Call: ${_text(safeResult['callId'], fallback: '-')}\n'
                    'At: ${_formatDateTime(safeResult['timestamp'])}',
                    style: const TextStyle(color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Fallback',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    _text(
                      data['fallbackPlan'],
                      fallback: 'No fallback notes',
                    ),
                    style: const TextStyle(color: Color(0xFF334155)),
                  ),
                ],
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

  bool _isOverdue(dynamic rawNextActionAt) {
    final next = _toDate(rawNextActionAt);
    if (next == null) {
      return false;
    }
    return next.isBefore(DateTime.now());
  }

  String _currency(double value) {
    if (value <= 0) {
      return '₹0';
    }
    if (value % 1 == 0) {
      return '₹${value.toInt()}';
    }
    return '₹${value.toStringAsFixed(2)}';
  }

  Widget _summaryCard({
    required String title,
    required String value,
    required Color color,
  }) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
        ],
      ),
    );
  }

  Widget _agentStatCard(_AgentPerformance stat) {
    final avgQuality =
        stat.qualityCount == 0 ? 0 : stat.qualityTotal / stat.qualityCount;
    final successRate =
        stat.total == 0 ? 0 : (stat.success * 100 / stat.total).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              stat.name,
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            _chip('Total', '${stat.total}'),
            const SizedBox(height: 6),
            _chip('Success', '$successRate%'),
            const SizedBox(height: 6),
            _chip('Follow-up', '${stat.followUps}'),
            const SizedBox(height: 6),
            _chip('Avg Quality', '${avgQuality.toStringAsFixed(1)}'),
            const SizedBox(height: 6),
            _chip('Est. Revenue', _currency(stat.totalRevenue)),
          ],
        ),
      ),
    );
  }

  Widget _submissionCard({
    required String id,
    required Map<String, dynamic> data,
  }) {
    final status = _safeStatus(data['status']);
    final quality = _safeInt(data['qualityScore'], fallback: 0);
    final nextActionAt = data['nextActionAt'];
    final isOverdue = _isOverdue(nextActionAt);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${_text(data['customerName'], fallback: 'Unknown Customer')}'
                    ' (${_text(data['leadId'], fallback: 'No lead id')})',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF0F172A),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _statusChip(status),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chip('Agent', _text(data['agentName'], fallback: 'Unknown')),
                _chip('Project', _text(data['project'], fallback: 'ALL')),
                _chip('Priority', _text(data['priority'], fallback: 'MEDIUM')),
                _chip('Quality', '$quality'),
                if (data['qualityLabel'] is String)
                  _chip('QS Hint', _text(data['qualityLabel'])),
                _chip(
                  'Revenue',
                  _currency(_safeDouble(data['estimatedRevenue'], fallback: 0)),
                ),
                _chip(
                  'Created',
                  _formatDateTime(data['createdAt']),
                ),
              ],
            ),
            if (nextActionAt != null) ...[
              const SizedBox(height: 8),
              _chip(isOverdue ? 'Overdue' : 'Follow-up',
                  _formatDateTime(nextActionAt)),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => _openDetail(context, id, data),
                  icon: const Icon(Icons.visibility),
                  label: const Text('Details'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasFilters = _selectedStatus != 'ALL' ||
        _selectedProject != 'ALL' ||
        _selectedPriority != 'ALL' ||
        _query.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFEFF3FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: const Text('AI Calling Agent Submissions'),
        actions: [
          if (hasFilters)
            IconButton(
              tooltip: 'Clear filters',
              onPressed: () {
                setState(() {
                  _selectedStatus = 'ALL';
                  _selectedProject = 'ALL';
                  _selectedPriority = 'ALL';
                  _searchController.clear();
                });
              },
              icon: const Icon(Icons.filter_alt_off_outlined),
            ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('ai_calling_agent_submissions')
            .orderBy('createdAt', descending: true)
            .limit(400)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Data load failed: ${snapshot.error}',
                  style: const TextStyle(color: Color(0xFFB91C1C)),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ??
              <QueryDocumentSnapshot<Map<String, dynamic>>>[];
          final filtered = docs.where((doc) {
            final data = doc.data();
            return _matchesFilters(data);
          }).toList();

          final total = filtered.length;
          final success = filtered
              .where(
                (doc) =>
                    _safeStatus(doc['status']) == 'CONNECTED' ||
                    _safeStatus(doc['status']) == 'INTERESTED',
              )
              .length;
          final followUps = filtered
              .where(
                (doc) => _overdueTags.contains(_safeStatus(doc['status'])),
              )
              .length;
          final overdue = filtered
              .where((doc) => _isOverdue(doc['nextActionAt']))
              .where((doc) => _overdueTags.contains(_safeStatus(doc['status'])))
              .length;
          final totalRevenue = filtered.fold<double>(
            0,
            (totalRevenue, doc) =>
                totalRevenue +
                _safeDouble(doc['estimatedRevenue'], fallback: 0),
          );

          final teamStats = _computeTeamStats(
            filtered,
            (doc) => _text(doc['agentUid'], fallback: doc.id),
          );
          final topAgents = _topAgents(teamStats);
          final avgQuality = total == 0
              ? 0
              : (filtered.fold<int>(
                    0,
                    (acc, doc) =>
                        acc + _safeInt(doc['qualityScore'], fallback: 0),
                  ) ~/
                  total);

          final search = Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'Search by customer/agent/phone/lead',
                border: OutlineInputBorder(),
              ),
            ),
          );

          final quickFilters = Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _filterChip('Status', _selectedStatus, _statusOptions, (value) {
                  setState(() => _selectedStatus = value);
                }),
                _filterChip('Project', _selectedProject, _projectOptions,
                    (value) {
                  setState(() => _selectedProject = value);
                }),
                _filterChip('Priority', _selectedPriority, _priorityOptions,
                    (value) {
                  setState(() => _selectedPriority = value);
                }),
              ],
            ),
          );

          final summary = Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _summaryCard(
                  title: 'Total',
                  value: '$total',
                  color: const Color(0xFF0F172A),
                ),
                _summaryCard(
                  title: 'Success',
                  value:
                      total == 0 ? '0' : '${(success * 100 / total).round()}%',
                  color: const Color(0xFF15803D),
                ),
                _summaryCard(
                  title: 'Follow-ups',
                  value: '$followUps',
                  color: const Color(0xFFB45309),
                ),
                _summaryCard(
                  title: 'Overdue Follow-ups',
                  value: '$overdue',
                  color: const Color(0xFFB91C1C),
                ),
                _summaryCard(
                  title: 'Avg Quality',
                  value: '$avgQuality /100',
                  color: const Color(0xFF7C3AED),
                ),
                _summaryCard(
                  title: 'Total Potential Revenue',
                  value: _currency(totalRevenue),
                  color: const Color(0xFF0E7490),
                ),
              ],
            ),
          );

          final leaderBoard = topAgents.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Team Performance',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 180,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemBuilder: (context, index) {
                            return SizedBox(
                              width: 180,
                              child: _agentStatCard(topAgents[index]),
                            );
                          },
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 10),
                          itemCount: topAgents.length,
                        ),
                      ),
                    ],
                  ),
                );

          return ListView(
            children: [
              search,
              quickFilters,
              summary,
              leaderBoard,
              if (filtered.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      'No AI calling submissions found.',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (filtered.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Column(
                    children: filtered.map((doc) {
                      return _submissionCard(
                        id: doc.id,
                        data: doc.data(),
                      );
                    }).toList(),
                  ),
                ),
              const SizedBox(height: 12),
            ],
          );
        },
      ),
    );
  }

  Widget _filterChip(
    String title,
    String selectedValue,
    List<String> options,
    void Function(String) onChanged,
  ) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: title,
        border: const OutlineInputBorder(),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selectedValue,
          isExpanded: false,
          items: options
              .map(
                (item) => DropdownMenuItem<String>(
                  value: item,
                  child: Text(item),
                ),
              )
              .toList(),
          onChanged: (next) {
            if (next == null) {
              return;
            }
            onChanged(next);
          },
        ),
      ),
    );
  }
}

class _AgentPerformance {
  _AgentPerformance({
    required this.uid,
    required this.name,
  });

  final String uid;
  final String name;
  int total = 0;
  int success = 0;
  int followUps = 0;
  int qualityCount = 0;
  int qualityTotal = 0;
  double avgQuality = 0;
  double totalRevenue = 0;
}
