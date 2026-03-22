import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../role_router.dart';
import '../../services/engagement_content_service.dart';
import 'audit_logs_screen.dart';
import 'branch_management_screen.dart';
import 'correction_approval_screen.dart';
import 'device_reset_screen.dart';
import 'employee_management.dart';
import 'employee_submissions_screen.dart';
import 'expense_approval_screen.dart';
import 'field_route_proof_screen.dart';
import 'fraud_audit_screen.dart';
import 'holiday_calendar_screen.dart';
import 'leave_approval_screen.dart';
import 'reports_screen.dart';
import 'salary_advance_approval_screen.dart';
import 'salary_settlement_screen.dart';
import 'shift_roster_screen.dart';
import 'timesheet_utilization_screen.dart';
import 'crm_project_config_screen.dart';
import '../crm/calling_crm_screen.dart';
import '../ai_calling/ai_calling_agent_screen.dart';
import '../ai_calling/ai_calling_agent_submissions_screen.dart';
import '../shared/announcement_training_screen.dart';

class _AdminFeatureItem {
  final String title;
  final String subtitle;
  final String category;
  final IconData icon;
  final Color color;
  final Widget page;

  const _AdminFeatureItem({
    required this.title,
    required this.subtitle,
    required this.category,
    required this.icon,
    required this.color,
    required this.page,
  });
}

class _AdminDrawerSection {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<_AdminFeatureItem> items;

  const _AdminDrawerSection({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.items,
  });
}

class _AgentLeadStat {
  final String uid;
  final String name;
  final String phone;
  final String role;
  final String status;
  final int assignedLeads;
  final int newLeads;
  final int inProgressLeads;
  final int connectedLeads;
  final int noAnswerLeads;
  final int callbackLeads;
  final int followUpLeads;
  final int closedWonLeads;
  final int closedLostLeads;
  final int dueFollowUps;
  final int highPriorityLeads;
  final Map<String, dynamic> userData;

  const _AgentLeadStat({
    required this.uid,
    required this.name,
    required this.phone,
    required this.role,
    required this.status,
    required this.assignedLeads,
    required this.newLeads,
    required this.inProgressLeads,
    required this.connectedLeads,
    required this.noAnswerLeads,
    required this.callbackLeads,
    required this.followUpLeads,
    required this.closedWonLeads,
    required this.closedLostLeads,
    required this.dueFollowUps,
    required this.highPriorityLeads,
    required this.userData,
  });
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  static const bool _showEmployeeDashboardData = false;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _employeeDashboardSearchController =
      TextEditingController();
  static const String _crmSettingsCollection = 'crm_settings';
  static const String _interaktPreObSettingsDoc = 'interakt_pre_ob';
  static const String _defaultInteraktApiKey =
      'S2dfbzRVeDdWd1dQTzBCU0t4SVpZR01VLTktYldsREY0MmVwWEF5c2dTWTo=';
  static const String _defaultInteraktTemplateName =
      'call_not_received_riminder';
  static const String _defaultInteraktLanguageCode = 'en';
  static const String _defaultInteraktEndpoint =
      'https://api.interakt.ai/v1/public/message/';
  static const List<String> _agentEditableRoles = <String>[
    'employee',
    'agent',
    'manager',
    'hr',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    _employeeDashboardSearchController.dispose();
    super.dispose();
  }

  String _todayKey() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  void _open(BuildContext context, Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
  }

  void _openFromDrawer(Widget page) {
    Navigator.of(context).pop();
    _open(context, page);
  }

