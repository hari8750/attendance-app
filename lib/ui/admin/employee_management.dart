import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../../config/employee_feature_permissions.dart';
import '../../firebase_options.dart';
import '../../services/branch_service.dart';

class EmployeeManagement extends StatefulWidget {
  const EmployeeManagement({super.key});

  @override
  State<EmployeeManagement> createState() => _EmployeeManagementState();
}

class _EmployeeManagementState extends State<EmployeeManagement> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final TextEditingController _searchController = TextEditingController();
  bool _creating = false;
  String get _query => _searchController.text.trim().toLowerCase();

  static const List<String> _allowedRoles = <String>[
    'employee',
    'agent',
    'manager',
    'hr',
  ];
  static const List<String> _callingScriptProjects = <String>[
    'PRE_OB',
    'POST_OB',
    'FOD_TRACKER',
  ];
  static const String _smartfloAuthLoginUrl =
      'https://api-smartflo.tatateleservices.com/v1/auth/login';
  static const Map<String, Map<String, String>> _aiVoicePresets =
      <String, Map<String, String>>{
    'Custom': <String, String>{},
    'Hindi - Female': <String, String>{
      'voiceName': 'Hindi Female',
      'language': 'hi-IN',
      'ttsProvider': 'smartflo',
    },
    'Hindi - Male': <String, String>{
      'voiceName': 'Hindi Male',
      'language': 'hi-IN',
      'ttsProvider': 'smartflo',
    },
    'English - Female': <String, String>{
      'voiceName': 'English Female',
      'language': 'en-US',
      'ttsProvider': 'smartflo',
    },
    'English - Male': <String, String>{
      'voiceName': 'English Male',
      'language': 'en-US',
      'ttsProvider': 'smartflo',
    },
  };

  String _safeText(dynamic value, {String fallback = ''}) {
    if (value is String) {
      final clean = value.trim();
      if (clean.isNotEmpty) {
        return clean;
      }
    }
    return fallback;
  }

  String _resolveAiVoicePreset({
    required String voiceId,
    required String voiceName,
    required String language,
    required String ttsProvider,
  }) {
    for (final entry in _aiVoicePresets.entries) {
      if (entry.key == 'Custom') {
        continue;
      }
      final preset = entry.value;
      final presetVoiceId = (preset['voiceId'] ?? '').trim();
      final presetVoiceName = (preset['voiceName'] ?? '').trim();
      final presetLanguage = (preset['language'] ?? '').trim();
      final presetTtsProvider = (preset['ttsProvider'] ?? '').trim();

      if (presetVoiceId.isNotEmpty && presetVoiceId != voiceId.trim()) {
        continue;
      }
      if (presetVoiceName.isNotEmpty && presetVoiceName != voiceName.trim()) {
        continue;
      }
      if (presetLanguage.isNotEmpty && presetLanguage != language.trim()) {
        continue;
      }
      if (presetTtsProvider.isNotEmpty &&
          presetTtsProvider != ttsProvider.trim()) {
        continue;
      }
      return entry.key;
    }
    return 'Custom';
  }

  Map<String, String> _safeStringMap(dynamic value) {
    if (value is! Map) {
      return <String, String>{};
    }
    final output = <String, String>{};
    value.forEach((key, rawValue) {
      final cleanKey = key.toString().trim().toUpperCase();
      final cleanValue = rawValue?.toString().trim() ?? '';
      if (cleanKey.isEmpty || cleanValue.isEmpty) {
        return;
      }
      output[cleanKey] = cleanValue;
    });
    return output;
  }

  Map<String, bool> _safeBoolMap(dynamic value) {
    if (value is! Map) {
      return <String, bool>{};
    }
    final output = <String, bool>{};
    value.forEach((key, rawValue) {
      final cleanKey = key.toString().trim().toUpperCase();
      if (cleanKey.isEmpty || rawValue is! bool) {
        return;
      }
      output[cleanKey] = rawValue;
    });
    return output;
  }

  String _callingScriptProjectLabel(String key) {
    switch (key.toUpperCase()) {
      case 'PRE_OB':
        return 'PRE OB';
      case 'POST_OB':
        return 'POST OB';
      case 'FOD_TRACKER':
        return 'FOD TRACKER';
      default:
        return key;
    }
  }

  bool _isEmployeeLikeRole(String roleRaw) {
    final role = roleRaw.trim().toLowerCase();
    return role != 'admin' && role != 'employer' && role != 'owner';
  }

  String _roleLabel(String roleRaw) {
    final role = roleRaw.trim().toLowerCase();
    if (role.isEmpty) {
      return 'EMPLOYEE';
    }
    return role.toUpperCase();
  }

  Color _roleColor(String roleRaw) {
    final role = roleRaw.trim().toLowerCase();
    switch (role) {
      case 'manager':
        return const Color(0xFF7C3AED);
      case 'hr':
        return const Color(0xFF0E7490);
      case 'employee':
        return const Color(0xFF1D4ED8);
      case 'agent':
        return const Color(0xFF0E7490);
      default:
        return const Color(0xFF475569);
    }
  }

  Future<void> _toggleStatus({
    required String uid,
    required bool active,
  }) async {
    await _db.collection('users').doc(uid).set({
      'status': active ? 'ACTIVE' : 'INACTIVE',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _openEditEmployeeProfileDialog({
    required String uid,
    required Map<String, dynamic> data,
  }) async {
    final nameController = TextEditingController(
      text: _safeText(data['name'], fallback: uid),
    );
    final phoneController = TextEditingController(
      text: _safeText(data['phone']),
    );
    final roleCurrent =
        _safeText(data['role'], fallback: 'employee').toLowerCase();
    final statusCurrent =
        _safeText(data['status'], fallback: 'ACTIVE').toUpperCase();
    var selectedRole =
        _allowedRoles.contains(roleCurrent) ? roleCurrent : 'employee';
    var selectedStatus = statusCurrent == 'INACTIVE' ? 'INACTIVE' : 'ACTIVE';

    final payload = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit Employee Profile'),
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
                      DropdownButtonFormField<String>(
                        initialValue: selectedRole,
                        decoration: const InputDecoration(labelText: 'Role'),
                        items: _allowedRoles
                            .map(
                              (role) => DropdownMenuItem<String>(
                                value: role,
                                child: Text(_roleLabel(role)),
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
      await _db.collection('users').doc(uid).set({
        'name': _safeText(payload['name'], fallback: uid),
        'phone': _safeText(payload['phone']),
        'role': _safeText(payload['role'], fallback: 'employee'),
        'status': _safeText(payload['status'], fallback: 'ACTIVE'),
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

  Map<String, bool> _featurePermissionsFromData(Map<String, dynamic> data) {
    return EmployeeFeaturePermissions.mergeWithDefaults(
      data['featurePermissions'],
    );
  }

  Set<String> _crmVisibilityIdsFromData(Map<String, dynamic> data) {
    final raw = data['crmCrossEmployeeWorkEmployeeIds'];
    if (raw is! Iterable) {
      return <String>{};
    }
    return raw
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet();
  }

  int _enabledFeatureCount(Map<String, bool> permissions) {
    var enabled = 0;
    for (final option in EmployeeFeaturePermissions.options) {
      if (permissions[option.key] ?? true) {
        enabled += 1;
      }
    }
    return enabled;
  }

  Future<void> _setFeaturePermission({
    required String uid,
    required String permissionKey,
    required bool enabled,
  }) async {
    final payload = <String, dynamic>{
      'featurePermissions': <String, bool>{permissionKey: enabled},
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (permissionKey == EmployeeFeaturePermissions.crmCrossEmployeeWork &&
        enabled) {
      payload['crmCrossEmployeeWorkAll'] = true;
    }

    await _db
        .collection('users')
        .doc(uid)
        .set(payload, SetOptions(merge: true));
  }

  Future<void> _setAllFeaturePermissions({
    required String uid,
    required bool enabled,
  }) async {
    final payload = <String, bool>{
      for (final option in EmployeeFeaturePermissions.options)
        option.key: enabled,
    };
    await _db.collection('users').doc(uid).set({
      'featurePermissions': payload,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _setCrmVisibilityAll({
    required String uid,
    required bool enabled,
  }) async {
    await _db.collection('users').doc(uid).set({
      'crmCrossEmployeeWorkAll': enabled,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _setCrmVisibilityEmployee({
    required String uid,
    required String employeeId,
    required bool enabled,
  }) async {
    final target = employeeId.trim();
    if (target.isEmpty) {
      return;
    }
    await _db.collection('users').doc(uid).set({
      'crmCrossEmployeeWorkAll': false,
      'crmCrossEmployeeWorkEmployeeIds': enabled
          ? FieldValue.arrayUnion(<String>[target])
          : FieldValue.arrayRemove(<String>[target]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _openSmartfloCredentialDialog({
    required String uid,
    required String employeeName,
    required Map<String, dynamic> data,
  }) async {
    final loginIdController = TextEditingController(
      text: _safeText(
        data['smartfloLoginEmail'],
        fallback: _safeText(data['smartfloEmail']),
      ),
    );
    final passwordController = TextEditingController(
      text: _safeText(
        data['smartfloLoginPassword'],
        fallback: _safeText(data['smartfloPassword']),
      ),
    );
    final agentController = TextEditingController(
      text: _safeText(data['smartfloAgentNumber']),
    );
    final callerIdController = TextEditingController(
      text: _safeText(data['smartfloCallerId']),
    );
    final tokenController = TextEditingController(
      text: _safeText(
        data['smartfloAuthToken'],
        fallback: _safeText(
          data['smartfloAuthorization'],
          fallback: _safeText(data['smartfloApiToken']),
        ),
      ),
    );
    final aiVoiceIdController = TextEditingController(
      text: _safeText(
        data['smartfloAiPhase1VoiceId'],
        fallback: _safeText(data['aiCallingAgentVoiceId']),
      ),
    );
    final aiVoiceNameController = TextEditingController(
      text: _safeText(
        data['smartfloAiPhase1VoiceName'],
        fallback: _safeText(data['aiCallingAgentVoiceName']),
      ),
    );
    final aiLanguageController = TextEditingController(
      text: _safeText(
        data['smartfloAiPhase1Language'],
        fallback: _safeText(data['aiCallingAgentLanguage'], fallback: 'hi-IN'),
      ),
    );
    final aiTtsProviderController = TextEditingController(
      text: _safeText(
        data['smartfloAiPhase1TtsProvider'],
        fallback: _safeText(data['aiCallingAgentTtsProvider']),
      ),
    );
    final interaktApiKeyController = TextEditingController(
      text: _safeText(
        data['interaktApiKey'],
        fallback: _safeText(data['interaktSecretKey']),
      ),
    );
    final interaktTemplateController = TextEditingController(
      text: _safeText(
        data['interaktPreObTemplateName'],
        fallback: _safeText(
          data['interaktTemplateName'],
          fallback: 'call_not_received_riminder',
        ),
      ),
    );
    final interaktLanguageController = TextEditingController(
      text: _safeText(
        data['interaktTemplateLanguageCode'],
        fallback: _safeText(data['interaktLanguageCode'], fallback: 'en'),
      ),
    );
    final interaktEndpointController = TextEditingController(
      text: _safeText(
        data['interaktApiEndpoint'],
        fallback: _safeText(
          data['interaktMessageApiEndpoint'],
          fallback: 'https://api.interakt.ai/v1/public/message/',
        ),
      ),
    );
    var smartfloEnabled = (data['smartfloEnabled'] as bool?) ?? true;
    var hidePassword = true;
    var selectedAiVoicePreset = _resolveAiVoicePreset(
      voiceId: aiVoiceIdController.text,
      voiceName: aiVoiceNameController.text,
      language: aiLanguageController.text,
      ttsProvider: aiTtsProviderController.text,
    );
    final aiVoicePresetKeys = _aiVoicePresets.keys.toList(growable: false);

    void applyAiVoicePreset(String presetKey) {
      if (presetKey == 'Custom') {
        selectedAiVoicePreset = 'Custom';
        return;
      }
      final preset = _aiVoicePresets[presetKey];
      if (preset == null) {
        selectedAiVoicePreset = 'Custom';
        return;
      }
      selectedAiVoicePreset = presetKey;
      final voiceName = preset['voiceName'];
      if (voiceName != null && voiceName.isNotEmpty) {
        aiVoiceNameController.text = voiceName;
      }
      final language = preset['language'];
      if (language != null && language.isNotEmpty) {
        aiLanguageController.text = language;
      }
      final ttsProvider = preset['ttsProvider'];
      if (ttsProvider != null && ttsProvider.isNotEmpty) {
        aiTtsProviderController.text = ttsProvider;
      }
    }

    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Smartflo Login - $employeeName'),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: 420,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Smartflo'),
                        value: smartfloEnabled,
                        onChanged: (value) {
                          setDialogState(() {
                            smartfloEnabled = value;
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: loginIdController,
                        decoration: const InputDecoration(
                          labelText: 'Smartflo Login ID / Email',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: passwordController,
                        obscureText: hidePassword,
                        decoration: InputDecoration(
                          labelText: 'Smartflo Password',
                          suffixIcon: IconButton(
                            onPressed: () {
                              setDialogState(() {
                                hidePassword = !hidePassword;
                              });
                            },
                            icon: Icon(
                              hidePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: agentController,
                        decoration: const InputDecoration(
                          labelText: 'Smartflo Agent Number (optional)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: callerIdController,
                        decoration: const InputDecoration(
                          labelText: 'Smartflo Caller ID (optional)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: aiVoiceIdController,
                        decoration: const InputDecoration(
                          labelText: 'AI Voice ID (optional)',
                          hintText: 'eg: hindi-female-1',
                        ),
                        onChanged: (_) {
                          setDialogState(() {
                            selectedAiVoicePreset = 'Custom';
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        key: ValueKey(selectedAiVoicePreset),
                        initialValue: selectedAiVoicePreset,
                        decoration: const InputDecoration(
                          labelText: 'AI Voice Preset (optional)',
                          hintText: 'Custom',
                        ),
                        items: aiVoicePresetKeys
                            .map(
                              (value) => DropdownMenuItem<String>(
                                value: value,
                                child: Text(value),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setDialogState(() {
                            applyAiVoicePreset(value);
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: aiVoiceNameController,
                        decoration: const InputDecoration(
                          labelText: 'AI Voice Name (optional)',
                          hintText: 'eg: Jyoti',
                        ),
                        onChanged: (_) {
                          setDialogState(() {
                            selectedAiVoicePreset = 'Custom';
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: aiLanguageController,
                        decoration: const InputDecoration(
                          labelText: 'AI Voice Language',
                          hintText: 'hi-IN',
                        ),
                        onChanged: (_) {
                          setDialogState(() {
                            selectedAiVoicePreset = 'Custom';
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: aiTtsProviderController,
                        decoration: const InputDecoration(
                          labelText: 'AI TTS Provider (optional)',
                          hintText: 'smartflo',
                        ),
                        onChanged: (_) {
                          setDialogState(() {
                            selectedAiVoicePreset = 'Custom';
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: tokenController,
                        decoration: const InputDecoration(
                          labelText: 'Authorization Token (optional)',
                        ),
                        minLines: 1,
                        maxLines: 2,
                      ),
                      const SizedBox(height: 14),
                      const Divider(height: 1),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Interakt WhatsApp (PRE OB only)',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: interaktApiKeyController,
                        decoration: const InputDecoration(
                          labelText: 'Interakt API Key (Basic Secret)',
                        ),
                        minLines: 1,
                        maxLines: 2,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: interaktTemplateController,
                        decoration: const InputDecoration(
                          labelText: 'Interakt PRE OB Template Name',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: interaktLanguageController,
                        decoration: const InputDecoration(
                          labelText: 'Interakt Template Language Code',
                          hintText: 'en',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: interaktEndpointController,
                        decoration: const InputDecoration(
                          labelText: 'Interakt Message API Endpoint',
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
                    final loginId = loginIdController.text.trim();
                    final password = passwordController.text.trim();
                    final authToken = tokenController.text.trim();
                    if (smartfloEnabled &&
                        authToken.isEmpty &&
                        (loginId.isEmpty || password.isEmpty)) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Smartflo enabled hai to Login ID + Password ya Authorization token required hai.',
                          ),
                        ),
                      );
                      return;
                    }
                    Navigator.pop(context, <String, dynamic>{
                      'smartfloEnabled': smartfloEnabled,
                      'smartfloLoginEmail': loginId,
                      'smartfloLoginPassword': password,
                      'smartfloAgentNumber': agentController.text.trim(),
                      'smartfloCallerId': callerIdController.text.trim(),
                      'smartfloAiPhase1VoiceId':
                          aiVoiceIdController.text.trim(),
                      'smartfloAiPhase1VoiceName':
                          aiVoiceNameController.text.trim(),
                      'smartfloAiPhase1Language':
                          aiLanguageController.text.trim(),
                      'smartfloAiPhase1TtsProvider':
                          aiTtsProviderController.text.trim(),
                      'smartfloAuthToken': authToken,
                      'interaktApiKey': interaktApiKeyController.text.trim(),
                      'interaktPreObTemplateName':
                          interaktTemplateController.text.trim(),
                      'interaktTemplateLanguageCode':
                          interaktLanguageController.text.trim(),
                      'interaktApiEndpoint':
                          interaktEndpointController.text.trim(),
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

    loginIdController.dispose();
    passwordController.dispose();
    agentController.dispose();
    callerIdController.dispose();
    aiVoiceIdController.dispose();
    aiVoiceNameController.dispose();
    aiLanguageController.dispose();
    aiTtsProviderController.dispose();
    tokenController.dispose();
    interaktApiKeyController.dispose();
    interaktTemplateController.dispose();
    interaktLanguageController.dispose();
    interaktEndpointController.dispose();

    if (payload == null) {
      return;
    }

    try {
      await _db.collection('users').doc(uid).set({
        'smartfloEnabled': payload['smartfloEnabled'] == true,
        'smartfloLoginEmail': _safeText(payload['smartfloLoginEmail']),
        'smartfloEmail': _safeText(payload['smartfloLoginEmail']),
        'smartfloLoginPassword': _safeText(payload['smartfloLoginPassword']),
        'smartfloPassword': _safeText(payload['smartfloLoginPassword']),
        'smartfloAgentNumber': _safeText(payload['smartfloAgentNumber']),
        'smartfloCallerId': _safeText(payload['smartfloCallerId']),
        'smartfloAiPhase1VoiceId':
            _safeText(payload['smartfloAiPhase1VoiceId']),
        'smartfloAiPhase1VoiceName':
            _safeText(payload['smartfloAiPhase1VoiceName']),
        'smartfloAiPhase1Language':
            _safeText(payload['smartfloAiPhase1Language']),
        'smartfloAiPhase1TtsProvider':
            _safeText(payload['smartfloAiPhase1TtsProvider']),
        'smartfloAuthToken': _safeText(payload['smartfloAuthToken']),
        'smartfloAuthHeaderName': 'Authorization',
        'smartfloAuthLoginUrl': _smartfloAuthLoginUrl,
        'interaktApiKey': _safeText(payload['interaktApiKey']),
        'interaktSecretKey': _safeText(payload['interaktApiKey']),
        'interaktPreObTemplateName':
            _safeText(payload['interaktPreObTemplateName']),
        'interaktTemplateName': _safeText(payload['interaktPreObTemplateName']),
        'interaktTemplateLanguageCode':
            _safeText(payload['interaktTemplateLanguageCode'], fallback: 'en'),
        'interaktLanguageCode':
            _safeText(payload['interaktTemplateLanguageCode'], fallback: 'en'),
        'interaktApiEndpoint': _safeText(
          payload['interaktApiEndpoint'],
          fallback: 'https://api.interakt.ai/v1/public/message/',
        ),
        'interaktMessageApiEndpoint': _safeText(
          payload['interaktApiEndpoint'],
          fallback: 'https://api.interakt.ai/v1/public/message/',
        ),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Smartflo credentials updated for $employeeName.'),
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

  Future<void> _openCurrentAdminSmartfloDialog() async {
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
      final userDoc = await _db.collection('users').doc(currentUser.uid).get();
      final data = userDoc.data() ?? <String, dynamic>{};
      final name = _safeText(
        data['name'],
        fallback: _safeText(
          currentUser.displayName,
          fallback: _safeText(currentUser.email, fallback: currentUser.uid),
        ),
      );

      if (!mounted) {
        return;
      }

      await _openSmartfloCredentialDialog(
        uid: currentUser.uid,
        employeeName: '$name (Admin)',
        data: data,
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

  Future<void> _openCurrentAdminProfileDialog() async {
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
      final userRef = _db.collection('users').doc(currentUser.uid);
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

  Future<void> _openCallingScriptDialog({
    required String uid,
    required String employeeName,
    required Map<String, dynamic> data,
  }) async {
    final defaultTemplateController = TextEditingController(
      text: _safeText(
        data['callingAgentScriptTemplate'],
        fallback: _safeText(
          data['callingScriptTemplate'],
          fallback: _safeText(data['aiCallingAgentScriptTemplate']),
        ),
      ),
    );
    final projectScripts = _safeStringMap(data['callingAgentProjectScripts']);
    final projectEnabledMap = _safeBoolMap(
      data['callingAgentProjectScriptEnabled'],
    );
    final projectControllers = <String, TextEditingController>{
      for (final key in _callingScriptProjects)
        key: TextEditingController(text: projectScripts[key] ?? ''),
    };
    var allProjectsEnabled = projectEnabledMap['ALL'] ?? true;
    final enabledProjects = <String, bool>{
      for (final key in _callingScriptProjects)
        key: projectEnabledMap[key] ?? true,
    };

    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Project-wise Calling Script - $employeeName'),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: 500,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Placeholders: {greeting}, {customerName}, {firstName}, {callerName}, {mode}, {project}, {status}, {priority}, {obType}, {lifecycleStatus}, {lastOutcome}',
                        style: TextStyle(
                          color: Color(0xFF475569),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable default script'),
                        subtitle: const Text(
                          'OFF hoga to default script apply nahi hogi.',
                        ),
                        value: allProjectsEnabled,
                        onChanged: (value) {
                          setDialogState(() {
                            allProjectsEnabled = value;
                          });
                        },
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 140,
                        child: TextField(
                          controller: defaultTemplateController,
                          minLines: 4,
                          maxLines: null,
                          expands: true,
                          decoration: const InputDecoration(
                            labelText: 'Default Script (All projects)',
                            alignLabelWithHint: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ..._callingScriptProjects.map((key) {
                        final enabled = enabledProjects[key] ?? true;
                        final controller = projectControllers[key]!;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(_callingScriptProjectLabel(key)),
                                subtitle: const Text(
                                  'OFF: is project par custom/default script apply nahi hogi.',
                                ),
                                value: enabled,
                                onChanged: (value) {
                                  setDialogState(() {
                                    enabledProjects[key] = value;
                                  });
                                },
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 112,
                                child: TextField(
                                  controller: controller,
                                  minLines: 3,
                                  maxLines: null,
                                  expands: true,
                                  enabled: enabled,
                                  decoration: InputDecoration(
                                    labelText:
                                        '${_callingScriptProjectLabel(key)} script (optional)',
                                    alignLabelWithHint: true,
                                    hintText:
                                        'Blank rakhenge to default script use hogi.',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, <String, dynamic>{
                    'defaultTemplate': '',
                    'projectScripts': <String, String>{},
                    'projectEnabled': <String, bool>{},
                  }),
                  child: const Text('Clear All'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final cleanedProjectScripts = <String, String>{};
                    for (final entry in projectControllers.entries) {
                      final script = entry.value.text.trim();
                      if (script.isNotEmpty) {
                        cleanedProjectScripts[entry.key] = script;
                      }
                    }
                    Navigator.pop(context, <String, dynamic>{
                      'defaultTemplate': defaultTemplateController.text.trim(),
                      'projectScripts': cleanedProjectScripts,
                      'projectEnabled': <String, bool>{
                        'ALL': allProjectsEnabled,
                        for (final key in _callingScriptProjects)
                          key: enabledProjects[key] ?? true,
                      },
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

    defaultTemplateController.dispose();
    for (final controller in projectControllers.values) {
      controller.dispose();
    }

    if (payload == null) {
      return;
    }

    final defaultTemplate = _safeText(payload['defaultTemplate']);
    final projectScriptPayload = _safeStringMap(payload['projectScripts']);
    final projectEnabledPayload = _safeBoolMap(payload['projectEnabled']);
    try {
      await _db.collection('users').doc(uid).set({
        'callingAgentScriptTemplate': defaultTemplate,
        'callingAgentProjectScripts': projectScriptPayload,
        'callingAgentProjectScriptEnabled': projectEnabledPayload,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!mounted) {
        return;
      }
      final projectScriptCount = projectScriptPayload.length;
      final disabledProjects = projectEnabledPayload.entries
          .where((entry) => entry.value == false)
          .map((entry) => entry.key)
          .toList();
      final summary = disabledProjects.isEmpty
          ? 'Default: ${defaultTemplate.isEmpty ? 'No' : 'Yes'} | Project scripts: $projectScriptCount'
          : 'Default: ${defaultTemplate.isEmpty ? 'No' : 'Yes'} | Project scripts: $projectScriptCount | Disabled: ${disabledProjects.join(', ')}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Script config updated for $employeeName. $summary')),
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

  Future<void> _openCreateCredentialDialog() async {
    if (_creating) {
      return;
    }

    final nameController = TextEditingController();
    final emailController = TextEditingController();
    final phoneController = TextEditingController();
    final passwordController = TextEditingController(text: 'Temp@123456');
    var selectedRole = 'employee';
    var hidePassword = true;

    final payload = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Create Employee Credential'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Employee Name',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: emailController,
                      decoration: const InputDecoration(
                        labelText: 'Login Email',
                      ),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: phoneController,
                      decoration: const InputDecoration(
                        labelText: 'Phone (optional)',
                      ),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: passwordController,
                      decoration: InputDecoration(
                        labelText: 'Temporary Password',
                        suffixIcon: IconButton(
                          onPressed: () {
                            setDialogState(() {
                              hidePassword = !hidePassword;
                            });
                          },
                          icon: Icon(
                            hidePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      obscureText: hidePassword,
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedRole,
                      decoration: const InputDecoration(labelText: 'Role'),
                      items: _allowedRoles
                          .map(
                            (role) => DropdownMenuItem<String>(
                              value: role,
                              child: Text(_roleLabel(role)),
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
                    final email = emailController.text.trim().toLowerCase();
                    final password = passwordController.text.trim();

                    if (name.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Employee name required hai.'),
                        ),
                      );
                      return;
                    }

                    if (email.isEmpty || !email.contains('@')) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Valid login email dalen.'),
                        ),
                      );
                      return;
                    }

                    if (password.length < 6) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Password minimum 6 characters hona chahiye.',
                          ),
                        ),
                      );
                      return;
                    }

                    Navigator.pop(context, {
                      'name': name,
                      'email': email,
                      'phone': phoneController.text.trim(),
                      'password': password,
                      'role': selectedRole,
                    });
                  },
                  child: const Text('Create'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    passwordController.dispose();

    if (payload == null) {
      return;
    }

    setState(() {
      _creating = true;
    });

    try {
      final admin = FirebaseAuth.instance.currentUser;
      if (admin == null) {
        throw Exception('Admin login required.');
      }

      final name = payload['name']!;
      final email = payload['email']!;
      final phone = payload['phone'] ?? '';
      final password = payload['password']!;
      final role = payload['role'] ?? 'employee';

      FirebaseApp? secondaryApp;
      late final UserCredential credential;

      try {
        secondaryApp = await Firebase.initializeApp(
          name: 'employee_credential_${DateTime.now().microsecondsSinceEpoch}',
          options: DefaultFirebaseOptions.currentPlatform,
        );
        final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
        credential = await secondaryAuth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        await secondaryAuth.signOut();
      } on FirebaseAuthException catch (e) {
        switch (e.code) {
          case 'email-already-in-use':
            throw Exception('Yeh email pehle se registered hai.');
          case 'invalid-email':
            throw Exception('Email format invalid hai.');
          case 'weak-password':
            throw Exception('Password weak hai. Strong password use karein.');
          default:
            throw Exception(e.message ?? 'Credential create failed.');
        }
      } finally {
        if (secondaryApp != null) {
          await secondaryApp.delete();
        }
      }

      final uid = credential.user?.uid;
      if (uid == null || uid.isEmpty) {
        throw Exception('Credential create failed. UID missing.');
      }

      await _db.collection('users').doc(uid).set({
        'uid': uid,
        'name': name,
        'email': email,
        'phone': phone,
        'role': role,
        'status': 'ACTIVE',
        'branchId': BranchService.defaultBranchId,
        'branchName': BranchProfile.fallback().name,
        'credentialType': 'email_password',
        'featurePermissions': EmployeeFeaturePermissions.defaults(),
        'crmCrossEmployeeWorkAll': true,
        'crmCrossEmployeeWorkEmployeeIds': const <String>[],
        'createdBy': admin.uid,
        'createdByRole': 'admin',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Credential created. Login email: $email | Temp password: $password',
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
          _creating = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Employee Management'),
        actions: [
          TextButton.icon(
            onPressed: _openCurrentAdminProfileDialog,
            icon: const Icon(Icons.person_outline_rounded),
            label: const Text('My Profile'),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: _openCurrentAdminSmartfloDialog,
            icon: const Icon(Icons.settings_phone_rounded),
            label: const Text('Admin Smartflo'),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: _creating ? null : _openCreateCredentialDialog,
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Create'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _creating ? null : _openCreateCredentialDialog,
        icon: _creating
            ? const SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.person_add_alt_1),
        label: Text(_creating ? 'Creating...' : 'Create Credential'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _db.collection('users').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final allDocs = snapshot.data?.docs ??
              const <QueryDocumentSnapshot<Map<String, dynamic>>>[];

          final employeeDocs = allDocs.where((doc) {
            final role = _safeText(
              doc.data()['role'],
              fallback: 'employee',
            );
            if (!_isEmployeeLikeRole(role)) {
              return false;
            }

            if (_query.isEmpty) {
              return true;
            }

            final name = _safeText(doc.data()['name']);
            final email = _safeText(doc.data()['email']);
            final phone = _safeText(doc.data()['phone']);
            return '$name $email $phone $role'.toLowerCase().contains(
                  _query,
                );
          }).toList()
            ..sort((a, b) {
              final aName = _safeText(
                a.data()['name'],
                fallback: a.id,
              ).toLowerCase();
              final bName = _safeText(
                b.data()['name'],
                fallback: b.id,
              ).toLowerCase();
              return aName.compareTo(bName);
            });
          final visibilityDocs = allDocs.where((doc) {
            final role = _safeText(
              doc.data()['role'],
              fallback: 'employee',
            );
            return _isEmployeeLikeRole(role);
          }).toList()
            ..sort((a, b) {
              final aName = _safeText(
                a.data()['name'],
                fallback: a.id,
              ).toLowerCase();
              final bName = _safeText(
                b.data()['name'],
                fallback: b.id,
              ).toLowerCase();
              return aName.compareTo(bName);
            });

          if (employeeDocs.isEmpty) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'Search employee',
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('No Employees Found'),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed:
                              _creating ? null : _openCreateCredentialDialog,
                          icon: const Icon(Icons.person_add_alt_1),
                          label: const Text('Create Employee Credential'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _creating ? null : _openCreateCredentialDialog,
                    icon: _creating
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.person_add_alt_1),
                    label: Text(
                      _creating
                          ? 'Creating Employee Credential...'
                          : 'Create Employee Credential',
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Search employee',
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 18),
                  itemCount: employeeDocs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final doc = employeeDocs[index];
                    final data = doc.data();
                    final uid = doc.id;
                    final name = _safeText(data['name'], fallback: uid);
                    final email = _safeText(data['email'], fallback: '-');
                    final phone = _safeText(data['phone'], fallback: '-');
                    final role = _safeText(data['role'], fallback: 'employee');
                    final status = _safeText(
                      data['status'],
                      fallback: 'ACTIVE',
                    );
                    final active = status.toUpperCase() != 'INACTIVE';
                    final permissions = _featurePermissionsFromData(data);
                    final enabledCount = _enabledFeatureCount(permissions);
                    final crossEmployeeEnabled = permissions[
                            EmployeeFeaturePermissions.crmCrossEmployeeWork] ??
                        false;
                    final crmVisibilityAll =
                        (data['crmCrossEmployeeWorkAll'] as bool?) ?? true;
                    final crmVisibleIds = _crmVisibilityIdsFromData(data)
                      ..remove(uid);
                    final callingScriptTemplate = _safeText(
                      data['callingAgentScriptTemplate'],
                      fallback: _safeText(
                        data['callingScriptTemplate'],
                        fallback:
                            _safeText(data['aiCallingAgentScriptTemplate']),
                      ),
                    );
                    final callingProjectScripts = _safeStringMap(
                      data['callingAgentProjectScripts'],
                    );
                    final callingProjectEnabled = _safeBoolMap(
                      data['callingAgentProjectScriptEnabled'],
                    );
                    final hasDefaultScript = callingScriptTemplate.isNotEmpty;
                    final projectScriptCount = callingProjectScripts.length;
                    final disabledProjectCount = callingProjectEnabled.entries
                        .where((entry) => entry.value == false)
                        .length;
                    final scriptSummary =
                        'Default:${hasDefaultScript ? 'Yes' : 'No'} | Projects:$projectScriptCount | Off:$disabledProjectCount';

                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          ListTile(
                            title: Text(name),
                            subtitle: Text(
                              'Email: $email\nPhone: $phone\nCalling Script: $scriptSummary',
                            ),
                            isThreeLine: true,
                            trailing: Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _roleColor(
                                      role,
                                    ).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    _roleLabel(role),
                                    style: TextStyle(
                                      color: _roleColor(role),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  onSelected: (value) async {
                                    if (value == 'edit_profile') {
                                      await _openEditEmployeeProfileDialog(
                                        uid: uid,
                                        data: data,
                                      );
                                      return;
                                    }
                                    if (value == 'toggle_status') {
                                      await _toggleStatus(
                                        uid: uid,
                                        active: !active,
                                      );
                                      if (!mounted) {
                                        return;
                                      }
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            active
                                                ? 'Employee deactivated.'
                                                : 'Employee activated.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }
                                    if (value == 'smartflo_credentials') {
                                      await _openSmartfloCredentialDialog(
                                        uid: uid,
                                        employeeName: name,
                                        data: data,
                                      );
                                      return;
                                    }
                                    if (value == 'calling_script') {
                                      await _openCallingScriptDialog(
                                        uid: uid,
                                        employeeName: name,
                                        data: data,
                                      );
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem<String>(
                                      value: 'edit_profile',
                                      child: Text('Edit Profile'),
                                    ),
                                    PopupMenuItem<String>(
                                      value: 'toggle_status',
                                      child: Text(
                                        active ? 'Deactivate' : 'Activate',
                                      ),
                                    ),
                                    const PopupMenuItem<String>(
                                      value: 'smartflo_credentials',
                                      child: Text('Smartflo Login'),
                                    ),
                                    const PopupMenuItem<String>(
                                      value: 'calling_script',
                                      child: Text('Project Scripts'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          ExpansionTile(
                            tilePadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                            ),
                            childrenPadding: const EdgeInsets.fromLTRB(
                              10,
                              0,
                              10,
                              8,
                            ),
                            title: const Text(
                              'Feature Permissions',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              'Enabled: $enabledCount/${EmployeeFeaturePermissions.options.length}',
                            ),
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 4,
                                  right: 4,
                                  bottom: 4,
                                ),
                                child: Row(
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () async {
                                        try {
                                          await _setAllFeaturePermissions(
                                            uid: uid,
                                            enabled: true,
                                          );
                                        } catch (e) {
                                          if (!mounted) {
                                            return;
                                          }
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                e.toString().replaceFirst(
                                                      'Exception: ',
                                                      '',
                                                    ),
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                      icon: const Icon(Icons.done_all_outlined),
                                      label: const Text('Enable All'),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton.icon(
                                      onPressed: () async {
                                        try {
                                          await _setAllFeaturePermissions(
                                            uid: uid,
                                            enabled: false,
                                          );
                                        } catch (e) {
                                          if (!mounted) {
                                            return;
                                          }
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                e.toString().replaceFirst(
                                                      'Exception: ',
                                                      '',
                                                    ),
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                      icon: const Icon(Icons.block_outlined),
                                      label: const Text('Disable All'),
                                    ),
                                  ],
                                ),
                              ),
                              ...EmployeeFeaturePermissions.options.map((item) {
                                final enabled = permissions[item.key] ?? true;
                                return SwitchListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  title: Text(
                                    item.label,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  value: enabled,
                                  onChanged: (value) async {
                                    try {
                                      await _setFeaturePermission(
                                        uid: uid,
                                        permissionKey: item.key,
                                        enabled: value,
                                      );
                                    } catch (e) {
                                      if (!mounted) {
                                        return;
                                      }
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            e.toString().replaceFirst(
                                                  'Exception: ',
                                                  '',
                                                ),
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                );
                              }),
                              if (crossEmployeeEnabled) ...[
                                const Divider(height: 12),
                                const Padding(
                                  padding: EdgeInsets.fromLTRB(4, 2, 4, 4),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'CRM Data Visibility Control',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                SwitchListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  title: const Text(
                                    'All Employees CRM Data',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: const Text(
                                    'ON: sab employees ki leads visible/workable',
                                  ),
                                  value: crmVisibilityAll,
                                  onChanged: (value) async {
                                    try {
                                      await _setCrmVisibilityAll(
                                        uid: uid,
                                        enabled: value,
                                      );
                                    } catch (e) {
                                      if (!mounted) {
                                        return;
                                      }
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            e.toString().replaceFirst(
                                                  'Exception: ',
                                                  '',
                                                ),
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    0,
                                    4,
                                    6,
                                  ),
                                  child: Text(
                                    crmVisibilityAll
                                        ? 'All mode ON hai. Custom employee selection ke liye "All Employees CRM Data" OFF karein.'
                                        : 'Custom selection mode: neeche jis employee ko ON karenge uska CRM data visible/workable hoga.',
                                    style: const TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                ...visibilityDocs
                                    .where((candidate) => candidate.id != uid)
                                    .map((candidate) {
                                  final candidateData = candidate.data();
                                  final candidateName = _safeText(
                                    candidateData['name'],
                                    fallback: candidate.id,
                                  );
                                  final candidateRole = _safeText(
                                    candidateData['role'],
                                    fallback: 'employee',
                                  );
                                  final canSee = crmVisibilityAll
                                      ? true
                                      : crmVisibleIds.contains(
                                          candidate.id,
                                        );
                                  return SwitchListTile(
                                    dense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    title: Text(
                                      candidateName,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${candidate.id} | ${_roleLabel(candidateRole)}',
                                    ),
                                    value: canSee,
                                    onChanged: crmVisibilityAll
                                        ? null
                                        : (value) async {
                                            try {
                                              await _setCrmVisibilityEmployee(
                                                uid: uid,
                                                employeeId: candidate.id,
                                                enabled: value,
                                              );
                                            } catch (e) {
                                              if (!mounted) {
                                                return;
                                              }
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    e.toString().replaceFirst(
                                                          'Exception: ',
                                                          '',
                                                        ),
                                                  ),
                                                ),
                                              );
                                            }
                                          },
                                  );
                                }),
                              ],
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
