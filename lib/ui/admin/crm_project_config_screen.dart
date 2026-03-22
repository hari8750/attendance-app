import 'package:flutter/material.dart';

import '../../services/crm_project_config_service.dart';

class CrmProjectConfigScreen extends StatefulWidget {
  const CrmProjectConfigScreen({super.key});

  @override
  State<CrmProjectConfigScreen> createState() => _CrmProjectConfigScreenState();
}

class _CrmProjectConfigScreenState extends State<CrmProjectConfigScreen> {
  static const List<String> _statusOptions = <String>[
    'ALL',
    'NEW',
    'IN_PROGRESS',
    'CONNECTED',
    'NO_ANSWER',
    'CALL_NOT_CONNECTED',
    'CALLBACK',
    'FOLLOW_UP',
    'INTERESTED',
    'NOT_INTERESTED',
  ];

  static const List<String> _obTypeOptions = <String>[
    'ALL',
    'PRE_OB',
    'PRE_OB_ZEPTO',
    'POST_OB',
    'FOD_TRACKER',
  ];

  static const List<String> _assignmentOptions = <String>[
    'ALL',
    'UNASSIGNED',
    'IMPORTANT',
    'PRE_OB_ASSIGNED',
    'POST_OB_ASSIGNED',
    'PRE_OB_UNASSIGNED',
    'POST_OB_UNASSIGNED',
  ];

  static const List<String> _projectTypeOptions = <String>[
    'ALL',
    'BLINKIT',
    'ZEPTO',
  ];

  static const List<String> _uploadObTypeOptions = <String>[
    'AUTO',
    'PRE_OB',
    'PRE_OB_ZEPTO',
    'POST_OB',
    'FOD_TRACKER',
  ];

  static const List<String> _ruleOperators = <String>[
    'equals',
    'not_equals',
    'contains',
    'not_contains',
    'starts_with',
    'ends_with',
    'is_empty',
    'is_not_empty',
  ];

