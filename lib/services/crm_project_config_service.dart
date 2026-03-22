import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'audit_log_service.dart';

class CrmProjectFilterRule {
  final String fieldKey;
  final String operatorType;
  final String value;

  const CrmProjectFilterRule({
    required this.fieldKey,
    required this.operatorType,
    required this.value,
  });

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'fieldKey': fieldKey,
      'operator': operatorType,
      'value': value,
    };
  }

  static CrmProjectFilterRule fromMap(
    dynamic raw, {
    String fallbackFieldKey = '',
    String fallbackOperator = 'equals',
    String fallbackValue = '',
  }) {
    if (raw is! Map) {
      return CrmProjectFilterRule(
        fieldKey: fallbackFieldKey,
        operatorType: fallbackOperator,
        value: fallbackValue,
      );
    }
    final map = raw.cast<dynamic, dynamic>();
    final fieldKey = _text(
      map['fieldKey'],
      fallback: _text(
        map['field'],
        fallback: fallbackFieldKey,
      ),
    );
    final operatorType = _normalizeRuleOperator(
      _text(
        map['operator'],
        fallback: _text(map['operatorType'], fallback: fallbackOperator),
      ),
    );
    final value = _text(map['value'], fallback: fallbackValue);
    return CrmProjectFilterRule(
      fieldKey: fieldKey,
      operatorType: operatorType,
      value: value,
    );
  }
}

class CrmProjectChipConfig {
  final String id;
  final String label;
  final bool enabled;
  final String statusFilter;
  final String obTypeFilter;
  final String assignmentCategoryFilter;
  final String postObRemarkFilter;
  final List<CrmProjectFilterRule> rules;

  const CrmProjectChipConfig({
    required this.id,
    required this.label,
    this.enabled = true,
    this.statusFilter = 'ALL',
    this.obTypeFilter = 'ALL',
    this.assignmentCategoryFilter = 'ALL',
    this.postObRemarkFilter = 'ALL',
    this.rules = const <CrmProjectFilterRule>[],
  });

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'label': label,
      'enabled': enabled,
      'statusFilter': statusFilter,
      'obTypeFilter': obTypeFilter,
      'assignmentCategoryFilter': assignmentCategoryFilter,
      'postObRemarkFilter': postObRemarkFilter,
      'rules': rules.map((item) => item.toMap()).toList(),
    };
  }

  static CrmProjectChipConfig fromMap(
    dynamic raw, {
    required String fallbackIdPrefix,
    int index = 0,
  }) {
    if (raw is! Map) {
      final fallbackLabel = 'Chip ${index + 1}';
      final fallbackId = CrmProjectConfigService.sanitizeId(
        '$fallbackIdPrefix-$fallbackLabel',
        fallback: '${fallbackIdPrefix}_${index + 1}',
      );
      return CrmProjectChipConfig(id: fallbackId, label: fallbackLabel);
    }
    final map = raw.cast<dynamic, dynamic>();
    final label = _text(map['label'], fallback: 'Chip ${index + 1}');
    final id = CrmProjectConfigService.sanitizeId(
      _text(map['id'], fallback: label),
      fallback: '${fallbackIdPrefix}_${index + 1}',
    );
    final rulesRaw = map['rules'];
    final parsedRules = <CrmProjectFilterRule>[];
    if (rulesRaw is List) {
      for (final item in rulesRaw) {
        final parsed = CrmProjectFilterRule.fromMap(item);
        if (parsed.fieldKey.trim().isEmpty) {
          continue;
        }
        parsedRules.add(parsed);
      }
    }
    return CrmProjectChipConfig(
      id: id,
      label: label,
      enabled: _bool(map['enabled'], fallback: true),
      statusFilter: _safeFilterValue(
        _text(map['statusFilter'], fallback: 'ALL'),
      ),
      obTypeFilter: _safeFilterValue(
        _text(map['obTypeFilter'], fallback: 'ALL'),
      ),
      assignmentCategoryFilter: _safeFilterValue(
        _text(map['assignmentCategoryFilter'], fallback: 'ALL'),
      ),
      postObRemarkFilter: _safeFilterValue(
        _text(map['postObRemarkFilter'], fallback: 'ALL'),
      ),
      rules: parsedRules,
    );
  }
}

