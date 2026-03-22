import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'audit_log_service.dart';
import 'notification_service.dart';

class CrmAssigneeOption {
  final String uid;
  final String name;
  final String role;
  final String phone;

  const CrmAssigneeOption({
    required this.uid,
    required this.name,
    required this.role,
    required this.phone,
  });
}

class CrmBulkCreateResult {
  final int createdCount;
  final int updatedCount;
  final List<String> skippedRows;

  const CrmBulkCreateResult({
    required this.createdCount,
    required this.updatedCount,
    required this.skippedRows,
  });
}

class CrmBulkAssignResult {
  final int requestedCount;
  final int updatedCount;
  final String assignmentBatchId;
  final String assignedByName;

  const CrmBulkAssignResult({
    required this.requestedCount,
    required this.updatedCount,
    this.assignmentBatchId = '',
    this.assignedByName = '',
  });
}

class CrmBulkDeleteResult {
  final int requestedCount;
  final int deletedLeadsCount;
  final int deletedLogsCount;

  const CrmBulkDeleteResult({
    required this.requestedCount,
    required this.deletedLeadsCount,
    required this.deletedLogsCount,
  });
}

class CrmBulkUploadRunInfo {
  final String runId;
  final String uploadedByUid;
  final String uploadedByName;
  final DateTime? createdAt;
  final DateTime? completedAt;
  final DateTime? rolledBackAt;
  final String status;
  final int requestedCount;
  final int processedCount;
  final int createdCount;
  final int updatedCount;
  final int skippedCount;
  final bool keepAssignmentAndStoreUnassigned;
  final String obTypeContext;

  const CrmBulkUploadRunInfo({
    required this.runId,
    required this.uploadedByUid,
    required this.uploadedByName,
    required this.createdAt,
    required this.completedAt,
    required this.rolledBackAt,
    required this.status,
    required this.requestedCount,
    required this.processedCount,
    required this.createdCount,
    required this.updatedCount,
    required this.skippedCount,
    required this.keepAssignmentAndStoreUnassigned,
    required this.obTypeContext,
  });
}

class CrmBulkUploadDeleteResult {
  final int requestedCount;
  final int deletedLeadsCount;
  final int deletedLogsCount;
  final int deletedEntriesCount;

  const CrmBulkUploadDeleteResult({
    required this.requestedCount,
    required this.deletedLeadsCount,
    required this.deletedLogsCount,
    required this.deletedEntriesCount,
  });
}

class CrmDuplicateNumberCleanupResult {
  final int scannedCount;
  final int duplicateBuckets;
  final int duplicateLeadsFound;
  final int deletedLeadsCount;
  final int deletedLogsCount;

  const CrmDuplicateNumberCleanupResult({
    required this.scannedCount,
    required this.duplicateBuckets,
    required this.duplicateLeadsFound,
    required this.deletedLeadsCount,
    required this.deletedLogsCount,
  });
}

class CrmWhatsAppTemplate {
  final String templateId;
  final String message;
  final String createdBy;
  final DateTime? updatedAt;

  const CrmWhatsAppTemplate({
    required this.templateId,
    required this.message,
    required this.createdBy,
    required this.updatedAt,
  });
}

