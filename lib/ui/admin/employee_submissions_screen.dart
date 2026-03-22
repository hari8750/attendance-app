import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class EmployeeSubmissionsScreen extends StatefulWidget {
  const EmployeeSubmissionsScreen({super.key});

  @override
  State<EmployeeSubmissionsScreen> createState() =>
      _EmployeeSubmissionsScreenState();
}

class _EmployeeSubmissionsScreenState extends State<EmployeeSubmissionsScreen> {
  final TextEditingController _searchController = TextEditingController();

  String get _query => _searchController.text.trim().toLowerCase();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _safeText(dynamic value, {String fallback = ''}) {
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
    return fallback;
  }

  double _safeDouble(dynamic value, {double fallback = 0}) {
    if (value is num) {
      return value.toDouble();
    }
    return fallback;
  }

  String _formatDateTime(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final h = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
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

  String _timeLabel(dynamic raw, {String fallback = '-'}) {
    final date = _toDate(raw);
    if (date != null) {
      return _formatDateTime(date);
    }
    final text = _safeText(raw);
    if (text.isNotEmpty) {
      return text;
    }
    return fallback;
  }

  String _dateKeyLabel(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      return '-';
    }
    return text;
  }

  Map<String, String> _userNameMap(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final map = <String, String>{};
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final uid = doc.id;
      final name = _safeText(data['name']);
      final email = _safeText(data['email']);
      final phone = _safeText(data['phone']);
      map[uid] = name.isNotEmpty
          ? name
          : (email.isNotEmpty ? email : (phone.isNotEmpty ? phone : uid));
    }
    return map;
  }

  String _employeeLabel(Map<String, String> userNames, String employeeId) {
    final id = employeeId.trim();
    if (id.isEmpty) {
      return 'Unknown Employee';
    }
    return userNames[id] ?? id;
  }

  bool _matchesSearch(String text) {
    if (_query.isEmpty) {
      return true;
    }
    return text.toLowerCase().contains(_query);
  }

  Color _statusColor(String statusRaw) {
    final status = statusRaw.trim().toUpperCase();
    switch (status) {
      case 'PENDING':
      case 'WAITING':
      case 'ACTIVE':
        return const Color(0xFFB45309);
      case 'ACCEPTED':
        return const Color(0xFF15803D);
      case 'REJECTED':
        return const Color(0xFFB91C1C);
      case 'APPROVED':
      case 'COMPLETED':
      case 'SUBMITTED':
        return const Color(0xFF15803D);
      case 'FAILED':
        return const Color(0xFFB91C1C);
      default:
        return const Color(0xFF334155);
    }
  }

  Widget _statusChip(String status) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _metaChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          color: Color(0xFF334155),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _empty(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          style: const TextStyle(
            color: Color(0xFF64748B),
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _error(Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Data load failed: $error',
          style: const TextStyle(color: Color(0xFFB91C1C)),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _loading() {
    return const Center(child: CircularProgressIndicator());
  }

  Widget _submissionCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String status,
    required List<Widget> chips,
    Widget? extra,
    List<Widget> actions = const <Widget>[],
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                _statusChip(status),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: chips),
            if (extra != null) ...[
              const SizedBox(height: 10),
              extra,
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _currentAdminLabel() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return 'Admin';
    }
    final display = _safeText(user.displayName);
    if (display.isNotEmpty) {
      return display;
    }
    final email = _safeText(user.email);
    if (email.isNotEmpty) {
      return email;
    }
    final phone = _safeText(user.phoneNumber);
    if (phone.isNotEmpty) {
      return phone;
    }
    return user.uid;
  }

  Future<void> _updateAttendanceDecision({
    required String attendanceDocId,
    required String decision,
    String reason = '',
  }) async {
    final admin = FirebaseAuth.instance.currentUser;
    if (admin == null) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Admin login required.')),
      );
      return;
    }

    final cleanDecision = decision.trim().toUpperCase();
    final cleanReason = reason.trim();

    try {
      await FirebaseFirestore.instance
          .collection('attendance')
          .doc(attendanceDocId)
          .set({
        'adminAttendanceDecision': cleanDecision,
        'adminAttendanceReviewReason': cleanReason,
        'adminAttendanceReviewedAt': FieldValue.serverTimestamp(),
        'adminAttendanceReviewedByUid': admin.uid,
        'adminAttendanceReviewedByName': _currentAdminLabel(),
      }, SetOptions(merge: true));

      if (!mounted) {
        return;
      }
      final action = cleanDecision == 'REJECTED' ? 'reject' : 'accept';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Attendance $action ho gaya.')),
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

  Future<void> _openRejectAttendanceDialog({
    required String attendanceDocId,
  }) async {
    final reasonController = TextEditingController();

    final reason = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Reject Attendance'),
          content: TextField(
            controller: reasonController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Reason',
              hintText: 'Reason likhein...',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, reasonController.text),
              child: const Text('Reject'),
            ),
          ],
        );
      },
    );

    reasonController.dispose();

    if (reason == null) {
      return;
    }

    await _updateAttendanceDecision(
      attendanceDocId: attendanceDocId,
      decision: 'REJECTED',
      reason: reason,
    );
  }

  Future<void> _openEditEmployeeProfileDialog({
    required String uid,
  }) async {
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty) {
      return;
    }

    final userRef =
        FirebaseFirestore.instance.collection('users').doc(cleanUid);
    final snap = await userRef.get();
    final userData = snap.data() ?? <String, dynamic>{};

    final nameController = TextEditingController(
      text: _safeText(userData['name'], fallback: cleanUid),
    );
    final phoneController = TextEditingController(
      text: _safeText(userData['phone']),
    );
    final statusCurrent =
        _safeText(userData['status'], fallback: 'ACTIVE').toUpperCase();
    final roleCurrent =
        _safeText(userData['role'], fallback: 'employee').toLowerCase();

    var selectedStatus = statusCurrent == 'INACTIVE' ? 'INACTIVE' : 'ACTIVE';
    const roles = <String>['employee', 'agent', 'manager', 'hr', 'admin'];
    var selectedRole = roles.contains(roleCurrent) ? roleCurrent : 'employee';

    final payload = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit Employee Profile'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Name'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Phone'),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedRole,
                      decoration: const InputDecoration(labelText: 'Role'),
                      items: roles
                          .map(
                            (item) => DropdownMenuItem<String>(
                              value: item,
                              child: Text(item.toUpperCase()),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedRole = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedStatus,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: const [
                        DropdownMenuItem(
                          value: 'ACTIVE',
                          child: Text('ACTIVE'),
                        ),
                        DropdownMenuItem(
                          value: 'INACTIVE',
                          child: Text('INACTIVE'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedStatus = value;
                        });
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final name = nameController.text.trim();
                    if (name.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Name required hai.')),
                      );
                      return;
                    }
                    Navigator.pop(context, {
                      'name': name,
                      'phone': phoneController.text.trim(),
                      'role': selectedRole,
                      'status': selectedStatus,
                    });
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    phoneController.dispose();

    if (payload == null) {
      return;
    }

    try {
      await userRef.set({
        'name': payload['name'] ?? '',
        'phone': payload['phone'] ?? '',
        'role': payload['role'] ?? 'employee',
        'status': payload['status'] ?? 'ACTIVE',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Employee profile update ho gaya.')),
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

  double? _locationNumber(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      return double.tryParse(value.trim());
    }
    return null;
  }

  Map<String, dynamic> _safeMap(dynamic value) {
    if (value is! Map) {
      return <String, dynamic>{};
    }
    final map = <String, dynamic>{};
    value.forEach((key, val) {
      map[key.toString()] = val;
    });
    return map;
  }

  Map<String, dynamic> _resolveCurrentLocationMap(Map<String, dynamic> data) {
    final routePoints = data['routePoints'];
    if (routePoints is List && routePoints.isNotEmpty) {
      final last = routePoints.last;
      final map = _safeMap(last);
      if (_locationNumber(map['lat']) != null &&
          _locationNumber(map['lng']) != null) {
        return map;
      }
    }

    final isActive = data['isActive'] == true && data['punchOut'] == null;
    final punchInLocation = _safeMap(data['punchInLocation']);
    final punchOutLocation = _safeMap(data['punchOutLocation']);

    if (isActive &&
        _locationNumber(punchInLocation['lat']) != null &&
        _locationNumber(punchInLocation['lng']) != null) {
      return punchInLocation;
    }

    if (_locationNumber(punchOutLocation['lat']) != null &&
        _locationNumber(punchOutLocation['lng']) != null) {
      return punchOutLocation;
    }

    return punchInLocation;
  }

  Future<void> _openMapLocation(double lat, double lng) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Map open nahi ho paya.')),
    );
  }

  void _openCurrentLocationDialog({
    required String employeeName,
    required Map<String, dynamic> attendanceData,
  }) {
    final location = _resolveCurrentLocationMap(attendanceData);
    final lat = _locationNumber(location['lat']);
    final lng = _locationNumber(location['lng']);
    if (lat == null || lng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Current location available nahi hai.')),
      );
      return;
    }
    final accuracy = _locationNumber(location['accuracy']);
    final distanceFromOffice =
        _locationNumber(location['distanceFromOfficeMeters']);
    final source = _safeText(location['source'], fallback: '-');

    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Current Location • $employeeName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Latitude: ${lat.toStringAsFixed(6)}'),
              Text('Longitude: ${lng.toStringAsFixed(6)}'),
              if (accuracy != null)
                Text('Accuracy: ${accuracy.toStringAsFixed(1)} m'),
              if (distanceFromOffice != null)
                Text(
                    'Office Distance: ${distanceFromOffice.toStringAsFixed(1)} m'),
              Text('Source: $source'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            ElevatedButton.icon(
              onPressed: () => _openMapLocation(lat, lng),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Open Map'),
            ),
          ],
        );
      },
    );
  }

  void _openSelfiePreview({
    required String title,
    required String imageUrl,
  }) {
    if (imageUrl.trim().isEmpty) {
      return;
    }
    showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.0,
                    child: AspectRatio(
                      aspectRatio: 3 / 4,
                      child: Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: const Color(0xFFF1F5F9),
                          alignment: Alignment.center,
                          child: const Text(
                            'Selfie load nahi hui.',
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _attendanceSelfieTile({
    required String label,
    required String imageUrl,
  }) {
    final hasUrl = imageUrl.trim().isNotEmpty;
    return SizedBox(
      width: 132,
      child: InkWell(
        onTap: hasUrl
            ? () => _openSelfiePreview(title: label, imageUrl: imageUrl)
            : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFDCE6F5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF334155),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: double.infinity,
                  height: 96,
                  child: hasUrl
                      ? Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            color: const Color(0xFFE2E8F0),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.broken_image_outlined,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        )
                      : Container(
                          color: const Color(0xFFE2E8F0),
                          alignment: Alignment.center,
                          child: const Text(
                            'No image',
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                ),
              ),
              if (hasUrl) ...[
                const SizedBox(height: 5),
                const Text(
                  'Tap to open',
                  style: TextStyle(
                    color: Color(0xFF1D4ED8),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _attendanceTab(Map<String, String> userNames) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('attendance')
          .orderBy('date', descending: true)
          .limit(250)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _error(snapshot.error!);
        }
        if (!snapshot.hasData) {
          return _loading();
        }

        final docs = snapshot.data!.docs.where((doc) {
          final data = doc.data();
          final uid = _safeText(data['uid']);
          final name = _employeeLabel(userNames, uid);
          final date = _safeText(data['date']);
          final mode = _safeText(data['workMode'], fallback: 'OFFICE');
          return _matchesSearch('$uid $name $date $mode');
        }).toList();

        if (docs.isEmpty) {
          return _empty('Attendance submissions yahan dikhengi.');
        }

        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final data = docs[index].data();
            final uid = _safeText(data['uid']);
            final employeeName = _employeeLabel(userNames, uid);
            final date = _dateKeyLabel(_safeText(data['date']));
            final mode = _safeText(data['workMode'], fallback: 'OFFICE');
            final active = data['isActive'] == true && data['punchOut'] == null;
            final status = active
                ? 'ACTIVE'
                : (data['punchOut'] != null ? 'COMPLETED' : 'SUBMITTED');
            final attendanceDecision = _safeText(
              data['adminAttendanceDecision'],
              fallback: 'PENDING',
            ).toUpperCase();
            final decisionBy = _safeText(data['adminAttendanceReviewedByName']);
            final decisionAt = _timeLabel(
              data['adminAttendanceReviewedAt'],
              fallback: '-',
            );
            final punchInSelfieUrl = _safeText(data['punchInSelfieUrl']);
            final punchOutSelfieUrl = _safeText(data['punchOutSelfieUrl']);
            final inDistance = _safeDouble(
              (data['punchInLocation'] as Map?)?['distanceFromOfficeMeters'],
              fallback: -1,
            );

            return _submissionCard(
              icon: Icons.fingerprint_outlined,
              color: const Color(0xFF2563EB),
              title: '$employeeName ($uid)',
              subtitle:
                  'Date: $date | In: ${_timeLabel(data['punchIn'])} | Out: ${_timeLabel(data['punchOut'])}',
              status: status,
              chips: [
                _metaChip('Mode', mode),
                _metaChip(
                  'Mock',
                  data['antiFraudLocationMockDetected'] == true ? 'Yes' : 'No',
                ),
                if (inDistance >= 0)
                  _metaChip('Distance', '${inDistance.toStringAsFixed(0)}m'),
                _metaChip('Decision', attendanceDecision),
                if (decisionBy.isNotEmpty) _metaChip('Reviewed By', decisionBy),
                if (decisionAt != '-') _metaChip('Reviewed At', decisionAt),
              ],
              extra: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _attendanceSelfieTile(
                    label: 'Punch In Selfie',
                    imageUrl: punchInSelfieUrl,
                  ),
                  _attendanceSelfieTile(
                    label: 'Punch Out Selfie',
                    imageUrl: punchOutSelfieUrl,
                  ),
                ],
              ),
              actions: [
                FilledButton.icon(
                  onPressed: () => _updateAttendanceDecision(
                    attendanceDocId: docs[index].id,
                    decision: 'ACCEPTED',
                  ),
                  icon: const Icon(Icons.check_circle_outline, size: 16),
                  label: const Text('Accept'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openRejectAttendanceDialog(
                    attendanceDocId: docs[index].id,
                  ),
                  icon: const Icon(Icons.cancel_outlined, size: 16),
                  label: const Text('Reject'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openEditEmployeeProfileDialog(uid: uid),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit Profile'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openCurrentLocationDialog(
                    employeeName: employeeName,
                    attendanceData: data,
                  ),
                  icon: const Icon(Icons.my_location_rounded, size: 16),
                  label: const Text('Current Location'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _leaveTab(Map<String, String> userNames) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('leave_requests')
          .orderBy('createdAt', descending: true)
          .limit(250)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _error(snapshot.error!);
        }
        if (!snapshot.hasData) {
          return _loading();
        }

        final docs = snapshot.data!.docs.where((doc) {
          final data = doc.data();
          final employeeId = _safeText(data['employeeId']);
          final employee = _employeeLabel(userNames, employeeId);
          final leaveType = _safeText(data['leaveType']);
          final startDate = _safeText(data['startDate']);
          final endDate = _safeText(data['endDate']);
          final status = _safeText(data['status']);
          return _matchesSearch(
            '$employee $employeeId $leaveType $startDate $endDate $status',
          );
        }).toList();

        if (docs.isEmpty) {
          return _empty('Leave requests yahan dikhengi.');
        }

        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final data = docs[index].data();
            final employeeId = _safeText(data['employeeId']);
            final employee = _employeeLabel(userNames, employeeId);
            final type = _safeText(data['leaveType'], fallback: '-');
            final startDate = _safeText(data['startDate'], fallback: '-');
            final endDate = _safeText(data['endDate'], fallback: '-');
            final days = _safeInt(data['days']);
            final status = _safeText(data['status'], fallback: 'PENDING');
            final stage = _safeText(data['approvalStage'], fallback: '-');
            final attachmentCount = _safeInt(data['attachmentCount']);

            return _submissionCard(
              icon: Icons.event_note_outlined,
              color: const Color(0xFF15803D),
              title: '$employee ($employeeId)',
              subtitle:
                  '$type leave | $startDate to $endDate | Submitted: ${_timeLabel(data['createdAt'])}',
              status: status,
              chips: [
                _metaChip('Days', '$days'),
                _metaChip('Stage', stage),
                _metaChip('Docs', '$attachmentCount'),
              ],
            );
          },
        );
      },
    );
  }

  Widget _expenseTab(Map<String, String> userNames) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('expense_claims')
          .orderBy('createdAt', descending: true)
          .limit(250)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _error(snapshot.error!);
        }
        if (!snapshot.hasData) {
          return _loading();
        }

        final docs = snapshot.data!.docs.where((doc) {
          final data = doc.data();
          final employee = _safeText(data['employeeName']);
          final employeeId = _safeText(data['employeeId']);
          final category = _safeText(data['category']);
          final status = _safeText(data['status']);
          final title = _safeText(data['title']);
          return _matchesSearch(
            '$employee $employeeId $category $status $title',
          );
        }).toList();

        if (docs.isEmpty) {
          return _empty('Expense claims yahan dikhengi.');
        }

        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final data = docs[index].data();
            final employeeId = _safeText(data['employeeId']);
            final fallbackEmployee = _employeeLabel(userNames, employeeId);
            final employeeName =
                _safeText(data['employeeName'], fallback: fallbackEmployee);
            final amount = _safeDouble(data['amount']).toStringAsFixed(0);
            final category = _safeText(data['category'], fallback: '-');
            final expenseDate = _safeText(data['expenseDate'], fallback: '-');
            final title = _safeText(data['title'], fallback: '-');
            final status = _safeText(data['status'], fallback: 'PENDING');
            final attachmentCount = _safeInt(data['attachmentCount']);

            return _submissionCard(
              icon: Icons.receipt_long_outlined,
              color: const Color(0xFF7E22CE),
              title: '$employeeName ($employeeId)',
              subtitle: '₹$amount | $category | Date: $expenseDate | $title',
              status: status,
              chips: [
                _metaChip('Docs', '$attachmentCount'),
                _metaChip('Month', _safeText(data['monthKey'], fallback: '-')),
                _metaChip('Submitted', _timeLabel(data['createdAt'])),
              ],
            );
          },
        );
      },
    );
  }

  Widget _correctionTab(Map<String, String> userNames) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('correction_requests')
          .orderBy('createdAt', descending: true)
          .limit(250)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _error(snapshot.error!);
        }
        if (!snapshot.hasData) {
          return _loading();
        }

        final docs = snapshot.data!.docs.where((doc) {
          final data = doc.data();
          final employeeId = _safeText(data['employeeId']);
          final employee = _employeeLabel(userNames, employeeId);
          final attendanceDate = _safeText(data['attendanceDate']);
          final status = _safeText(data['status']);
          return _matchesSearch(
            '$employee $employeeId $attendanceDate $status',
          );
        }).toList();

        if (docs.isEmpty) {
          return _empty('Correction requests yahan dikhengi.');
        }

        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final data = docs[index].data();
            final employeeId = _safeText(data['employeeId']);
            final employee = _employeeLabel(userNames, employeeId);
            final attendanceDate =
                _safeText(data['attendanceDate'], fallback: '-');
            final checkIn = _safeText(data['requestedCheckIn'], fallback: '-');
            final checkOut =
                _safeText(data['requestedCheckOut'], fallback: '-');
            final status = _safeText(data['status'], fallback: 'PENDING');

            return _submissionCard(
              icon: Icons.rule_folder_outlined,
              color: const Color(0xFFB45309),
              title: '$employee ($employeeId)',
              subtitle: 'Date: $attendanceDate | In: $checkIn | Out: $checkOut',
              status: status,
              chips: [
                _metaChip('Reason', _safeText(data['reason'], fallback: '-')),
                _metaChip('Submitted', _timeLabel(data['createdAt'])),
              ],
            );
          },
        );
      },
    );
  }

  Widget _timesheetTab(Map<String, String> userNames) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('timesheets')
          .orderBy('submittedAt', descending: true)
          .limit(250)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _error(snapshot.error!);
        }
        if (!snapshot.hasData) {
          return _loading();
        }

        final docs = snapshot.data!.docs.where((doc) {
          final data = doc.data();
          final employeeName = _safeText(data['employeeName']);
          final employeeId = _safeText(data['employeeId']);
          final date = _safeText(data['date']);
          final status = _safeText(data['status']);
          return _matchesSearch(
            '$employeeName $employeeId $date $status',
          );
        }).toList();

        if (docs.isEmpty) {
          return _empty('Timesheet submissions yahan dikhengi.');
        }

        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final data = docs[index].data();
            final employeeId = _safeText(data['employeeId']);
            final fallbackEmployee = _employeeLabel(userNames, employeeId);
            final employeeName =
                _safeText(data['employeeName'], fallback: fallbackEmployee);
            final date = _safeText(data['date'], fallback: '-');
            final status = _safeText(data['status'], fallback: 'SUBMITTED');
            final totalHours =
                _safeDouble(data['totalHours']).toStringAsFixed(1);
            final entryCount = _safeInt(data['entryCount']);
            final projectCount = _safeInt(data['projectCount']);

            return _submissionCard(
              icon: Icons.assessment_outlined,
              color: const Color(0xFF7C3AED),
              title: '$employeeName ($employeeId)',
              subtitle: 'Date: $date | Total Hours: $totalHours',
              status: status,
              chips: [
                _metaChip('Entries', '$entryCount'),
                _metaChip('Projects', '$projectCount'),
                _metaChip('Submitted', _timeLabel(data['submittedAt'])),
              ],
            );
          },
        );
      },
    );
  }

  Widget _advanceTab(Map<String, String> userNames) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('salary_advance_requests')
          .orderBy('createdAt', descending: true)
          .limit(250)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _error(snapshot.error!);
        }
        if (!snapshot.hasData) {
          return _loading();
        }

        final docs = snapshot.data!.docs.where((doc) {
          final data = doc.data();
          final employeeName = _safeText(data['employeeName']);
          final employeeId = _safeText(data['employeeId']);
          final status = _safeText(data['status']);
          final monthKey = _safeText(data['monthKey']);
          return _matchesSearch(
            '$employeeName $employeeId $status $monthKey',
          );
        }).toList();

        if (docs.isEmpty) {
          return _empty('Salary advance requests yahan dikhengi.');
        }

        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final data = docs[index].data();
            final employeeId = _safeText(data['employeeId']);
            final fallbackEmployee = _employeeLabel(userNames, employeeId);
            final employeeName =
                _safeText(data['employeeName'], fallback: fallbackEmployee);
            final status = _safeText(data['status'], fallback: 'PENDING');
            final amount = _safeDouble(data['amount']).toStringAsFixed(0);
            final monthKey = _safeText(data['monthKey'], fallback: '-');

            return _submissionCard(
              icon: Icons.account_balance_wallet_outlined,
              color: const Color(0xFF1E40AF),
              title: '$employeeName ($employeeId)',
              subtitle: 'Advance: ₹$amount | Month: $monthKey',
              status: status,
              chips: [
                _metaChip('Reason', _safeText(data['reason'], fallback: '-')),
                _metaChip('Submitted', _timeLabel(data['createdAt'])),
              ],
            );
          },
        );
      },
    );
  }

  Widget _body() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _error(snapshot.error!);
        }
        if (!snapshot.hasData) {
          return _loading();
        }

        final userNames = _userNameMap(snapshot.data!);

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Search employee / id / status',
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _attendanceTab(userNames),
                  _leaveTab(userNames),
                  _expenseTab(userNames),
                  _correctionTab(userNames),
                  _timesheetTab(userNames),
                  _advanceTab(userNames),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Employee Submissions'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Attendance'),
              Tab(text: 'Leave'),
              Tab(text: 'Expense'),
              Tab(text: 'Correction'),
              Tab(text: 'Timesheet'),
              Tab(text: 'Advance'),
            ],
          ),
        ),
        body: _body(),
      ),
    );
  }
}