class CrmProjectConfig {
  final String id;
  final String name;
  final bool enabled;
  final String projectType;
  final String uploadObType;
  final List<String> uploadHeaders;
  final List<CrmProjectFilterRule> rules;
  final List<CrmProjectChipConfig> chips;

  const CrmProjectConfig({
    required this.id,
    required this.name,
    this.enabled = true,
    this.projectType = 'ALL',
    this.uploadObType = 'AUTO',
    this.uploadHeaders = const <String>[],
    this.rules = const <CrmProjectFilterRule>[],
    this.chips = const <CrmProjectChipConfig>[],
  });

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'enabled': enabled,
      'projectType': projectType,
      'uploadObType': uploadObType,
      'uploadHeaders': uploadHeaders,
      'rules': rules.map((item) => item.toMap()).toList(),
      'chips': chips.map((item) => item.toMap()).toList(),
    };
  }

  static CrmProjectConfig fromMap(
    dynamic raw, {
    int index = 0,
  }) {
    if (raw is! Map) {
      final fallbackName = 'PROJECT ${index + 1}';
      final fallbackId = CrmProjectConfigService.sanitizeId(
        fallbackName,
        fallback: 'PROJECT_${index + 1}',
      );
      return CrmProjectConfig(id: fallbackId, name: fallbackName);
    }
    final map = raw.cast<dynamic, dynamic>();
    final name = _text(map['name'], fallback: 'PROJECT ${index + 1}');
    final id = CrmProjectConfigService.sanitizeId(
      _text(map['id'], fallback: name),
      fallback: 'PROJECT_${index + 1}',
    );
    final rulesRaw = map['rules'];
    final parsedRules = <CrmProjectFilterRule>[];
    if (rulesRaw is List) {
      for (final item in rulesRaw) {
        final parsed = CrmProjectFilterRule.fromMap(item);
        if (parsed.fieldKey.trim().isEmpty) {
          continue;
        }
        parsedRules.add(parsed);
      }
    }
    final chipsRaw = map['chips'];
    final parsedChips = <CrmProjectChipConfig>[];
    if (chipsRaw is List) {
      for (var i = 0; i < chipsRaw.length; i++) {
        final parsed = CrmProjectChipConfig.fromMap(
          chipsRaw[i],
          fallbackIdPrefix: id,
          index: i,
        );
        parsedChips.add(parsed);
      }
    }

    final uploadHeadersRaw = map.containsKey('uploadHeaders')
        ? map['uploadHeaders']
        : map['bulkUploadHeaders'];
    final parsedUploadHeaders = _safeUploadHeaderList(uploadHeadersRaw);
    final uploadObType = _safeUploadObType(
      _text(
        map['uploadObType'],
        fallback: _text(map['bulkUploadObType'], fallback: 'AUTO'),
      ),
    );

    return CrmProjectConfig(
      id: id,
      name: name,
      enabled: _bool(map['enabled'], fallback: true),
      projectType: _safeProjectType(_text(map['projectType'], fallback: 'ALL')),
      uploadObType: uploadObType,
      uploadHeaders: parsedUploadHeaders,
      rules: parsedRules,
      chips: parsedChips,
    );
  }
}

class CrmProjectConfigBundle {
  final List<CrmProjectConfig> projects;
  final DateTime? updatedAt;
  final String updatedByUid;
  final String updatedByName;

  const CrmProjectConfigBundle({
    this.projects = const <CrmProjectConfig>[],
    this.updatedAt,
    this.updatedByUid = '',
    this.updatedByName = '',
  });
}

