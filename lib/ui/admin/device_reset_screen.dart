import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../services/device_binding_service.dart';

class DeviceResetScreen extends StatefulWidget {
  const DeviceResetScreen({super.key});

  @override
  State<DeviceResetScreen> createState() => _DeviceResetScreenState();
}

class _DeviceResetScreenState extends State<DeviceResetScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _processingUserIds = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _normalize(dynamic value) {
    return (value is String ? value : '').trim();
  }

  String _dateTimeLabel(dynamic value) {
    DateTime? date;

    if (value is Timestamp) {
      date = value.toDate();
    } else if (value is DateTime) {
      date = value;
    }

    if (date == null) {
      return '-';
    }

    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final h = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
  }

  String _maskDeviceId(String raw) {
    final value = raw.trim();
    if (value.isEmpty) {
      return '-';
    }
    if (value.length <= 12) {
      return value;
    }
    return '${value.substring(0, 8)}...${value.substring(value.length - 4)}';
  }

  bool _matchesSearch({
    required String query,
    required String userId,
    required Map<String, dynamic> data,
    required Map<String, dynamic> security,
  }) {
    if (query.isEmpty) {
      return true;
    }

    final haystack = [
      userId,
      _normalize(data['name']),
      _normalize(data['email']),
      _normalize(data['role']),
      _normalize(data['phone']),
      _normalize(security['boundPlatform']),
      _normalize(security['boundDeviceId']),
    ].join(' ').toLowerCase();

    return haystack.contains(query);
  }

  Future<void> _resetUserDevice({
    required String userId,
    required String displayName,
  }) async {
    final reasonController = TextEditingController();

    final reason = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Reset Trusted Device'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$displayName ka trusted device reset karna hai?'),
              const SizedBox(height: 10),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, reasonController.text),
              child: const Text('Reset'),
            ),
          ],
        );
      },
    );

    if (reason == null) {
      return;
    }

    setState(() {
      _processingUserIds.add(userId);
    });

    try {
      await DeviceBindingService.adminResetUserDeviceBinding(
        userId: userId,
        reason: reason,
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$displayName ka device binding reset ho gaya.'),
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _processingUserIds.remove(userId);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;

    return FutureBuilder<String>(
      future: DeviceBindingService.fetchMyRole(),
      builder: (context, roleSnapshot) {
        if (roleSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (roleSnapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Admin Device Reset')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  roleSnapshot.error.toString().replaceFirst('Exception: ', ''),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        if ((roleSnapshot.data ?? 'employee') != 'admin') {
          return Scaffold(
            appBar: AppBar(title: const Text('Admin Device Reset')),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('Device reset screen sirf admin ke liye hai.'),
              ),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Admin Device Reset')),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Trusted Device Unblock',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'User ka trusted device reset karne ke baad next login par naya device bind ho jayega.',
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _searchController,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Search user (name/email/uid)',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.search),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: FirebaseFirestore.instance
                        .collection('users')
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Center(child: Text('Error: ${snapshot.error}'));
                      }

                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final query = _searchController.text.trim().toLowerCase();
                      final docs = snapshot.data!.docs.where((doc) {
                        if (doc.id == currentUserId) {
                          return false;
                        }

                        final data = doc.data();
                        final security = data['security'] is Map
                            ? Map<String, dynamic>.from(
                                data['security'] as Map<dynamic, dynamic>,
                              )
                            : <String, dynamic>{};

                        return _matchesSearch(
                          query: query,
                          userId: doc.id,
                          data: data,
                          security: security,
                        );
                      }).toList();

                      docs.sort((a, b) {
                        final an = _normalize(a.data()['name']);
                        final bn = _normalize(b.data()['name']);
                        if (an.isEmpty && bn.isEmpty) {
                          return a.id.compareTo(b.id);
                        }
                        if (an.isEmpty) {
                          return 1;
                        }
                        if (bn.isEmpty) {
                          return -1;
                        }
                        return an.toLowerCase().compareTo(bn.toLowerCase());
                      });

                      if (docs.isEmpty) {
                        return const Center(
                          child: Text('Koi user record match nahi hua.'),
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        itemCount: docs.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final doc = docs[index];
                          final data = doc.data();
                          final security = data['security'] is Map
                              ? Map<String, dynamic>.from(
                                  data['security'] as Map<dynamic, dynamic>,
                                )
                              : <String, dynamic>{};

                          final name = _normalize(data['name']);
                          final email = _normalize(data['email']);
                          final role = _normalize(data['role']).toUpperCase();
                          final boundDeviceId =
                              _normalize(security['boundDeviceId']);
                          final boundPlatform =
                              _normalize(security['boundPlatform']);
                          final resetReason =
                              _normalize(security['resetReason']);
                          final hasBinding = boundDeviceId.isNotEmpty;
                          final processing =
                              _processingUserIds.contains(doc.id);

                          final displayName = name.isNotEmpty
                              ? name
                              : (email.isNotEmpty ? email : doc.id);

                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text('UID: ${doc.id}'),
                                  Text('Email: ${email.isEmpty ? '-' : email}'),
                                  Text('Role: ${role.isEmpty ? '-' : role}'),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Trusted Device: ${hasBinding ? 'BOUND' : 'NOT BOUND'}',
                                    style: TextStyle(
                                      color: hasBinding
                                          ? Colors.green
                                          : Colors.orange,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    'Device ID: ${_maskDeviceId(boundDeviceId)}',
                                  ),
                                  Text(
                                    'Platform: ${boundPlatform.isEmpty ? '-' : boundPlatform}',
                                  ),
                                  Text(
                                    'Bound At: ${_dateTimeLabel(security['boundAt'])}',
                                  ),
                                  Text(
                                    'Last Seen: ${_dateTimeLabel(security['lastSeenAt'])}',
                                  ),
                                  Text(
                                    'Last Reset: ${_dateTimeLabel(security['resetAt'])}',
                                  ),
                                  if (resetReason.isNotEmpty)
                                    Text('Last Reset Reason: $resetReason'),
                                  const SizedBox(height: 10),
                                  SizedBox(
                                    width: double.infinity,
                                    child: OutlinedButton.icon(
                                      onPressed: processing
                                          ? null
                                          : () => _resetUserDevice(
                                                userId: doc.id,
                                                displayName: displayName,
                                              ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.red,
                                      ),
                                      icon: processing
                                          ? const SizedBox(
                                              height: 16,
                                              width: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(Icons.phonelink_erase),
                                      label: Text(
                                        processing
                                            ? 'Resetting...'
                                            : 'Reset Trusted Device',
                                      ),
                                    ),
                                  ),
                                ],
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
      },
    );
  }
}