  bool _loading = true;
  bool _saving = false;
  List<CrmProjectConfig> _projects = <CrmProjectConfig>[];
  DateTime? _updatedAt;
  String _updatedBy = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
    });
    try {
      final bundle = await CrmProjectConfigService.fetchConfig();
      if (!mounted) {
        return;
      }
      setState(() {
        _projects = bundle.projects;
        _updatedAt = bundle.updatedAt;
        _updatedBy = bundle.updatedByName.trim().isEmpty
            ? bundle.updatedByUid
            : bundle.updatedByName;
      });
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
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
    });
    try {
      await CrmProjectConfigService.saveConfig(projects: _projects);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Project-chip-filter config save ho gaya.'),
        ),
      );
      await _load();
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
          _saving = false;
        });
      }
    }
  }

  Future<CrmProjectFilterRule?> _openRuleEditor({
    CrmProjectFilterRule? initial,
  }) async {
    final fieldController = TextEditingController(
      text: initial?.fieldKey ?? '',
    );
    final valueController = TextEditingController(
      text: initial?.value ?? '',
    );
    var operatorType = initial?.operatorType ?? 'equals';
    if (!_ruleOperators.contains(operatorType)) {
      operatorType = 'equals';
    }

    final result = await showDialog<CrmProjectFilterRule>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setLocalState) {
            final needValue =
                operatorType != 'is_empty' && operatorType != 'is_not_empty';
            return AlertDialog(
              title: Text(initial == null ? 'Add Data Rule' : 'Edit Data Rule'),
              content: SizedBox(
                width: 460,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: fieldController,
                      decoration: const InputDecoration(
                        labelText: 'Field Key',
                        hintText:
                            'example: city_name, source, lifecycle_status',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: operatorType,
                      decoration: const InputDecoration(
                        labelText: 'Operator',
                      ),
                      items: _ruleOperators
                          .map(
                            (item) => DropdownMenuItem<String>(
                              value: item,
                              child: Text(item),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setLocalState(() {
                          operatorType = value;
                        });
                      },
                    ),
                    if (needValue) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: valueController,
                        decoration: const InputDecoration(
                          labelText: 'Value',
                          hintText: 'example: MUMBAI or ZEPTO',
                        ),
                      ),
                    ],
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
                    final fieldKey = fieldController.text.trim();
                    if (fieldKey.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Field key required hai.'),
                        ),
                      );
                      return;
                    }
                    final value = valueController.text.trim();
                    if (needValue && value.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Value required hai.'),
                        ),
                      );
                      return;
                    }
                    Navigator.pop(
                      context,
                      CrmProjectFilterRule(
                        fieldKey: fieldKey,
                        operatorType: operatorType,
                        value: needValue ? value : '',
                      ),
                    );
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    fieldController.dispose();
    valueController.dispose();
    return result;
  }

  Future<List<CrmProjectFilterRule>?> _openRuleListEditor({
    required String title,
    required List<CrmProjectFilterRule> currentRules,
  }) async {
    final rules = currentRules.toList(growable: true);
    return showDialog<List<CrmProjectFilterRule>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setLocalState) {
            Future<void> addRule() async {
              final nextRule = await _openRuleEditor();
              if (nextRule == null) {
                return;
              }
              setLocalState(() {
                rules.add(nextRule);
              });
            }

            Future<void> editRule(int index) async {
              final edited = await _openRuleEditor(initial: rules[index]);
              if (edited == null) {
                return;
              }
              setLocalState(() {
                rules[index] = edited;
              });
            }

            return AlertDialog(
              title: Text(title),
              content: SizedBox(
                width: 560,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: addRule,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add Rule'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (rules.isEmpty)
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'No rules. Empty rules means all data allowed.',
                          style: TextStyle(color: Color(0xFF64748B)),
                        ),
                      ),
                    if (rules.isNotEmpty)
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: rules.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final rule = rules[index];
                            final subtitle =
                                '${rule.fieldKey} ${rule.operatorType} ${rule.value}'
                                    .trim();
                            return ListTile(
                              dense: true,
                              tileColor: const Color(0xFFF8FAFF),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: const BorderSide(
                                  color: Color(0xFFDCE6F5),
                                ),
                              ),
                              title: Text(
                                'Rule ${index + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(subtitle),
                              onTap: () => editRule(index),
                              trailing: IconButton(
                                tooltip: 'Delete rule',
                                onPressed: () {
                                  setLocalState(() {
                                    rules.removeAt(index);
                                  });
                                },
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: Color(0xFFB91C1C),
                                ),
                              ),
                            );
                          },
                        ),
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
                  onPressed: () => Navigator.pop(
                    context,
                    List<CrmProjectFilterRule>.from(rules),
                  ),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String _normalizeUploadHeaderName(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean.isEmpty) {
      return '';
    }
    return clean
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  List<String> _parseUploadHeadersText(String raw) {
    final pieces = raw.split(RegExp(r'[\n,]'));
    final seen = <String>{};
    final headers = <String>[];
    for (final piece in pieces) {
      final normalized = _normalizeUploadHeaderName(piece);
      if (normalized.isEmpty || seen.contains(normalized)) {
        continue;
      }
      seen.add(normalized);
      headers.add(normalized);
    }
    return headers;
  }

  Future<CrmProjectConfig?> _openProjectEditor({
    CrmProjectConfig? initial,
  }) async {
    final nameController = TextEditingController(text: initial?.name ?? '');
    final idController = TextEditingController(text: initial?.id ?? '');
    final uploadHeadersController = TextEditingController(
      text: (initial?.uploadHeaders ?? const <String>[]).join(','),
    );
    var enabled = initial?.enabled ?? true;
    var projectType = initial?.projectType ?? 'ALL';
    var uploadObType = initial?.uploadObType ?? 'AUTO';
    var rules = (initial?.rules ?? const <CrmProjectFilterRule>[])
        .toList(growable: true);
    if (!_projectTypeOptions.contains(projectType)) {
      projectType = 'ALL';
    }
    if (!_uploadObTypeOptions.contains(uploadObType)) {
      uploadObType = 'AUTO';
    }

    final result = await showDialog<CrmProjectConfig>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setLocalState) {
            return AlertDialog(
              title: Text(initial == null ? 'Add Project' : 'Edit Project'),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: 520,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'Project Name',
                          hintText: 'Example: BLINKIT PROJECT',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: idController,
                        decoration: const InputDecoration(
                          labelText: 'Project ID (optional)',
                          hintText: 'Auto-generate if blank',
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: projectType,
                        decoration: const InputDecoration(
                          labelText: 'Project Type Guard',
                        ),
                        items: _projectTypeOptions
                            .map(
                              (item) => DropdownMenuItem<String>(
                                value: item,
                                child: Text(item),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setLocalState(() {
                            projectType = value;
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: uploadObType,
                        decoration: const InputDecoration(
                          labelText: 'Upload OB Type (Project Default)',
                        ),
                        items: _uploadObTypeOptions
                            .map(
                              (item) => DropdownMenuItem<String>(
                                value: item,
                                child: Text(item),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setLocalState(() {
                            uploadObType = value;
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: uploadHeadersController,
                        minLines: 4,
                        maxLines: 8,
                        decoration: const InputDecoration(
                          labelText: 'Upload Headers (comma/new-line)',
                          hintText:
                              'Example: driver_phone_number,id,lead_expire_date,name',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Project upload is format se parse hoga. Header names ko snake_case me save kiya jayega.',
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: enabled,
                        title: const Text('Enabled'),
                        subtitle:
                            const Text('Disabled project CRM me hide rahega.'),
                        onChanged: (value) {
                          setLocalState(() {
                            enabled = value;
                          });
                        },
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFDCE6F5)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Project rules: ${rules.length}',
                                style: const TextStyle(
                                  color: Color(0xFF334155),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () async {
                                final nextRules = await _openRuleListEditor(
                                  title: 'Project Data Rules',
                                  currentRules: rules,
                                );
                                if (nextRules == null) {
                                  return;
                                }
                                setLocalState(() {
                                  rules = nextRules;
                                });
                              },
                              icon: const Icon(Icons.tune_rounded),
                              label: const Text('Configure'),
                            ),
                          ],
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
                        const SnackBar(
                          content: Text('Project name required hai.'),
                        ),
                      );
                      return;
                    }
                    final id = CrmProjectConfigService.sanitizeId(
                      idController.text.trim(),
                      fallback: name,
                    );
                    final uploadHeaders =
                        _parseUploadHeadersText(uploadHeadersController.text);
                    Navigator.pop(
                      context,
                      CrmProjectConfig(
                        id: id,
                        name: name,
                        enabled: enabled,
                        projectType: projectType,
                        uploadObType: uploadObType,
                        uploadHeaders: uploadHeaders,
                        rules: rules,
                        chips: initial?.chips ?? const <CrmProjectChipConfig>[],
                      ),
                    );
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
    idController.dispose();
    uploadHeadersController.dispose();
    return result;
  }

  Future<CrmProjectChipConfig?> _openChipEditor({
    required String projectId,
    CrmProjectChipConfig? initial,
  }) async {
    final labelController = TextEditingController(text: initial?.label ?? '');
    final idController = TextEditingController(text: initial?.id ?? '');
    var enabled = initial?.enabled ?? true;
    var statusFilter = initial?.statusFilter ?? 'ALL';
    var obTypeFilter = initial?.obTypeFilter ?? 'ALL';
    var assignmentFilter = initial?.assignmentCategoryFilter ?? 'ALL';
    var postObRemarkFilter = initial?.postObRemarkFilter ?? 'ALL';
    final postObRemarkController = TextEditingController(
      text: postObRemarkFilter == 'ALL' ? '' : postObRemarkFilter,
    );
    var rules = (initial?.rules ?? const <CrmProjectFilterRule>[])
        .toList(growable: true);
    if (!_statusOptions.contains(statusFilter)) {
      statusFilter = 'ALL';
    }
    if (!_obTypeOptions.contains(obTypeFilter)) {
      obTypeFilter = 'ALL';
    }
    if (!_assignmentOptions.contains(assignmentFilter)) {
      assignmentFilter = 'ALL';
    }

    final result = await showDialog<CrmProjectChipConfig>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setLocalState) {
            return AlertDialog(
              title: Text(initial == null ? 'Add Chip' : 'Edit Chip'),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: 560,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: labelController,
                        decoration: const InputDecoration(
                          labelText: 'Chip Label',
                          hintText: 'Example: HIGH PRIORITY NEW',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: idController,
                        decoration: const InputDecoration(
                          labelText: 'Chip ID (optional)',
                          hintText: 'Auto-generate if blank',
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: statusFilter,
                        decoration: const InputDecoration(
                          labelText: 'Status Filter',
                        ),
                        items: _statusOptions
                            .map(
                              (item) => DropdownMenuItem<String>(
                                value: item,
                                child: Text(item),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setLocalState(() {
                            statusFilter = value;
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: obTypeFilter,
                        decoration: const InputDecoration(
                          labelText: 'OB Type Filter',
                        ),
                        items: _obTypeOptions
                            .map(
                              (item) => DropdownMenuItem<String>(
                                value: item,
                                child: Text(item),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setLocalState(() {
                            obTypeFilter = value;
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: assignmentFilter,
                        decoration: const InputDecoration(
                          labelText: 'Assignment Filter',
                        ),
                        items: _assignmentOptions
                            .map(
                              (item) => DropdownMenuItem<String>(
                                value: item,
                                child: Text(item),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setLocalState(() {
                            assignmentFilter = value;
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: postObRemarkController,
                        onChanged: (value) {
                          postObRemarkFilter = value.trim().isEmpty
                              ? 'ALL'
                              : value.trim().toUpperCase();
                        },
                        decoration: const InputDecoration(
                          labelText: 'POST OB Remark Filter (optional)',
                          hintText: 'Example: CALL_NOT_CONNECTED',
                        ),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: enabled,
                        title: const Text('Enabled'),
                        subtitle:
                            const Text('Disabled chip CRM me hide rahega.'),
                        onChanged: (value) {
                          setLocalState(() {
                            enabled = value;
                          });
                        },
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFDCE6F5)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Data rules: ${rules.length}',
                                style: const TextStyle(
                                  color: Color(0xFF334155),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () async {
                                final nextRules = await _openRuleListEditor(
                                  title: 'Chip Data Rules',
                                  currentRules: rules,
                                );
                                if (nextRules == null) {
                                  return;
                                }
                                setLocalState(() {
                                  rules = nextRules;
                                });
                              },
                              icon: const Icon(Icons.tune_rounded),
                              label: const Text('Configure'),
                            ),
                          ],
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
                    final label = labelController.text.trim();
                    if (label.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Chip label required hai.'),
                        ),
                      );
                      return;
                    }
                    final id = CrmProjectConfigService.sanitizeId(
                      idController.text.trim(),
                      fallback: '${projectId}_$label',
                    );
                    Navigator.pop(
                      context,
                      CrmProjectChipConfig(
                        id: id,
                        label: label,
                        enabled: enabled,
                        statusFilter: statusFilter,
                        obTypeFilter: obTypeFilter,
                        assignmentCategoryFilter: assignmentFilter,
                        postObRemarkFilter: postObRemarkFilter,
                        rules: rules,
                      ),
                    );
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    labelController.dispose();
    idController.dispose();
    postObRemarkController.dispose();
    return result;
  }

  Future<void> _addProject() async {
    final project = await _openProjectEditor();
    if (project == null) {
      return;
    }
    setState(() {
      _projects = <CrmProjectConfig>[..._projects, project];
    });
  }

  Future<void> _editProject(int index) async {
    final current = _projects[index];
    final edited = await _openProjectEditor(initial: current);
    if (edited == null) {
      return;
    }
    setState(() {
      final next = _projects.toList(growable: true);
      next[index] = CrmProjectConfig(
        id: edited.id,
        name: edited.name,
        enabled: edited.enabled,
        projectType: edited.projectType,
        uploadObType: edited.uploadObType,
        uploadHeaders: edited.uploadHeaders,
        rules: edited.rules,
        chips: current.chips,
      );
      _projects = next;
    });
  }

  Future<void> _addChip(int projectIndex) async {
    final project = _projects[projectIndex];
    final chip = await _openChipEditor(projectId: project.id);
    if (chip == null) {
      return;
    }
    setState(() {
      final next = _projects.toList(growable: true);
      final chips = [...project.chips, chip];
      next[projectIndex] = CrmProjectConfig(
        id: project.id,
        name: project.name,
        enabled: project.enabled,
        projectType: project.projectType,
        uploadObType: project.uploadObType,
        uploadHeaders: project.uploadHeaders,
        rules: project.rules,
        chips: chips,
      );
      _projects = next;
    });
  }

  Future<void> _editChip(int projectIndex, int chipIndex) async {
    final project = _projects[projectIndex];
    final chip = project.chips[chipIndex];
    final edited = await _openChipEditor(projectId: project.id, initial: chip);
    if (edited == null) {
      return;
    }
    setState(() {
      final next = _projects.toList(growable: true);
      final chips = project.chips.toList(growable: true);
      chips[chipIndex] = edited;
      next[projectIndex] = CrmProjectConfig(
        id: project.id,
        name: project.name,
        enabled: project.enabled,
        projectType: project.projectType,
        uploadObType: project.uploadObType,
        uploadHeaders: project.uploadHeaders,
        rules: project.rules,
        chips: chips,
      );
      _projects = next;
    });
  }

  void _deleteProject(int index) {
    setState(() {
      final next = _projects.toList(growable: true);
      next.removeAt(index);
      _projects = next;
    });
  }

  void _deleteChip(int projectIndex, int chipIndex) {
    final project = _projects[projectIndex];
    setState(() {
      final next = _projects.toList(growable: true);
      final chips = project.chips.toList(growable: true);
      chips.removeAt(chipIndex);
      next[projectIndex] = CrmProjectConfig(
        id: project.id,
        name: project.name,
        enabled: project.enabled,
        projectType: project.projectType,
        uploadObType: project.uploadObType,
        uploadHeaders: project.uploadHeaders,
        rules: project.rules,
        chips: chips,
      );
      _projects = next;
    });
  }

  String _updatedLabel() {
    final by = _updatedBy.trim();
    final time = _updatedAt;
    if (time == null && by.isEmpty) {
      return 'No saved config yet.';
    }
    final dateLabel = time == null
        ? '-'
        : '${time.day.toString().padLeft(2, '0')}/'
            '${time.month.toString().padLeft(2, '0')}/'
            '${time.year} '
            '${time.hour.toString().padLeft(2, '0')}:'
            '${time.minute.toString().padLeft(2, '0')}';
    if (by.isEmpty) {
      return 'Last update: $dateLabel';
    }
    return 'Last update: $dateLabel by $by';
  }

  Widget _ruleBadge(CrmProjectFilterRule rule) {
    final text = '${rule.fieldKey} ${rule.operatorType} ${rule.value}'.trim();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF334155),
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _projectCard(CrmProjectConfig project, int index) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFDCE6F5)),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        title: Text(
          '${project.name} (${project.id})',
          style: const TextStyle(
            color: Color(0xFF0F172A),
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Text(
          'Type: ${project.projectType} • Chips: ${project.chips.length} • Upload headers: ${project.uploadHeaders.length} • ${project.enabled ? 'Enabled' : 'Disabled'}',
          style: const TextStyle(
            color: Color(0xFF64748B),
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'edit') {
              _editProject(index);
            } else if (value == 'delete') {
              _deleteProject(index);
            } else if (value == 'add_chip') {
              _addChip(index);
            }
          },
          itemBuilder: (context) {
            return const [
              PopupMenuItem(value: 'edit', child: Text('Edit Project')),
              PopupMenuItem(value: 'add_chip', child: Text('Add Chip')),
              PopupMenuItem(value: 'delete', child: Text('Delete Project')),
            ];
          },
        ),
        children: [
          if (project.rules.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: project.rules.map(_ruleBadge).toList(),
            ),
          if (project.rules.isNotEmpty) const SizedBox(height: 10),
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFDCE6F5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bulk Upload Format',
                  style: TextStyle(
                    color: const Color(0xFF0F172A),
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'OB Type: ${project.uploadObType} • Headers: ${project.uploadHeaders.length}',
                  style: const TextStyle(
                    color: Color(0xFF475569),
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                if (project.uploadHeaders.isEmpty) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Upload header format configure nahi hai. Edit Project me headers add karein.',
                    style: TextStyle(
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: project.uploadHeaders
                        .take(14)
                        .map(
                          (header) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFFDCE6F5),
                              ),
                            ),
                            child: Text(
                              header,
                              style: const TextStyle(
                                color: Color(0xFF334155),
                                fontWeight: FontWeight.w600,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  if (project.uploadHeaders.length > 14) ...[
                    const SizedBox(height: 4),
                    Text(
                      '+${project.uploadHeaders.length - 14} more headers',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Project Chips',
              style: TextStyle(
                color: const Color(0xFF0F172A),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (project.chips.isEmpty)
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'No chips in this project.',
                style: TextStyle(
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ...project.chips.asMap().entries.map((entry) {
            final chipIndex = entry.key;
            final chip = entry.value;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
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
                          '${chip.label} (${chip.id})',
                          style: const TextStyle(
                            color: Color(0xFF0F172A),
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            _editChip(index, chipIndex);
                          } else if (value == 'delete') {
                            _deleteChip(index, chipIndex);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                              value: 'edit', child: Text('Edit Chip')),
                          PopupMenuItem(
                              value: 'delete', child: Text('Delete Chip')),
                        ],
                      ),
                    ],
                  ),
                  Text(
                    'status=${chip.statusFilter} | ob=${chip.obTypeFilter} | assign=${chip.assignmentCategoryFilter} | remark=${chip.postObRemarkFilter}',
                    style: const TextStyle(
                      color: Color(0xFF475569),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    chip.enabled ? 'Enabled' : 'Disabled',
                    style: TextStyle(
                      color: chip.enabled
                          ? const Color(0xFF15803D)
                          : const Color(0xFFB45309),
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  if (chip.rules.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: chip.rules.map(_ruleBadge).toList(),
                    ),
                  ],
                ],
              ),
            );
          }),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _addChip(index),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Chip'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEFF3FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: const Text(
          'CRM Project + Chip Builder',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Save',
            onPressed: _loading || _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading || _saving ? null : _addProject,
        backgroundColor: const Color(0xFF1D4ED8),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Project'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 90),
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFDCE6F5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Admin yahan project, chip filters aur bulk upload header format configure kar sakta hai.',
                        style: TextStyle(
                          color: Color(0xFF334155),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _updatedLabel(),
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_projects.isEmpty) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'No projects configured. Add Project se start karein.',
                          style: TextStyle(
                            color: Color(0xFF1D4ED8),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                ..._projects.asMap().entries.map(
                      (entry) => _projectCard(entry.value, entry.key),
                    ),
              ],
            ),
    );
  }
}