class CrmProjectConfigService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String _crmSettingsCollection = 'crm_settings';
  static const String _projectChipSettingsDoc = 'project_chip_builder';

  static String sanitizeId(String raw, {required String fallback}) {
    final clean = raw.trim().toUpperCase();
    final normalized = clean
        .replaceAll(RegExp(r'[^A-Z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (normalized.isNotEmpty) {
      return normalized;
    }
    final fallbackNormalized = fallback
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return fallbackNormalized.isNotEmpty ? fallbackNormalized : 'PROJECT';
  }

  static Future<CrmProjectConfigBundle> fetchConfig() async {
    final snap = await _db
        .collection(_crmSettingsCollection)
        .doc(_projectChipSettingsDoc)
        .get();
    final data = snap.data() ?? const <String, dynamic>{};
    final projectsRaw = data['projects'];
    final parsedProjects = <CrmProjectConfig>[];
    if (projectsRaw is List) {
      for (var i = 0; i < projectsRaw.length; i++) {
        final parsed = CrmProjectConfig.fromMap(projectsRaw[i], index: i);
        parsedProjects.add(parsed);
      }
    }
    DateTime? updatedAt;
    final updatedAtRaw = data['updatedAt'];
    if (updatedAtRaw is Timestamp) {
      updatedAt = updatedAtRaw.toDate();
    } else if (updatedAtRaw is DateTime) {
      updatedAt = updatedAtRaw;
    }
    return CrmProjectConfigBundle(
      projects: parsedProjects,
      updatedAt: updatedAt,
      updatedByUid: _text(data['updatedByUid']),
      updatedByName: _text(data['updatedByName']),
    );
  }

  static Future<void> saveConfig({
    required List<CrmProjectConfig> projects,
  }) async {
    final actor = FirebaseAuth.instance.currentUser;
    if (actor == null) {
      throw Exception('Admin login required.');
    }

    final sanitizedProjects = <CrmProjectConfig>[];
    final seenProjectIds = <String>{};
    for (final project in projects) {
      final safeProjectId = sanitizeId(
        project.id,
        fallback: project.name,
      );
      if (seenProjectIds.contains(safeProjectId)) {
        continue;
      }
      seenProjectIds.add(safeProjectId);

      final safeProjectName = _text(project.name, fallback: safeProjectId);
      final safeProjectRules = project.rules
          .where((rule) => rule.fieldKey.trim().isNotEmpty)
          .toList(growable: false);
      final safeUploadHeaders =
          _safeUploadHeaderList(project.uploadHeaders).toList(growable: false);
      final safeUploadObType = _safeUploadObType(project.uploadObType);

      final seenChipIds = <String>{};
      final safeChips = <CrmProjectChipConfig>[];
      for (final chip in project.chips) {
        final safeChipId = sanitizeId(
          chip.id,
          fallback: '${safeProjectId}_${chip.label}',
        );
        if (seenChipIds.contains(safeChipId)) {
          continue;
        }
        seenChipIds.add(safeChipId);
        final safeChipRules = chip.rules
            .where((rule) => rule.fieldKey.trim().isNotEmpty)
            .toList(growable: false);
        safeChips.add(
          CrmProjectChipConfig(
            id: safeChipId,
            label: _text(chip.label, fallback: safeChipId),
            enabled: chip.enabled,
            statusFilter: _safeFilterValue(chip.statusFilter),
            obTypeFilter: _safeFilterValue(chip.obTypeFilter),
            assignmentCategoryFilter:
                _safeFilterValue(chip.assignmentCategoryFilter),
            postObRemarkFilter: _safeFilterValue(chip.postObRemarkFilter),
            rules: safeChipRules,
          ),
        );
      }

      sanitizedProjects.add(
        CrmProjectConfig(
          id: safeProjectId,
          name: safeProjectName,
          enabled: project.enabled,
          projectType: _safeProjectType(project.projectType),
          uploadObType: safeUploadObType,
          uploadHeaders: safeUploadHeaders,
          rules: safeProjectRules,
          chips: safeChips,
        ),
      );
    }

    final actorLabel = _text(
      actor.displayName,
      fallback: _text(actor.email, fallback: actor.uid),
    );
    final payload = <String, dynamic>{
      'projects': sanitizedProjects.map((item) => item.toMap()).toList(),
      'updatedByUid': actor.uid,
      'updatedByName': actorLabel,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    await _db
        .collection(_crmSettingsCollection)
        .doc(_projectChipSettingsDoc)
        .set(payload, SetOptions(merge: true));

    await AuditLogService.logCurrentUserAction(
      module: 'CALLING_CRM',
      action: 'PROJECT_CHIP_FILTER_CONFIG_UPDATED',
      entityType: 'CRM_SETTINGS',
      entityId: _projectChipSettingsDoc,
      description: 'Admin updated CRM project-chip-filter configuration.',
      data: <String, dynamic>{
        'projectCount': sanitizedProjects.length,
        'projectIds': sanitizedProjects.map((item) => item.id).toList(),
      },
    );
  }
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

bool _bool(dynamic value, {bool fallback = false}) {
  if (value is bool) {
    return value;
  }
  final text = _text(value).toLowerCase();
  if (text == 'true' || text == '1' || text == 'yes' || text == 'y') {
    return true;
  }
  if (text == 'false' || text == '0' || text == 'no' || text == 'n') {
    return false;
  }
  return fallback;
}

String _safeProjectType(String raw) {
  final normalized = raw.trim().toUpperCase().replaceAll('-', '_');
  if (normalized == 'BLINKIT') {
    return 'BLINKIT';
  }
  if (normalized == 'ZEPTO') {
    return 'ZEPTO';
  }
  return 'ALL';
}

String _safeUploadObType(String raw) {
  final normalized = raw.trim().toUpperCase().replaceAll('-', '_');
  if (normalized == 'PRE_OB') {
    return 'PRE_OB';
  }
  if (normalized == 'PRE_OB_ZEPTO') {
    return 'PRE_OB_ZEPTO';
  }
  if (normalized == 'POST_OB') {
    return 'POST_OB';
  }
  if (normalized == 'FOD_TRACKER') {
    return 'FOD_TRACKER';
  }
  return 'AUTO';
}

String _safeUploadHeaderName(String raw) {
  final clean = raw.trim().toLowerCase();
  if (clean.isEmpty) {
    return '';
  }
  return clean
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
}

List<String> _safeUploadHeaderList(dynamic raw) {
  final source = <String>[];
  if (raw is List) {
    for (final item in raw) {
      final value = _text(item);
      if (value.isNotEmpty) {
        source.add(value);
      }
    }
  } else if (raw is String) {
    source.addAll(raw.split(RegExp(r'[\n,]')));
  }
  final unique = <String>{};
  final headers = <String>[];
  for (final item in source) {
    final normalized = _safeUploadHeaderName(item);
    if (normalized.isEmpty || unique.contains(normalized)) {
      continue;
    }
    unique.add(normalized);
    headers.add(normalized);
  }
  return headers;
}

String _safeFilterValue(String raw) {
  final clean = raw.trim().toUpperCase().replaceAll('-', '_');
  return clean.isEmpty ? 'ALL' : clean;
}

String _normalizeRuleOperator(String raw) {
  final normalized = raw.trim().toLowerCase().replaceAll('-', '_');
  if (normalized == 'contains') {
    return 'contains';
  }
  if (normalized == 'not_contains') {
    return 'not_contains';
  }
  if (normalized == 'starts_with') {
    return 'starts_with';
  }
  if (normalized == 'ends_with') {
    return 'ends_with';
  }
  if (normalized == 'not_equals') {
    return 'not_equals';
  }
  if (normalized == 'is_empty') {
    return 'is_empty';
  }
  if (normalized == 'is_not_empty') {
    return 'is_not_empty';
  }
  return 'equals';
}