  Future<void> _logout() async {
    try {
      await FirebaseAuth.instance.signOut();
      if (!mounted) {
        return;
      }
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RoleRouter()),
        (_) => false,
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

  Future<void> _openEditMyProfileDialog() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Login required.')),
      );
      return;
    }

    try {
      final userRef =
          FirebaseFirestore.instance.collection('users').doc(currentUser.uid);
      final snap = await userRef.get();
      final data = snap.data() ?? <String, dynamic>{};

      final nameController = TextEditingController(
        text: _safeText(
          data['name'],
          fallback: _safeText(
            currentUser.displayName,
            fallback: currentUser.uid,
          ),
        ),
      );
      final phoneController = TextEditingController(
        text: _safeText(
          data['phone'],
          fallback: _safeText(currentUser.phoneNumber),
        ),
      );
      final emailText = _safeText(
        data['email'],
        fallback: _safeText(currentUser.email, fallback: '-'),
      );
      final roleText = _safeText(data['role'], fallback: 'admin').toUpperCase();

      final payload = await showDialog<Map<String, String>>(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('Edit My Profile'),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 420,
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
                    TextField(
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: 'Email',
                        hintText: emailText,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: 'Role',
                        hintText: roleText,
                      ),
                    ),
                  ],
                ),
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
                  Navigator.pop(context, <String, String>{
                    'name': name,
                    'phone': phoneController.text.trim(),
                  });
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      );

      nameController.dispose();
      phoneController.dispose();

      if (payload == null) {
        return;
      }

      await userRef.set({
        'name': _safeText(payload['name']),
        'phone': _safeText(payload['phone']),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (_safeText(payload['name']).isNotEmpty) {
        await currentUser.updateDisplayName(_safeText(payload['name']));
      }

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('My profile updated successfully.')),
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

  String get _query => _searchController.text.trim().toLowerCase();

  bool _matchesQuery(_AdminFeatureItem item) {
    if (_query.isEmpty) {
      return true;
    }

    final haystack =
        '${item.title} ${item.subtitle} ${item.category}'.toLowerCase();
    return haystack.contains(_query);
  }

  List<_AdminFeatureItem> _filterFeatures(List<_AdminFeatureItem> items) {
    return items.where(_matchesQuery).toList();
  }

  String _greetingLabel() {
    final hour = DateTime.now().hour;
    if (hour < 12) {
      return 'Good Morning';
    }
    if (hour < 17) {
      return 'Good Afternoon';
    }
    return 'Good Evening';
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

  Stream<int> _aiCallingUnreadCountStream() {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) {
      return Stream<int>.value(0);
    }
    return FirebaseFirestore.instance
        .collection('user_notifications')
        .where('userId', isEqualTo: uid)
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((snapshot) {
      var count = 0;
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final type = _safeText(data['type']).toUpperCase();
        final payload = data['data'];
        final screen =
            payload is Map ? _safeText(payload['screen']).toUpperCase() : '';
        if (type == 'AI_CALLING_AGENT_DATA' || screen == 'AI_CALLING_AGENT') {
          count += 1;
        }
      }
      return count;
    });
  }

  Widget _aiCallingSubmissionAction() {
    return StreamBuilder<int>(
      stream: _aiCallingUnreadCountStream(),
      builder: (context, snapshot) {
        final unreadCount = snapshot.data ?? 0;
        return IconButton(
          tooltip: unreadCount > 0
              ? 'AI Calling Submissions ($unreadCount new)'
              : 'AI Calling Submissions',
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(Icons.fact_check_outlined),
              if (unreadCount > 0)
                Positioned(
                  right: -8,
                  top: -8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFF0F172A)),
                    ),
                    child: Text(
                      unreadCount > 99 ? '99+' : '$unreadCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          onPressed: () =>
              _open(context, const AiCallingAgentSubmissionsScreen()),
        );
      },
    );
  }

  DateTime? _safeDateTime(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    if (value is String) {
      return DateTime.tryParse(value.trim());
    }
    return null;
  }

  String _normalizeCrmLeadStatus(dynamic raw) {
    final status =
        _safeText(raw, fallback: 'NEW').toUpperCase().replaceAll(' ', '_');
    const allowed = <String>{
      'NEW',
      'IN_PROGRESS',
      'CONNECTED',
      'NO_ANSWER',
      'CALLBACK',
      'FOLLOW_UP',
      'CLOSED_WON',
      'CLOSED_LOST',
    };
    if (allowed.contains(status)) {
      return status;
    }
    return 'NEW';
  }

  bool _isAdminLikeRole(String roleRaw) {
    final role = roleRaw.trim().toLowerCase();
    return role == 'admin' || role == 'employer' || role == 'owner';
  }

  Future<void> _syncAgentNameToLeads({
    required String uid,
    required String name,
  }) async {
    final targetName = name.trim();
    if (uid.trim().isEmpty || targetName.isEmpty) {
      return;
    }

    final query = await FirebaseFirestore.instance
        .collection('crm_leads')
        .where('assignedTo', isEqualTo: uid.trim())
        .get();
    if (query.docs.isEmpty) {
      return;
    }

    var batch = FirebaseFirestore.instance.batch();
    var opCount = 0;

    for (final doc in query.docs) {
      batch.set(
        doc.reference,
        {
          'assignedToName': targetName,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      opCount += 1;

      if (opCount >= 350) {
        await batch.commit();
        batch = FirebaseFirestore.instance.batch();
        opCount = 0;
      }
    }

    if (opCount > 0) {
      await batch.commit();
    }
  }

  Future<void> _openEditAgentDialog({
    required String uid,
    required Map<String, dynamic> userData,
  }) async {
    final nameController = TextEditingController(
      text: _safeText(userData['name'], fallback: uid),
    );
    final phoneController = TextEditingController(
      text: _safeText(userData['phone']),
    );
    final currentRole =
        _safeText(userData['role'], fallback: 'agent').toLowerCase();
    final currentStatus =
        _safeText(userData['status'], fallback: 'ACTIVE').toUpperCase();
    var selectedRole =
        _agentEditableRoles.contains(currentRole) ? currentRole : 'agent';
    var selectedStatus = currentStatus == 'INACTIVE' ? 'INACTIVE' : 'ACTIVE';

    final payload = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit Agent Data'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration:
                          const InputDecoration(labelText: 'Agent Name'),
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
                      items: _agentEditableRoles
                          .map(
                            (role) => DropdownMenuItem<String>(
                              value: role,
                              child: Text(role.toUpperCase()),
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
                        const SnackBar(
                          content: Text('Agent name required hai.'),
                        ),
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
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'name': payload['name'] ?? '',
        'phone': payload['phone'] ?? '',
        'role': payload['role'] ?? 'agent',
        'status': payload['status'] ?? 'ACTIVE',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await _syncAgentNameToLeads(
        uid: uid,
        name: payload['name'] ?? '',
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Agent data update ho gaya.'),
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

  Future<void> _openPreObTemplateSettingsDialog() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Admin login required.')),
      );
      return;
    }

    try {
      final settingsSnap = await FirebaseFirestore.instance
          .collection(_crmSettingsCollection)
          .doc(_interaktPreObSettingsDoc)
          .get();
      final settings = settingsSnap.data() ?? <String, dynamic>{};

      final userSnap = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();
      final userData = userSnap.data() ?? <String, dynamic>{};

      final globalApiKey = _safeText(
        settings['interaktApiKey'],
        fallback: _safeText(settings['interaktSecretKey']),
      );
      final adminApiKey = _safeText(
        userData['interaktApiKey'],
        fallback: _safeText(userData['interaktSecretKey']),
      );
      final resolvedApiKey = _safeText(
        globalApiKey,
        fallback: _safeText(
          adminApiKey,
          fallback: _defaultInteraktApiKey,
        ),
      );
      final resolvedTemplateName = _safeText(
        settings['interaktPreObTemplateName'],
        fallback: _safeText(
          settings['interaktTemplateName'],
          fallback: _safeText(
            userData['interaktPreObTemplateName'],
            fallback: _safeText(
              userData['interaktTemplateName'],
              fallback: _defaultInteraktTemplateName,
            ),
          ),
        ),
      );
      final resolvedLanguageCode = _safeText(
        settings['interaktTemplateLanguageCode'],
        fallback: _safeText(
          settings['interaktLanguageCode'],
          fallback: _safeText(
            userData['interaktTemplateLanguageCode'],
            fallback: _safeText(
              userData['interaktLanguageCode'],
              fallback: _defaultInteraktLanguageCode,
            ),
          ),
        ),
      );
      final resolvedEndpoint = _safeText(
        settings['interaktApiEndpoint'],
        fallback: _safeText(
          settings['interaktMessageApiEndpoint'],
          fallback: _safeText(
            userData['interaktApiEndpoint'],
            fallback: _safeText(
              userData['interaktMessageApiEndpoint'],
              fallback: _defaultInteraktEndpoint,
            ),
          ),
        ),
      );

      if (resolvedApiKey.isNotEmpty) {
        if (globalApiKey.isEmpty) {
          await FirebaseFirestore.instance
              .collection(_crmSettingsCollection)
              .doc(_interaktPreObSettingsDoc)
              .set({
            'interaktApiKey': resolvedApiKey,
            'interaktSecretKey': resolvedApiKey,
            'interaktPreObTemplateName': resolvedTemplateName,
            'interaktTemplateName': resolvedTemplateName,
            'interaktTemplateLanguageCode': resolvedLanguageCode,
            'interaktLanguageCode': resolvedLanguageCode,
            'interaktApiEndpoint': resolvedEndpoint,
            'interaktMessageApiEndpoint': resolvedEndpoint,
            'updatedByUid': currentUser.uid,
            'updatedByEmail': _safeText(currentUser.email),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }

        if (adminApiKey.isEmpty) {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .set({
            'interaktApiKey': resolvedApiKey,
            'interaktSecretKey': resolvedApiKey,
            'interaktPreObTemplateName': resolvedTemplateName,
            'interaktTemplateName': resolvedTemplateName,
            'interaktTemplateLanguageCode': resolvedLanguageCode,
            'interaktLanguageCode': resolvedLanguageCode,
            'interaktApiEndpoint': resolvedEndpoint,
            'interaktMessageApiEndpoint': resolvedEndpoint,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }

      final apiKeyController = TextEditingController(
        text: resolvedApiKey,
      );
      final templateController = TextEditingController(
        text: resolvedTemplateName,
      );
      final languageController = TextEditingController(
        text: resolvedLanguageCode,
      );
      final endpointController = TextEditingController(
        text: resolvedEndpoint,
      );

      final payload = await showDialog<Map<String, String>>(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('PRE OB WhatsApp Template (Admin)'),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 460,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Ye setting PRE OB WhatsApp send ke liye global default rahegi.',
                        style: TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: templateController,
                      decoration: const InputDecoration(
                        labelText: 'Interakt PRE OB Template Name',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: languageController,
                      decoration: const InputDecoration(
                        labelText: 'Template Language Code',
                        hintText: 'en',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: endpointController,
                      decoration: const InputDecoration(
                        labelText: 'Interakt Message API Endpoint',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: apiKeyController,
                      decoration: const InputDecoration(
                        labelText: 'Interakt API Key (optional)',
                      ),
                      minLines: 1,
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  final templateName = templateController.text.trim();
                  if (templateName.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Template name required hai.'),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(context, <String, String>{
                    'interaktApiKey': apiKeyController.text.trim(),
                    'interaktPreObTemplateName': templateName,
                    'interaktTemplateLanguageCode':
                        languageController.text.trim(),
                    'interaktApiEndpoint': endpointController.text.trim(),
                  });
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      );

      apiKeyController.dispose();
      templateController.dispose();
      languageController.dispose();
      endpointController.dispose();

      if (payload == null) {
        return;
      }

      final apiKey = _safeText(payload['interaktApiKey']);
      final templateName =
          _safeText(payload['interaktPreObTemplateName'], fallback: '');
      final languageCode = _safeText(
        payload['interaktTemplateLanguageCode'],
        fallback: _defaultInteraktLanguageCode,
      );
      final endpoint = _safeText(
        payload['interaktApiEndpoint'],
        fallback: _defaultInteraktEndpoint,
      );

      await FirebaseFirestore.instance
          .collection(_crmSettingsCollection)
          .doc(_interaktPreObSettingsDoc)
          .set({
        'interaktApiKey': apiKey,
        'interaktSecretKey': apiKey,
        'interaktPreObTemplateName': templateName,
        'interaktTemplateName': templateName,
        'interaktTemplateLanguageCode': languageCode,
        'interaktLanguageCode': languageCode,
        'interaktApiEndpoint': endpoint,
        'interaktMessageApiEndpoint': endpoint,
        'updatedByUid': currentUser.uid,
        'updatedByEmail': _safeText(currentUser.email),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .set({
        'interaktApiKey': apiKey,
        'interaktSecretKey': apiKey,
        'interaktPreObTemplateName': templateName,
        'interaktTemplateName': templateName,
        'interaktTemplateLanguageCode': languageCode,
        'interaktLanguageCode': languageCode,
        'interaktApiEndpoint': endpoint,
        'interaktMessageApiEndpoint': endpoint,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'PRE OB template settings update ho gayi. CRM refresh karke use karein.',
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

  Widget _surfacePanel({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(10),
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCE6F5)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D0F172A),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }

  Widget _metricCard({
    required String label,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      constraints: const BoxConstraints(minWidth: 150),
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFE2E8F0),
                    fontSize: 10,
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    color: color,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pendingTile({
    required String label,
    required Stream<QuerySnapshot<Map<String, dynamic>>> stream,
    required Color color,
    required IconData icon,
  }) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        final count = snapshot.data?.docs.length ?? 0;

        return Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF334155),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _heroCard() {
    final todayKey = _todayKey();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (context, userSnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('attendance')
              .where('date', isEqualTo: todayKey)
              .snapshots(),
          builder: (context, attendanceSnapshot) {
            final users = userSnapshot.data?.docs ??
                const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
            final attendance = attendanceSnapshot.data?.docs ??
                const <QueryDocumentSnapshot<Map<String, dynamic>>>[];

            final workforce = users.where((doc) {
              final role = _safeText(
                doc.data()['role'],
                fallback: 'employee',
              ).toLowerCase();
              return role != 'admin';
            }).length;

            var onDuty = 0;
            var riskFlags = 0;
            final presentUsers = <String>{};

            for (final doc in attendance) {
              final data = doc.data();
              final uid = _safeText(data['uid']);
              if (uid.isNotEmpty && data['punchIn'] != null) {
                presentUsers.add(uid);
              }

              if (data['isActive'] == true && data['punchOut'] == null) {
                onDuty += 1;
              }

              if (data['antiFraudLocationMockDetected'] == true) {
                riskFlags += 1;
              }
            }

            final presentToday = presentUsers.length;

            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0F172A), Color(0xFF1D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1A0F172A),
                    blurRadius: 12,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Admin Command Center',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_greetingLabel()} | Today: $todayKey | Live compliance and operations',
                    style: const TextStyle(
                      color: Color(0xFFDDE7FF),
                      fontWeight: FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _metricCard(
                        label: 'Workforce',
                        value: '$workforce',
                        color: const Color(0xFF1D4ED8),
                        icon: Icons.groups_2_outlined,
                      ),
                      _metricCard(
                        label: 'Present Today',
                        value: '$presentToday',
                        color: const Color(0xFF15803D),
                        icon: Icons.how_to_reg_outlined,
                      ),
                      _metricCard(
                        label: 'On Duty',
                        value: '$onDuty',
                        color: const Color(0xFF0F766E),
                        icon: Icons.timelapse_outlined,
                      ),
                      _metricCard(
                        label: 'Risk Flags',
                        value: '$riskFlags',
                        color: const Color(0xFFB91C1C),
                        icon: Icons.warning_amber_outlined,
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _announcementPreviewCard() {
    return StreamBuilder<List<EngagementBanner>>(
      stream: EngagementContentService.bannersStream(),
      builder: (context, snapshot) {
        final now = DateTime.now();
        final allItems = snapshot.data ?? const <EngagementBanner>[];
        final visible = allItems
            .where((item) =>
                EngagementContentService.isBannerVisibleNow(item, now: now))
            .toList();
        final latest = visible.isNotEmpty ? visible.first : null;

        return _surfacePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.campaign_outlined,
                    color: Color(0xFF1D4ED8),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Notifications, Offers & Announcements',
                      style: TextStyle(
                        color: Color(0xFF0F172A),
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _open(
                      context,
                      const AnnouncementTrainingScreen(canManage: true),
                    ),
                    icon: const Icon(Icons.school_outlined, size: 16),
                    label: const Text('Open'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (snapshot.hasError)
                const Text(
                  'Announcements load failed.',
                  style: TextStyle(
                    color: Color(0xFFB91C1C),
                    fontWeight: FontWeight.w600,
                  ),
                )
              else if (latest == null)
                const Text(
                  'Abhi koi active announcement/offer available nahi hai.',
                  style: TextStyle(
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w600,
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFDCE6F5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              latest.title,
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE2E8F0),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              latest.type,
                              style: const TextStyle(
                                color: Color(0xFF334155),
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        latest.message,
                        style: const TextStyle(
                          color: Color(0xFF334155),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionHeader(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          subtitle,
          style: const TextStyle(
            color: Color(0xFF64748B),
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _featureGrid(BuildContext context, List<_AdminFeatureItem> items) {
    final width = MediaQuery.of(context).size.width;
    final crossAxisCount = width >= 1500
        ? 5
        : width >= 1200
            ? 4
            : width >= 900
                ? 3
                : width >= 600
                    ? 2
                    : 1;
    final compactAspectRatio = width >= 1500
        ? 2.95
        : width >= 1200
            ? 2.6
            : width >= 900
                ? 2.2
                : width >= 600
                    ? 1.95
                    : 1.7;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: compactAspectRatio,
      ),
      itemBuilder: (context, index) {
        final item = items[index];
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _open(context, item.page),
            borderRadius: BorderRadius.circular(12),
            child: Ink(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0D0F172A),
                    blurRadius: 7,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: item.color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(item.icon, color: item.color, size: 17),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            item.category,
                            style: const TextStyle(
                              color: Color(0xFF475569),
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      maxLines: width >= 900 ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Row(
                      children: [
                        Text(
                          'Open',
                          style: TextStyle(
                            color: Color(0xFF1D4ED8),
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 15,
                          color: Color(0xFF1D4ED8),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _searchCard(List<_AdminFeatureItem> allFeatures) {
    final filtered = _filterFeatures(allFeatures);
    final byCategory = <String, int>{};

    for (final item in filtered) {
      byCategory[item.category] = (byCategory[item.category] ?? 0) + 1;
    }

    final sortedCategoryEntries = byCategory.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return _surfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            'Feature Launcher',
            'Search any admin feature quickly',
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search feature by name',
              filled: true,
              fillColor: const Color(0xFFF8FAFF),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFDBEAFE),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Matches: ${filtered.length}',
                  style: const TextStyle(
                    color: Color(0xFF1E3A8A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ...sortedCategoryEntries.map(
                (entry) => Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${entry.key}: ${entry.value}',
                    style: const TextStyle(
                      color: Color(0xFF475569),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _crmBuilderLaunchCard(BuildContext context) {
    return _surfacePanel(
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFDBEAFE),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.tune_rounded,
              color: Color(0xFF1E40AF),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CRM Builder',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Project, chips, filters aur upload headers yahin configure karein.',
                  style: TextStyle(
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton.icon(
            onPressed: () => _open(context, const CrmProjectConfigScreen()),
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: const Text('Open'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1E40AF),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }

  Widget _agentLeadAssignmentCard() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (context, usersSnapshot) {
        final userDocs = usersSnapshot.data?.docs ??
            const <QueryDocumentSnapshot<Map<String, dynamic>>>[];

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream:
              FirebaseFirestore.instance.collection('crm_leads').snapshots(),
          builder: (context, leadsSnapshot) {
            final usersLoadError = usersSnapshot.hasError;
            final leadsLoadError = leadsSnapshot.hasError;
            final usersLoading =
                usersSnapshot.connectionState == ConnectionState.waiting &&
                    !usersSnapshot.hasData;
            final leadsLoading =
                leadsSnapshot.connectionState == ConnectionState.waiting &&
                    !leadsSnapshot.hasData;

            final leadDocs = leadsSnapshot.data?.docs ??
                const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
            final now = DateTime.now();

            Map<String, int> emptyMetrics() {
              return <String, int>{
                'TOTAL': 0,
                'NEW': 0,
                'IN_PROGRESS': 0,
                'CONNECTED': 0,
                'NO_ANSWER': 0,
                'CALLBACK': 0,
                'FOLLOW_UP': 0,
                'CLOSED_WON': 0,
                'CLOSED_LOST': 0,
                'DUE_FOLLOW_UP': 0,
                'HIGH_PRIORITY': 0,
              };
            }

            final leadMetricsByUid = <String, Map<String, int>>{};
            var unassignedLeads = 0;

            for (final lead in leadDocs) {
              final data = lead.data();
              final assignedTo = _safeText(data['assignedTo']);
              if (assignedTo.isEmpty) {
                unassignedLeads += 1;
                continue;
              }

              final metrics = leadMetricsByUid.putIfAbsent(
                assignedTo,
                emptyMetrics,
              );
              final status = _normalizeCrmLeadStatus(data['status']);
              final priority =
                  _safeText(data['priority'], fallback: 'MEDIUM').toUpperCase();
              final nextFollowUpAt = _safeDateTime(data['nextFollowUpAt']);
              final isClosed =
                  status == 'CLOSED_WON' || status == 'CLOSED_LOST';

              metrics['TOTAL'] = (metrics['TOTAL'] ?? 0) + 1;
              metrics[status] = (metrics[status] ?? 0) + 1;
              if (priority == 'HIGH') {
                metrics['HIGH_PRIORITY'] = (metrics['HIGH_PRIORITY'] ?? 0) + 1;
              }
              if (nextFollowUpAt != null &&
                  !nextFollowUpAt.isAfter(now) &&
                  !isClosed) {
                metrics['DUE_FOLLOW_UP'] = (metrics['DUE_FOLLOW_UP'] ?? 0) + 1;
              }
            }

            final stats = <_AgentLeadStat>[];
            final knownUserIds = <String>{};
            for (final userDoc in userDocs) {
              final uid = userDoc.id;
              final data = userDoc.data();
              final role = _safeText(data['role'], fallback: 'employee');
              final roleLower = role.toLowerCase();

              if (_isAdminLikeRole(role)) {
                continue;
              }

              if (!_agentEditableRoles.contains(roleLower)) {
                continue;
              }

              knownUserIds.add(uid);
              final metrics = leadMetricsByUid[uid] ?? emptyMetrics();

              stats.add(
                _AgentLeadStat(
                  uid: uid,
                  name: _safeText(data['name'], fallback: uid),
                  phone: _safeText(data['phone'], fallback: '-'),
                  role: roleLower,
                  status: _safeText(data['status'], fallback: 'ACTIVE')
                      .toUpperCase(),
                  assignedLeads: metrics['TOTAL'] ?? 0,
                  newLeads: metrics['NEW'] ?? 0,
                  inProgressLeads: metrics['IN_PROGRESS'] ?? 0,
                  connectedLeads: metrics['CONNECTED'] ?? 0,
                  noAnswerLeads: metrics['NO_ANSWER'] ?? 0,
                  callbackLeads: metrics['CALLBACK'] ?? 0,
                  followUpLeads: metrics['FOLLOW_UP'] ?? 0,
                  closedWonLeads: metrics['CLOSED_WON'] ?? 0,
                  closedLostLeads: metrics['CLOSED_LOST'] ?? 0,
                  dueFollowUps: metrics['DUE_FOLLOW_UP'] ?? 0,
                  highPriorityLeads: metrics['HIGH_PRIORITY'] ?? 0,
                  userData: data,
                ),
              );
            }

            for (final entry in leadMetricsByUid.entries) {
              if (knownUserIds.contains(entry.key)) {
                continue;
              }
              final metrics = entry.value;
              stats.add(
                _AgentLeadStat(
                  uid: entry.key,
                  name: 'Unknown (${entry.key})',
                  phone: '-',
                  role: 'employee',
                  status: 'ACTIVE',
                  assignedLeads: metrics['TOTAL'] ?? 0,
                  newLeads: metrics['NEW'] ?? 0,
                  inProgressLeads: metrics['IN_PROGRESS'] ?? 0,
                  connectedLeads: metrics['CONNECTED'] ?? 0,
                  noAnswerLeads: metrics['NO_ANSWER'] ?? 0,
                  callbackLeads: metrics['CALLBACK'] ?? 0,
                  followUpLeads: metrics['FOLLOW_UP'] ?? 0,
                  closedWonLeads: metrics['CLOSED_WON'] ?? 0,
                  closedLostLeads: metrics['CLOSED_LOST'] ?? 0,
                  dueFollowUps: metrics['DUE_FOLLOW_UP'] ?? 0,
                  highPriorityLeads: metrics['HIGH_PRIORITY'] ?? 0,
                  userData: const <String, dynamic>{},
                ),
              );
            }

            stats.sort((a, b) {
              final leadSort = b.assignedLeads.compareTo(a.assignedLeads);
              if (leadSort != 0) {
                return leadSort;
              }
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });

            final query =
                _employeeDashboardSearchController.text.trim().toLowerCase();
            final filteredStats = query.isEmpty
                ? stats
                : stats.where((item) {
                    final haystack =
                        '${item.name} ${item.phone} ${item.role} ${item.status} ${item.uid}'
                            .toLowerCase();
                    return haystack.contains(query);
                  }).toList();

            final totalAssignedLeads = stats.fold<int>(
              0,
              (sum, item) => sum + item.assignedLeads,
            );
            final activeAgents = stats
                .where((item) => item.status.toUpperCase() != 'INACTIVE')
                .length;
            final agentsWithLeads =
                stats.where((item) => item.assignedLeads > 0).length;
            final dueFollowUpTotal = stats.fold<int>(
              0,
              (sum, item) => sum + item.dueFollowUps,
            );
            final highPriorityTotal = stats.fold<int>(
              0,
              (sum, item) => sum + item.highPriorityLeads,
            );

            Widget statPill({
              required String label,
              required int value,
              required Color color,
            }) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: color.withValues(alpha: 0.25)),
                ),
                child: Text(
                  '$label: $value',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              );
            }

            return _surfacePanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionHeader(
                    'Employee Wise CRM Dashboard',
                    'Admin panel par employee-wise lead assignment aur status breakdown',
                  ),
                  const SizedBox(height: 10),
                  if (usersLoadError || leadsLoadError)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Text(
                        'Data load issue: ${usersSnapshot.error ?? leadsSnapshot.error}',
                        style: const TextStyle(
                          color: Color(0xFF991B1B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (usersLoadError || leadsLoadError)
                    const SizedBox(height: 10),
                  if (usersLoading || leadsLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: LinearProgressIndicator(minHeight: 3),
                    ),
                  if (usersLoading || leadsLoading) const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDBEAFE),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Employees: ${stats.length}',
                          style: const TextStyle(
                            color: Color(0xFF1E3A8A),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'With Leads: $agentsWithLeads',
                          style: const TextStyle(
                            color: Color(0xFF334155),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Active: $activeAgents',
                          style: const TextStyle(
                            color: Color(0xFF166534),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Assigned Leads: $totalAssignedLeads',
                          style: const TextStyle(
                            color: Color(0xFF334155),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEDD5),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Unassigned: $unassignedLeads',
                          style: const TextStyle(
                            color: Color(0xFF9A3412),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Due Follow Up: $dueFollowUpTotal',
                          style: const TextStyle(
                            color: Color(0xFF92400E),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'High Priority: $highPriorityTotal',
                          style: const TextStyle(
                            color: Color(0xFF991B1B),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _employeeDashboardSearchController,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.person_search_outlined),
                      hintText: 'Search employee by name / phone / role',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFF),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (stats.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Abhi agent list ya lead assignment data available nahi hai.',
                        style: TextStyle(color: Color(0xFF64748B)),
                      ),
                    ),
                  if (stats.isNotEmpty && filteredStats.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Search filter ke hisaab se koi employee match nahi hua.',
                        style: TextStyle(color: Color(0xFF64748B)),
                      ),
                    ),
                  if (filteredStats.isNotEmpty)
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filteredStats.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final item = filteredStats[index];
                        final isInactive =
                            item.status.toUpperCase() == 'INACTIVE';

                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                            color: Colors.white,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 15,
                                    backgroundColor: const Color(0xFFDBEAFE),
                                    child: Text(
                                      '${index + 1}',
                                      style: const TextStyle(
                                        color: Color(0xFF1D4ED8),
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          'Role: ${item.role.toUpperCase()} | Phone: ${item.phone} | ${item.status}',
                                          style: TextStyle(
                                            color: isInactive
                                                ? const Color(0xFFB91C1C)
                                                : const Color(0xFF475569),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEEF2FF),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      'Leads: ${item.assignedLeads}',
                                      style: const TextStyle(
                                        color: Color(0xFF3730A3),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (item.userData.isNotEmpty)
                                    IconButton(
                                      tooltip: 'Edit Employee',
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () => _openEditAgentDialog(
                                        uid: item.uid,
                                        userData: item.userData,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  statPill(
                                    label: 'NEW',
                                    value: item.newLeads,
                                    color: const Color(0xFF1D4ED8),
                                  ),
                                  statPill(
                                    label: 'IN PROGRESS',
                                    value: item.inProgressLeads,
                                    color: const Color(0xFF7C3AED),
                                  ),
                                  statPill(
                                    label: 'CONNECTED',
                                    value: item.connectedLeads,
                                    color: const Color(0xFF15803D),
                                  ),
                                  statPill(
                                    label: 'NO ANSWER',
                                    value: item.noAnswerLeads,
                                    color: const Color(0xFFB45309),
                                  ),
                                  statPill(
                                    label: 'CALLBACK',
                                    value: item.callbackLeads,
                                    color: const Color(0xFF0E7490),
                                  ),
                                  statPill(
                                    label: 'FOLLOW UP',
                                    value: item.followUpLeads,
                                    color: const Color(0xFF2563EB),
                                  ),
                                  statPill(
                                    label: 'WON',
                                    value: item.closedWonLeads,
                                    color: const Color(0xFF166534),
                                  ),
                                  statPill(
                                    label: 'LOST',
                                    value: item.closedLostLeads,
                                    color: const Color(0xFFB91C1C),
                                  ),
                                  statPill(
                                    label: 'DUE',
                                    value: item.dueFollowUps,
                                    color: const Color(0xFF92400E),
                                  ),
                                  statPill(
                                    label: 'HIGH',
                                    value: item.highPriorityLeads,
                                    color: const Color(0xFFBE123C),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _featureDrawer(List<_AdminDrawerSection> sections) {
    var stepCounter = 1;
    final sectionWidgets = <Widget>[];

    for (final section in sections) {
      final start = stepCounter;
      final tiles = <Widget>[];

      for (final item in section.items) {
        final step = stepCounter;
        stepCounter += 1;
        tiles.add(
          ListTile(
            leading: CircleAvatar(
              radius: 14,
              backgroundColor: item.color.withValues(alpha: 0.14),
              child: Text(
                '$step',
                style: TextStyle(
                  color: item.color,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
            title: Text(
              item.title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(item.subtitle),
            trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
            onTap: () => _openFromDrawer(item.page),
          ),
        );
      }

      final end = stepCounter - 1;
      sectionWidgets.add(
        ExpansionTile(
          leading: Icon(section.icon, color: const Color(0xFF1D4ED8)),
          title: Text(
            section.title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text('Step $start-$end | ${section.subtitle}'),
          children: tiles,
        ),
      );
      sectionWidgets.add(const Divider(height: 1));
    }

    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF0F172A), Color(0xFF1D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Main Features',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '3-line menu se sections kholo, step by step feature open karo.',
                    style: TextStyle(color: Color(0xFFDDE7FF)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: sectionWidgets,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categorySection({
    required BuildContext context,
    required String title,
    required String subtitle,
    required List<_AdminFeatureItem> items,
  }) {
    final filtered = _filterFeatures(items);

    return _surfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _sectionHeader(title, subtitle)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${filtered.length}',
                  style: const TextStyle(
                    color: Color(0xFF334155),
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'Search filter me is section ka koi feature match nahi hua.',
                style: TextStyle(color: Color(0xFF64748B)),
              ),
            ),
          if (filtered.isNotEmpty) _featureGrid(context, filtered),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workforceAndPolicy = <_AdminFeatureItem>[
      const _AdminFeatureItem(
        title: 'Manage Employees',
        subtitle: 'User list and employee controls',
        category: 'WORKFORCE',
        icon: Icons.badge_outlined,
        color: Color(0xFF1D4ED8),
        page: EmployeeManagement(),
      ),
      const _AdminFeatureItem(
        title: 'Branch Management',
        subtitle: 'Multi-branch geofence and policies',
        category: 'WORKFORCE',
        icon: Icons.apartment_outlined,
        color: Color(0xFF0F766E),
        page: BranchManagementScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Holiday Calendar',
        subtitle: 'Branch-wise weekly off and holidays',
        category: 'POLICY',
        icon: Icons.event_available_outlined,
        color: Color(0xFF7C3AED),
        page: HolidayCalendarScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Shift Roster',
        subtitle: 'Assign branch-aware shifts',
        category: 'WORKFORCE',
        icon: Icons.calendar_month_outlined,
        color: Color(0xFF0E7490),
        page: ShiftRosterScreen(),
      ),
    ];

    final approvalsAndOps = <_AdminFeatureItem>[
      const _AdminFeatureItem(
        title: 'Leave Approvals',
        subtitle: 'Manager -> HR -> Admin flow',
        category: 'APPROVAL',
        icon: Icons.event_note_outlined,
        color: Color(0xFF15803D),
        page: LeaveApprovalScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Correction Approvals',
        subtitle: 'Attendance correction validation',
        category: 'APPROVAL',
        icon: Icons.rule_folder_outlined,
        color: Color(0xFFB45309),
        page: CorrectionApprovalScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Expense Claims',
        subtitle: 'Reimbursement approvals',
        category: 'APPROVAL',
        icon: Icons.receipt_long_outlined,
        color: Color(0xFF7E22CE),
        page: ExpenseApprovalScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Salary Advance',
        subtitle: 'Advance request approvals',
        category: 'APPROVAL',
        icon: Icons.account_balance_wallet_outlined,
        color: Color(0xFF1E40AF),
        page: SalaryAdvanceApprovalScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Employee Submissions',
        subtitle: 'All employee-uploaded data in one place',
        category: 'OPERATIONS',
        icon: Icons.inbox_outlined,
        color: Color(0xFF0E7490),
        page: EmployeeSubmissionsScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Announcements & Training',
        subtitle: 'Banner announcements and training content',
        category: 'OPERATIONS',
        icon: Icons.campaign_outlined,
        color: Color(0xFF1D4ED8),
        page: AnnouncementTrainingScreen(canManage: true),
      ),
    ];

    final complianceAndSecurity = <_AdminFeatureItem>[
      const _AdminFeatureItem(
        title: 'Compliance Reports',
        subtitle: 'Monthly audit, OT and absence trend',
        category: 'COMPLIANCE',
        icon: Icons.assignment_outlined,
        color: Color(0xFF0F766E),
        page: ReportsScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Fraud Audit',
        subtitle: 'Mock location and liveness alerts',
        category: 'SECURITY',
        icon: Icons.shield_outlined,
        color: Color(0xFFB91C1C),
        page: FraudAuditScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Field Route Proof',
        subtitle: 'Route checkpoints and map evidence',
        category: 'COMPLIANCE',
        icon: Icons.route_outlined,
        color: Color(0xFF1D4ED8),
        page: FieldRouteProofScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Audit Logs',
        subtitle: 'Action history across modules',
        category: 'COMPLIANCE',
        icon: Icons.receipt_long,
        color: Color(0xFF334155),
        page: AuditLogsScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Device Reset',
        subtitle: 'Device binding reset',
        category: 'SECURITY',
        icon: Icons.phonelink_erase,
        color: Color(0xFFBE123C),
        page: DeviceResetScreen(),
      ),
    ];

    const callingCrmFeature = _AdminFeatureItem(
      title: 'Calling CRM',
      subtitle: 'Lead assignment and call performance',
      category: 'PRODUCTIVITY',
      icon: Icons.support_agent_outlined,
      color: Color(0xFF0E7490),
      page: CallingCrmScreen(),
    );
    const aiCallingAgentFeature = _AdminFeatureItem(
      title: 'AI Calling Agent',
      subtitle: 'Standalone AI calling workflow',
      category: 'PRODUCTIVITY',
      icon: Icons.smart_toy_outlined,
      color: Color(0xFF2563EB),
      page: AiCallingAgentScreen(),
    );
    const aiCallingAgentSubmissionsFeature = _AdminFeatureItem(
      title: 'AI Calling Submissions',
      subtitle: 'Review AI calling entries with quality and revenue',
      category: 'PRODUCTIVITY',
      icon: Icons.fact_check_outlined,
      color: Color(0xFF0E7490),
      page: AiCallingAgentSubmissionsScreen(),
    );

    final payrollAndProductivity = <_AdminFeatureItem>[
      aiCallingAgentFeature,
      aiCallingAgentSubmissionsFeature,
      const _AdminFeatureItem(
        title: 'CRM Project Builder',
        subtitle: 'Create projects, chips and data filters',
        category: 'PRODUCTIVITY',
        icon: Icons.tune_rounded,
        color: Color(0xFF1E40AF),
        page: CrmProjectConfigScreen(),
      ),
      callingCrmFeature,
      const _AdminFeatureItem(
        title: 'Salary Settlement',
        subtitle: 'Finalize and lock monthly salaries',
        category: 'PAYROLL',
        icon: Icons.request_quote_outlined,
        color: Color(0xFF2563EB),
        page: SalarySettlementScreen(),
      ),
      const _AdminFeatureItem(
        title: 'Utilization Reports',
        subtitle: 'Timesheet and project-hour analysis',
        category: 'PRODUCTIVITY',
        icon: Icons.assessment_outlined,
        color: Color(0xFF7C3AED),
        page: TimesheetUtilizationScreen(),
      ),
    ];

    final allFeatures = <_AdminFeatureItem>[
      ...workforceAndPolicy,
      ...approvalsAndOps,
      ...complianceAndSecurity,
      ...payrollAndProductivity,
    ];
    final drawerSections = <_AdminDrawerSection>[
      _AdminDrawerSection(
        title: 'Workforce & Policy',
        subtitle: 'Employee, branch and shift setup',
        icon: Icons.groups_2_outlined,
        items: workforceAndPolicy,
      ),
      _AdminDrawerSection(
        title: 'Approvals & Operations',
        subtitle: 'Leave, correction, expense approvals',
        icon: Icons.approval_outlined,
        items: approvalsAndOps,
      ),
      _AdminDrawerSection(
        title: 'Compliance & Security',
        subtitle: 'Audit, fraud and device security',
        icon: Icons.shield_outlined,
        items: complianceAndSecurity,
      ),
      _AdminDrawerSection(
        title: 'Payroll & Productivity',
        subtitle: 'Settlement and utilization tools',
        icon: Icons.request_quote_outlined,
        items: payrollAndProductivity,
      ),
    ];

    final quickResults = _filterFeatures(allFeatures);

    return Scaffold(
      backgroundColor: const Color(0xFFEFF3FB),
      drawer: _featureDrawer(drawerSections),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: Builder(
          builder: (context) => IconButton(
            tooltip: 'Menu',
            icon: const Icon(Icons.menu_rounded),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: const Text(
          'Admin Dashboard',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'CRM Builder',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => _open(context, const CrmProjectConfigScreen()),
          ),
          IconButton(
            tooltip: 'Edit My Profile',
            icon: const Icon(Icons.person_outline_rounded),
            onPressed: _openEditMyProfileDialog,
          ),
          IconButton(
            tooltip: 'Calling CRM',
            icon: const Icon(Icons.support_agent_outlined),
            onPressed: () => _open(context, const CallingCrmScreen()),
          ),
          IconButton(
            tooltip: 'AI Calling Agent',
            icon: const Icon(Icons.smart_toy_outlined),
            onPressed: () => _open(context, const AiCallingAgentScreen()),
          ),
          _aiCallingSubmissionAction(),
          IconButton(
            tooltip: 'Audit Logs',
            icon: const Icon(Icons.receipt_long),
            onPressed: () => _open(context, const AuditLogsScreen()),
          ),
          IconButton(
            tooltip: 'Announcements & Training',
            icon: const Icon(Icons.campaign_outlined),
            onPressed: () => _open(
              context,
              const AnnouncementTrainingScreen(canManage: true),
            ),
          ),
          IconButton(
            tooltip: 'PRE OB Template',
            icon: const Icon(Icons.message_outlined),
            onPressed: _openPreObTemplateSettingsDialog,
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout_rounded),
            onPressed: _logout,
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFEFF3FB), Color(0xFFF8FAFF)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),
          Positioned(
            top: -120,
            left: -40,
            child: Container(
              width: 230,
              height: 230,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0x221D4ED8), Color(0x1114B8A6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          ),
          Positioned(
            top: 320,
            right: -50,
            child: Container(
              width: 210,
              height: 210,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0x227C3AED), Color(0x111D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          ),
          ListView(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 16),
            children: [
              _heroCard(),
              const SizedBox(height: 8),
              _announcementPreviewCard(),
              const SizedBox(height: 8),
              _searchCard(allFeatures),
              const SizedBox(height: 8),
              _crmBuilderLaunchCard(context),
              if (_showEmployeeDashboardData) ...[
                const SizedBox(height: 8),
                _agentLeadAssignmentCard(),
              ],
              const SizedBox(height: 8),
              if (_query.isNotEmpty)
                _surfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionHeader(
                        'Quick Launch Results',
                        'Fast matches from all categories',
                      ),
                      const SizedBox(height: 8),
                      if (quickResults.isEmpty)
                        const Text(
                          'Is search ke liye koi feature match nahi hua.',
                          style: TextStyle(color: Color(0xFF64748B)),
                        ),
                      if (quickResults.isNotEmpty)
                        _featureGrid(context, quickResults),
                    ],
                  ),
                ),
              if (_query.isNotEmpty) const SizedBox(height: 8),
              _surfacePanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionHeader(
                      'Pending Queue Snapshot',
                      'Live approvals that need immediate action',
                    ),
                    const SizedBox(height: 8),
                    _pendingTile(
                      label: 'Leave Approvals',
                      stream: FirebaseFirestore.instance
                          .collection('leave_requests')
                          .where('status', isEqualTo: 'PENDING')
                          .snapshots(),
                      color: const Color(0xFF15803D),
                      icon: Icons.event_note_outlined,
                    ),
                    const SizedBox(height: 6),
                    _pendingTile(
                      label: 'Correction Requests',
                      stream: FirebaseFirestore.instance
                          .collection('correction_requests')
                          .where('status', isEqualTo: 'PENDING')
                          .snapshots(),
                      color: const Color(0xFFB45309),
                      icon: Icons.rule_folder_outlined,
                    ),
                    const SizedBox(height: 6),
                    _pendingTile(
                      label: 'Expense Claims',
                      stream: FirebaseFirestore.instance
                          .collection('expense_claims')
                          .where('status', isEqualTo: 'PENDING')
                          .snapshots(),
                      color: const Color(0xFF7E22CE),
                      icon: Icons.receipt_long_outlined,
                    ),
                    const SizedBox(height: 6),
                    _pendingTile(
                      label: 'Salary Advance',
                      stream: FirebaseFirestore.instance
                          .collection('salary_advance_requests')
                          .where('status', isEqualTo: 'PENDING')
                          .snapshots(),
                      color: const Color(0xFF1E40AF),
                      icon: Icons.account_balance_wallet_outlined,
                    ),
                  ],
                ),
              ),
              _categorySection(
                context: context,
                title: 'Workforce & Policy',
                subtitle: 'Branch, employee master and schedule controls',
                items: workforceAndPolicy,
              ),
              const SizedBox(height: 8),
              _categorySection(
                context: context,
                title: 'Approvals & Operations',
                subtitle: 'Requests, escalations and day-to-day approvals',
                items: approvalsAndOps,
              ),
              const SizedBox(height: 8),
              _categorySection(
                context: context,
                title: 'Compliance & Security',
                subtitle: 'Audit visibility, fraud checks and security actions',
                items: complianceAndSecurity,
              ),
              const SizedBox(height: 8),
              _categorySection(
                context: context,
                title: 'Payroll & Productivity',
                subtitle: 'Settlement, utilization and month-end control',
                items: payrollAndProductivity,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
