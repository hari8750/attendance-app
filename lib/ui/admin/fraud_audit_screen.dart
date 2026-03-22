import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum FraudFilter { all, highRisk, mockLocation, liveness }

class FraudAuditScreen extends StatefulWidget {
  const FraudAuditScreen({super.key});

  @override
  State<FraudAuditScreen> createState() => _FraudAuditScreenState();
}

class _FraudAuditScreenState extends State<FraudAuditScreen> {
  static const double _livenessThreshold = 0.55;
  FraudFilter _filter = FraudFilter.all;

  String _filterLabel(FraudFilter filter) {
    switch (filter) {
      case FraudFilter.all:
        return 'All Fraud Flags';
      case FraudFilter.highRisk:
        return 'High Risk';
      case FraudFilter.mockLocation:
        return 'Mock Location';
      case FraudFilter.liveness:
        return 'Liveness Issues';
    }
  }

  DateTime _startWindow() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: 60));
  }

  String _dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  DateTime? _parseDate(String raw) {
    final parts = raw.split('-');
    if (parts.length != 3) {
      return null;
    }

    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) {
      return null;
    }

    return DateTime(y, m, d);
  }

  double? _score(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is num) {
      return value.toDouble();
    }
    return null;
  }

  bool _mockFlag(Map<String, dynamic> data) {
    if (data['antiFraudLocationMockDetected'] == true) {
      return true;
    }

    final inLoc = data['punchInLocation'];
    if (inLoc is Map && inLoc['isMocked'] == true) {
      return true;
    }

    final outLoc = data['punchOutLocation'];
    if (outLoc is Map && outLoc['isMocked'] == true) {
      return true;
    }

    return false;
  }

  bool _lowLiveness(Map<String, dynamic> data) {
    final inScore = _score(data, 'punchInLivenessScore');
    final outScore = _score(data, 'punchOutLivenessScore');

    final inLow = inScore != null && inScore < _livenessThreshold;
    final outLow = outScore != null && outScore < _livenessThreshold;

    return inLow || outLow;
  }

  bool _multipleFaceFlag(Map<String, dynamic> data) {
    final inCount = (data['punchInDetectedFaceCount'] as num?)?.toInt() ?? 0;
    final outCount = (data['punchOutDetectedFaceCount'] as num?)?.toInt() ?? 0;
    return inCount > 1 || outCount > 1;
  }

  bool _missingLiveness(Map<String, dynamic> data) {
    final inSelfie = data['punchInSelfieUrl'] as String?;
    final outSelfie = data['punchOutSelfieUrl'] as String?;
    final inScore = _score(data, 'punchInLivenessScore');
    final outScore = _score(data, 'punchOutLivenessScore');

    final inMissing =
        inSelfie != null && inSelfie.isNotEmpty && inScore == null;
    final outMissing =
        outSelfie != null && outSelfie.isNotEmpty && outScore == null;
    return inMissing || outMissing;
  }

  bool _isSuspicious(Map<String, dynamic> data) {
    return _mockFlag(data) ||
        _lowLiveness(data) ||
        _multipleFaceFlag(data) ||
        _missingLiveness(data);
  }

  bool _isHighRisk(Map<String, dynamic> data) {
    return _mockFlag(data) || _multipleFaceFlag(data);
  }

  bool _matchesFilter(Map<String, dynamic> data) {
    switch (_filter) {
      case FraudFilter.all:
        return _isSuspicious(data);
      case FraudFilter.highRisk:
        return _isHighRisk(data);
      case FraudFilter.mockLocation:
        return _mockFlag(data);
      case FraudFilter.liveness:
        return _lowLiveness(data) || _missingLiveness(data);
    }
  }

  List<String> _riskTags(Map<String, dynamic> data) {
    final tags = <String>[];

    if (_mockFlag(data)) {
      tags.add('MOCK LOCATION');
    }

    if (_multipleFaceFlag(data)) {
      tags.add('MULTI FACE');
    }

    final inScore = _score(data, 'punchInLivenessScore');
    if (inScore != null && inScore < _livenessThreshold) {
      tags.add('LOW IN LIVENESS ${(inScore * 100).toStringAsFixed(0)}%');
    }

    final outScore = _score(data, 'punchOutLivenessScore');
    if (outScore != null && outScore < _livenessThreshold) {
      tags.add('LOW OUT LIVENESS ${(outScore * 100).toStringAsFixed(0)}%');
    }

    if (_missingLiveness(data)) {
      tags.add('LIVENESS MISSING');
    }

    if (tags.isEmpty) {
      tags.add('FLAGGED');
    }

    return tags;
  }

  Widget _summaryCard(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    var suspicious = 0;
    var highRisk = 0;
    var mock = 0;
    var liveness = 0;

    for (final doc in docs) {
      final data = doc.data();
      if (!_isSuspicious(data)) {
        continue;
      }

      suspicious += 1;
      if (_isHighRisk(data)) {
        highRisk += 1;
      }
      if (_mockFlag(data)) {
        mock += 1;
      }
      if (_lowLiveness(data) || _missingLiveness(data)) {
        liveness += 1;
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Fraud Audit Summary (Last 60 Days)',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text('Suspicious entries: $suspicious'),
            Text('High risk: $highRisk'),
            Text('Mock location flags: $mock'),
            Text('Liveness issues: $liveness'),
          ],
        ),
      ),
    );
  }

  Widget _filterBar() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: FraudFilter.values.map((item) {
            return ChoiceChip(
              label: Text(_filterLabel(item)),
              selected: _filter == item,
              onSelected: (_) {
                setState(() {
                  _filter = item;
                });
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  Color _chipColor(String tag) {
    if (tag.contains('MOCK') || tag.contains('MULTI FACE')) {
      return Colors.red;
    }
    if (tag.contains('LOW') || tag.contains('MISSING')) {
      return Colors.orange;
    }
    return Colors.blueGrey;
  }

  Widget _auditList(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final suspiciousDocs = docs.where((doc) {
      final data = doc.data();
      return _isSuspicious(data) && _matchesFilter(data);
    }).toList();

    suspiciousDocs.sort((a, b) {
      final aDate = (a.data()['date'] as String?) ?? '';
      final bDate = (b.data()['date'] as String?) ?? '';
      if (aDate != bDate) {
        return bDate.compareTo(aDate);
      }

      final aTs = a.data()['updatedAt'];
      final bTs = b.data()['updatedAt'];
      final aMs = aTs is Timestamp ? aTs.millisecondsSinceEpoch : 0;
      final bMs = bTs is Timestamp ? bTs.millisecondsSinceEpoch : 0;
      return bMs.compareTo(aMs);
    });

    if (suspiciousDocs.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Text('Selected filter ke liye suspicious entry nahi mili.'),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Flagged Records: ${suspiciousDocs.length}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: suspiciousDocs.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final doc = suspiciousDocs[index];
                final data = doc.data();
                final uid = (data['uid'] as String?) ?? '-';
                final dateKey = (data['date'] as String?) ?? '-';
                final date = _parseDate(dateKey);
                final dateLabel = date == null
                    ? dateKey
                    : '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                final tags = _riskTags(data);

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Employee: $uid',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text('Date: $dateLabel'),
                      Text(
                        'In Liveness: ${(_score(data, 'punchInLivenessScore') ?? 0).toStringAsFixed(2)} | Out Liveness: ${(_score(data, 'punchOutLivenessScore') ?? 0).toStringAsFixed(2)}',
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: tags
                            .map(
                              (tag) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      _chipColor(tag).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color:
                                        _chipColor(tag).withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Text(
                                  tag,
                                  style: TextStyle(
                                    color: _chipColor(tag),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fromDate = _startWindow();

    return Scaffold(
      appBar: AppBar(title: const Text('Admin Fraud Audit')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('attendance')
            .where('date', isGreaterThanOrEqualTo: _dateKey(fromDate))
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _summaryCard(docs),
              const SizedBox(height: 10),
              _filterBar(),
              const SizedBox(height: 10),
              _auditList(docs),
            ],
          );
        },
      ),
    );
  }
}