class CallingCrmService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String _leadsCollection = 'crm_leads';
  static const String _logsCollection = 'crm_call_logs';
  static const String _whatsAppTemplatesCollection = 'crm_whatsapp_templates';
  static const String _crmSettingsCollection = 'crm_settings';
  static const String _interaktPreObSettingsDoc = 'interakt_pre_ob';
  static const String _bulkUploadRunsCollection = 'crm_bulk_upload_runs';
  static const String _bulkUploadRunEntriesSubcollection = 'entries';
  static const String _defaultInteraktPreObTemplateName =
      'call_not_received_riminder';
  static const String _defaultInteraktTemplateLanguageCode = 'en';
  static const String _defaultInteraktMessageApiEndpoint =
      'https://api.interakt.ai/v1/public/message/';
  // Firestore structured query per-request cap is 10000; use page scan where needed.
  static const int _maxLeadScanPageSize = 10000;
  static const int _maxCallLogQueryDocs = 400;
  static const Set<String> _reservedBulkLeadKeys = <String>{
    'customerName',
    'hasCustomerName',
    'phone',
    'company',
    'source',
    'status',
    'priority',
    'assignedTo',
    'assignedToName',
    'notes',
    'targetProjectId',
    'targetProjectName',
    'targetProjectType',
  };
  static const Set<String> _preObMarkerKeys = <String>{
    'intersted',
    'id',
    'lead_expire_date',
    'store_selected',
    'not_intrested',
    'ob_done',
    'city_name',
  };
  static const Set<String> _preObZeptoMarkerKeys = <String>{
    'phone_number_pre_ob_zepto',
    'current_status',
    'lead_upload_date',
    'days_remaining_for_submission',
    'city_pre_ob_zepto',
    'store_name_pre_ob_zepto',
    'uploaded_vendor_ph_no_pre_ob_zepto',
  };
  static const Set<String> _postObMarkerKeys = <String>{
    'driver_phone_number',
    'onboarding_date',
    'blinkit_store_name',
    'lifecycle_status',
    'first_order_date',
    'lifetime_orders',
  };
  static const Set<String> _fodTrackerMarkerKeys = <String>{
    'performance_status',
    'expected_orders_till_today',
    'pending_orders',
    'fod_order_tracker',
    'runnr_city',
  };

  static User? get _currentUser => FirebaseAuth.instance.currentUser;

  static String _text(dynamic value, {String fallback = ''}) {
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

  static bool _isAdminLikeRole(String role) {
    final raw = role.trim().toLowerCase();
    if (raw.isEmpty) {
      return false;
    }
    final normalized = raw.replaceAll(RegExp(r'[^a-z0-9]+'), '');
    return normalized == 'admin' ||
        normalized == 'superadmin' ||
        normalized == 'employer' ||
        normalized == 'owner' ||
        normalized.contains('admin') ||
        normalized.contains('owner') ||
        normalized.contains('employer');
  }

  static String _safePriority(String raw) {
    final normalized = raw.trim().toUpperCase();
    if (normalized == 'LOW' || normalized == 'MEDIUM' || normalized == 'HIGH') {
      return normalized;
    }
    return 'MEDIUM';
  }

  static String _safeUserIdentityLabel(User? user) {
    if (user == null) {
      return 'system';
    }
    return _text(
      user.displayName,
      fallback: _text(user.email, fallback: user.uid),
    );
  }

  static Future<String> _safeUserIdentityLabelAsync(User? user) async {
    final fallback = _safeUserIdentityLabel(user);
    final uid = _text(user?.uid);
    if (uid.isEmpty) {
      return fallback;
    }
    try {
      final snap = await _db.collection('users').doc(uid).get();
      final data = snap.data() ?? const <String, dynamic>{};
      final name = _text(
        data['name'],
        fallback: _text(
          data['displayName'],
          fallback: _text(data['email'], fallback: fallback),
        ),
      );
      return name.isEmpty ? fallback : name;
    } catch (_) {
      return fallback;
    }
  }

  static Map<String, dynamic> _assignmentHistoryEntry({
    required String toUid,
    required String toName,
    String fromUid = '',
    String fromName = '',
    String event = 'REASSIGN',
    User? actor,
  }) {
    final safeFromUid = fromUid.trim();
    final safeFromName = fromName.trim().isEmpty
        ? (safeFromUid.isEmpty ? 'Unassigned' : safeFromUid)
        : fromName.trim();
    final safeToUid = toUid.trim();
    final safeToName = toName.trim().isEmpty
        ? (safeToUid.isEmpty ? 'Unassigned' : safeToUid)
        : toName.trim();
    final safeActor = actor ?? _currentUser;
    return <String, dynamic>{
      'event': event.trim().isEmpty ? 'REASSIGN' : event.trim().toUpperCase(),
      'fromUid': safeFromUid,
      'fromName': safeFromName,
      'toUid': safeToUid,
      'toName': safeToName,
      'changedByUid': safeActor?.uid ?? '',
      'changedByName': _safeUserIdentityLabel(safeActor),
      'changedAt': Timestamp.now(),
    };
  }

  static Future<void> _notifyAssigneeDataShared({
    required String assigneeUid,
    required String title,
    required String body,
    Map<String, dynamic> data = const <String, dynamic>{},
  }) async {
    final targetUid = assigneeUid.trim();
    if (targetUid.isEmpty) {
      return;
    }
    final actor = _currentUser;
    if (actor != null && actor.uid == targetUid) {
      return;
    }
    try {
      await NotificationService.createUserNotification(
        userId: targetUid,
        type: 'CRM_DATA_SHARED',
        title: title,
        body: body,
        data: data,
      );
    } catch (_) {
      // Notification failure should not block CRM assignment workflow.
    }
  }

  static String _normalizePhoneForDedup(String raw) {
    var cleaned = raw.trim().replaceAll('"', '').replaceAll("'", '');
    if (RegExp(r'^\d+\.0+$').hasMatch(cleaned)) {
      cleaned = cleaned.split('.').first;
    } else if (RegExp(r'^[+-]?\d+(\.\d+)?[eE][+-]?\d+$').hasMatch(cleaned)) {
      final parsed = num.tryParse(cleaned);
      if (parsed != null) {
        cleaned = parsed.toInt().toString();
      }
    }

    final digits = cleaned.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return '';
    }

    var normalized = digits;
    if (normalized.length == 11 &&
        normalized.endsWith('0') &&
        raw.contains('.')) {
      normalized = normalized.substring(0, 10);
    }
    if (normalized.length == 11 && normalized.startsWith('0')) {
      normalized = normalized.substring(1);
    }
    if (normalized.length >= 12 && normalized.startsWith('91')) {
      normalized = normalized.substring(2);
    }
    while (normalized.length > 10 && normalized.startsWith('0')) {
      normalized = normalized.substring(1);
    }
    if (normalized.length > 10) {
      normalized = normalized.substring(normalized.length - 10);
    }
    return normalized;
  }

  static int _timestampScoreFromMap(Map<String, dynamic> data) {
    final updatedAt = data['updatedAt'];
    if (updatedAt is Timestamp) {
      return updatedAt.millisecondsSinceEpoch;
    }
    if (updatedAt is DateTime) {
      return updatedAt.millisecondsSinceEpoch;
    }

    final createdAt = data['createdAt'];
    if (createdAt is Timestamp) {
      return createdAt.millisecondsSinceEpoch;
    }
    if (createdAt is DateTime) {
      return createdAt.millisecondsSinceEpoch;
    }
    return 0;
  }

  static DateTime? _dateTimeFromAny(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    if (value is String) {
      return DateTime.tryParse(value);
    }
    return null;
  }

  static int _intFromAny(dynamic value, {int fallback = 0}) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value.trim()) ?? fallback;
    }
    return fallback;
  }

  static String _safeObAccessType(String raw) {
    final normalized = raw.trim().toUpperCase().replaceAll('-', '_');
    if (normalized == 'PRE' || normalized == 'PRE_OB') {
      return 'PRE_OB';
    }
    if (normalized == 'PRE_OB_ZEPTO' ||
        normalized == 'PRE_ZEPTO' ||
        normalized == 'PREOBZEPTO' ||
        normalized == 'PREOB_ZEPTO' ||
        normalized == 'PRE_OBZEPTO' ||
        normalized == 'ZEPTO' ||
        normalized == 'ZEPTO_PRE_OB') {
      return 'PRE_OB_ZEPTO';
    }
    if (normalized == 'POST' || normalized == 'POST_OB') {
      return 'POST_OB';
    }
    if (normalized == 'FOD' ||
        normalized == 'TRACKER' ||
        normalized == 'ORDER_TRACKER' ||
        normalized == 'FOD_TRACKER') {
      return 'FOD_TRACKER';
    }
    return 'ALL';
  }

  static String _normalizeFieldKey(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean.isEmpty) {
      return '';
    }
    final replaced = clean.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return replaced.replaceAll(RegExp(r'_+'), '_').replaceAll(
          RegExp(r'^_+|_+$'),
          '',
        );
  }

  static Map<String, dynamic> _normalizedKeyedMap(dynamic raw) {
    if (raw is! Map) {
      return const <String, dynamic>{};
    }
    final normalized = <String, dynamic>{};
    raw.forEach((key, value) {
      final normalizedKey = _normalizeFieldKey(key.toString());
      if (normalizedKey.isEmpty) {
        return;
      }
      normalized.putIfAbsent(normalizedKey, () => value);
    });
    return normalized;
  }

  static String _normalizeIdentityValue(String raw) {
    final clean = raw.trim().toUpperCase();
    if (clean.isEmpty) {
      return '';
    }
    return clean.replaceAll(RegExp(r'[^A-Z0-9]+'), '');
  }

  static String _dedupPhoneFromLeadMap(Map<String, dynamic> data) {
    final candidates = <String>[
      _text(data['phone']),
      _text(data['driver_phone_number']),
      _text(data['phone_number']),
      _text(data['mobile_number']),
      _text(data['mobile']),
      _text(data['contact_number']),
      _text(data['number']),
    ];
    for (final candidate in candidates) {
      final normalized = _normalizePhoneForDedup(candidate);
      if (normalized.isNotEmpty) {
        return normalized;
      }
    }
    return '';
  }

  static Map<String, dynamic> _mergeBulkLeadRows(
    Map<String, dynamic> previous,
    Map<String, dynamic> next,
  ) {
    String pickText(String key) {
      final nextValue = _text(next[key]);
      if (nextValue.isNotEmpty) {
        return nextValue;
      }
      return _text(previous[key]);
    }

    final merged = <String, dynamic>{...previous, ...next};
    merged['rowNo'] = _intFromAny(next['rowNo'],
        fallback: _intFromAny(previous['rowNo'], fallback: 0));

    final customerName = pickText('customerName');
    merged['customerName'] = customerName;
    merged['fallbackCustomerName'] = _text(
      next['fallbackCustomerName'],
      fallback: _text(
        previous['fallbackCustomerName'],
        fallback: customerName,
      ),
    );
    merged['hasCustomerName'] = _text(customerName).isNotEmpty ||
        previous['hasCustomerName'] == true ||
        next['hasCustomerName'] == true;
    merged['phone'] = pickText('phone');
    merged['phoneNormalized'] = pickText('phoneNormalized');
    merged['assignedTo'] = pickText('assignedTo');
    merged['assignedToName'] = pickText('assignedToName');
    merged['targetProjectId'] = pickText('targetProjectId');
    merged['targetProjectName'] = pickText('targetProjectName');
    merged['targetProjectType'] = pickText('targetProjectType');
    merged['companyRaw'] = pickText('companyRaw');
    merged['sourceRaw'] = pickText('sourceRaw');
    merged['statusRaw'] = pickText('statusRaw');
    merged['priorityRaw'] = pickText('priorityRaw');

    final previousNotes = _text(previous['notesRaw']);
    final nextNotes = _text(next['notesRaw']);
    if (nextNotes.isEmpty) {
      merged['notesRaw'] = previousNotes;
    } else if (previousNotes.isEmpty || previousNotes == nextNotes) {
      merged['notesRaw'] = nextNotes;
    } else {
      merged['notesRaw'] = '$previousNotes | $nextNotes';
    }

    final previousExtra = previous['extraFields'] is Map<String, dynamic>
        ? previous['extraFields'] as Map<String, dynamic>
        : <String, dynamic>{};
    final nextExtra = next['extraFields'] is Map<String, dynamic>
        ? next['extraFields'] as Map<String, dynamic>
        : <String, dynamic>{};
    final mergedExtra = <String, dynamic>{...previousExtra};
    nextExtra.forEach((key, value) {
      final cleanKey = key.trim();
      final cleanValue = _text(value);
      if (cleanKey.isEmpty || cleanValue.isEmpty) {
        return;
      }
      mergedExtra[cleanKey] = cleanValue;
    });
    merged['extraFields'] = mergedExtra;
    final mergedObType = _safeObAccessType(
      _text(next['rowObType'], fallback: _text(previous['rowObType'])),
    );
    merged['rowObType'] = mergedObType;
    merged['leadIdentityKey'] = _leadIdentityKey(
      obTypeRaw: mergedObType,
      normalizedPhone: _text(merged['phoneNormalized']),
      extraFieldsRaw: mergedExtra,
    );
    return merged;
  }

  static String _firstIdentityValue(
    Map<String, dynamic> normalizedMap,
    List<String> keys,
  ) {
    for (final key in keys) {
      final normalizedKey = _normalizeFieldKey(key);
      if (normalizedKey.isEmpty) {
        continue;
      }
      final value =
          _normalizeIdentityValue(_text(normalizedMap[normalizedKey]));
      if (value.isNotEmpty) {
        return value;
      }
    }
    return '';
  }

  static String _leadIdentityKey({
    required String obTypeRaw,
    required String normalizedPhone,
    required dynamic extraFieldsRaw,
    String fallbackDocId = '',
  }) {
    final obType = _safeObAccessType(obTypeRaw);
    final normalizedMap = _normalizedKeyedMap(extraFieldsRaw);
    final driverId = _firstIdentityValue(
      normalizedMap,
      const ['driver_id', 'driverid', 'fe_id', 'driveridnumber'],
    );
    final leadId = _firstIdentityValue(
      normalizedMap,
      const ['id', 'lead_id', 'leadid'],
    );
    final userId = _firstIdentityValue(
      normalizedMap,
      const ['user_id', 'userid'],
    );
    final refferCode = _firstIdentityValue(
      normalizedMap,
      const ['reffer_code', 'refer_code', 'referrer_code', 'reference_code'],
    );
    if (obType == 'POST_OB' || obType == 'FOD_TRACKER') {
      if (driverId.isNotEmpty) {
        return '$obType|DRIVER|$driverId';
      }
      if (userId.isNotEmpty) {
        return '$obType|USER|$userId';
      }
    } else if (obType == 'PRE_OB' || obType == 'PRE_OB_ZEPTO') {
      if (leadId.isNotEmpty) {
        return '$obType|LEAD|$leadId';
      }
      if (driverId.isNotEmpty) {
        return '$obType|DRIVER|$driverId';
      }
    }
    if (leadId.isNotEmpty) {
      return '$obType|LEAD|$leadId';
    }
    if (driverId.isNotEmpty) {
      return '$obType|DRIVER|$driverId';
    }
    if (userId.isNotEmpty) {
      return '$obType|USER|$userId';
    }
    if (refferCode.isNotEmpty) {
      return '$obType|REFFER|$refferCode';
    }
    if (normalizedPhone.isNotEmpty) {
      return '$obType|PHONE|$normalizedPhone';
    }
    final safeDocId = _normalizeIdentityValue(fallbackDocId);
    if (safeDocId.isNotEmpty) {
      return '$obType|DOC|$safeDocId';
    }
    return '$obType|UNKEYED';
  }

  static String _obAssigneeUidField(String obTypeRaw) {
    final obType = _safeObAccessType(obTypeRaw);
    if (obType == 'PRE_OB' || obType == 'PRE_OB_ZEPTO') {
      return 'assignedToPreOb';
    }
    if (obType == 'POST_OB') {
      return 'assignedToPostOb';
    }
    if (obType == 'FOD_TRACKER') {
      return 'assignedToFodTracker';
    }
    return '';
  }

  static String _obAssigneeNameField(String obTypeRaw) {
    final obType = _safeObAccessType(obTypeRaw);
    if (obType == 'PRE_OB' || obType == 'PRE_OB_ZEPTO') {
      return 'assignedToNamePreOb';
    }
    if (obType == 'POST_OB') {
      return 'assignedToNamePostOb';
    }
    if (obType == 'FOD_TRACKER') {
      return 'assignedToNameFodTracker';
    }
    return '';
  }

  static String _projectTypeFromText(String raw) {
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty) {
      return '';
    }
    final hasZepto = normalized.contains('zepto');
    final hasBlinkit = normalized.contains('blinkit');
    if (hasZepto && !hasBlinkit) {
      return 'ZEPTO';
    }
    if (hasBlinkit && !hasZepto) {
      return 'BLINKIT';
    }
    return '';
  }

  static String _normalizeProjectIdToken(String raw) {
    final clean = raw.trim().toUpperCase();
    if (clean.isEmpty) {
      return '';
    }
    return clean
        .replaceAll(RegExp(r'[^A-Z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  static String _projectIdFromLeadMap(Map<String, dynamic> data) {
    final normalized = _normalizedKeyedMap(data);
    final keys = <String>[
      'project_id',
      'projectid',
      'crm_project_id',
      'dataset_project_id',
      'project_key',
      'project_code',
    ];
    for (final key in keys) {
      final value = _text(normalized[key]);
      final normalizedId = _normalizeProjectIdToken(value);
      if (normalizedId.isNotEmpty) {
        return normalizedId;
      }
    }
    return '';
  }

  static String _projectTypeForObType({
    required String obTypeRaw,
    String sourceRaw = '',
    String companyRaw = '',
  }) {
    final fromSource = _projectTypeFromText(sourceRaw);
    if (fromSource.isNotEmpty) {
      return fromSource;
    }
    final fromCompany = _projectTypeFromText(companyRaw);
    if (fromCompany.isNotEmpty) {
      return fromCompany;
    }
    final obType = _safeObAccessType(obTypeRaw);
    if (obType == 'PRE_OB_ZEPTO') {
      return 'ZEPTO';
    }
    if (obType == 'PRE_OB' || obType == 'POST_OB' || obType == 'FOD_TRACKER') {
      return 'BLINKIT';
    }
    return '';
  }

  static String _detectLeadObTypeFromExtraFields(dynamic extraFieldsRaw) {
    if (extraFieldsRaw is! Map) {
      return 'ALL';
    }
    final explicit = _safeObAccessType(_text(extraFieldsRaw['ob_type']));
    if (explicit != 'ALL') {
      return explicit;
    }

    int scoreFor(Set<String> markers) {
      var count = 0;
      for (final key in markers) {
        final value = _text(extraFieldsRaw[key]);
        if (value.isNotEmpty) {
          count += 1;
        }
      }
      return count;
    }

    final preZeptoScore = scoreFor(_preObZeptoMarkerKeys);
    final preScore = scoreFor(_preObMarkerKeys);
    final postScore = scoreFor(_postObMarkerKeys);
    final fodScore = scoreFor(_fodTrackerMarkerKeys);
    if (preZeptoScore == 0 &&
        preScore == 0 &&
        postScore == 0 &&
        fodScore == 0) {
      return 'ALL';
    }
    if (preZeptoScore >= preScore &&
        preZeptoScore >= postScore &&
        preZeptoScore >= fodScore) {
      return 'PRE_OB_ZEPTO';
    }
    if (fodScore >= postScore &&
        fodScore >= preScore &&
        fodScore >= preZeptoScore) {
      return 'FOD_TRACKER';
    }
    if (postScore >= preScore &&
        postScore >= fodScore &&
        postScore >= preZeptoScore) {
      return 'POST_OB';
    }
    return 'PRE_OB';
  }

  static bool canManageAllForRole(String role) {
    final normalized = role.trim().toLowerCase();
    return _isAdminLikeRole(normalized) ||
        normalized == 'manager' ||
        normalized == 'hr';
  }

  static Query<Map<String, dynamic>> _leadBaseQuery({
    required String uid,
    required String role,
    bool canManageAllOverride = false,
    bool includeUnassignedAccess = false,
  }) {
    final collection = _db.collection(_leadsCollection);
    if (canManageAllForRole(role) ||
        canManageAllOverride ||
        includeUnassignedAccess) {
      return collection;
    }
    // Employee visibility must be stable across PRE/POST tabs.
    // We query by generic assignee and let UI apply OB-type filters,
    // so legacy rows (without typed assignee fields) still appear.
    return collection.where('assignedTo', isEqualTo: uid);
  }

  static Future<Map<String, dynamic>> fetchCurrentUserProfile() async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('Login required.');
    }

    final snap = await _db.collection('users').doc(user.uid).get();
    final data = snap.data() ?? <String, dynamic>{};
    Map<String, dynamic> globalInteraktSettings = const <String, dynamic>{};
    try {
      final settingsSnap = await _db
          .collection(_crmSettingsCollection)
          .doc(_interaktPreObSettingsDoc)
          .get();
      globalInteraktSettings = settingsSnap.data() ?? const <String, dynamic>{};
    } catch (_) {
      globalInteraktSettings = const <String, dynamic>{};
    }

    final resolvedInteraktApiKey = _text(
      data['interaktApiKey'],
      fallback: _text(
        data['interaktSecretKey'],
        fallback: _text(
          globalInteraktSettings['interaktApiKey'],
          fallback: _text(globalInteraktSettings['interaktSecretKey']),
        ),
      ),
    );
    final resolvedInteraktTemplateName = _text(
      data['interaktPreObTemplateName'],
      fallback: _text(
        data['interaktTemplateName'],
        fallback: _text(
          globalInteraktSettings['interaktPreObTemplateName'],
          fallback: _text(
            globalInteraktSettings['interaktTemplateName'],
            fallback: _defaultInteraktPreObTemplateName,
          ),
        ),
      ),
    );
    final resolvedInteraktLanguageCode = _text(
      data['interaktTemplateLanguageCode'],
      fallback: _text(
        data['interaktLanguageCode'],
        fallback: _text(
          globalInteraktSettings['interaktTemplateLanguageCode'],
          fallback: _text(
            globalInteraktSettings['interaktLanguageCode'],
            fallback: _defaultInteraktTemplateLanguageCode,
          ),
        ),
      ),
    );
    final resolvedInteraktEndpoint = _text(
      data['interaktApiEndpoint'],
      fallback: _text(
        data['interaktMessageApiEndpoint'],
        fallback: _text(
          globalInteraktSettings['interaktApiEndpoint'],
          fallback: _text(
            globalInteraktSettings['interaktMessageApiEndpoint'],
            fallback: _defaultInteraktMessageApiEndpoint,
          ),
        ),
      ),
    );

    final role = _text(data['role'], fallback: 'employee').toLowerCase();
    final obAccessType = _safeObAccessType(
      _text(
        data['obAccessType'],
        fallback: _text(data['obDatasetAccess'], fallback: 'ALL'),
      ),
    );
    final name = _text(
      data['name'],
      fallback: _text(
        user.displayName,
        fallback: _text(user.email, fallback: user.uid),
      ),
    );

    final canManageByRole = canManageAllForRole(role);
    final canManageFlag =
        data['canManageAll'] == true || data['isAdmin'] == true;

    return <String, dynamic>{
      'uid': user.uid,
      'role': role,
      'canManageAll': canManageByRole || canManageFlag,
      'name': name,
      'email': _text(data['email'], fallback: _text(user.email)),
      'phone': _text(data['phone'], fallback: _text(user.phoneNumber)),
      'obAccessType': obAccessType,
      'featurePermissions': data['featurePermissions'],
      'crmCrossEmployeeWorkAll': data['crmCrossEmployeeWorkAll'],
      'crmCrossEmployeeWorkEmployeeIds':
          data['crmCrossEmployeeWorkEmployeeIds'],
      'smartfloEnabled': data['smartfloEnabled'],
      'smartfloAgentNumber': data['smartfloAgentNumber'],
      'smartfloCallerId': data['smartfloCallerId'],
      'smartfloAuthToken': _text(
        data['smartfloAuthToken'],
        fallback: _text(
          data['smartfloAuthorization'],
          fallback: _text(data['smartfloApiToken']),
        ),
      ),
      'smartfloAuthorization': data['smartfloAuthorization'],
      'smartfloApiToken': data['smartfloApiToken'],
      'smartfloAuthHeaderName': data['smartfloAuthHeaderName'],
      'smartfloExtraHeaders': data['smartfloExtraHeaders'],
      'smartfloExtraPayload': data['smartfloExtraPayload'],
      'smartfloLoginEmail': _text(
        data['smartfloLoginEmail'],
        fallback: _text(data['smartfloEmail']),
      ),
      'smartfloLoginPassword': _text(
        data['smartfloLoginPassword'],
        fallback: _text(data['smartfloPassword']),
      ),
      'smartfloAuthLoginUrl': _text(data['smartfloAuthLoginUrl']),
      'interaktApiKey': resolvedInteraktApiKey,
      'interaktSecretKey': resolvedInteraktApiKey,
      'interaktPreObTemplateName': resolvedInteraktTemplateName,
      'interaktTemplateName': resolvedInteraktTemplateName,
      'interaktTemplateLanguageCode': resolvedInteraktLanguageCode,
      'interaktLanguageCode': resolvedInteraktLanguageCode,
      'interaktApiEndpoint': resolvedInteraktEndpoint,
      'interaktMessageApiEndpoint': resolvedInteraktEndpoint,
      'smartfloAiPhase1Enabled': data['smartfloAiPhase1Enabled'],
      'aiCallingAgentEnabled': data['aiCallingAgentEnabled'],
      'smartfloAiPhase1StartUrl': _text(
        data['smartfloAiPhase1StartUrl'],
        fallback: _text(
          data['smartfloAiAgentStartUrl'],
          fallback: _text(data['aiCallingAgentStartUrl']),
        ),
      ),
      'smartfloAiPhase1ApiKey': _text(
        data['smartfloAiPhase1ApiKey'],
        fallback: _text(
          data['smartfloAiAgentApiKey'],
          fallback: _text(data['aiCallingAgentApiKey']),
        ),
      ),
      'smartfloAiPhase1VoiceId': _text(
        data['smartfloAiPhase1VoiceId'],
        fallback: _text(
          data['aiCallingAgentVoiceId'],
          fallback: _text(data['smartfloAIVoiceId']),
        ),
      ),
      'smartfloAiPhase1Language': _text(
        data['smartfloAiPhase1Language'],
        fallback: _text(
          data['aiCallingAgentLanguage'],
          fallback: _text(data['smartfloAILanguage']),
        ),
      ),
      'smartfloAiPhase1VoiceName': _text(
        data['smartfloAiPhase1VoiceName'],
        fallback: _text(data['aiCallingAgentVoiceName']),
      ),
      'smartfloAiPhase1TtsProvider': _text(
        data['smartfloAiPhase1TtsProvider'],
        fallback: _text(data['aiCallingAgentTtsProvider']),
      ),
      'callingAgentScriptTemplate': _text(
        data['callingAgentScriptTemplate'],
        fallback: _text(
          data['callingScriptTemplate'],
          fallback: _text(data['aiCallingAgentScriptTemplate']),
        ),
      ),
      'callingScriptTemplate': _text(data['callingScriptTemplate']),
      'aiCallingAgentScriptTemplate':
          _text(data['aiCallingAgentScriptTemplate']),
      'callingAgentProjectScripts': data['callingAgentProjectScripts'],
      'callingAgentProjectScriptEnabled':
          data['callingAgentProjectScriptEnabled'],
    };
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> leadsStream({
    required String uid,
    required String role,
    bool canManageAllOverride = false,
    bool includeUnassignedAccess = false,
    String obTypeContext = 'ALL',
    int? limit,
  }) {
    Query<Map<String, dynamic>> baseQuery = _leadBaseQuery(
      uid: uid,
      role: role,
      canManageAllOverride: canManageAllOverride,
      includeUnassignedAccess: includeUnassignedAccess,
    );
    final safeLimit = limit ?? 0;
    if (safeLimit > 0) {
      baseQuery = baseQuery.limit(safeLimit);
    }
    return baseQuery.snapshots();
  }

  static Future<int> fetchLeadsCount({
    required String uid,
    required String role,
    bool canManageAllOverride = false,
    bool includeUnassignedAccess = false,
  }) async {
    final query = _leadBaseQuery(
      uid: uid,
      role: role,
      canManageAllOverride: canManageAllOverride,
      includeUnassignedAccess: includeUnassignedAccess,
    );
    final aggregate = await query.count().get();
    final count = aggregate.count ?? 0;
    if (count < 0) {
      return 0;
    }
    return count;
  }

  static Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
      fetchAllLeadsByPages({
    required String uid,
    required String role,
    bool canManageAllOverride = false,
    bool includeUnassignedAccess = false,
    int pageSize = _maxLeadScanPageSize,
    void Function(int loadedCount)? onProgress,
  }) async {
    final safePageSize = pageSize.clamp(200, _maxLeadScanPageSize).toInt();
    final docs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    QueryDocumentSnapshot<Map<String, dynamic>>? lastDoc;
    String? lastDocId;

    while (true) {
      Query<Map<String, dynamic>> query = _leadBaseQuery(
        uid: uid,
        role: role,
        canManageAllOverride: canManageAllOverride,
        includeUnassignedAccess: includeUnassignedAccess,
      ).orderBy(FieldPath.documentId).limit(safePageSize);
      if (lastDoc != null) {
        query = query.startAfterDocument(lastDoc);
      }

      final snapshot = await query.get();
      if (snapshot.docs.isEmpty) {
        break;
      }

      docs.addAll(snapshot.docs);
      onProgress?.call(docs.length);

      final currentLastDoc = snapshot.docs.last;
      final currentLastDocId = currentLastDoc.id;
      if (lastDocId != null && currentLastDocId == lastDocId) {
        break;
      }
      lastDoc = currentLastDoc;
      lastDocId = currentLastDocId;
    }

    return docs;
  }

  static Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
      fetchLeadsPage({
    required String uid,
    required String role,
    bool canManageAllOverride = false,
    bool includeUnassignedAccess = false,
    int pageSize = 1200,
    QueryDocumentSnapshot<Map<String, dynamic>>? startAfterDoc,
    Source source = Source.serverAndCache,
  }) async {
    final safePageSize = pageSize.clamp(200, _maxLeadScanPageSize).toInt();
    Query<Map<String, dynamic>> query = _leadBaseQuery(
      uid: uid,
      role: role,
      canManageAllOverride: canManageAllOverride,
      includeUnassignedAccess: includeUnassignedAccess,
    ).orderBy(FieldPath.documentId).limit(safePageSize);
    if (startAfterDoc != null) {
      query = query.startAfterDocument(startAfterDoc);
    }
    final snapshot = await query.get(GetOptions(source: source));
    return snapshot.docs;
  }

  static Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
      fetchLeadsPageForChipLoad({
    required String uid,
    required String role,
    bool canManageAllOverride = false,
    bool includeUnassignedAccess = false,
    required String statusFilter,
    required String assignmentCategoryFilter,
    required String obTypeFilter,
    int pageSize = 1200,
    QueryDocumentSnapshot<Map<String, dynamic>>? startAfterDoc,
    Source source = Source.serverAndCache,
  }) async {
    final safePageSize = pageSize.clamp(200, _maxLeadScanPageSize).toInt();
    final safeStatus = statusFilter.trim().toUpperCase();
    final safeAssignment = assignmentCategoryFilter.trim().toUpperCase();

    Query<Map<String, dynamic>> query = _leadBaseQuery(
      uid: uid,
      role: role,
      canManageAllOverride: canManageAllOverride,
      includeUnassignedAccess: includeUnassignedAccess,
    );

    // Only apply high-confidence coarse filters at query level.
    // Exact chip matching still runs on UI side for every doc.
    if (safeAssignment == 'IMPORTANT') {
      query = query.where('importantLead', isEqualTo: true);
    } else if (safeStatus.isNotEmpty && safeStatus != 'ALL') {
      query = query.where('status', isEqualTo: safeStatus);
    }

    query = query.orderBy(FieldPath.documentId).limit(safePageSize);
    if (startAfterDoc != null) {
      query = query.startAfterDocument(startAfterDoc);
    }

    final snapshot = await query.get(GetOptions(source: source));
    return snapshot.docs;
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> callLogsStream({
    required String uid,
    required String role,
    bool canManageAllOverride = false,
    bool includeUnassignedAccess = false,
    int? limit,
  }) {
    final collection = _db.collection(_logsCollection);
    final safeLimit =
        (limit ?? _maxCallLogQueryDocs).clamp(40, _maxCallLogQueryDocs).toInt();
    if (canManageAllForRole(role) ||
        canManageAllOverride ||
        includeUnassignedAccess) {
      return collection.limit(safeLimit).snapshots();
    }
    return collection
        .where('agentId', isEqualTo: uid)
        .limit(safeLimit)
        .snapshots();
  }

  static Future<void> _scanAllLeadsByPages({
    required void Function(QuerySnapshot<Map<String, dynamic>> snapshot) onPage,
  }) async {
    QueryDocumentSnapshot<Map<String, dynamic>>? lastDoc;
    while (true) {
      Query<Map<String, dynamic>> query = _db
          .collection(_leadsCollection)
          .orderBy(FieldPath.documentId)
          .limit(_maxLeadScanPageSize);
      if (lastDoc != null) {
        query = query.startAfterDocument(lastDoc);
      }
      final snapshot = await query.get();
      if (snapshot.docs.isEmpty) {
        break;
      }
      onPage(snapshot);
      if (snapshot.docs.length < _maxLeadScanPageSize) {
        break;
      }
      lastDoc = snapshot.docs.last;
    }
  }

  static Iterable<List<String>> _chunkedStringValues(
    Iterable<String> values, {
    int chunkSize = 30,
  }) sync* {
    if (chunkSize <= 0) {
      return;
    }
    final safeValues = values
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
    for (var i = 0; i < safeValues.length; i += chunkSize) {
      final end =
          i + chunkSize > safeValues.length ? safeValues.length : i + chunkSize;
      yield safeValues.sublist(i, end);
    }
  }

  static Future<void> _scanLeadsByPhoneCandidates({
    required Iterable<String> normalizedPhones,
    required Iterable<String> rawPhones,
    required void Function(QuerySnapshot<Map<String, dynamic>> snapshot) onPage,
  }) async {
    for (final chunk in _chunkedStringValues(
      normalizedPhones,
      chunkSize: 30,
    )) {
      final snapshot = await _db
          .collection(_leadsCollection)
          .where('phoneNormalized', whereIn: chunk)
          .limit(_maxLeadScanPageSize)
          .get();
      if (snapshot.docs.isNotEmpty) {
        onPage(snapshot);
      }
    }

    for (final chunk in _chunkedStringValues(
      rawPhones,
      chunkSize: 30,
    )) {
      final snapshot = await _db
          .collection(_leadsCollection)
          .where('phone', whereIn: chunk)
          .limit(_maxLeadScanPageSize)
          .get();
      if (snapshot.docs.isNotEmpty) {
        onPage(snapshot);
      }
    }
  }

  static Future<void> ensureWhatsAppTemplates({
    required List<String> defaultMessages,
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final existing =
        await _db.collection(_whatsAppTemplatesCollection).limit(1).get();
    if (existing.docs.isNotEmpty) {
      return;
    }

    final uniqueMessages = defaultMessages
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .toList();

    if (uniqueMessages.isEmpty) {
      return;
    }

    const chunkSize = 300;
    for (var i = 0; i < uniqueMessages.length; i += chunkSize) {
      final chunk = uniqueMessages.sublist(
        i,
        i + chunkSize > uniqueMessages.length
            ? uniqueMessages.length
            : i + chunkSize,
      );

      final batch = _db.batch();
      for (final message in chunk) {
        final ref = _db.collection(_whatsAppTemplatesCollection).doc();
        batch.set(ref, {
          'templateId': ref.id,
          'message': message,
          'createdBy': actor.uid,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedBy': actor.uid,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
  }

  static Future<List<CrmWhatsAppTemplate>> fetchWhatsAppTemplates() async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final snapshot = await _db
        .collection(_whatsAppTemplatesCollection)
        .orderBy('updatedAt', descending: true)
        .limit(200)
        .get();

    final templates = <CrmWhatsAppTemplate>[];
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final message = _text(data['message']);
      if (message.isEmpty) {
        continue;
      }

      final updatedAtRaw = data['updatedAt'];
      DateTime? updatedAt;
      if (updatedAtRaw is Timestamp) {
        updatedAt = updatedAtRaw.toDate();
      }

      templates.add(
        CrmWhatsAppTemplate(
          templateId: doc.id,
          message: message,
          createdBy: _text(data['createdBy']),
          updatedAt: updatedAt,
        ),
      );
    }

    return templates;
  }

  static Future<void> createWhatsAppTemplate({required String message}) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final safeMessage = message.trim();
    if (safeMessage.isEmpty) {
      throw Exception('Template message empty nahi ho sakta.');
    }

    final ref = _db.collection(_whatsAppTemplatesCollection).doc();
    await ref.set({
      'templateId': ref.id,
      'message': safeMessage,
      'createdBy': actor.uid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedBy': actor.uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'WHATSAPP_TEMPLATE_CREATED',
      entityType: 'CRM_WHATSAPP_TEMPLATE',
      entityId: ref.id,
      description: 'WhatsApp template created for Calling CRM.',
      data: {'messageLength': safeMessage.length},
    );
  }

  static Future<void> updateWhatsAppTemplate({
    required String templateId,
    required String message,
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final safeId = templateId.trim();
    final safeMessage = message.trim();

    if (safeId.isEmpty) {
      throw Exception('Template id missing hai.');
    }
    if (safeMessage.isEmpty) {
      throw Exception('Template message empty nahi ho sakta.');
    }

    await _db.collection(_whatsAppTemplatesCollection).doc(safeId).set({
      'message': safeMessage,
      'updatedBy': actor.uid,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'WHATSAPP_TEMPLATE_UPDATED',
      entityType: 'CRM_WHATSAPP_TEMPLATE',
      entityId: safeId,
      description: 'WhatsApp template updated for Calling CRM.',
      data: {'messageLength': safeMessage.length},
    );
  }

  static Future<void> deleteWhatsAppTemplate({
    required String templateId,
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final safeId = templateId.trim();
    if (safeId.isEmpty) {
      throw Exception('Template id missing hai.');
    }

    await _db.collection(_whatsAppTemplatesCollection).doc(safeId).delete();

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'WHATSAPP_TEMPLATE_DELETED',
      entityType: 'CRM_WHATSAPP_TEMPLATE',
      entityId: safeId,
      description: 'WhatsApp template deleted from Calling CRM.',
      data: const {},
    );
  }

  static Future<List<CrmAssigneeOption>> fetchAssigneeOptions({
    bool includeAdminLike = true,
  }) async {
    final snapshot = await _db.collection('users').get();
    final users = <CrmAssigneeOption>[];

    for (final doc in snapshot.docs) {
      final data = doc.data();
      final role = _text(data['role'], fallback: 'employee').toLowerCase();
      if (!includeAdminLike && _isAdminLikeRole(role)) {
        continue;
      }

      final name = _text(
        data['name'],
        fallback: _text(
          data['email'],
          fallback: _text(data['phone'], fallback: doc.id),
        ),
      );

      users.add(
        CrmAssigneeOption(
          uid: doc.id,
          name: name,
          role: role,
          phone: _text(data['phone']),
        ),
      );
    }

    users.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return users;
  }

  static Future<void> createLead({
    required String customerName,
    required String phone,
    required String source,
    required String company,
    required String assignedTo,
    required String assignedToName,
    required String notes,
    String status = 'NEW',
    String priority = 'MEDIUM',
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final safeName = customerName.trim();
    final safePhone = phone.trim();
    final safeAssignee = assignedTo.trim();

    if (safeName.isEmpty) {
      throw Exception('Customer name required hai.');
    }
    if (safePhone.isEmpty) {
      throw Exception('Phone required hai.');
    }
    if (safeAssignee.isEmpty) {
      throw Exception('Assignee required hai.');
    }

    final now = FieldValue.serverTimestamp();
    final ref = _db.collection(_leadsCollection).doc();
    await ref.set({
      'leadId': ref.id,
      'customerName': safeName,
      'phone': safePhone,
      'company': company.trim(),
      'source': source.trim(),
      'status': status.trim().toUpperCase(),
      'priority': priority.trim().toUpperCase(),
      'assignedTo': safeAssignee,
      'assignedToName': assignedToName.trim(),
      'notes': notes.trim(),
      'callCount': 0,
      'lastOutcome': '',
      'lastCallNotes': '',
      'lastCallDurationSec': 0,
      'lastCallAt': null,
      'nextFollowUpAt': null,
      'createdBy': actor.uid,
      'createdAt': now,
      'updatedAt': now,
      'assignmentHistory': <Map<String, dynamic>>[
        _assignmentHistoryEntry(
          fromUid: '',
          fromName: 'Unassigned',
          toUid: safeAssignee,
          toName: assignedToName.trim(),
          event: 'CREATED',
          actor: actor,
        ),
      ],
    });

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'LEAD_CREATED',
      entityType: 'CRM_LEAD',
      entityId: ref.id,
      description: 'Calling CRM lead created.',
      data: {
        'customerName': safeName,
        'assignedTo': safeAssignee,
        'status': status.trim().toUpperCase(),
        'priority': priority.trim().toUpperCase(),
      },
    );

    await _notifyAssigneeDataShared(
      assigneeUid: safeAssignee,
      title: 'New CRM Lead Assigned',
      body:
          'Aapko naya lead assign hua hai: $safeName ($safePhone). Source: ${source.trim().isEmpty ? '-' : source.trim()}.',
      data: <String, dynamic>{
        'leadId': ref.id,
        'customerName': safeName,
        'phone': safePhone,
        'source': source.trim(),
        'event': 'LEAD_CREATED',
      },
    );
  }

  static Future<CrmBulkCreateResult> createLeadsBulk({
    required List<Map<String, dynamic>> leads,
    bool keepAssignmentAndStoreUnassigned = false,
    String targetProjectId = '',
    String targetProjectName = '',
    String targetProjectType = '',
    void Function(int processedRows, int totalRows)? onProgress,
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    if (leads.isEmpty) {
      throw Exception('Bulk upload me valid leads nahi mile.');
    }

    final scopedProjectId = _normalizeProjectIdToken(targetProjectId);
    final scopedProjectName = _text(
      targetProjectName,
      fallback: scopedProjectId,
    );
    var scopedProjectType = _projectTypeFromText(targetProjectType);
    if (scopedProjectType.isEmpty) {
      scopedProjectType = _projectTypeFromText(scopedProjectId);
    }
    if (scopedProjectType.isEmpty) {
      scopedProjectType = _projectTypeFromText(scopedProjectName);
    }
    final hasScopedProject = scopedProjectId.isNotEmpty;

    final safeLeads = <Map<String, dynamic>>[];
    final skippedRows = <String>[];

    for (var i = 0; i < leads.length; i++) {
      final rowNo = i + 1;
      final raw = leads[i];

      final customerName = _text(raw['customerName']);
      final hasCustomerName = raw['hasCustomerName'] == true;
      final phone = _text(raw['phone']);
      final normalizedPhone = _normalizePhoneForDedup(phone);
      final assignedTo = _text(raw['assignedTo']);
      final assignedToName = _text(
        raw['assignedToName'],
        fallback: assignedTo.isEmpty ? 'Unassigned' : assignedTo,
      );
      final sourceRaw = _text(raw['source']);
      final companyRaw = _text(raw['company']);
      final statusRaw = _text(raw['status']);
      final priorityRaw = _text(raw['priority']);
      final notesRaw = _text(raw['notes']);

      if (phone.isEmpty) {
        skippedRows.add('Row $rowNo: Phone missing.');
        continue;
      }
      if (normalizedPhone.isEmpty) {
        skippedRows.add('Row $rowNo: Phone format invalid.');
        continue;
      }

      final extraFields = <String, dynamic>{};
      raw.forEach((key, value) {
        if (_reservedBulkLeadKeys.contains(key)) {
          return;
        }
        final cleanKey = key.trim();
        if (cleanKey.isEmpty) {
          return;
        }
        final cleanValue = _text(value);
        if (cleanValue.isEmpty) {
          return;
        }
        extraFields[cleanKey] = cleanValue;
      });
      final rowObType = _detectLeadObTypeFromExtraFields(extraFields);
      final leadIdentityKey = _leadIdentityKey(
        obTypeRaw: rowObType,
        normalizedPhone: normalizedPhone,
        extraFieldsRaw: extraFields,
      );
      final fallbackCustomerName =
          customerName.isNotEmpty ? customerName : 'Lead $normalizedPhone';

      safeLeads.add({
        'rowNo': rowNo,
        'customerName': customerName,
        'fallbackCustomerName': fallbackCustomerName,
        'hasCustomerName': hasCustomerName,
        'phone': phone,
        'phoneNormalized': normalizedPhone,
        'leadIdentityKey': leadIdentityKey,
        'companyRaw': companyRaw,
        'sourceRaw': sourceRaw,
        'statusRaw': statusRaw,
        'priorityRaw': priorityRaw,
        'notesRaw': notesRaw,
        'assignedTo': assignedTo,
        'assignedToName': assignedToName,
        'extraFields': extraFields,
        'rowObType': rowObType,
        'targetProjectId': scopedProjectId,
        'targetProjectName': scopedProjectName,
        'targetProjectType': scopedProjectType,
      });
    }

    if (safeLeads.isEmpty) {
      throw Exception('Koi bhi valid lead process nahi ho payi.');
    }

    final dedupedByLeadKey = <String, Map<String, dynamic>>{};
    var mergedDuplicateLeadIdentityRows = 0;
    for (final lead in safeLeads) {
      // Keep phone in this key so same ID across different numbers never
      // collapses into one row during CSV dedupe.
      final projectScope = _text(lead['targetProjectId']);
      final leadKey =
          '${projectScope.isEmpty ? '__GLOBAL__' : projectScope}|${_text(lead['leadIdentityKey'])}|PHONE|${_text(lead['phoneNormalized'])}';
      final previous = dedupedByLeadKey[leadKey];
      if (previous != null) {
        mergedDuplicateLeadIdentityRows += 1;
        dedupedByLeadKey[leadKey] = _mergeBulkLeadRows(previous, lead);
        continue;
      }
      dedupedByLeadKey[leadKey] = lead;
    }

    // Final CSV-level dedupe by phone within same OB bucket so one number
    // never creates multiple leads in a single upload.
    final dedupedByPhoneScope = <String, Map<String, dynamic>>{};
    var mergedDuplicatePhoneRows = 0;
    for (final lead in dedupedByLeadKey.values) {
      final normalizedPhone = _text(lead['phoneNormalized']);
      if (normalizedPhone.isEmpty) {
        continue;
      }
      final projectScope = _text(lead['targetProjectId']);
      final rowObType = _safeObAccessType(_text(lead['rowObType']));
      final phoneScopeKey =
          '${projectScope.isEmpty ? '__GLOBAL__' : projectScope}|$rowObType|$normalizedPhone';
      final previous = dedupedByPhoneScope[phoneScopeKey];
      if (previous != null) {
        mergedDuplicatePhoneRows += 1;
        dedupedByPhoneScope[phoneScopeKey] = _mergeBulkLeadRows(previous, lead);
        continue;
      }
      dedupedByPhoneScope[phoneScopeKey] = lead;
    }
    if (mergedDuplicateLeadIdentityRows > 0 || mergedDuplicatePhoneRows > 0) {
      skippedRows.add(
        'CSV duplicates merged: lead-identity=$mergedDuplicateLeadIdentityRows, phone-scope=$mergedDuplicatePhoneRows.',
      );
    }

    final dedupedLeads = dedupedByPhoneScope.values.toList();
    final existingByLeadKey =
        <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
    final existingByPhoneAndObType =
        <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
    final existingByAnyPhone =
        <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};

    void absorbExistingDocs(QuerySnapshot<Map<String, dynamic>> snapshot) {
      void keepLatestDoc(
        Map<String, QueryDocumentSnapshot<Map<String, dynamic>>> target,
        String key,
        QueryDocumentSnapshot<Map<String, dynamic>> nextDoc,
      ) {
        final previous = target[key];
        if (previous == null) {
          target[key] = nextDoc;
          return;
        }
        final previousScore = _timestampScoreFromMap(previous.data());
        final nextScore = _timestampScoreFromMap(nextDoc.data());
        if (nextScore >= previousScore) {
          target[key] = nextDoc;
        }
      }

      for (final doc in snapshot.docs) {
        final docData = doc.data();
        if (hasScopedProject) {
          final existingProjectId = _projectIdFromLeadMap(docData);
          if (existingProjectId != scopedProjectId) {
            continue;
          }
        }
        final normalizedPhone = _dedupPhoneFromLeadMap(docData);
        if (normalizedPhone.isEmpty) {
          continue;
        }
        final existingObType = _detectLeadObTypeFromExtraFields(docData);
        final leadKey = _leadIdentityKey(
          obTypeRaw: existingObType,
          normalizedPhone: normalizedPhone,
          extraFieldsRaw: docData,
          fallbackDocId: doc.id,
        );
        keepLatestDoc(existingByLeadKey, leadKey, doc);
        final obPhoneKey =
            '${_safeObAccessType(existingObType)}|$normalizedPhone';
        keepLatestDoc(existingByPhoneAndObType, obPhoneKey, doc);
        keepLatestDoc(existingByAnyPhone, normalizedPhone, doc);
      }
    }

    final runNormalizedPhones = dedupedLeads
        .map((lead) => _text(lead['phoneNormalized']))
        .where((phone) => phone.isNotEmpty)
        .toSet();
    final runRawPhones = dedupedLeads
        .map((lead) => _text(lead['phone']))
        .where((phone) => phone.isNotEmpty)
        .toSet();
    await _scanLeadsByPhoneCandidates(
      normalizedPhones: runNormalizedPhones,
      rawPhones: runRawPhones,
      onPage: absorbExistingDocs,
    );

    final runObTypes = dedupedLeads
        .map((lead) => _safeObAccessType(_text(lead['rowObType'])))
        .toSet();
    final runObTypeContext = runObTypes.length == 1
        ? runObTypes.first
        : runObTypes.isEmpty
            ? 'ALL'
            : 'MIXED';
    final runRef = _db.collection(_bulkUploadRunsCollection).doc();
    await runRef.set({
      'runId': runRef.id,
      'uploadedByUid': actor.uid,
      'uploadedByName': _safeUserIdentityLabel(actor),
      'targetProjectId': scopedProjectId,
      'targetProjectName': scopedProjectName,
      'targetProjectType': scopedProjectType,
      'status': 'RUNNING',
      'requestedCount': dedupedLeads.length,
      'processedCount': 0,
      'createdCount': 0,
      'updatedCount': 0,
      'skippedCount': skippedRows.length,
      'keepAssignmentAndStoreUnassigned': keepAssignmentAndStoreUnassigned,
      'obTypeContext': runObTypeContext,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    onProgress?.call(0, dedupedLeads.length);

    var createdCount = 0;
    var updatedCount = 0;
    var processedCount = 0;
    try {
      const chunkSize = 300;
      for (var i = 0; i < dedupedLeads.length; i += chunkSize) {
        final batch = _db.batch();
        final chunkEntries = <Map<String, dynamic>>[];
        final chunk = dedupedLeads.sublist(
          i,
          i + chunkSize > dedupedLeads.length
              ? dedupedLeads.length
              : i + chunkSize,
        );

        for (final lead in chunk) {
          final normalizedPhone = _text(lead['phoneNormalized']);
          final rowObType = _safeObAccessType(_text(lead['rowObType']));
          final leadKey = _text(lead['leadIdentityKey']);
          // Phone-first matching prevents cross-row mismatch when same lead-id
          // appears with different numbers in upload files.
          QueryDocumentSnapshot<Map<String, dynamic>>? existingDoc;
          if (normalizedPhone.isNotEmpty) {
            if (rowObType != 'ALL') {
              final sameTypeKey = '$rowObType|$normalizedPhone';
              existingDoc = existingByPhoneAndObType[sameTypeKey] ??
                  existingByPhoneAndObType['ALL|$normalizedPhone'];
            } else {
              existingDoc = existingByAnyPhone[normalizedPhone];
            }
          }
          if (existingDoc == null) {
            final leadKeyDoc = existingByLeadKey[leadKey];
            if (leadKeyDoc != null) {
              final leadKeyData = leadKeyDoc.data();
              final leadKeyPhone = _dedupPhoneFromLeadMap(leadKeyData);
              final leadKeyObType = _safeObAccessType(
                _detectLeadObTypeFromExtraFields(leadKeyData),
              );
              final obTypeMatches = rowObType == 'ALL' ||
                  leadKeyObType == 'ALL' ||
                  leadKeyObType == rowObType;
              if (leadKeyPhone == normalizedPhone && obTypeMatches) {
                existingDoc = leadKeyDoc;
              }
            }
          }
          final sourceRaw = _text(lead['sourceRaw']);
          final companyRaw = _text(lead['companyRaw']);
          final statusRaw = _text(lead['statusRaw']);
          final priorityRaw = _text(lead['priorityRaw']);
          final notesRaw = _text(lead['notesRaw']);
          var projectType = _projectTypeForObType(
            obTypeRaw: rowObType,
            sourceRaw: sourceRaw,
            companyRaw: companyRaw,
          );
          if (scopedProjectType.isNotEmpty) {
            projectType = scopedProjectType;
          }
          final extraFields = lead['extraFields'];
          final hasCustomerName = lead['hasCustomerName'] == true;
          final fallbackCustomerName = _text(
            lead['fallbackCustomerName'],
            fallback: _text(lead['customerName']),
          );
          final obAssigneeUidField = _obAssigneeUidField(rowObType);
          final obAssigneeNameField = _obAssigneeNameField(rowObType);
          final rowNo = _intFromAny(lead['rowNo'], fallback: 0);
          if (existingDoc != null) {
            final existingData = existingDoc.data();
            final previousAssigneeUid = _text(existingData['assignedTo']);
            final previousAssigneeName = _text(
              existingData['assignedToName'],
              fallback: previousAssigneeUid,
            );
            final updatePayload = <String, dynamic>{
              'phone': lead['phone'],
              'phoneNormalized': normalizedPhone,
              'updatedAt': FieldValue.serverTimestamp(),
            };
            if (hasCustomerName && _text(lead['customerName']).isNotEmpty) {
              updatePayload['customerName'] = lead['customerName'];
            }
            if (!keepAssignmentAndStoreUnassigned) {
              final previousObAssigneeUid = obAssigneeUidField.isEmpty
                  ? ''
                  : _text(existingData[obAssigneeUidField]);
              final previousObAssigneeName = obAssigneeNameField.isEmpty
                  ? ''
                  : _text(
                      existingData[obAssigneeNameField],
                      fallback: previousObAssigneeUid,
                    );
              final uploadedAssigneeUid = _text(lead['assignedTo']);
              final uploadedAssigneeName = _text(
                lead['assignedToName'],
                fallback: uploadedAssigneeUid.isEmpty
                    ? 'Unassigned'
                    : uploadedAssigneeUid,
              );
              final nextObAssigneeUid = previousObAssigneeUid.isNotEmpty
                  ? previousObAssigneeUid
                  : uploadedAssigneeUid.isNotEmpty
                      ? uploadedAssigneeUid
                      : previousAssigneeUid;
              final nextObAssigneeName = previousObAssigneeUid.isNotEmpty
                  ? previousObAssigneeName
                  : uploadedAssigneeUid.isNotEmpty
                      ? uploadedAssigneeName
                      : previousAssigneeName;
              // Generic owner remains sticky once assigned.
              final nextAssigneeUid = previousAssigneeUid.isNotEmpty
                  ? previousAssigneeUid
                  : nextObAssigneeUid;
              final nextAssigneeName = previousAssigneeUid.isNotEmpty
                  ? previousAssigneeName
                  : nextObAssigneeName;
              updatePayload['assignedTo'] = nextAssigneeUid;
              updatePayload['assignedToName'] = nextAssigneeName;
              if (obAssigneeUidField.isNotEmpty) {
                updatePayload[obAssigneeUidField] = nextObAssigneeUid;
              }
              if (obAssigneeNameField.isNotEmpty) {
                updatePayload[obAssigneeNameField] = nextObAssigneeName;
              }
              if (previousAssigneeUid != nextAssigneeUid ||
                  previousAssigneeName != nextAssigneeName) {
                updatePayload['assignmentHistory'] = FieldValue.arrayUnion([
                  _assignmentHistoryEntry(
                    fromUid: previousAssigneeUid,
                    fromName: previousAssigneeName,
                    toUid: nextAssigneeUid,
                    toName: nextAssigneeName,
                    event: 'BULK_UPSERT_REASSIGN',
                    actor: actor,
                  ),
                ]);
              }
            }
            if (rowObType != 'ALL') {
              updatePayload['ob_type'] = rowObType;
              updatePayload['obTypeTags'] = FieldValue.arrayUnion([rowObType]);
            }
            if (projectType.isNotEmpty) {
              updatePayload['projectType'] = projectType;
              updatePayload['project_type'] = projectType;
            }
            if (hasScopedProject) {
              updatePayload['projectId'] = scopedProjectId;
              updatePayload['project_id'] = scopedProjectId;
              updatePayload['projectName'] = scopedProjectName;
              updatePayload['project_name'] = scopedProjectName;
            }

            if (companyRaw.isNotEmpty) {
              updatePayload['company'] = companyRaw;
            }
            if (sourceRaw.isNotEmpty) {
              updatePayload['source'] = sourceRaw;
            }
            if (statusRaw.isNotEmpty) {
              updatePayload['status'] = statusRaw.toUpperCase();
            }
            if (priorityRaw.isNotEmpty) {
              updatePayload['priority'] = _safePriority(priorityRaw);
            }
            if (notesRaw.isNotEmpty) {
              updatePayload['notes'] = notesRaw;
            }

            if (extraFields is Map<String, dynamic>) {
              extraFields.forEach((key, value) {
                if (key.trim().isEmpty || updatePayload.containsKey(key)) {
                  return;
                }
                updatePayload[key] = value;
              });
            }

            batch.set(
                existingDoc.reference, updatePayload, SetOptions(merge: true));
            chunkEntries.add({
              'leadId': existingDoc.id,
              'action': 'UPDATED',
              'rowNo': rowNo,
              'phoneNormalized': normalizedPhone,
              'obType': rowObType,
              if (hasScopedProject) 'projectId': scopedProjectId,
            });
            updatedCount += 1;
            continue;
          }

          final ref = _db.collection(_leadsCollection).doc();
          final createAssigneeUid =
              keepAssignmentAndStoreUnassigned ? '' : _text(lead['assignedTo']);
          final createAssigneeName = _text(
            lead['assignedToName'],
            fallback:
                createAssigneeUid.isEmpty ? 'Unassigned' : createAssigneeUid,
          );
          final payload = <String, dynamic>{
            'leadId': ref.id,
            'customerName': fallbackCustomerName,
            'phone': lead['phone'],
            'phoneNormalized': normalizedPhone,
            'company': companyRaw,
            'source': sourceRaw.isEmpty ? 'Bulk Upload' : sourceRaw,
            'status': statusRaw.isEmpty ? 'NEW' : statusRaw.toUpperCase(),
            'priority': _safePriority(
              priorityRaw.isEmpty ? 'MEDIUM' : priorityRaw,
            ),
            'assignedTo': createAssigneeUid,
            'assignedToName': createAssigneeName,
            'notes': notesRaw,
            'callCount': 0,
            'lastOutcome': '',
            'lastCallNotes': '',
            'lastCallDurationSec': 0,
            'lastCallAt': null,
            'nextFollowUpAt': null,
            'createdBy': actor.uid,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
            'assignmentHistory': <Map<String, dynamic>>[
              _assignmentHistoryEntry(
                fromUid: '',
                fromName: 'Unassigned',
                toUid: createAssigneeUid,
                toName: createAssigneeName,
                event: 'BULK_CREATED',
                actor: actor,
              ),
            ],
          };
          if (obAssigneeUidField.isNotEmpty) {
            payload[obAssigneeUidField] = createAssigneeUid;
          }
          if (obAssigneeNameField.isNotEmpty) {
            payload[obAssigneeNameField] = createAssigneeName;
          }
          if (rowObType != 'ALL') {
            payload['ob_type'] = rowObType;
            payload['obTypeTags'] = <String>[rowObType];
          }
          if (projectType.isNotEmpty) {
            payload['projectType'] = projectType;
            payload['project_type'] = projectType;
          }
          if (hasScopedProject) {
            payload['projectId'] = scopedProjectId;
            payload['project_id'] = scopedProjectId;
            payload['projectName'] = scopedProjectName;
            payload['project_name'] = scopedProjectName;
          }

          if (extraFields is Map<String, dynamic>) {
            extraFields.forEach((key, value) {
              if (key.trim().isEmpty || payload.containsKey(key)) {
                return;
              }
              payload[key] = value;
            });
          }

          batch.set(ref, payload);
          chunkEntries.add({
            'leadId': ref.id,
            'action': 'CREATED',
            'rowNo': rowNo,
            'phoneNormalized': normalizedPhone,
            'obType': rowObType,
            if (hasScopedProject) 'projectId': scopedProjectId,
          });
          createdCount += 1;
        }

        await batch.commit();

        if (chunkEntries.isNotEmpty) {
          const entryChunkSize = 350;
          for (var e = 0; e < chunkEntries.length; e += entryChunkSize) {
            final entryBatch = _db.batch();
            final entrySlice = chunkEntries.sublist(
              e,
              e + entryChunkSize > chunkEntries.length
                  ? chunkEntries.length
                  : e + entryChunkSize,
            );
            for (final entry in entrySlice) {
              final entryRef =
                  runRef.collection(_bulkUploadRunEntriesSubcollection).doc();
              entryBatch.set(entryRef, {
                ...entry,
                'createdAt': FieldValue.serverTimestamp(),
              });
            }
            await entryBatch.commit();
          }
        }

        processedCount += chunk.length;
        onProgress?.call(processedCount, dedupedLeads.length);
        await runRef.set({
          'processedCount': processedCount,
          'createdCount': createdCount,
          'updatedCount': updatedCount,
          'skippedCount': skippedRows.length,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      await runRef.set({
        'status': 'COMPLETED',
        'completedAt': FieldValue.serverTimestamp(),
        'processedCount': processedCount,
        'createdCount': createdCount,
        'updatedCount': updatedCount,
        'skippedCount': skippedRows.length,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await AuditLogService.logCurrentUserAction(
        module: 'CALLING_CRM',
        action: 'LEADS_BULK_CREATED',
        entityType: 'CRM_LEAD',
        entityId: actor.uid,
        description: 'Bulk leads upsert completed in Calling CRM.',
        data: {
          'createdCount': createdCount,
          'updatedCount': updatedCount,
          'requestedCount': dedupedLeads.length,
          'skippedCount': skippedRows.length,
          'keepAssignmentAndStoreUnassigned': keepAssignmentAndStoreUnassigned,
          'bulkUploadRunId': runRef.id,
          'targetProjectId': scopedProjectId,
          'targetProjectType': scopedProjectType,
        },
      );

      return CrmBulkCreateResult(
        createdCount: createdCount,
        updatedCount: updatedCount,
        skippedRows: skippedRows,
      );
    } catch (e) {
      await runRef.set({
        'status': 'FAILED',
        'error': e.toString(),
        'processedCount': processedCount,
        'createdCount': createdCount,
        'updatedCount': updatedCount,
        'skippedCount': skippedRows.length,
        'failedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      rethrow;
    }
  }

  static CrmBulkUploadRunInfo _bulkUploadRunInfoFromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    return CrmBulkUploadRunInfo(
      runId: doc.id,
      uploadedByUid: _text(data['uploadedByUid']),
      uploadedByName: _text(
        data['uploadedByName'],
        fallback: _text(data['uploadedByUid'], fallback: '-'),
      ),
      createdAt: _dateTimeFromAny(data['createdAt']),
      completedAt: _dateTimeFromAny(data['completedAt']),
      rolledBackAt: _dateTimeFromAny(data['rolledBackAt']),
      status: _text(data['status'], fallback: 'UNKNOWN'),
      requestedCount: _intFromAny(data['requestedCount']),
      processedCount: _intFromAny(data['processedCount']),
      createdCount: _intFromAny(data['createdCount']),
      updatedCount: _intFromAny(data['updatedCount']),
      skippedCount: _intFromAny(data['skippedCount']),
      keepAssignmentAndStoreUnassigned:
          data['keepAssignmentAndStoreUnassigned'] == true,
      obTypeContext: _text(data['obTypeContext'], fallback: 'ALL'),
    );
  }

  static Future<CrmBulkUploadRunInfo?> fetchLatestBulkUploadRun({
    bool onlyCurrentUser = true,
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final snapshot = await _db
        .collection(_bulkUploadRunsCollection)
        .orderBy('createdAt', descending: true)
        .limit(40)
        .get();
    if (snapshot.docs.isEmpty) {
      return null;
    }

    for (final doc in snapshot.docs) {
      final data = doc.data();
      final uploadedByUid = _text(data['uploadedByUid']);
      if (onlyCurrentUser && uploadedByUid != actor.uid) {
        continue;
      }
      return _bulkUploadRunInfoFromDoc(doc);
    }
    return null;
  }

  static Future<CrmBulkUploadDeleteResult> deleteLatestBulkUploadData({
    bool deleteRelatedLogs = false,
    bool onlyCurrentUser = true,
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final latestRun = await fetchLatestBulkUploadRun(
      onlyCurrentUser: onlyCurrentUser,
    );
    if (latestRun == null) {
      throw Exception('Latest bulk upload run nahi mila.');
    }

    final normalizedStatus = latestRun.status.trim().toUpperCase();
    if (normalizedStatus == 'RUNNING') {
      throw Exception(
        'Latest bulk upload abhi running hai. Complete hone ke baad delete karein.',
      );
    }
    if (normalizedStatus == 'ROLLED_BACK') {
      throw Exception('Latest bulk upload data pehle hi delete ho chuka hai.');
    }
    if (normalizedStatus != 'COMPLETED') {
      throw Exception(
        'Latest bulk upload status "$normalizedStatus" hai, delete allowed nahi hai.',
      );
    }

    final runRef =
        _db.collection(_bulkUploadRunsCollection).doc(latestRun.runId);
    final entriesSnapshot =
        await runRef.collection(_bulkUploadRunEntriesSubcollection).get();
    if (entriesSnapshot.docs.isEmpty) {
      throw Exception(
        'Is upload run ke entries track nahi hui. Is run ka auto delete available nahi hai.',
      );
    }

    final createdLeadIds = <String>{};
    for (final entry in entriesSnapshot.docs) {
      final data = entry.data();
      final action = _text(data['action']).toUpperCase();
      if (action != 'CREATED') {
        continue;
      }
      final leadId = _text(data['leadId']);
      if (leadId.isNotEmpty) {
        createdLeadIds.add(leadId);
      }
    }

    CrmBulkDeleteResult leadDeleteResult = const CrmBulkDeleteResult(
      requestedCount: 0,
      deletedLeadsCount: 0,
      deletedLogsCount: 0,
    );
    if (createdLeadIds.isNotEmpty) {
      leadDeleteResult = await bulkDeleteLeads(
        leadIds: createdLeadIds.toList(),
        deleteRelatedLogs: deleteRelatedLogs,
      );
    }

    var deletedEntriesCount = 0;
    const entryDeleteChunkSize = 400;
    for (var i = 0;
        i < entriesSnapshot.docs.length;
        i += entryDeleteChunkSize) {
      final chunk = entriesSnapshot.docs.sublist(
        i,
        i + entryDeleteChunkSize > entriesSnapshot.docs.length
            ? entriesSnapshot.docs.length
            : i + entryDeleteChunkSize,
      );
      final batch = _db.batch();
      for (final doc in chunk) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      deletedEntriesCount += chunk.length;
    }

    await runRef.set({
      'status': 'ROLLED_BACK',
      'rolledBackAt': FieldValue.serverTimestamp(),
      'rolledBackByUid': actor.uid,
      'rolledBackByName': _safeUserIdentityLabel(actor),
      'rollbackDeleteRelatedLogs': deleteRelatedLogs,
      'rollbackRequestedCount': leadDeleteResult.requestedCount,
      'rollbackDeletedLeadsCount': leadDeleteResult.deletedLeadsCount,
      'rollbackDeletedLogsCount': leadDeleteResult.deletedLogsCount,
      'rollbackDeletedEntriesCount': deletedEntriesCount,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'LEADS_BULK_UPLOAD_ROLLED_BACK',
      entityType: 'CRM_LEAD',
      entityId: latestRun.runId,
      description: 'Latest bulk upload created leads deleted from Calling CRM.',
      data: {
        'runId': latestRun.runId,
        'requestedCount': leadDeleteResult.requestedCount,
        'deletedLeadsCount': leadDeleteResult.deletedLeadsCount,
        'deletedLogsCount': leadDeleteResult.deletedLogsCount,
        'deletedEntriesCount': deletedEntriesCount,
      },
    );

    return CrmBulkUploadDeleteResult(
      requestedCount: leadDeleteResult.requestedCount,
      deletedLeadsCount: leadDeleteResult.deletedLeadsCount,
      deletedLogsCount: leadDeleteResult.deletedLogsCount,
      deletedEntriesCount: deletedEntriesCount,
    );
  }

  static Future<CrmDuplicateNumberCleanupResult>
      deleteDuplicateNumbersAcrossLeads({
    bool deleteRelatedLogs = false,
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final latestLeadByBucket = <String, Map<String, dynamic>>{};
    final duplicateBuckets = <String>{};
    final leadIdsToDelete = <String>{};
    var scannedCount = 0;

    await _scanAllLeadsByPages(onPage: (snapshot) {
      for (final doc in snapshot.docs) {
        scannedCount += 1;
        final data = doc.data();
        final normalizedPhone = _normalizePhoneForDedup(_text(data['phone']));
        if (normalizedPhone.isEmpty) {
          continue;
        }

        final obType = _detectLeadObTypeFromExtraFields(data);
        final bucketKey = '$normalizedPhone|$obType';
        final score = _timestampScoreFromMap(data);
        final previous = latestLeadByBucket[bucketKey];

        if (previous == null) {
          latestLeadByBucket[bucketKey] = {
            'leadId': doc.id,
            'score': score,
          };
          continue;
        }

        duplicateBuckets.add(bucketKey);

        final previousLeadId = _text(previous['leadId']);
        final previousScore = _intFromAny(previous['score']);
        if (score >= previousScore) {
          if (previousLeadId.isNotEmpty) {
            leadIdsToDelete.add(previousLeadId);
          }
          latestLeadByBucket[bucketKey] = {
            'leadId': doc.id,
            'score': score,
          };
        } else {
          leadIdsToDelete.add(doc.id);
        }
      }
    });

    if (leadIdsToDelete.isEmpty) {
      return CrmDuplicateNumberCleanupResult(
        scannedCount: scannedCount,
        duplicateBuckets: 0,
        duplicateLeadsFound: 0,
        deletedLeadsCount: 0,
        deletedLogsCount: 0,
      );
    }

    final deleteResult = await bulkDeleteLeads(
      leadIds: leadIdsToDelete.toList(),
      deleteRelatedLogs: deleteRelatedLogs,
    );

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'LEADS_DUPLICATE_NUMBERS_CLEANUP',
      entityType: 'CRM_LEAD',
      entityId: actor.uid,
      description:
          'Duplicate phone numbers cleanup executed in Calling CRM leads.',
      data: {
        'scannedCount': scannedCount,
        'duplicateBuckets': duplicateBuckets.length,
        'duplicateLeadsFound': leadIdsToDelete.length,
        'deletedLeadsCount': deleteResult.deletedLeadsCount,
        'deletedLogsCount': deleteResult.deletedLogsCount,
      },
    );

    return CrmDuplicateNumberCleanupResult(
      scannedCount: scannedCount,
      duplicateBuckets: duplicateBuckets.length,
      duplicateLeadsFound: leadIdsToDelete.length,
      deletedLeadsCount: deleteResult.deletedLeadsCount,
      deletedLogsCount: deleteResult.deletedLogsCount,
    );
  }

  static Future<CrmBulkAssignResult> bulkReassignLeads({
    required List<String> leadIds,
    required String assignedTo,
    required String assignedToName,
    Map<String, Map<String, String>> previousAssignmentByLeadId =
        const <String, Map<String, String>>{},
    String obTypeContext = '',
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final actorLabel = await _safeUserIdentityLabelAsync(actor);
    final assignmentBatchId =
        'crm_assign_${DateTime.now().microsecondsSinceEpoch}_${actor.uid}';

    final targetUid = assignedTo.trim();
    final targetName = assignedToName.trim();
    final safeObTypeContext = _safeObAccessType(obTypeContext);
    final obAssigneeUidField = _obAssigneeUidField(safeObTypeContext);
    final obAssigneeNameField = _obAssigneeNameField(safeObTypeContext);
    if (targetUid.isEmpty) {
      throw Exception('Assignee required hai.');
    }

    final uniqueIds = leadIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    if (uniqueIds.isEmpty) {
      throw Exception('Assign karne ke liye koi lead select nahi hui.');
    }

    const chunkSize = 400;
    for (var i = 0; i < uniqueIds.length; i += chunkSize) {
      final chunk = uniqueIds.sublist(
        i,
        i + chunkSize > uniqueIds.length ? uniqueIds.length : i + chunkSize,
      );

      final batch = _db.batch();
      for (final leadId in chunk) {
        final previousAssignment = previousAssignmentByLeadId[leadId];
        final previousUid = _text(previousAssignment?['uid']);
        final previousName = _text(
          previousAssignment?['name'],
          fallback: previousUid,
        );
        final ref = _db.collection(_leadsCollection).doc(leadId);
        final payload = <String, dynamic>{
          'updatedAt': FieldValue.serverTimestamp(),
          'lastAssignmentBatchId': assignmentBatchId,
          'lastAssignedByUid': actor.uid,
          'lastAssignedByName': actorLabel,
          'lastAssignedAt': FieldValue.serverTimestamp(),
          'assignmentHistory': FieldValue.arrayUnion([
            _assignmentHistoryEntry(
              fromUid: previousUid,
              fromName: previousName,
              toUid: targetUid,
              toName: targetName,
              event: 'BULK_REASSIGN',
              actor: actor,
            ),
          ]),
        };
        if (safeObTypeContext == 'ALL') {
          payload['assignedTo'] = targetUid;
          payload['assignedToName'] = targetName;
        }
        if (obAssigneeUidField.isNotEmpty) {
          payload[obAssigneeUidField] = targetUid;
        }
        if (obAssigneeNameField.isNotEmpty) {
          payload[obAssigneeNameField] = targetName;
        }
        if (safeObTypeContext != 'ALL') {
          payload['obTypeTags'] = FieldValue.arrayUnion([safeObTypeContext]);
        }
        batch.set(ref, payload, SetOptions(merge: true));
      }

      await batch.commit();
    }

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'LEADS_BULK_REASSIGNED',
      entityType: 'CRM_LEAD',
      entityId: actor.uid,
      description: 'Bulk lead assignment completed in Calling CRM.',
      data: {
        'assignedTo': targetUid,
        'assignedToName': targetName,
        'requestedCount': uniqueIds.length,
        'updatedCount': uniqueIds.length,
      },
    );

    return CrmBulkAssignResult(
      requestedCount: uniqueIds.length,
      updatedCount: uniqueIds.length,
      assignmentBatchId: assignmentBatchId,
      assignedByName: actorLabel,
    );
  }

  static Future<CrmBulkDeleteResult> bulkDeleteLeads({
    required List<String> leadIds,
    bool deleteRelatedLogs = false,
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final uniqueLeadIds = leadIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    if (uniqueLeadIds.isEmpty) {
      throw Exception('Delete karne ke liye koi lead select nahi hui.');
    }

    var deletedLogs = 0;
    if (deleteRelatedLogs) {
      const whereInChunkSize = 10;
      for (var i = 0; i < uniqueLeadIds.length; i += whereInChunkSize) {
        final idsChunk = uniqueLeadIds.sublist(
          i,
          i + whereInChunkSize > uniqueLeadIds.length
              ? uniqueLeadIds.length
              : i + whereInChunkSize,
        );

        final logsSnapshot = await _db
            .collection(_logsCollection)
            .where('leadId', whereIn: idsChunk)
            .get();

        final logDocs = logsSnapshot.docs;
        deletedLogs += logDocs.length;

        const deleteChunkSize = 400;
        for (var j = 0; j < logDocs.length; j += deleteChunkSize) {
          final deleteChunk = logDocs.sublist(
            j,
            j + deleteChunkSize > logDocs.length
                ? logDocs.length
                : j + deleteChunkSize,
          );

          final batch = _db.batch();
          for (final doc in deleteChunk) {
            batch.delete(doc.reference);
          }
          await batch.commit();
        }
      }
    }

    var deletedLeads = 0;
    const leadDeleteChunkSize = 400;
    for (var i = 0; i < uniqueLeadIds.length; i += leadDeleteChunkSize) {
      final idsChunk = uniqueLeadIds.sublist(
        i,
        i + leadDeleteChunkSize > uniqueLeadIds.length
            ? uniqueLeadIds.length
            : i + leadDeleteChunkSize,
      );

      final batch = _db.batch();
      for (final leadId in idsChunk) {
        batch.delete(_db.collection(_leadsCollection).doc(leadId));
      }
      await batch.commit();
      deletedLeads += idsChunk.length;
    }

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'LEADS_BULK_DELETED',
      entityType: 'CRM_LEAD',
      entityId: actor.uid,
      description: 'Bulk lead delete completed in Calling CRM.',
      data: {
        'requestedCount': uniqueLeadIds.length,
        'deletedLeadsCount': deletedLeads,
        'deletedLogsCount': deletedLogs,
        'deleteRelatedLogs': deleteRelatedLogs,
      },
    );

    return CrmBulkDeleteResult(
      requestedCount: uniqueLeadIds.length,
      deletedLeadsCount: deletedLeads,
      deletedLogsCount: deletedLogs,
    );
  }

  static Future<void> reassignLead({
    required String leadId,
    required String assignedTo,
    required String assignedToName,
  }) async {
    if (leadId.trim().isEmpty) {
      throw Exception('Lead id missing hai.');
    }
    if (assignedTo.trim().isEmpty) {
      throw Exception('Assignee required hai.');
    }

    final leadRef = _db.collection(_leadsCollection).doc(leadId);
    final leadSnap = await leadRef.get();
    final leadData = leadSnap.data() ?? const <String, dynamic>{};
    final leadObType = _safeObAccessType(_text(leadData['ob_type']));
    final obAssigneeUidField = _obAssigneeUidField(leadObType);
    final obAssigneeNameField = _obAssigneeNameField(leadObType);
    final previousUid = leadObType == 'ALL' || obAssigneeUidField.isEmpty
        ? _text(leadData['assignedTo'])
        : _text(
            leadData[obAssigneeUidField],
            fallback: _text(leadData['assignedTo']),
          );
    final previousName = leadObType == 'ALL' || obAssigneeNameField.isEmpty
        ? _text(leadData['assignedToName'], fallback: previousUid)
        : _text(
            leadData[obAssigneeNameField],
            fallback: _text(leadData['assignedToName'], fallback: previousUid),
          );
    final nextUid = assignedTo.trim();
    final nextName = assignedToName.trim();
    final actor = _currentUser;
    final actorLabel = await _safeUserIdentityLabelAsync(actor);
    final assignmentBatchId =
        'crm_assign_${DateTime.now().microsecondsSinceEpoch}_${actor?.uid ?? 'system'}';
    final payload = <String, dynamic>{
      'updatedAt': FieldValue.serverTimestamp(),
      'lastAssignmentBatchId': assignmentBatchId,
      'lastAssignedByUid': actor?.uid ?? '',
      'lastAssignedByName': actorLabel,
      'lastAssignedAt': FieldValue.serverTimestamp(),
      'assignmentHistory': FieldValue.arrayUnion([
        _assignmentHistoryEntry(
          fromUid: previousUid,
          fromName: previousName,
          toUid: nextUid,
          toName: nextName,
          event: 'REASSIGN',
          actor: actor,
        ),
      ]),
    };
    if (leadObType == 'ALL') {
      payload['assignedTo'] = nextUid;
      payload['assignedToName'] = nextName;
    } else if (_text(leadData['assignedTo']).isEmpty) {
      payload['assignedTo'] = nextUid;
      payload['assignedToName'] = nextName;
    }
    if (obAssigneeUidField.isNotEmpty) {
      payload[obAssigneeUidField] = nextUid;
    }
    if (obAssigneeNameField.isNotEmpty) {
      payload[obAssigneeNameField] = nextName;
    }
    if (leadObType != 'ALL') {
      payload['obTypeTags'] = FieldValue.arrayUnion([leadObType]);
    }

    await leadRef.set(payload, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'LEAD_REASSIGNED',
      entityType: 'CRM_LEAD',
      entityId: leadId,
      description: 'Lead reassigned in Calling CRM.',
      data: {
        'assignedTo': assignedTo.trim(),
        'assignedToName': assignedToName.trim(),
      },
    );
  }

  static Future<void> updateLeadNotes({
    required String leadId,
    required String notes,
  }) async {
    if (leadId.trim().isEmpty) {
      throw Exception('Lead id missing hai.');
    }
    await _db.collection(_leadsCollection).doc(leadId).set({
      'notes': notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> updateLeadStatus({
    required String leadId,
    required String status,
    DateTime? nextFollowUpAt,
  }) async {
    if (leadId.trim().isEmpty) {
      throw Exception('Lead id missing hai.');
    }

    await _db.collection(_leadsCollection).doc(leadId).set({
      'status': status.trim().toUpperCase(),
      'nextFollowUpAt':
          nextFollowUpAt == null ? null : Timestamp.fromDate(nextFollowUpAt),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'LEAD_STATUS_UPDATED',
      entityType: 'CRM_LEAD',
      entityId: leadId,
      description: 'Lead status updated in Calling CRM.',
      data: {
        'status': status.trim().toUpperCase(),
        'nextFollowUpAt': nextFollowUpAt?.toIso8601String(),
      },
    );
  }

  static Future<void> setLeadImportantFlag({
    required String leadId,
    required bool isImportant,
    String tag = 'IMPORTANT_LEAD',
  }) async {
    final safeLeadId = leadId.trim();
    if (safeLeadId.isEmpty) {
      throw Exception('Lead id missing hai.');
    }
    final actor = _currentUser;
    final actorUid = actor?.uid ?? '';
    final actorName = _safeUserIdentityLabel(actor);
    final safeTag = _text(tag, fallback: 'IMPORTANT_LEAD').toUpperCase();

    await _db.collection(_leadsCollection).doc(safeLeadId).set({
      'isImportantLead': isImportant,
      'importantLead': isImportant,
      'highlightLead': isImportant,
      'importantLeadTag': isImportant ? safeTag : FieldValue.delete(),
      'importantLeadUpdatedAt': FieldValue.serverTimestamp(),
      'importantLeadUpdatedByUid': actorUid,
      'importantLeadUpdatedByName': actorName,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: isImportant ? 'LEAD_MARKED_IMPORTANT' : 'LEAD_UNMARKED_IMPORTANT',
      entityType: 'CRM_LEAD',
      entityId: safeLeadId,
      description: isImportant
          ? 'Lead marked as important in Calling CRM.'
          : 'Lead removed from important list in Calling CRM.',
      data: <String, dynamic>{
        'isImportantLead': isImportant,
        'importantLeadTag': isImportant ? safeTag : '',
      },
    );
  }

  static Future<void> bulkSetLeadImportantFlags({
    required List<String> leadIds,
    required bool isImportant,
    String tag = 'IMPORTANT_LEAD',
  }) async {
    final uniqueIds = leadIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (uniqueIds.isEmpty) {
      return;
    }

    final actor = _currentUser;
    final actorUid = actor?.uid ?? '';
    final actorName = _safeUserIdentityLabel(actor);
    final safeTag = _text(tag, fallback: 'IMPORTANT_LEAD').toUpperCase();

    const chunkSize = 400;
    for (var i = 0; i < uniqueIds.length; i += chunkSize) {
      final chunk = uniqueIds.sublist(
        i,
        i + chunkSize > uniqueIds.length ? uniqueIds.length : i + chunkSize,
      );
      final batch = _db.batch();
      for (final leadId in chunk) {
        final ref = _db.collection(_leadsCollection).doc(leadId);
        batch.set(
            ref,
            <String, dynamic>{
              'isImportantLead': isImportant,
              'importantLead': isImportant,
              'highlightLead': isImportant,
              'importantLeadTag': isImportant ? safeTag : FieldValue.delete(),
              'importantLeadUpdatedAt': FieldValue.serverTimestamp(),
              'importantLeadUpdatedByUid': actorUid,
              'importantLeadUpdatedByName': actorName,
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true));
      }
      await batch.commit();
    }

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: isImportant
          ? 'LEADS_BULK_MARKED_IMPORTANT'
          : 'LEADS_BULK_UNMARKED_IMPORTANT',
      entityType: 'CRM_LEAD',
      entityId: actorUid.isEmpty ? 'system' : actorUid,
      description: isImportant
          ? 'Bulk important tag applied in Calling CRM.'
          : 'Bulk important tag removed in Calling CRM.',
      data: <String, dynamic>{
        'count': uniqueIds.length,
        'isImportantLead': isImportant,
        'importantLeadTag': isImportant ? safeTag : '',
      },
    );
  }

  static String statusFromOutcome(String outcome) {
    switch (outcome.trim().toUpperCase()) {
      case 'CONNECTED':
        return 'CONNECTED';
      case 'NO_ANSWER':
        return 'NO_ANSWER';
      case 'CALL_NOT_CONNECTED':
      case 'CALL NOT CONNECTED':
      case 'NOT CONNECTED':
        return 'CALL_NOT_CONNECTED';
      case 'CALLBACK':
        return 'CALLBACK';
      case 'FOLLOW_UP':
        return 'FOLLOW_UP';
      case 'INTERESTED':
        return 'INTERESTED';
      case 'NOT_INTERESTED':
        return 'NOT_INTERESTED';
      default:
        return 'IN_PROGRESS';
    }
  }

  static Future<String> logCall({
    required String leadId,
    required String outcome,
    required int durationSec,
    required String notes,
    DateTime? nextFollowUpAt,
    String recordingUrl = '',
    String recordingFileName = '',
    String agentName = '',
    String leadCustomerName = '',
    String leadPhone = '',
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }
    if (leadId.trim().isEmpty) {
      throw Exception('Lead id missing hai.');
    }

    final safeAgentName = _text(
      agentName,
      fallback: _text(
        actor.displayName,
        fallback: _text(actor.email, fallback: actor.uid),
      ),
    );
    final safeOutcome = outcome.trim().toUpperCase();
    final safeStatus = statusFromOutcome(safeOutcome);
    final safeDuration = durationSec < 0 ? 0 : durationSec;
    final safeRecordingUrl = recordingUrl.trim();
    final safeRecordingFileName = recordingFileName.trim();
    final providedLeadCustomerName = leadCustomerName.trim();
    final providedLeadPhone = leadPhone.trim();

    final leadRef = _db.collection(_leadsCollection).doc(leadId);
    final logRef = _db.collection(_logsCollection).doc();
    final callLogId = logRef.id;
    Map<String, dynamic> leadData = const <String, dynamic>{};

    if (providedLeadCustomerName.isEmpty || providedLeadPhone.isEmpty) {
      final leadSnap = await leadRef.get();
      if (!leadSnap.exists) {
        throw Exception('Lead not found.');
      }
      leadData = leadSnap.data() ?? <String, dynamic>{};
    }

    final safeLeadCustomerName = providedLeadCustomerName.isNotEmpty
        ? providedLeadCustomerName
        : _text(leadData['customerName'], fallback: leadId);
    final safeLeadPhone = providedLeadPhone.isNotEmpty
        ? providedLeadPhone
        : _text(leadData['phone']);

    final batch = _db.batch();
    batch.set(logRef, {
      'logId': callLogId,
      'leadId': leadId,
      'leadCustomerName': safeLeadCustomerName,
      'leadPhone': safeLeadPhone,
      'agentId': actor.uid,
      'agentName': safeAgentName,
      'outcome': safeOutcome,
      'leadStatus': safeStatus,
      'durationSec': safeDuration,
      'notes': notes.trim(),
      'nextFollowUpAt':
          nextFollowUpAt == null ? null : Timestamp.fromDate(nextFollowUpAt),
      'recordingUrl': safeRecordingUrl.isEmpty ? null : safeRecordingUrl,
      'recordingFileName':
          safeRecordingFileName.isEmpty ? null : safeRecordingFileName,
      'callAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
    });

    batch.update(leadRef, {
      'status': safeStatus,
      'callCount': FieldValue.increment(1),
      'lastOutcome': safeOutcome,
      'lastCallNotes': notes.trim(),
      'lastCallDurationSec': safeDuration,
      'lastCallAt': FieldValue.serverTimestamp(),
      'lastCallRecordingUrl':
          safeRecordingUrl.isEmpty ? null : safeRecordingUrl,
      'lastCallRecordingFileName':
          safeRecordingFileName.isEmpty ? null : safeRecordingFileName,
      'nextFollowUpAt':
          nextFollowUpAt == null ? null : Timestamp.fromDate(nextFollowUpAt),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    try {
      await batch.commit();
    } catch (e) {
      final raw = e.toString().toLowerCase();
      if (raw.contains('not-found') || raw.contains('not found')) {
        throw Exception('Lead not found.');
      }
      throw Exception(
        'Call log save failed. Internet check karke dubara try karein.',
      );
    }

    unawaited(
      AuditLogService.logCurrentUserAction(
        module: 'CALLING_CRM',
        action: 'CALL_LOGGED',
        entityType: 'CRM_LEAD',
        entityId: leadId,
        description: 'Calling CRM call logged.',
        data: {
          'outcome': safeOutcome,
          'durationSec': safeDuration,
          'nextFollowUpAt': nextFollowUpAt?.toIso8601String(),
          'recordingAttached': safeRecordingUrl.isNotEmpty,
        },
      ).catchError((_) {}),
    );

    return callLogId;
  }

  static Future<void> enrichCallLog({
    required String leadId,
    required String callLogId,
    int durationSec = 0,
    String recordingUrl = '',
    String recordingFileName = '',
    String smartfloCallId = '',
  }) async {
    final safeLeadId = leadId.trim();
    final safeCallLogId = callLogId.trim();
    if (safeLeadId.isEmpty || safeCallLogId.isEmpty) {
      return;
    }

    final callLogRef = _db.collection(_logsCollection).doc(safeCallLogId);
    final snapshot = await callLogRef.get();
    if (!snapshot.exists) {
      return;
    }

    final data = snapshot.data() ?? const <String, dynamic>{};
    if (_text(data['leadId']) != safeLeadId) {
      return;
    }

    final updates = <String, dynamic>{};
    if (durationSec > 0) {
      updates['durationSec'] = durationSec;
    }
    if (recordingUrl.trim().isNotEmpty) {
      updates['recordingUrl'] = recordingUrl.trim();
    }
    if (recordingFileName.trim().isNotEmpty) {
      updates['recordingFileName'] = recordingFileName.trim();
    }
    if (smartfloCallId.trim().isNotEmpty) {
      updates['smartfloCallId'] = smartfloCallId.trim();
    }

    final existingNotes = _text(data['notes']);
    final safeSmartfloCallId = smartfloCallId.trim();
    if (safeSmartfloCallId.isNotEmpty &&
        !existingNotes.toLowerCase().contains(
              'smartflo call id: ${safeSmartfloCallId.toLowerCase()}',
            )) {
      final suffix = 'Smartflo Call ID: $safeSmartfloCallId';
      updates['notes'] =
          existingNotes.isEmpty ? suffix : '$existingNotes\n$suffix';
    }

    if (updates.isEmpty) {
      return;
    }

    await callLogRef.update(updates);
  }
}
