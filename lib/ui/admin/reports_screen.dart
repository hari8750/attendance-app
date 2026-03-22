import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/branch_service.dart';
import '../../services/report_service.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  static const Color _pageBg = Color(0xFFF2F5FF);
  static const Color _surface = Color(0xFFFFFFFF);
  static const Color _border = Color(0xFFD8E2F3);
  static const Color _heading = Color(0xFF0F172A);
  static const Color _muted = Color(0xFF475569);

  DateTime _selectedMonth = DateTime.now();
  String _selectedBranchId = '';
  String _selectedBranchName = 'All Branches';

  ComplianceMonthlyReport? _report;
  String? _pdfPath;
  bool _loading = false;
  bool _exportingPdf = false;
  bool _openingPdf = false;
  bool _sharingPdf = false;
  bool _showOnlyWorkingDays = true;
  bool _expandAbsence = false;
  String? _errorText;

  Widget _sectionCard({
    required IconData icon,
    required String title,
    String? subtitle,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F0F172A),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 36,
                width: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: const Color(0xFF1D4ED8)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _heading,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: _muted,
                          fontWeight: FontWeight.w500,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  String _monthKey(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  String _hours(double value) {
    return value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1);
  }

  double _percent(num numerator, num denominator) {
    if (denominator <= 0) {
      return 0;
    }
    final value = (numerator / denominator) * 100;
    if (value < 0) {
      return 0;
    }
    if (value > 100) {
      return 100;
    }
    return value.toDouble();
  }

  Future<void> _loadReport() async {
    setState(() {
      _loading = true;
      _errorText = null;
    });

    try {
      final report = await ReportService.buildMonthlyComplianceReport(
        month: _selectedMonth,
        branchId: _selectedBranchId.isEmpty ? null : _selectedBranchId,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _report = report;
        _pdfPath = null;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _errorText = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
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
    await _loadReport();
  }

  Future<String?> _generatePdfIfNeeded({bool showSavedMessage = false}) async {
    final report = _report;
    if (report == null) {
      return null;
    }

    if (kIsWeb) {
      throw Exception(
        'Web preview me PDF export abhi supported nahi hai. Android/macOS app se export karein.',
      );
    }

    final existing = _pdfPath;
    if (existing != null && await File(existing).exists()) {
      return existing;
    }

    if (_exportingPdf) {
      return null;
    }

    setState(() {
      _exportingPdf = true;
    });

    try {
      final path = await ReportService.generateCompliancePdf(report: report);

      if (!mounted) {
        return null;
      }

      setState(() {
        _pdfPath = path;
      });

      if (showSavedMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF saved: $path')),
        );
      }
      return path;
    } finally {
      if (mounted) {
        setState(() {
          _exportingPdf = false;
        });
      }
    }
  }

  Future<void> _exportPdf() async {
    try {
      await _generatePdfIfNeeded(showSavedMessage: true);
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _openPdf() async {
    if (_openingPdf) {
      return;
    }

    setState(() {
      _openingPdf = true;
    });

    try {
      final path = await _generatePdfIfNeeded();
      if (path == null || !mounted) {
        return;
      }

      final result = await OpenFilex.open(path);
      if (!mounted) {
        return;
      }

      if (result.type != ResultType.done) {
        final message =
            result.message.isNotEmpty ? result.message : 'PDF open nahi hui.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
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
          _openingPdf = false;
        });
      }
    }
  }

  Future<void> _sharePdf() async {
    if (_sharingPdf) {
      return;
    }

    setState(() {
      _sharingPdf = true;
    });

    try {
      final path = await _generatePdfIfNeeded();
      if (path == null || !mounted) {
        return;
      }

      await Share.shareXFiles(
        [XFile(path)],
        text:
            'Compliance report (${_report?.monthKey ?? _monthKey(_selectedMonth)}) - ${_selectedBranchName.trim().isEmpty ? 'All Branches' : _selectedBranchName}',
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
          _sharingPdf = false;
        });
      }
    }
  }

  Widget _pill({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        borderRadius: BorderRadius.circular(999),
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

  Widget _metricTile({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 170, maxWidth: 220),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: _heading,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                color: _muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required bool loading,
    required VoidCallback? onPressed,
    bool primary = false,
  }) {
    return SizedBox(
      height: 40,
      child: primary
          ? FilledButton.icon(
              onPressed: loading ? null : onPressed,
              icon: loading
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(icon, size: 16),
              label: Text(label),
            )
          : OutlinedButton.icon(
              onPressed: loading ? null : onPressed,
              icon: loading
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(icon, size: 16),
              label: Text(label),
            ),
    );
  }

  Widget _filtersPanel() {
    return StreamBuilder<List<BranchProfile>>(
      stream: BranchService.branchesStream(),
      builder: (context, snapshot) {
        final branches = snapshot.data ?? <BranchProfile>[];
        final hasSelectedBranch = _selectedBranchId.isNotEmpty &&
            branches.any((branch) => branch.branchId == _selectedBranchId);
        final dropdownValue = hasSelectedBranch ? _selectedBranchId : '';

        if (!hasSelectedBranch && _selectedBranchId.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) {
              return;
            }
            setState(() {
              _selectedBranchId = '';
              _selectedBranchName = 'All Branches';
            });
            _loadReport();
          });
        }

        return _sectionCard(
          icon: Icons.tune_rounded,
          title: 'Report Filters',
          subtitle: 'Month, branch aur export actions control karein',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 620;
                  final monthBadge = Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Month: ${_monthKey(_selectedMonth)}',
                      style: const TextStyle(
                        color: _heading,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );

                  final changeButton = TextButton.icon(
                    onPressed: _pickMonth,
                    icon: const Icon(Icons.calendar_month_outlined, size: 16),
                    label: const Text('Change'),
                  );

                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        monthBadge,
                        const SizedBox(height: 8),
                        changeButton,
                      ],
                    );
                  }

                  return Row(
                    children: [
                      monthBadge,
                      const Spacer(),
                      changeButton,
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: dropdownValue,
                decoration: const InputDecoration(
                  labelText: 'Branch',
                  prefixIcon: Icon(Icons.location_city_outlined),
                ),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text('All Branches'),
                  ),
                  ...branches.map(
                    (branch) => DropdownMenuItem<String>(
                      value: branch.branchId,
                      child: Text('${branch.name} (${branch.code})'),
                    ),
                  ),
                ],
                onChanged: (value) {
                  final next = (value ?? '').trim().toLowerCase();
                  final selected = branches.where(
                    (branch) => branch.branchId == next,
                  );

                  final selectedName = next.isEmpty
                      ? 'All Branches'
                      : (selected.isEmpty
                          ? next.toUpperCase()
                          : selected.first.name);

                  setState(() {
                    _selectedBranchId = next;
                    _selectedBranchName = selectedName;
                  });
                  _loadReport();
                },
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _actionButton(
                    label: 'Refresh',
                    icon: Icons.refresh_rounded,
                    loading: _loading,
                    onPressed: _loadReport,
                    primary: true,
                  ),
                  _actionButton(
                    label: 'Export PDF',
                    icon: Icons.picture_as_pdf_outlined,
                    loading: _exportingPdf,
                    onPressed: _exportPdf,
                  ),
                  _actionButton(
                    label: 'Open PDF',
                    icon: Icons.open_in_new_rounded,
                    loading: _openingPdf,
                    onPressed: kIsWeb ? null : _openPdf,
                  ),
                  _actionButton(
                    label: 'Share PDF',
                    icon: Icons.share_outlined,
                    loading: _sharingPdf,
                    onPressed: kIsWeb ? null : _sharePdf,
                  ),
                ],
              ),
              if (kIsWeb)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFED7AA)),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: Color(0xFFB45309),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Web preview me PDF export/download supported nahi hai. Desktop ya Android app use karein.',
                          style: TextStyle(
                            color: Color(0xFF9A3412),
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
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

  Widget _summaryHero(ComplianceMonthlyReport report) {
    final expectedPresence =
        math.max(1, report.workforceCount * report.workingDaysCount);
    final attendanceRate = _percent(report.attendanceRecords, expectedPresence);
    final absenceRate =
        _percent(report.totalAbsentAcrossWorkingDays, expectedPresence);
    final punctualityRate = _percent(
      report.attendanceRecords - report.lateInRecords,
      math.max(1, report.attendanceRecords),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0B1738), Color(0xFF1948C7), Color(0xFF1E3A8A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A0F172A),
            blurRadius: 24,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Compliance Command Snapshot',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Month: ${report.monthKey}   |   Branch: ${report.branchName}',
            style: const TextStyle(
              color: Color(0xFFD0DEFF),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _pill(
                label: 'Workforce',
                value: '${report.workforceCount}',
                color: const Color(0xFFE2E8F0),
              ),
              _pill(
                label: 'Attendance',
                value: '${attendanceRate.toStringAsFixed(0)}%',
                color: const Color(0xFFDCFCE7),
              ),
              _pill(
                label: 'Absence',
                value: '${absenceRate.toStringAsFixed(0)}%',
                color: const Color(0xFFFFEDD5),
              ),
              _pill(
                label: 'Risk',
                value: '${report.suspiciousRecords}',
                color: const Color(0xFFFECACA),
              ),
              _pill(
                label: 'Punctuality',
                value: '${punctualityRate.toStringAsFixed(0)}%',
                color: const Color(0xFFBFDBFE),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _monthlyAuditCard(ComplianceMonthlyReport report) {
    return _sectionCard(
      icon: Icons.checklist_rtl_rounded,
      title: 'Monthly Audit',
      subtitle: 'Punch completeness aur anti-fraud flags',
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          _metricTile(
            label: 'Working Days',
            value: '${report.workingDaysCount}',
            icon: Icons.calendar_month_outlined,
            color: const Color(0xFF1D4ED8),
          ),
          _metricTile(
            label: 'Attendance Records',
            value: '${report.attendanceRecords}',
            icon: Icons.fact_check_outlined,
            color: const Color(0xFF0E7490),
          ),
          _metricTile(
            label: 'Complete Punch',
            value: '${report.completePunchRecords}',
            icon: Icons.check_circle_outline,
            color: const Color(0xFF15803D),
          ),
          _metricTile(
            label: 'Missing Punch-Out',
            value: '${report.missingPunchOutRecords}',
            icon: Icons.warning_amber_outlined,
            color: const Color(0xFFB45309),
          ),
          _metricTile(
            label: 'Mock Flags',
            value: '${report.mockLocationFlags}',
            icon: Icons.my_location_outlined,
            color: const Color(0xFFB91C1C),
          ),
          _metricTile(
            label: 'Liveness Flags',
            value: '${report.lowLivenessFlags}',
            icon: Icons.face_retouching_natural,
            color: const Color(0xFF7C3AED),
          ),
        ],
      ),
    );
  }

  Widget _overtimeCard(ComplianceMonthlyReport report) {
    final topEmployees = report.overtimeEmployees.take(8).toList();
    final maxHours = topEmployees.fold<double>(
      0,
      (maxValue, item) => math.max(maxValue, item.overtimeHours),
    );

    return _sectionCard(
      icon: Icons.more_time_rounded,
      title: 'Overtime Compliance',
      subtitle: 'OT load, breaches aur punctuality overview',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _metricTile(
                label: 'Total Overtime',
                value: '${_hours(report.overtimeHours)}h',
                icon: Icons.more_time_outlined,
                color: const Color(0xFF1D4ED8),
              ),
              _metricTile(
                label: 'OT Records',
                value: '${report.overtimeRecords}',
                icon: Icons.history_toggle_off,
                color: const Color(0xFF0E7490),
              ),
              _metricTile(
                label: 'OT Breaches',
                value: '${report.overtimeBreachRecords}',
                icon: Icons.error_outline,
                color: const Color(0xFFB91C1C),
              ),
              _metricTile(
                label: 'Late In',
                value: '${report.lateInRecords}',
                icon: Icons.login,
                color: const Color(0xFFB45309),
              ),
              _metricTile(
                label: 'Early Out',
                value: '${report.earlyOutRecords}',
                icon: Icons.logout,
                color: const Color(0xFF7C3AED),
              ),
            ],
          ),
          if (topEmployees.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'Top Overtime Contributors',
              style: TextStyle(
                color: _heading,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ...topEmployees.map((item) {
              final progress =
                  maxHours <= 0 ? 0.0 : item.overtimeHours / maxHours;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.employeeName,
                            style: const TextStyle(
                              color: _heading,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${_hours(item.overtimeHours)}h | ${item.overtimeDays} day(s)',
                          style: const TextStyle(
                            color: _muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        minHeight: 8,
                        value: progress,
                        color: const Color(0xFF2563EB),
                        backgroundColor: const Color(0xFFE2E8F0),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _absenceTrendCard(ComplianceMonthlyReport report) {
    final rows = _showOnlyWorkingDays
        ? report.absenceTrend.where((row) => !row.excluded).toList()
        : report.absenceTrend;

    final visibleRows = _expandAbsence ? rows : rows.take(14).toList();

    return _sectionCard(
      icon: Icons.stacked_line_chart_rounded,
      title: 'Absence Trend',
      subtitle: 'Daily presence vs absence with holiday exclusions',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Working Days Only'),
                selected: _showOnlyWorkingDays,
                onSelected: (_) {
                  setState(() {
                    _showOnlyWorkingDays = true;
                    _expandAbsence = false;
                  });
                },
              ),
              ChoiceChip(
                label: const Text('All Days'),
                selected: !_showOnlyWorkingDays,
                onSelected: (_) {
                  setState(() {
                    _showOnlyWorkingDays = false;
                    _expandAbsence = false;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Text(
              'Total Absent (Working Days): ${report.totalAbsentAcrossWorkingDays}',
              style: const TextStyle(
                color: _heading,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (rows.isEmpty)
            const Text('Selected filter me trend data available nahi hai.'),
          if (rows.isNotEmpty)
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: visibleRows.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final row = visibleRows[index];
                final statusColor = row.excluded
                    ? const Color(0xFF64748B)
                    : (row.absentCount > 0
                        ? const Color(0xFFB45309)
                        : const Color(0xFF15803D));

                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    height: 28,
                    width: 28,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      row.excluded ? Icons.event_busy : Icons.trending_up,
                      color: statusColor,
                      size: 16,
                    ),
                  ),
                  title: Text(
                    row.dateKey,
                    style: const TextStyle(
                      color: _heading,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: row.excluded
                      ? Text('Excluded: ${row.exclusionReason}')
                      : Text(
                          'Present: ${row.presentCount} | Absent: ${row.absentCount}',
                        ),
                );
              },
            ),
          if (rows.length > 14)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  setState(() {
                    _expandAbsence = !_expandAbsence;
                  });
                },
                child: Text(_expandAbsence ? 'Show Less' : 'Show More'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _auditActivityCard(ComplianceMonthlyReport report) {
    final modules = report.auditModuleCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final maxCount =
        modules.fold<int>(0, (maxValue, e) => math.max(maxValue, e.value));

    return _sectionCard(
      icon: Icons.rule_folder_outlined,
      title: 'Audit Activity',
      subtitle: 'Module-wise log volume for selected month',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (modules.isEmpty)
            const Text('Is month ke liye module activity nahi mili.'),
          if (modules.isNotEmpty)
            ...modules.map((entry) {
              final progress = maxCount <= 0 ? 0.0 : entry.value / maxCount;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.key,
                            style: const TextStyle(
                              color: _heading,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${entry.value}',
                          style: const TextStyle(
                            color: _muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        minHeight: 8,
                        value: progress,
                        color: const Color(0xFF0EA5E9),
                        backgroundColor: const Color(0xFFE2E8F0),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        titleSpacing: 10,
        title: const Text(
          'Compliance Reports',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF081734), Color(0xFF12357D)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          Positioned(
            top: -90,
            left: -60,
            child: Container(
              width: 280,
              height: 280,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0x251D4ED8), Color(0x1114B8A6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          ),
          Positioned(
            top: 420,
            right: -50,
            child: Container(
              width: 250,
              height: 250,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0x1F7C3AED), Color(0x111D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          ),
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            children: [
              _filtersPanel(),
              const SizedBox(height: 14),
              if (_loading)
                _sectionCard(
                  icon: Icons.hourglass_top_rounded,
                  title: 'Loading Report',
                  subtitle: 'Latest compliance insights fetch ho rahe hain',
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              if (!_loading && _errorText != null)
                _sectionCard(
                  icon: Icons.error_outline_rounded,
                  title: 'Report Load Failed',
                  subtitle: 'Please retry after checking configuration',
                  child: Text(
                    _errorText!,
                    style: const TextStyle(
                      color: Color(0xFF991B1B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (!_loading && _errorText == null && _report != null) ...[
                _summaryHero(_report!),
                const SizedBox(height: 12),
                _monthlyAuditCard(_report!),
                const SizedBox(height: 12),
                _overtimeCard(_report!),
                const SizedBox(height: 12),
                _absenceTrendCard(_report!),
                const SizedBox(height: 12),
                _auditActivityCard(_report!),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
