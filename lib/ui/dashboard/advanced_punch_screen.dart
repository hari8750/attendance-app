// ignore_for_file: unused_element

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../config/employee_feature_permissions.dart';
import '../../role_router.dart';
import '../../services/attendance_service.dart';
import '../../services/engagement_content_service.dart';
import '../admin/leave_approval_screen.dart';
import '../admin/timesheet_utilization_screen.dart';
import 'correction_request_screen.dart';
import 'employee_profile_screen.dart';
import 'expense_claim_screen.dart';
import 'field_route_map_screen.dart';
import 'leave_request_screen.dart';
import 'payroll_advance_screen.dart';
import 'payslip_history_screen.dart';
import 'shift_status_screen.dart';
import 'timesheet_entry_screen.dart';
import '../crm/calling_crm_screen.dart';
import '../ai_calling/ai_calling_agent_screen.dart';
import '../shared/announcement_training_screen.dart';

class _QuickActionItem {
  final String permissionKey;
  final String title;
  final String subtitle;
  final String category;
  final IconData icon;
  final Color color;
  final Widget page;

  const _QuickActionItem({
    required this.permissionKey,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.icon,
    required this.color,
    required this.page,
  });
}

class AdvancedPunchScreen extends StatefulWidget {
  const AdvancedPunchScreen({super.key});

  @override
  State<AdvancedPunchScreen> createState() => _AdvancedPunchScreenState();
}

class _AdvancedPunchScreenState extends State<AdvancedPunchScreen> {
  Duration _duration = Duration.zero;
  Timer? _timer;
  Timer? _routeTimer;
  DateTime? _punchInTime;

  bool _actionInProgress = false;
  bool _checkpointInProgress = false;
  int _actionToken = 0;
  int _checkpointToken = 0;
  DateTime? _actionStartedAt;
  DateTime? _checkpointStartedAt;

  String _userRole = 'employee';
  String _selectedWorkMode = 'OFFICE';
  String _selectedActionCategory = 'ALL';
  String _displayName = 'Team Member';
  String _branchName = 'Main Office';
  Map<String, bool> _featurePermissions = <String, bool>{};

  final TextEditingController _actionSearchController = TextEditingController();

  bool get _canOpenApprovalQueue {
    return _userRole == 'manager' || _userRole == 'hr' || _userRole == 'admin';
  }

  bool get _canManageEngagementContent {
    final role = _userRole.trim().toLowerCase();
    return role == 'admin' || role == 'employer' || role == 'owner';
  }

  @override
  void initState() {
    super.initState();
    _loadCurrentUserRole();
  }

  Future<void> _refreshDashboard() async {
    if (mounted) {
      setState(() {
        _actionInProgress = false;
        _checkpointInProgress = false;
        _actionToken += 1;
        _checkpointToken += 1;
        _actionStartedAt = null;
        _checkpointStartedAt = null;
      });
    }
    await _loadCurrentUserRole();
  }

  void _startActionLock() {
    setState(() {
      _actionInProgress = true;
      _actionToken += 1;
      _actionStartedAt = DateTime.now();
    });
    final token = _actionToken;
    Future<void>.delayed(const Duration(seconds: 60), () {
      if (!mounted || !_actionInProgress || token != _actionToken) {
        return;
      }
      setState(() {
        _actionInProgress = false;
        _actionStartedAt = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Action timeout hua. Aap dobara try kar sakte hain.'),
        ),
      );
    });
  }

  void _startCheckpointLock() {
    setState(() {
      _checkpointInProgress = true;
      _checkpointToken += 1;
      _checkpointStartedAt = DateTime.now();
    });
    final token = _checkpointToken;
    Future<void>.delayed(const Duration(seconds: 30), () {
      if (!mounted || !_checkpointInProgress || token != _checkpointToken) {
        return;
      }
      setState(() {
        _checkpointInProgress = false;
        _checkpointStartedAt = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Checkpoint timeout hua. Dobara try karein.'),
        ),
      );
    });
  }

