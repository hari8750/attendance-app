import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../services/calling_agent_service.dart';
import '../../services/calling_crm_service.dart';
import '../../services/notification_service.dart';
import '../../services/smartflo_ai_agent_service.dart';

class AiCallingAgentScreen extends StatefulWidget {
  const AiCallingAgentScreen({super.key});

  @override
  State<AiCallingAgentScreen> createState() => _AiCallingAgentScreenState();
}

class _AiCallingAgentScreenState extends State<AiCallingAgentScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final _formKey = GlobalKey<FormState>();
  final _leadIdController = TextEditingController();
  final _customerNameController = TextEditingController();
  final _customerPhoneController = TextEditingController();
  final _notesController = TextEditingController();
  final _followUpController = TextEditingController();
  final _estimatedRevenueController = TextEditingController();

  bool _loadingProfile = false;
  bool _isStartingCall = false;
  bool _isSaving = false;
  bool _autoSaveRemark = true;
  bool _hasProfile = false;
  bool _smartfloEnabled = true;
  bool _smartfloAiPhase1Enabled = false;
  String _smartfloAiPhase1StartUrl = '';
  String _smartfloAiPhase1ApiKey = '';
  String _smartfloAiPhase1VoiceId = '';
  String _smartfloAiPhase1VoiceName = '';
  String _smartfloAiPhase1Language = '';
  String _smartfloAiPhase1TtsProvider = '';
  String _smartfloAgentNumber = '';
  String _smartfloCallerId = '';
  String _uid = '';
  String _name = '';
  String _phone = '';
  String _role = 'employee';
  String _scriptTemplate = '';
  Map<String, String> _projectScripts = <String, String>{};
  Map<String, bool> _projectScriptEnabled = <String, bool>{};
  String _reportingManagerUid = '';
  String _teamLeadUid = '';

  String _lastResponseMessage = '';
  String _lastSessionId = '';
  String _lastCallId = '';
  bool _lastCallSuccess = false;
  int _lastCallAttempts = 0;
  String _lastSubmissionId = '';
  String _lastSubmissionMode = '';
  DateTime? _nextActionAt;

  static const List<String> _projectOptions = <String>[
    'ALL',
    'PRE_OB',
    'POST_OB',
    'FOD_TRACKER',
  ];
  static const List<String> _statusOptions = <String>[
    'NEW',
    'IN_PROGRESS',
    'CONNECTED',
    'NO_ANSWER',
    'CALLBACK',
    'FOLLOW_UP',
    'INTERESTED',
    'NOT_INTERESTED',
  ];
  static const List<String> _priorityOptions = <String>[
    'LOW',
    'MEDIUM',
    'HIGH',
  ];
  static const Map<String, int> _followUpMinutes = <String, int>{
    'NO_ANSWER': 240,
    'CALLBACK': 120,
    'FOLLOW_UP': 1440,
    'INTERESTED': 180,
    'NOT_INTERESTED': 720,
    'CONNECTED': 0,
    'IN_PROGRESS': 0,
    'NEW': 0,
  };

  String _selectedProject = 'ALL';
  String _selectedStatus = 'NEW';
  String _selectedPriority = 'MEDIUM';

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _leadIdController.dispose();
    _customerNameController.dispose();
    _customerPhoneController.dispose();
    _notesController.dispose();
    _followUpController.dispose();
    _estimatedRevenueController.dispose();
    super.dispose();
  }

  String _text(dynamic value, {String fallback = ''}) {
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

  double _doubleValue(dynamic value, {double fallback = 0}) {
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      return double.tryParse(value.trim()) ?? fallback;
    }
    return fallback;
  }

  DateTime? _resolveNextActionAt() {
    final status = _safeStatus(_selectedStatus);
    final minutes = _followUpMinutes[status];
    if (minutes == null || minutes <= 0) {
      return null;
    }
    return DateTime.now().add(Duration(minutes: minutes));
  }

  String _formatDateTime(DateTime? value) {
    if (value == null) {
      return 'Not set';
    }
    final y = value.year.toString().padLeft(4, '0');
    final m = value.month.toString().padLeft(2, '0');
    final d = value.day.toString().padLeft(2, '0');
    final h = value.hour.toString().padLeft(2, '0');
    final min = value.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
  }

  String _qualityScoreNote(int score) {
    if (score >= 85) {
      return 'Excellent call readiness';
    }
    if (score >= 70) {
      return 'Good, thoda aur details add karo';
    }
    if (score >= 50) {
      return 'Medium readiness, follow-up note improve karo';
    }
    return 'Low readiness - notes aur lead details complete karo';
  }

  int _qualityScore({
    required String script,
    required String status,
    required String priority,
    required String notes,
  }) {
    var score = 0;
    final cleanName = _text(_customerNameController.text);
    if (cleanName.isNotEmpty) {
      score += 15;
    }
    if (_smartfloPhone(_customerPhoneController.text).isNotEmpty) {
      score += 30;
    }
    if (script.isNotEmpty) {
      score += 20;
    }
    if (notes.trim().isNotEmpty) {
      score += 20;
    }
    if (_leadIdController.text.trim().isNotEmpty) {
      score += 5;
    }
    if (_followUpController.text.trim().isNotEmpty) {
      score += 5;
    }
    if (priority == 'HIGH') {
      score += 5;
    }
    if (status == 'NO_ANSWER' ||
        status == 'CALLBACK' ||
        status == 'FOLLOW_UP') {
      score += 5;
    }
    return math.min(100, score);
  }

  String _fallbackSuggestion() {
    final status = _safeStatus(_selectedStatus);
    switch (status) {
      case 'NO_ANSWER':
        return 'No answer: 1) whatsapp short message, 2) retry after 4h.';
      case 'CALLBACK':
        return 'Customer ne callback manga hai — follow-up time confirm karo.';
      case 'FOLLOW_UP':
        return 'Follow-up required: issue/objection close karke next action lock karo.';
      case 'INTERESTED':
        return 'Interested lead: 24h ke andar next step aur commitment lock karo.';
      case 'NOT_INTERESTED':
        return 'Not interested: final remark + proper reason capture karke close karo.';
      case 'IN_PROGRESS':
        return 'Lead active hai — next 2h me status refresh karke call karo.';
      default:
        return 'Status based follow-up suggestion apply karo.';
    }
  }

  String _buildSuggestedNotesDraft() {
    final customerName =
        _text(_customerNameController.text, fallback: 'Customer');
    final status = _safeStatus(_selectedStatus);
    final priority = _safePriority(_selectedPriority);
    final obType = _safeObType(_selectedProject);

    final draft = CallingAgentService.buildRemarkDraft(
      customerName: customerName,
      outcome: status,
      status: status,
      priority: priority,
      obType: obType,
      lifecycleStatus: '',
    );
    final quickNotes = CallingAgentService.quickNotesForOutcome(
      outcome: status,
      obType: obType,
    );
    final quickText = quickNotes
        .asMap()
        .entries
        .map((entry) => '${entry.key + 1}. ${entry.value}')
        .join('\n');
    return '$draft\n\nQuick suggestions:\n$quickText';
  }

  double _estimatedRevenue() {
    final explicit = _doubleValue(_estimatedRevenueController.text);
    if (explicit > 0) {
      return explicit;
    }

    final status = _safeStatus(_selectedStatus);
    final priority = _safePriority(_selectedPriority);
    if (status == 'INTERESTED') {
      return priority == 'HIGH' ? 12000 : (priority == 'LOW' ? 6000 : 9000);
    }
    if (status == 'FOLLOW_UP') {
      return priority == 'HIGH' ? 7000 : (priority == 'LOW' ? 3500 : 5000);
    }
    if (status == 'CALLBACK') {
      return priority == 'HIGH' ? 5000 : (priority == 'LOW' ? 1500 : 2500);
    }
    if (status == 'NOT_INTERESTED') {
      return priority == 'HIGH' ? 2500 : 1000;
    }
    return priority == 'HIGH' ? 3000 : (priority == 'LOW' ? 800 : 1500);
  }

  String _estimatedRevenueLabel() {
    final amount = _estimatedRevenue();
    if (amount <= 0) {
      return '₹0';
    }
    if (amount % 1 == 0) {
      return '₹${amount.toInt()}';
    }
    return '₹${amount.toStringAsFixed(2)}';
  }

  String _extractFirstTextFromAiResponse(
    Map<String, dynamic>? response,
    List<String> keys,
  ) {
    if (response == null) {
      return '';
    }
    for (final key in keys) {
      final value = response[key];
      final text = _text(value);
      if (text.isNotEmpty) {
        return text;
      }
    }
    return '';
  }

  String _extractAiRemarkPayload(Map<String, dynamic>? response) {
    final details = <String>[
      _extractFirstTextFromAiResponse(response, <String>[
        'remark',
        'notes',
        'aiNotes',
        'call_notes',
        'comment',
      ]),
      _extractFirstTextFromAiResponse(response, <String>[
        'summary',
        'transcriptSummary',
        'callSummary',
      ]),
    ];

    return details
        .where((item) => item.isNotEmpty)
        .map((item) => 'AI Data: $item')
        .join('\n');
  }

  String _buildAutoRemarkText({
    required String existingNotes,
    String? statusFromAi,
    String? followUpFromAi,
    Map<String, dynamic>? response,
  }) {
    final parts = <String>[
      existingNotes.trim().isNotEmpty
          ? existingNotes.trim()
          : _buildSuggestedNotesDraft(),
    ];

    final metadata = <String>[];
    if (statusFromAi != null && statusFromAi.trim().isNotEmpty) {
      metadata.add('Derived status: ${statusFromAi.trim().toUpperCase()}');
    }
    if (followUpFromAi != null && followUpFromAi.trim().isNotEmpty) {
      metadata.add('Suggested follow-up: $followUpFromAi');
    }
    if (_lastSessionId.isNotEmpty) {
      metadata.add('Session ID: $_lastSessionId');
    }
    if (_lastCallId.isNotEmpty) {
      metadata.add('Call ID: $_lastCallId');
    }
    if (metadata.isNotEmpty) {
      parts.add(metadata.join(' | '));
    }

    final responseInfo = _extractAiRemarkPayload(response);
    if (responseInfo.isNotEmpty) {
      parts.add(responseInfo);
    }

    final responseMessage = _extractFirstTextFromAiResponse(
      response,
      <String>['message', 'status', 'result'],
    );
    if (responseMessage.isNotEmpty &&
        !_lastResponseMessage.toLowerCase().contains(
              responseMessage.toLowerCase(),
            )) {
      parts.add('AI response: $responseMessage');
    }

    if (!_lastResponseMessage.isEmpty &&
        !_lastResponseMessage.toLowerCase().contains(
              _text(responseMessage).toLowerCase(),
            )) {
      parts.add('AI result: $_lastResponseMessage');
    }

    return parts.join('\n');
  }

  String _safeRemarkSaveModeLabel() {
    final mode = _lastSubmissionMode.trim().toUpperCase();
    if (mode.isEmpty) {
      return 'No remark saved yet';
    }
    if (mode == 'AUTO') {
      return 'Auto saved';
    }
    return 'Saved manually';
  }

  Future<String?> _saveAiCallingSubmission({
    required bool isAuto,
    String? customNotes,
    String? customFollowUp,
    bool silent = false,
  }) async {
    if (_isSaving) {
      return null;
    }
    if (!_hasProfile) {
      await _loadProfile();
      if (!_hasProfile) {
        return null;
      }
    }

    final customerName =
        _text(_customerNameController.text, fallback: 'Customer');
    final phone = _smartfloPhone(_customerPhoneController.text);
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Customer number valid karein.')));
      return null;
    }

    final notes = _text(customNotes ?? _notesController.text);
    final followUpNote = _text(customFollowUp ?? _followUpController.text);

    setState(() {
      _isSaving = true;
    });

    try {
      final now = DateTime.now();
      final status = _safeStatus(_selectedStatus);
      final priority = _safePriority(_selectedPriority);
      final project = _safeObType(_selectedProject);
      final script = _scriptPreview;
      final qualityScore = _qualityScore(
        script: script,
        status: status,
        priority: priority,
        notes: notes,
      );
      final qualityLabel = _qualityScoreNote(qualityScore);
      final estimatedRevenue = _estimatedRevenue();
      final fallbackPlan = _fallbackSuggestion();

      if (_nextActionAt == null) {
        _autoSetNextActionFromStatus();
      }

      final docRef = await _db.collection('ai_calling_agent_submissions').add({
        'agentUid': _uid,
        'agentName': _name,
        'agentRole': _role,
        'agentPhone': _phone,
        'reportingManagerUid': _reportingManagerUid,
        'teamLeadUid': _teamLeadUid,
        'leadId': _leadIdController.text.trim(),
        'customerName': customerName,
        'customerNumber': phone,
        'agentNumber': _smartfloPhone(_resolvedSmartfloAgentNumber()),
        'callerId': _smartfloPhone(_smartfloCallerId),
        'status': status,
        'priority': priority,
        'project': project,
        'script': script,
        'notes': notes,
        'followUpNote': followUpNote,
        'estimatedRevenue': estimatedRevenue,
        'qualityScore': qualityScore,
        'qualityLabel': qualityLabel,
        'fallbackPlan': fallbackPlan,
        'scriptVersionHint': 'AI_CALLING_AGENT_SCREEN_V1',
        if (_nextActionAt != null)
          'nextActionAt': Timestamp.fromDate(_nextActionAt!),
        'nextActionSuggestedBy': 'status_auto_rules',
        'result': {
          'success': _lastCallSuccess,
          'message': _text(_lastResponseMessage),
          'attempts': _lastCallAttempts,
          'sessionId': _lastSessionId,
          'callId': _lastCallId,
          'timestamp': now.toIso8601String(),
          'saveMode': isAuto ? 'AUTO' : 'MANUAL',
        },
        'createdBy': _uid,
        'agentContext': {
          'role': _role,
          'version': 1,
        },
        'createdAt': Timestamp.fromDate(now),
        'source': 'AI_CALLING_AGENT',
        'autoSaveMode': isAuto ? 'AUTO' : 'MANUAL',
      });

      final notifiedAdminCount = await _notifyAdmins(
        submissionId: docRef.id,
        customerName: customerName,
        phone: phone,
        qualityLabel: qualityLabel,
        estimatedRevenue: estimatedRevenue,
        qualityScore: qualityScore,
        fallbackPlan: fallbackPlan,
        nextActionAt: _nextActionAt,
        isAuto: isAuto,
      );

      if (!mounted) {
        return null;
      }

      setState(() {
        _lastSubmissionId = docRef.id;
        _lastSubmissionMode = isAuto ? 'AUTO' : 'MANUAL';
      });

      if (!silent) {
        final label = isAuto ? 'Auto remark' : 'Remark';
        final notifyHint = notifiedAdminCount > 0
            ? ' | Admin notify: $notifiedAdminCount'
            : ' | Admin notify pending';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$label saved$notifyHint. Ref: ${docRef.id.substring(0, 6)}',
            ),
          ),
        );
      }

      return docRef.id;
    } catch (error) {
      if (!mounted) {
        return null;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _autoSetNextActionFromStatus() {
    final nextAt = _resolveNextActionAt();
    setState(() {
      _nextActionAt = nextAt;
    });
  }

  void _handleStatusChanged(String value) {
    final oldStatus = _selectedStatus;
    setState(() {
      _selectedStatus = value;
      _autoSetNextActionFromStatus();
      if (_notesController.text.trim().isNotEmpty &&
          oldStatus == _safeStatus(_selectedStatus)) {
        return;
      }
      _followUpController.text = _fallbackSuggestion();
    });
  }

  void _applyDraftNotes() {
    final draft = _buildSuggestedNotesDraft();
    setState(() {
      _notesController.text = draft;
    });
  }

  void _applyFollowUpSuggestion() {
    final suggestion = _fallbackSuggestion();
    setState(() {
      _followUpController.text = suggestion;
      _autoSetNextActionFromStatus();
    });
  }

  bool _bool(dynamic value, {bool fallback = false}) {
    if (value is bool) {
      return value;
    }
    return fallback;
  }

  Map<String, String> _stringMap(dynamic raw) {
    if (raw is! Map) {
      return <String, String>{};
    }
    final output = <String, String>{};
    for (final entry in raw.entries) {
      final key = _text(entry.key).toUpperCase();
      final value = _text(entry.value);
      if (key.isEmpty || value.isEmpty) {
        continue;
      }
      output[key] = value;
    }
    return output;
  }

  Map<String, bool> _boolMap(dynamic raw) {
    if (raw is! Map) {
      return <String, bool>{};
    }
    final output = <String, bool>{};
    for (final entry in raw.entries) {
      final key = _text(entry.key).toUpperCase();
      if (key.isEmpty) {
        continue;
      }
      if (entry.value is bool) {
        output[key] = entry.value as bool;
      }
    }
    return output;
  }

  String _normalizedProjectKey(String raw) {
    final normalized = _text(raw).toUpperCase().replaceAll('_', ' ').trim();
    if (normalized == 'ALL') {
      return 'ALL';
    }
    if (normalized == 'PREOB') {
      return 'PRE_OB';
    }
    if (normalized == 'POSTOB') {
      return 'POST_OB';
    }
    if (normalized == 'FODTRACKER') {
      return 'FOD_TRACKER';
    }
    final withUnderscore = normalized.replaceAll(' ', '_');
    if (withUnderscore == 'PRE_OB' ||
        withUnderscore == 'POST_OB' ||
        withUnderscore == 'FOD_TRACKER') {
      return withUnderscore;
    }
    return 'ALL';
  }

  String _safePriority(String raw) {
    final safe = _text(raw, fallback: 'MEDIUM').toUpperCase();
    if (safe == 'LOW' || safe == 'MEDIUM' || safe == 'HIGH') {
      return safe;
    }
    return 'MEDIUM';
  }

  String _safeStatus(String raw) {
    final safe = _text(raw, fallback: 'NEW').toUpperCase().replaceAll('-', '_');
    if (safe == 'IN_PROGRESS' ||
        safe == 'CONNECTED' ||
        safe == 'NO_ANSWER' ||
        safe == 'CALLBACK' ||
        safe == 'FOLLOW_UP' ||
        safe == 'INTERESTED' ||
        safe == 'NOT_INTERESTED' ||
        safe == 'NEW') {
      return safe;
    }
    return 'NEW';
  }

  String _safeObType(String raw) {
    final normalized = _normalizedProjectKey(raw);
    if (normalized == 'PRE_OB' ||
        normalized == 'POST_OB' ||
        normalized == 'FOD_TRACKER' ||
        normalized == 'ALL') {
      return normalized;
    }
    return 'ALL';
  }

  String _smartfloPhone(String raw) {
    var digits = raw.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) {
      return '';
    }
    if (digits.startsWith('+')) {
      digits = digits.substring(1);
    }
    if (digits.startsWith('00') && digits.length > 2) {
      digits = digits.substring(2);
    }
    if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    if (digits.length == 10) {
      digits = '91$digits';
    }
    return digits;
  }

  String _resolvedSmartfloAgentNumber() {
    if (_smartfloAgentNumber.trim().isNotEmpty) {
      return _smartfloAgentNumber;
    }
    return _phone;
  }

  String _resolvedScriptTemplate() {
    final projectKey = _normalizedProjectKey(_selectedProject);
    final projectEnabled = _projectScriptEnabled[projectKey];
    final allEnabled = _projectScriptEnabled['ALL'];
    if (projectEnabled == false) {
      return '';
    }
    if (projectEnabled == null && allEnabled == false) {
      return '';
    }

    final projectTemplate = _projectScripts[projectKey] ?? '';
    if (projectTemplate.trim().isNotEmpty) {
      return projectTemplate.trim();
    }

    if (_scriptTemplate.trim().isEmpty) {
      return '';
    }
    if (allEnabled == false) {
      return '';
    }
    return _scriptTemplate.trim();
  }

  String _buildScriptPreview({
    required String customerName,
    required String customerNumber,
  }) {
    final template = _resolvedScriptTemplate();
    final brief = CallingAgentService.buildBrief(
      greeting: _text(_greetingText()),
      customerName: customerName,
      callerName: _name,
      modeLabel: _smartfloAiPhase1Enabled ? 'Smartflo AI Phase-1' : 'AI',
      status: _safeStatus(_selectedStatus),
      priority: _safePriority(_selectedPriority),
      obType: _safeObType(_selectedProject),
      lifecycleStatus: '',
      lastOutcome: _safeStatus(_selectedStatus),
    );

    if (template.isEmpty) {
      return brief.script;
    }

    final replacements = <String, String>{
      '{greeting}': _greetingText(),
      '{customerName}': customerName,
      '{firstName}': _firstName(customerName),
      '{callerName}': _name,
      '{mode}': 'AI Calling Agent',
      '{project}': _normalizedProjectKey(_selectedProject),
      '{status}': _safeStatus(_selectedStatus),
      '{priority}': _safePriority(_selectedPriority),
      '{obType}': _normalizedProjectKey(_selectedProject),
      '{lifecycleStatus}': '',
      '{lastOutcome}': _safeStatus(_selectedStatus),
      '{customerPhone}': customerNumber,
    };
    var finalScript = template;
    replacements.forEach((placeholder, value) {
      finalScript = finalScript.replaceAll(placeholder, value);
    });
    finalScript = finalScript.trim();
    if (finalScript.isNotEmpty) {
      return finalScript;
    }
    return brief.script;
  }

  String _firstName(String name) {
    final clean = name.trim();
    if (clean.isEmpty) {
      return 'Customer';
    }
    return clean.split(RegExp(r'\s+')).first;
  }

  String _greetingText() {
    final hour = DateTime.now().hour;
    if (hour < 12) {
      return 'Good morning';
    }
    if (hour < 17) {
      return 'Good afternoon';
    }
    return 'Good evening';
  }

  String get _scriptPreview {
    final customerName =
        _text(_customerNameController.text, fallback: 'Customer');
    final customerPhone = _smartfloPhone(_customerPhoneController.text);
    return _buildScriptPreview(
      customerName: customerName,
      customerNumber: customerPhone,
    );
  }

  Future<void> _loadProfile() async {
    if (_loadingProfile) {
      return;
    }
    setState(() {
      _loadingProfile = true;
    });

    try {
      final profile = await CallingCrmService.fetchCurrentUserProfile();
      final uid = _text(profile['uid']);
      if (uid.isEmpty) {
        throw Exception('Login required.');
      }

      final role = _text(profile['role'], fallback: 'employee').toLowerCase();
      final name = _text(profile['name'], fallback: uid);
      final phone = _text(profile['phone'], fallback: '');
      final smartfloEnabled = _bool(profile['smartfloEnabled'], fallback: true);
      final agentNumber = _text(profile['smartfloAgentNumber']);
      final callerId = _text(profile['smartfloCallerId']);
      final aiEnabled = profile['smartfloAiPhase1Enabled'] == true ||
          profile['aiCallingAgentEnabled'] == true;
      final startUrl = _text(
        profile['smartfloAiPhase1StartUrl'],
        fallback: _text(
          profile['smartfloAiAgentStartUrl'],
          fallback: _text(profile['aiCallingAgentStartUrl']),
        ),
      );
      final apiKey = _text(
        profile['smartfloAiPhase1ApiKey'],
        fallback: _text(
          profile['smartfloAiAgentApiKey'],
          fallback: _text(profile['aiCallingAgentApiKey']),
        ),
      );
      final aiVoiceId = _text(
        profile['smartfloAiPhase1VoiceId'],
        fallback: _text(profile['aiCallingAgentVoiceId']),
      );
      final aiVoiceName = _text(
        profile['smartfloAiPhase1VoiceName'],
        fallback: _text(profile['aiCallingAgentVoiceName']),
      );
      final aiLanguage = _text(
        profile['smartfloAiPhase1Language'],
        fallback: _text(profile['aiCallingAgentLanguage']),
      );
      final aiTtsProvider = _text(profile['smartfloAiPhase1TtsProvider']);
      final scriptTemplate = _text(
        profile['callingAgentScriptTemplate'],
        fallback: _text(
          profile['callingScriptTemplate'],
          fallback: _text(profile['aiCallingAgentScriptTemplate']),
        ),
      );
      final projectScripts = _stringMap(profile['callingAgentProjectScripts']);
      final projectEnabled =
          _boolMap(profile['callingAgentProjectScriptEnabled']);
      final reportingManagerUid = _text(profile['managerUid']);
      final teamLeadUid = _text(profile['teamLeadUid']);

      if (!mounted) {
        return;
      }

      setState(() {
        _uid = uid;
        _role = role;
        _name = name;
        _phone = phone;
        _smartfloEnabled = smartfloEnabled;
        _smartfloAiPhase1Enabled = aiEnabled && startUrl.trim().isNotEmpty;
        _smartfloAiPhase1StartUrl = startUrl.trim();
        _smartfloAiPhase1ApiKey = apiKey;
        _smartfloAiPhase1VoiceId = aiVoiceId;
        _smartfloAiPhase1VoiceName = aiVoiceName;
        _smartfloAiPhase1Language = aiLanguage;
        _smartfloAiPhase1TtsProvider = aiTtsProvider;
        _smartfloAgentNumber = agentNumber;
        _smartfloCallerId = callerId;
        _scriptTemplate = scriptTemplate;
        _projectScripts = projectScripts;
        _projectScriptEnabled = <String, bool>{
          'ALL': true,
          ...projectEnabled,
        };
        _reportingManagerUid = reportingManagerUid;
        _teamLeadUid = teamLeadUid;
        _hasProfile = true;
      });
      _autoSetNextActionFromStatus();
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _loadingProfile = false;
        });
      }
    }
  }

  Future<void> _startAiCall() async {
    if (_isStartingCall || !_hasProfile) {
      return;
    }

    final phone = _smartfloPhone(_customerPhoneController.text);
    final customerName =
        _text(_customerNameController.text, fallback: 'Customer');
    if (_formKey.currentState?.validate() != true || phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Customer phone number valid nahi hai.')),
      );
      return;
    }

    if (!_smartfloEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Smartflo disabled hai. Admin se enable karwayein.')),
      );
      return;
    }
    if (!_smartfloAiPhase1Enabled || _smartfloAiPhase1StartUrl.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'AI Phase-1 start URL/setting missing hai. Admin se confirm karein.',
          ),
        ),
      );
      return;
    }

    final endpoint = Uri.tryParse(_smartfloAiPhase1StartUrl.trim());
    if (endpoint == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('AI start URL invalid format me hai.')),
      );
      return;
    }

    final agentNumber = _smartfloPhone(_resolvedSmartfloAgentNumber());
    final callerId = _smartfloPhone(_smartfloCallerId);
    if (agentNumber.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Agent number missing hai. Profile me set karein.')),
      );
      return;
    }

    setState(() {
      _isStartingCall = true;
      _lastResponseMessage = 'AI call start ho rahi hai...';
      _lastSessionId = '';
      _lastCallId = '';
      _lastCallSuccess = false;
      _lastCallAttempts = 0;
    });
    _autoSetNextActionFromStatus();

    try {
      final result = await SmartfloAiAgentService.startPhase1Call(
        endpoint: endpoint,
        apiKey: _smartfloAiPhase1ApiKey,
        maxRetries: 2,
        payload: SmartfloAiPhase1StartRequest(
          leadId: _leadIdController.text.trim(),
          customerName: customerName,
          customerNumber: phone,
          agentNumber: agentNumber,
          callerId: callerId,
          agentUid: _uid,
          agentName: _name,
          obType: _normalizedProjectKey(_selectedProject),
          status: _safeStatus(_selectedStatus),
          priority: _safePriority(_selectedPriority),
          voiceId: _smartfloAiPhase1VoiceId,
          voiceName: _smartfloAiPhase1VoiceName,
          language: _smartfloAiPhase1Language,
          ttsProvider: _smartfloAiPhase1TtsProvider,
        ),
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _lastCallSuccess = result.success;
        _lastResponseMessage = result.message;
        _lastSessionId = result.sessionId;
        _lastCallId = result.callId;
        _lastCallAttempts = result.attempts;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.message)),
      );

      if (result.success && _autoSaveRemark && mounted) {
        final autoNotes = _buildAutoRemarkText(
          existingNotes: _notesController.text,
          statusFromAi: _extractFirstTextFromAiResponse(
            result.responseBody,
            <String>['status', 'outcome', 'state', 'callStatus'],
          ),
          followUpFromAi: _extractFirstTextFromAiResponse(
            result.responseBody,
            <String>[
              'followUp',
              'follow_up',
              'followUpSuggestion',
              'nextFollowUp',
            ],
          ),
          response: result.responseBody,
        );

        final followUp = _text(_followUpController.text).isNotEmpty
            ? _text(_followUpController.text)
            : _fallbackSuggestion();

        await _saveAiCallingSubmission(
          isAuto: true,
          customNotes: autoNotes,
          customFollowUp: followUp,
          silent: false,
        );
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastCallSuccess = false;
        _lastResponseMessage = error.toString().replaceFirst('Exception: ', '');
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_lastResponseMessage)),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isStartingCall = false;
        });
      }
    }
  }

  Future<List<String>> _adminUserIds() async {
    final adminUids = <String>{};
    final users = await _db.collection('users').get();
    for (final doc in users.docs) {
      final data = doc.data();
      final role = _text(data['role']).toLowerCase();
      final isAdminFlag = data['isAdmin'] == true;
      if (role == 'admin' ||
          role == 'owner' ||
          role == 'employer' ||
          role == 'superadmin' ||
          role == 'manager' ||
          role == 'hr' ||
          role.contains('admin') ||
          isAdminFlag) {
        adminUids.add(doc.id);
      }
    }
    if (_reportingManagerUid.isNotEmpty) {
      adminUids.add(_reportingManagerUid);
    }
    if (_teamLeadUid.isNotEmpty) {
      adminUids.add(_teamLeadUid);
    }
    final currentRole = _role.trim().toLowerCase();
    final senderIsAdminLike = currentRole == 'admin' ||
        currentRole == 'owner' ||
        currentRole == 'employer' ||
        currentRole == 'superadmin' ||
        currentRole == 'manager' ||
        currentRole == 'hr' ||
        currentRole.contains('admin');
    if (!senderIsAdminLike) {
      adminUids.remove(_uid);
    } else if (adminUids.length > 1) {
      adminUids.remove(_uid);
    }
    if (adminUids.isEmpty && senderIsAdminLike) {
      adminUids.add(_uid);
    }
    return adminUids.toList();
  }

  Future<int> _notifyAdmins({
    required String submissionId,
    required String customerName,
    required String phone,
    required String qualityLabel,
    required double estimatedRevenue,
    required int qualityScore,
    required String fallbackPlan,
    DateTime? nextActionAt,
    bool isAuto = false,
  }) async {
    final adminIds = await _adminUserIds();
    if (adminIds.isEmpty) {
      return 0;
    }

    final title = 'AI Calling Agent Data Received';
    final body =
        'Agent ${_name.isEmpty ? 'Employee' : _name} ne ${customerName.isEmpty ? 'customer' : customerName} ke liye data bheja.';
    final status = _safeStatus(_selectedStatus);
    final priority = _safePriority(_selectedPriority);
    final project = _normalizedProjectKey(_selectedProject);
    final payload = <String, dynamic>{
      'submissionId': submissionId,
      'agentUid': _uid,
      'agentName': _name,
      'leadId': _leadIdController.text.trim(),
      'customerName': customerName,
      'customerPhone': phone,
      'status': status,
      'priority': priority,
      'project': project,
      'screen': 'AI_CALLING_AGENT',
      'sessionId': _lastSessionId,
      'callId': _lastCallId,
      'qualityScore': qualityScore,
      'qualityLabel': qualityLabel,
      'estimatedRevenue': estimatedRevenue,
      'fallbackPlan': fallbackPlan,
      'saveMode': isAuto ? 'AUTO' : 'MANUAL',
    };
    if (nextActionAt != null) {
      payload['nextActionAt'] = Timestamp.fromDate(nextActionAt);
    }
    payload['callAttempts'] = _lastCallAttempts;
    var sent = 0;
    for (final adminUid in adminIds) {
      try {
        await NotificationService.createUserNotification(
          userId: adminUid,
          type: 'AI_CALLING_AGENT_DATA',
          title: title,
          body: body,
          data: payload,
        );
        sent += 1;
      } catch (_) {
        // Notification failures should not block submission.
      }
    }
    return sent;
  }

  Future<void> _saveAndSendToAdmin() async {
    await _saveAiCallingSubmission(isAuto: false);
  }

  Widget _inputField({
    required String label,
    required TextEditingController controller,
    String? hint,
    TextInputType keyboardType = TextInputType.text,
    int? maxLines,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator ??
          (value) {
            final clean = value?.trim() ?? '';
            if (clean.isEmpty) {
              return '$label required hai.';
            }
            return null;
          },
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) {
        if (mounted) {
          setState(() {});
        }
      },
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> options,
    required void Function(String) onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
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

  Widget _statusChip() {
    final statusColor = _lastCallSuccess
        ? const Color(0xFF15803D)
        : (_lastResponseMessage.isEmpty
            ? Colors.grey
            : const Color(0xFFB91C1C));
    final text = _lastResponseMessage.isEmpty
        ? 'No Action Yet'
        : (_lastCallSuccess ? 'AI Call Success' : 'AI Call Error');
    return Chip(
      label: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: statusColor,
    );
  }

  Widget _metaChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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

  @override
  Widget build(BuildContext context) {
    final isBusy = _isStartingCall || _isSaving || _loadingProfile;

    return Scaffold(
      backgroundColor: const Color(0xFFEFF3FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: const Text(
          'AI Calling Agent',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Profile',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: isBusy ? null : _loadProfile,
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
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
            Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Agent: $_name (${_role.isEmpty ? 'employee' : _role})',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Smartflo AI Config: '
                            '${_smartfloEnabled && _smartfloAiPhase1Enabled ? 'Ready' : 'Not Ready'}',
                            style: TextStyle(
                              color:
                                  _smartfloEnabled && _smartfloAiPhase1Enabled
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFFB91C1C),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          if (_smartfloAiPhase1VoiceId.isNotEmpty ||
                              _smartfloAiPhase1VoiceName.isNotEmpty ||
                              _smartfloAiPhase1Language.isNotEmpty ||
                              _smartfloAiPhase1TtsProvider.isNotEmpty)
                            const SizedBox(height: 6),
                          if (_smartfloAiPhase1VoiceId.isNotEmpty)
                            Text(
                              'AI Voice: ${_smartfloAiPhase1VoiceId}',
                              style: const TextStyle(
                                color: Color(0xFF334155),
                                fontSize: 12.5,
                              ),
                            ),
                          if (_smartfloAiPhase1VoiceName.isNotEmpty)
                            Text(
                              'Voice Name: ${_smartfloAiPhase1VoiceName}',
                              style: const TextStyle(
                                color: Color(0xFF334155),
                                fontSize: 12.5,
                              ),
                            ),
                          if (_smartfloAiPhase1Language.isNotEmpty)
                            Text(
                              'Language: ${_smartfloAiPhase1Language}',
                              style: const TextStyle(
                                color: Color(0xFF334155),
                                fontSize: 12.5,
                              ),
                            ),
                          if (_smartfloAiPhase1TtsProvider.isNotEmpty)
                            Text(
                              'TTS Provider: ${_smartfloAiPhase1TtsProvider}',
                              style: const TextStyle(
                                color: Color(0xFF334155),
                                fontSize: 12.5,
                              ),
                            ),
                          if (_loadingProfile) const SizedBox(height: 8),
                          if (_loadingProfile)
                            const LinearProgressIndicator(minHeight: 2),
                          if (!_loadingProfile && !_hasProfile)
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text(
                                'Profile load karo ya Refresh dabao.',
                                style: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _inputField(
                            label: 'Lead ID',
                            controller: _leadIdController,
                            hint: 'Optional',
                            maxLines: 1,
                            validator: (_) => null,
                          ),
                          const SizedBox(height: 10),
                          _inputField(
                            label: 'Customer Name',
                            controller: _customerNameController,
                            hint: 'Customer naam likhein',
                            validator: (value) {
                              final clean = _text(value);
                              if (clean.isEmpty) {
                                return 'Customer name required hai.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 10),
                          _inputField(
                            label: 'Customer Phone',
                            controller: _customerPhoneController,
                            hint: '10-digit number',
                            keyboardType: TextInputType.phone,
                            validator: (value) {
                              final clean = _smartfloPhone(_text(value));
                              if (clean.isEmpty) {
                                return 'Valid phone number dalein.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _dropdown(
                                  label: 'Project',
                                  value: _selectedProject,
                                  options: _projectOptions,
                                  onChanged: (value) =>
                                      _selectedProject = value,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _dropdown(
                                  label: 'Status',
                                  value: _selectedStatus,
                                  options: _statusOptions,
                                  onChanged: _handleStatusChanged,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _dropdown(
                            label: 'Priority',
                            value: _selectedPriority,
                            options: _priorityOptions,
                            onChanged: (value) => _selectedPriority = value,
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 110,
                            child: TextFormField(
                              controller: _estimatedRevenueController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Estimated Revenue (optional)',
                                hintText: 'Manual value, optional, e.g. 5000',
                                alignLabelWithHint: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) {
                                if (mounted) {
                                  setState(() {});
                                }
                              },
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 120,
                            child: TextFormField(
                              controller: _notesController,
                              maxLines: null,
                              expands: true,
                              keyboardType: TextInputType.multiline,
                              decoration: const InputDecoration(
                                labelText: 'Notes (optional)',
                                alignLabelWithHint: true,
                                border: OutlineInputBorder(),
                                hintText: 'Follow-up notes',
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 100,
                            child: TextFormField(
                              controller: _followUpController,
                              maxLines: null,
                              expands: true,
                              keyboardType: TextInputType.multiline,
                              decoration: const InputDecoration(
                                labelText: 'Follow-up Plan (optional)',
                                alignLabelWithHint: true,
                                border: OutlineInputBorder(),
                                hintText: 'What should happen next?',
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () {
                                  _applyDraftNotes();
                                },
                                icon: const Icon(Icons.auto_awesome),
                                label: const Text('Generate Draft Notes'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF7C3AED),
                                  foregroundColor: Colors.white,
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () {
                                  _applyFollowUpSuggestion();
                                },
                                icon:
                                    const Icon(Icons.event_available_outlined),
                                label: const Text('Apply Follow-up Suggestion'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _nextActionAt = null;
                                  });
                                },
                                icon: const Icon(Icons.clear),
                                label: const Text('Clear Follow-up'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _metaChip(
                                'Quality Score',
                                '${_qualityScore(
                                  script: _scriptPreview,
                                  status: _safeStatus(_selectedStatus),
                                  priority: _safePriority(_selectedPriority),
                                  notes: _text(_notesController.text),
                                )} / 100',
                              ),
                              _metaChip(
                                'Status Follow-up',
                                _formatDateTime(_nextActionAt),
                              ),
                              _metaChip(
                                'Est. Revenue',
                                _estimatedRevenueLabel(),
                              ),
                              _metaChip('Fallback', _fallbackSuggestion()),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Calling Script Preview',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            constraints: const BoxConstraints(
                              minHeight: 100,
                              maxHeight: 220,
                            ),
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFF),
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Scrollbar(
                              thumbVisibility: true,
                              child: SingleChildScrollView(
                                physics: const BouncingScrollPhysics(),
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Text(
                                    _scriptPreview,
                                    style: const TextStyle(
                                      color: Color(0xFF0F172A),
                                      height: 1.45,
                                      fontWeight: FontWeight.w500,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton.icon(
                            onPressed:
                                isBusy || !_hasProfile ? null : _startAiCall,
                            icon: _isStartingCall
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.smart_toy_outlined),
                            label: const Text('Start AI Call'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(double.infinity, 45),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Call Result / Notification',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _statusChip(),
                          const SizedBox(height: 8),
                          SwitchListTile(
                            value: _autoSaveRemark,
                            onChanged: isBusy
                                ? null
                                : (value) {
                                    setState(() {
                                      _autoSaveRemark = value;
                                    });
                                  },
                            title: const Text('Auto save remark'),
                            subtitle: const Text(
                              'AI call success par remark automatically save ho jayega.',
                            ),
                            contentPadding: EdgeInsets.zero,
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Text(
                                'Last saved:',
                                style: TextStyle(
                                  color: Color(0xFF334155),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                _safeRemarkSaveModeLabel(),
                                style: const TextStyle(
                                  color: Color(0xFF0F172A),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          if (_lastSubmissionId.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'Ref: ${_lastSubmissionId.substring(0, 6)}',
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          const SizedBox(height: 8),
                          Text(
                            _lastResponseMessage.isEmpty
                                ? 'No call initiated yet.'
                                : _lastResponseMessage,
                            style: const TextStyle(color: Color(0xFF334155)),
                          ),
                          if (_lastSessionId.isNotEmpty ||
                              _lastCallId.isNotEmpty)
                            const SizedBox(height: 6),
                          if (_lastSessionId.isNotEmpty)
                            Text('Session ID: $_lastSessionId'),
                          if (_lastCallId.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text('Call ID: $_lastCallId'),
                          ],
                          const SizedBox(height: 8),
                          _metaChip('Call Attempts', '$_lastCallAttempts'),
                          if (_nextActionAt != null)
                            _metaChip(
                              'Suggested Follow-up',
                              _formatDateTime(_nextActionAt),
                            ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: isBusy || !_hasProfile
                                ? null
                                : _saveAndSendToAdmin,
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.send_to_mobile_rounded),
                            label: const Text('Send Data To Admin'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0E7490),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(double.infinity, 45),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