  Future<void> _loadCurrentUserRole() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return;
    }

    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    final data = doc.data() ?? <String, dynamic>{};

    final role = ((data['role'] as String?) ?? 'employee').trim().toLowerCase();
    final name = ((data['name'] as String?) ?? '').trim();
    final email = ((data['email'] as String?) ?? '').trim();
    final phone = ((data['phone'] as String?) ?? '').trim();
    final branch = ((data['branchName'] as String?) ?? '').trim();
    final permissions = EmployeeFeaturePermissions.mergeWithDefaults(
        data['featurePermissions']);

    if (!mounted) {
      return;
    }

    setState(() {
      _userRole = role.isEmpty ? 'employee' : role;
      _displayName = name.isNotEmpty
          ? name
          : (email.isNotEmpty ? email : (phone.isNotEmpty ? phone : user.uid));
      _branchName = branch.isEmpty ? 'Main Office' : branch;
      _featurePermissions = permissions;
    });
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_punchInTime == null) {
        return;
      }

      setState(() {
        _duration = DateTime.now().difference(_punchInTime!);
      });
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _startRouteTimer() {
    _routeTimer?.cancel();
    _routeTimer = Timer.periodic(const Duration(minutes: 2), (_) async {
      await _addRouteCheckpoint(source: 'AUTO');
    });
  }

  void _stopRouteTimer() {
    _routeTimer?.cancel();
    _routeTimer = null;
  }

  void _syncRouteTimer({
    required bool isRunning,
    required String activeWorkMode,
  }) {
    if (isRunning && activeWorkMode == 'FIELD') {
      if (_routeTimer == null) {
        _startRouteTimer();
      }
      return;
    }
    _stopRouteTimer();
  }

  void _syncTimerWithSnapshot(Map<String, dynamic>? data) {
    final punchIn = data?['punchIn'];
    final punchOut = data?['punchOut'];
    final isActive = data?['isActive'] == true && punchOut == null;

    if (isActive && punchIn is Timestamp) {
      final punchInTime = punchIn.toDate();
      final changed =
          _punchInTime == null || !_punchInTime!.isAtSameMomentAs(punchInTime);

      if (changed) {
        _punchInTime = punchInTime;
        _duration = DateTime.now().difference(punchInTime);
      }

      if (_timer == null) {
        _startTimer();
      }
      return;
    }

    _punchInTime = null;
    _stopTimer();

    final totalSeconds = (data?['totalSeconds'] as num?)?.toInt() ?? 0;
    _duration = Duration(seconds: totalSeconds);
  }

  String _format(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes.remainder(60))}:${two(d.inSeconds.remainder(60))}';
  }

  String _formatShort(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }

  double? _distanceFrom(Map<String, dynamic>? data, String field) {
    final dynamic loc = data?[field];
    if (loc is Map) {
      final value = loc['distanceFromOfficeMeters'];
      if (value is num) {
        return value.toDouble();
      }
    }
    return null;
  }

  String _livenessLabel(double? score) {
    if (score == null) {
      return 'Pending';
    }
    return '${(score * 100).toStringAsFixed(0)}%';
  }

  String _workModeLabel(String mode) {
    return mode == 'FIELD' ? 'Field Staff (Route Proof)' : 'Office (Geo-Fence)';
  }

  Color _riskColor(bool risk) {
    return risk ? const Color(0xFFB91C1C) : const Color(0xFF15803D);
  }

  Future<void> _addRouteCheckpoint({
    String source = 'MANUAL',
  }) async {
    if (_checkpointInProgress) {
      return;
    }

    final manual = source.trim().toUpperCase() != 'AUTO';

    _startCheckpointLock();

    try {
      await AttendanceService.addRouteCheckpoint(
        source: source,
      ).timeout(const Duration(seconds: 20));

      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Route checkpoint add ho gaya.')),
        );
      }
    } on TimeoutException {
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Checkpoint request timeout. Network/location check karein.',
            ),
          ),
        );
      }
    } catch (e) {
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _checkpointInProgress = false;
          _checkpointToken += 1;
          _checkpointStartedAt = null;
        });
      }
    }
  }

  Future<void> _handlePunchIn() async {
    if (_actionInProgress) {
      return;
    }

    _startActionLock();

    try {
      await AttendanceService.punchInWithVerification(
        workMode: _selectedWorkMode,
      ).timeout(const Duration(seconds: 45));

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Punch in success (GPS + Selfie verified).'),
        ),
      );
    } on TimeoutException {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Punch in timeout. GPS/camera permission aur network check karein.',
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
          _actionInProgress = false;
          _actionToken += 1;
          _actionStartedAt = null;
        });
      }
    }
  }

  Future<void> _handlePunchOut(String activeWorkMode) async {
    if (_actionInProgress) {
      return;
    }

    _startActionLock();

    try {
      await AttendanceService.punchOutWithVerification(
        _duration,
        workModeOverride: activeWorkMode,
      ).timeout(const Duration(seconds: 45));

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Punch out success (GPS + Selfie verified).'),
        ),
      );
    } on TimeoutException {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Punch out timeout. GPS/camera permission aur network check karein.',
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
          _actionInProgress = false;
          _actionToken += 1;
          _actionStartedAt = null;
        });
      }
    }
  }

  void _forceResetActionLock() {
    if (!_actionInProgress) {
      return;
    }
    setState(() {
      _actionInProgress = false;
      _actionToken += 1;
      _actionStartedAt = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Action lock reset ho gaya.')),
    );
  }

  void _releaseStaleLocksIfNeeded() {
    final now = DateTime.now();
    final actionStale = _actionInProgress &&
        (_actionStartedAt == null ||
            now.difference(_actionStartedAt!).inSeconds >= 70);
    final checkpointStale = _checkpointInProgress &&
        (_checkpointStartedAt == null ||
            now.difference(_checkpointStartedAt!).inSeconds >= 40);

    if (!actionStale && !checkpointStale) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      setState(() {
        if (actionStale) {
          _actionInProgress = false;
          _actionToken += 1;
          _actionStartedAt = null;
        }
        if (checkpointStale) {
          _checkpointInProgress = false;
          _checkpointToken += 1;
          _checkpointStartedAt = null;
        }
      });
    });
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
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  void _openPage(Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
  }

  void _openFromDrawer(Widget page) {
    Navigator.of(context).pop();
    _openPage(page);
  }

  bool _isFeatureEnabled(String permissionKey) {
    return _featurePermissions[permissionKey] ?? true;
  }

  List<_QuickActionItem> _quickActions() {
    final actions = <_QuickActionItem>[
      _QuickActionItem(
        permissionKey: EmployeeFeaturePermissions.callingCrm,
        title: 'Calling CRM',
        subtitle: 'Assigned leads, call logs, follow-up',
        category: 'PRODUCTIVITY',
        icon: Icons.support_agent_outlined,
        color: const Color(0xFF0E7490),
        page: const CallingCrmScreen(),
      ),
      _QuickActionItem(
        permissionKey: EmployeeFeaturePermissions.aiCallingAgent,
        title: 'AI Calling Agent',
        subtitle: 'Smartflo phase-1 autonomous calling',
        category: 'PRODUCTIVITY',
        icon: Icons.smart_toy_outlined,
        color: const Color(0xFF2563EB),
        page: const AiCallingAgentScreen(),
      ),
      _QuickActionItem(
        permissionKey: EmployeeFeaturePermissions.shiftStatus,
        title: 'Shift Status',
        subtitle: 'Roster, late/OT view',
        category: 'ATTENDANCE',
        icon: Icons.schedule,
        color: const Color(0xFF1D4ED8),
        page: const ShiftStatusScreen(),
      ),
      _QuickActionItem(
        permissionKey: EmployeeFeaturePermissions.correction,
        title: 'Correction',
        subtitle: 'Attendance correction request',
        category: 'ATTENDANCE',
        icon: Icons.edit_calendar,
        color: const Color(0xFF0F766E),
        page: const CorrectionRequestScreen(),
      ),
      _QuickActionItem(
        permissionKey: EmployeeFeaturePermissions.applyLeave,
        title: 'Apply Leave',
        subtitle: 'Holiday-aware leave apply',
        category: 'HR',
        icon: Icons.event_note,
        color: const Color(0xFF7C3AED),
        page: const LeaveRequestScreen(),
      ),
      _QuickActionItem(
        permissionKey: EmployeeFeaturePermissions.timesheet,
        title: 'Timesheet',
        subtitle: 'Project/task-wise hours',
        category: 'PRODUCTIVITY',
        icon: Icons.timelapse_outlined,
        color: const Color(0xFF7E22CE),
        page: const TimesheetEntryScreen(),
      ),
      _QuickActionItem(
        permissionKey: EmployeeFeaturePermissions.expenses,
        title: 'Expenses',
        subtitle: 'Claim reimbursement',
        category: 'FINANCE',
        icon: Icons.receipt_long_outlined,
        color: const Color(0xFFB45309),
        page: const ExpenseClaimScreen(),
      ),
      _QuickActionItem(
        permissionKey: EmployeeFeaturePermissions.profile,
        title: 'Profile',
        subtitle: 'Self-service profile',
        category: 'PROFILE',
        icon: Icons.badge_outlined,
        color: const Color(0xFF0E7490),
        page: const EmployeeProfileScreen(),
      ),
      _QuickActionItem(
        permissionKey: EmployeeFeaturePermissions.salaryAdvance,
        title: 'Salary Advance',
        subtitle: 'Payroll advance request',
        category: 'FINANCE',
        icon: Icons.account_balance_wallet,
        color: const Color(0xFF1E40AF),
        page: const PayrollAdvanceScreen(),
      ),
      _QuickActionItem(
        permissionKey: EmployeeFeaturePermissions.payslipPdfs,
        title: 'Payslip PDFs',
        subtitle: 'Open/share payslips',
        category: 'FINANCE',
        icon: Icons.picture_as_pdf,
        color: const Color(0xFFDC2626),
        page: const PayslipHistoryScreen(),
      ),
    ];

    if (_canOpenApprovalQueue) {
      actions.add(
        _QuickActionItem(
          permissionKey: EmployeeFeaturePermissions.approvalQueue,
          title: 'Approval Queue',
          subtitle: 'Manager/HR approvals',
          category: 'MANAGER',
          icon: Icons.approval_outlined,
          color: const Color(0xFF15803D),
          page: const LeaveApprovalScreen(),
        ),
      );
      actions.add(
        _QuickActionItem(
          permissionKey: EmployeeFeaturePermissions.utilization,
          title: 'Utilization',
          subtitle: 'Team project-hour reports',
          category: 'MANAGER',
          icon: Icons.assessment_outlined,
          color: const Color(0xFF334155),
          page: const TimesheetUtilizationScreen(),
        ),
      );
    }

    return actions
        .where((item) => _isFeatureEnabled(item.permissionKey))
        .toList();
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 17,
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: const TextStyle(
            color: Color(0xFF64748B),
            fontSize: 12,
          ),
        ),
      ],
    );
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

  Widget _surfaceCard({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(14),
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDCE6F5)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D0F172A),
            blurRadius: 12,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }

  Widget _announcementTrainingPreviewCard() {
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

        return _surfaceCard(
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
                        fontSize: 15,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _openPage(
                      AnnouncementTrainingScreen(
                        canManage: _canManageEngagementContent,
                      ),
                    ),
                    child: const Text('Training Tab'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (snapshot.hasError)
                const Text(
                  'Announcements load nahi ho paaye.',
                  style: TextStyle(
                    color: Color(0xFFB91C1C),
                    fontWeight: FontWeight.w600,
                  ),
                )
              else if (latest == null)
                const Text(
                  'Abhi koi active announcement nahi hai.',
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

  List<String> _actionCategories(List<_QuickActionItem> actions) {
    final categories = <String>{'ALL'};
    for (final item in actions) {
      categories.add(item.category);
    }
    return categories.toList();
  }

  List<_QuickActionItem> _filteredActions(List<_QuickActionItem> actions) {
    final query = _actionSearchController.text.trim().toLowerCase();

    return actions.where((item) {
      if (_selectedActionCategory != 'ALL' &&
          item.category != _selectedActionCategory) {
        return false;
      }

      if (query.isEmpty) {
        return true;
      }

      final haystack =
          '${item.title} ${item.subtitle} ${item.category}'.toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  Widget _featureDiscoveryBar(List<_QuickActionItem> actions) {
    final categories = _actionCategories(actions);

    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            'Feature Finder',
            'Search and filter quickly by category',
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _actionSearchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search feature',
              filled: true,
              fillColor: const Color(0xFFF8FAFF),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: categories.map((category) {
              return FilterChip(
                label: Text(category),
                selected: _selectedActionCategory == category,
                side: BorderSide(
                  color: _selectedActionCategory == category
                      ? const Color(0xFF1D4ED8)
                      : const Color(0xFFCBD5E1),
                ),
                selectedColor: const Color(0xFFDBEAFE),
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _selectedActionCategory == category
                      ? const Color(0xFF1D4ED8)
                      : const Color(0xFF475569),
                ),
                onSelected: (_) {
                  setState(() {
                    _selectedActionCategory = category;
                  });
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'ATTENDANCE':
        return Icons.timer_outlined;
      case 'PRODUCTIVITY':
        return Icons.assessment_outlined;
      case 'FINANCE':
        return Icons.account_balance_wallet_outlined;
      case 'HR':
        return Icons.event_note_outlined;
      case 'MANAGER':
        return Icons.approval_outlined;
      case 'PROFILE':
        return Icons.badge_outlined;
      default:
        return Icons.widgets_outlined;
    }
  }

  Widget _featureDrawer(List<_QuickActionItem> actions) {
    final grouped = <String, List<_QuickActionItem>>{};
    for (final item in actions) {
      grouped.putIfAbsent(item.category, () => <_QuickActionItem>[]).add(item);
    }

    final categories = grouped.keys.toList()..sort();
    var stepCounter = 1;
    final sectionWidgets = <Widget>[];

    for (final category in categories) {
      final items = grouped[category] ?? const <_QuickActionItem>[];
      final start = stepCounter;
      final tiles = <Widget>[];

      for (final item in items) {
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
          leading:
              Icon(_categoryIcon(category), color: const Color(0xFF1D4ED8)),
          title: Text(
            category,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text('Step $start-$end | ${items.length} features'),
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
                    '3-line menu pe click karke category kholo, step by step feature open karo.',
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

  Widget _todaySnapshot({
    required bool isRunning,
    required String routeDistance,
    required int routeCheckpoints,
    required bool mockDetected,
    required String effectiveWorkMode,
  }) {
    Widget stat({
      required String label,
      required String value,
      required Color color,
      required IconData icon,
    }) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 15, color: color),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            'Today Snapshot',
            'Instant attendance, route and risk overview',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              stat(
                label: 'Shift',
                value: isRunning ? 'In Progress' : 'Not Active',
                color: isRunning
                    ? const Color(0xFF15803D)
                    : const Color(0xFF475569),
                icon: Icons.timelapse_outlined,
              ),
              const SizedBox(width: 8),
              stat(
                label: 'Mode',
                value: effectiveWorkMode == 'FIELD' ? 'Field' : 'Office',
                color: const Color(0xFF1D4ED8),
                icon: Icons.route_outlined,
              ),
              const SizedBox(width: 8),
              stat(
                label: 'Risk',
                value: mockDetected ? 'Flagged' : 'Secure',
                color: _riskColor(mockDetected),
                icon: Icons.shield_outlined,
              ),
            ],
          ),
          if (effectiveWorkMode == 'FIELD') ...[
            const SizedBox(height: 8),
            Row(
              children: [
                stat(
                  label: 'Checkpoints',
                  value: '$routeCheckpoints',
                  color: const Color(0xFF1E3A8A),
                  icon: Icons.add_location_alt_outlined,
                ),
                const SizedBox(width: 8),
                stat(
                  label: 'Distance',
                  value: '$routeDistance m',
                  color: const Color(0xFF0E7490),
                  icon: Icons.social_distance_outlined,
                ),
                const Spacer(),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _headerCard({required String effectiveWorkMode}) {
    final now = DateTime.now();
    final dateLabel =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF1D4ED8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A0F172A),
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_greetingLabel()}, $_displayName',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$dateLabel | ${_userRole.toUpperCase()}',
            style: const TextStyle(
              color: Color(0xFFDDE7FF),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Branch: $_branchName',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Mode: ${effectiveWorkMode == 'FIELD' ? 'Field' : 'Office'}',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _focusBoard({
    required bool isRunning,
    required bool mockDetected,
    required String effectiveWorkMode,
    required int visibleActions,
    required int totalActions,
  }) {
    final trackingLabel = effectiveWorkMode == 'FIELD'
        ? 'Field route verification active'
        : 'Office geofence verification active';

    final statusColor =
        isRunning ? const Color(0xFF15803D) : const Color(0xFF475569);
    final riskColor = _riskColor(mockDetected);

    Widget tile({
      required IconData icon,
      required String label,
      required String value,
      required Color color,
    }) {
      return Container(
        constraints: const BoxConstraints(minWidth: 180),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.26)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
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

    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            'Focus Board',
            'Aaj ke shift, security aur feature activity ka quick pulse',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              tile(
                icon: Icons.timelapse_outlined,
                label: 'Shift Status',
                value: isRunning ? 'Running' : 'Not Active',
                color: statusColor,
              ),
              tile(
                icon: Icons.shield_outlined,
                label: 'Security',
                value: mockDetected ? 'Risk Flag' : 'Secure',
                color: riskColor,
              ),
              tile(
                icon: Icons.route_outlined,
                label: 'Tracking Mode',
                value: effectiveWorkMode == 'FIELD' ? 'Field' : 'Office',
                color: const Color(0xFF1D4ED8),
              ),
              tile(
                icon: Icons.widgets_outlined,
                label: 'Feature View',
                value: '$visibleActions / $totalActions visible',
                color: const Color(0xFF7C3AED),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            trackingLabel,
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _timerCard({
    required bool isRunning,
    required String effectiveWorkMode,
  }) {
    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.timer_outlined, color: Color(0xFF1D4ED8)),
              const SizedBox(width: 8),
              const Text(
                'Live Working Timer',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isRunning
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isRunning ? 'Running' : 'Not Active',
                  style: TextStyle(
                    color: isRunning
                        ? const Color(0xFF166534)
                        : const Color(0xFF475569),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _format(_duration),
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Shift duration: ${_formatShort(_duration)}',
            style: const TextStyle(color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 6),
          Text(
            'Active Mode: ${_workModeLabel(effectiveWorkMode)}',
            style: const TextStyle(
              color: Color(0xFF334155),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _verificationCard({
    required double? inDistance,
    required double? outDistance,
    required double? inLiveness,
    required double? outLiveness,
    required bool mockDetected,
    required bool hasInSelfie,
    required bool hasOutSelfie,
  }) {
    Widget chip({
      required IconData icon,
      required String label,
      required String value,
      required Color color,
    }) {
      return Container(
        constraints: const BoxConstraints(minWidth: 150),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            'Verification & Security',
            'GPS, selfie liveness and anti-fraud status',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              chip(
                icon: Icons.face_retouching_natural,
                label: 'Punch In Selfie',
                value: hasInSelfie ? 'Captured' : 'Pending',
                color: hasInSelfie
                    ? const Color(0xFF15803D)
                    : const Color(0xFF475569),
              ),
              chip(
                icon: Icons.face_unlock_outlined,
                label: 'Punch Out Selfie',
                value: hasOutSelfie ? 'Captured' : 'Pending',
                color: hasOutSelfie
                    ? const Color(0xFF15803D)
                    : const Color(0xFF475569),
              ),
              chip(
                icon: Icons.radar,
                label: 'In Distance',
                value: inDistance == null
                    ? 'Pending'
                    : '${inDistance.toStringAsFixed(1)}m',
                color: const Color(0xFF1D4ED8),
              ),
              chip(
                icon: Icons.gps_fixed,
                label: 'Out Distance',
                value: outDistance == null
                    ? 'Pending'
                    : '${outDistance.toStringAsFixed(1)}m',
                color: const Color(0xFF1D4ED8),
              ),
              chip(
                icon: Icons.visibility,
                label: 'In Liveness',
                value: _livenessLabel(inLiveness),
                color: const Color(0xFF7C3AED),
              ),
              chip(
                icon: Icons.visibility_outlined,
                label: 'Out Liveness',
                value: _livenessLabel(outLiveness),
                color: const Color(0xFF7C3AED),
              ),
              chip(
                icon: Icons.shield_outlined,
                label: 'Anti-Fraud',
                value: mockDetected ? 'Risk Flag' : 'Secure',
                color: _riskColor(mockDetected),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _workModeCard({
    required bool isRunning,
    required String effectiveWorkMode,
  }) {
    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            'Work Mode',
            'Office geofence or field route-proof selection',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Office (Geo-Fence)'),
                selected: _selectedWorkMode == 'OFFICE',
                onSelected: isRunning
                    ? null
                    : (selected) {
                        if (!selected) {
                          return;
                        }
                        setState(() {
                          _selectedWorkMode = 'OFFICE';
                        });
                      },
              ),
              ChoiceChip(
                label: const Text('Field (Route Proof)'),
                selected: _selectedWorkMode == 'FIELD',
                onSelected: isRunning
                    ? null
                    : (selected) {
                        if (!selected) {
                          return;
                        }
                        setState(() {
                          _selectedWorkMode = 'FIELD';
                        });
                      },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Active Mode: ${_workModeLabel(effectiveWorkMode)}',
            style: const TextStyle(
              color: Color(0xFF334155),
              fontWeight: FontWeight.w600,
            ),
          ),
          if (isRunning)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Shift active hone ke baad work mode change nahi hoga.',
                style: TextStyle(
                  color: Color(0xFFB45309),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _routeCard({
    required bool isRunning,
    required String routeDistance,
    required int routeCheckpoints,
  }) {
    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            'Field Route Proof',
            'Live checkpoints, distance and map evidence',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0E7FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Checkpoints',
                        style: TextStyle(
                          color: Color(0xFF475569),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$routeCheckpoints',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          color: Color(0xFF1E3A8A),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDBEAFE),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Distance',
                        style: TextStyle(
                          color: Color(0xFF475569),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$routeDistance m',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          color: Color(0xFF1D4ED8),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed:
                      (!isRunning || _checkpointInProgress || _actionInProgress)
                          ? null
                          : () => _addRouteCheckpoint(source: 'MANUAL'),
                  icon: _checkpointInProgress
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_location_alt),
                  label: Text(
                    _checkpointInProgress ? 'Adding...' : 'Add Checkpoint',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openPage(const FieldRouteMapScreen()),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Open Route Map'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _punchActionCard({
    required bool isRunning,
    required String effectiveWorkMode,
    required String activeWorkMode,
  }) {
    final punchInLabel = effectiveWorkMode == 'FIELD'
        ? 'Punch In (Field Route + Selfie)'
        : 'Punch In (Geo-Fence + Selfie)';
    final punchOutLabel = activeWorkMode == 'FIELD'
        ? 'Punch Out (Field Route + Selfie)'
        : 'Punch Out (Geo-Fence + Selfie)';

    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            'Attendance Actions',
            'Primary punch controls with fraud-safe checks',
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isRunning || _actionInProgress ? null : _handlePunchIn,
              icon: const Icon(Icons.login),
              label: Text(_actionInProgress ? 'Please wait...' : punchInLabel),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: !isRunning || _actionInProgress
                  ? null
                  : () => _handlePunchOut(activeWorkMode),
              icon: const Icon(Icons.logout),
              label: Text(_actionInProgress ? 'Please wait...' : punchOutLabel),
            ),
          ),
          if (_actionInProgress)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _forceResetActionLock,
                icon: const Icon(Icons.refresh),
                label: const Text('Reset Action'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _quickActionTile(_QuickActionItem item) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openPage(item.page),
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D0F172A),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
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
                        color: item.color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(item.icon, color: item.color, size: 20),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        item.category,
                        style: const TextStyle(
                          color: Color(0xFF475569),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 12,
                    height: 1.25,
                  ),
                ),
                const Spacer(),
                const Row(
                  children: [
                    Text(
                      'Open',
                      style: TextStyle(
                        color: Color(0xFF1D4ED8),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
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
  }

  Widget _quickActionsGrid(List<_QuickActionItem> actions) {
    final width = MediaQuery.of(context).size.width;
    final crossAxisCount = width >= 1100
        ? 4
        : width >= 760
            ? 3
            : 2;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: actions.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: width >= 760 ? 1.45 : 1.25,
      ),
      itemBuilder: (context, index) => _quickActionTile(actions[index]),
    );
  }

  @override
  void dispose() {
    _stopTimer();
    _stopRouteTimer();
    _actionSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drawerActions = _quickActions();

    return Scaffold(
      backgroundColor: const Color(0xFFEFF3FB),
      drawer: _featureDrawer(drawerActions),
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
          'Attendance Hub',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (_isFeatureEnabled(EmployeeFeaturePermissions.callingCrm))
            IconButton(
              tooltip: 'Calling CRM',
              onPressed: () => _openPage(const CallingCrmScreen()),
              icon: const Icon(Icons.support_agent_outlined),
            ),
          if (_isFeatureEnabled(EmployeeFeaturePermissions.aiCallingAgent))
            IconButton(
              tooltip: 'AI Calling Agent',
              onPressed: () => _openPage(const AiCallingAgentScreen()),
              icon: const Icon(Icons.smart_toy_outlined),
            ),
          IconButton(
            tooltip: 'Refresh User Context',
            onPressed: _refreshDashboard,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: AttendanceService.todayStream(),
        builder: (context, snapshot) {
          _releaseStaleLocksIfNeeded();

          final data = snapshot.data?.data();
          _syncTimerWithSnapshot(data);

          final isRunning =
              data?['isActive'] == true && data?['punchOut'] == null;
          final activeWorkMode =
              AttendanceService.normalizeWorkMode(data?['workMode'] as String?);

          _syncRouteTimer(
            isRunning: isRunning,
            activeWorkMode: activeWorkMode,
          );

          final effectiveWorkMode =
              isRunning ? activeWorkMode : _selectedWorkMode;
          final routeDistance =
              AttendanceService.routeDistanceMeters(data).toStringAsFixed(1);
          final routeCheckpoints = AttendanceService.routeCheckpointCount(data);
          final mockDetected = data?['antiFraudLocationMockDetected'] == true;

          final actions = _quickActions();
          final isWide = MediaQuery.of(context).size.width >= 1180;

          return Stack(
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
                right: -40,
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0x220EA5E9), Color(0x111D4ED8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 260,
                left: -70,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0x2214B8A6), Color(0x1110B981)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),
              ),
              RefreshIndicator(
                onRefresh: _refreshDashboard,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                  children: [
                    _headerCard(effectiveWorkMode: effectiveWorkMode),
                    const SizedBox(height: 10),
                    _focusBoard(
                      isRunning: isRunning,
                      mockDetected: mockDetected,
                      effectiveWorkMode: effectiveWorkMode,
                      visibleActions: actions.length,
                      totalActions: actions.length,
                    ),
                    const SizedBox(height: 10),
                    _punchActionCard(
                      isRunning: isRunning,
                      effectiveWorkMode: effectiveWorkMode,
                      activeWorkMode: activeWorkMode,
                    ),
                    const SizedBox(height: 10),
                    _announcementTrainingPreviewCard(),
                    const SizedBox(height: 10),
                    if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _todaySnapshot(
                              isRunning: isRunning,
                              routeDistance: routeDistance,
                              routeCheckpoints: routeCheckpoints,
                              mockDetected: mockDetected,
                              effectiveWorkMode: effectiveWorkMode,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _timerCard(
                              isRunning: isRunning,
                              effectiveWorkMode: effectiveWorkMode,
                            ),
                          ),
                        ],
                      ),
                    if (!isWide) ...[
                      _todaySnapshot(
                        isRunning: isRunning,
                        routeDistance: routeDistance,
                        routeCheckpoints: routeCheckpoints,
                        mockDetected: mockDetected,
                        effectiveWorkMode: effectiveWorkMode,
                      ),
                      const SizedBox(height: 10),
                      _timerCard(
                        isRunning: isRunning,
                        effectiveWorkMode: effectiveWorkMode,
                      ),
                    ],
                    const SizedBox(height: 12),
                    _surfaceCard(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.insights_outlined,
                            color: Color(0xFF1D4ED8),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Home page par ab sirf performance dashboard cards dikh rahe hain.',
                              style: const TextStyle(
                                color: Color(0xFF334155),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
