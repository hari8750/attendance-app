import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class UserProfileCacheService {
  static const String _cacheKey = 'cached_user_profile_v1';

  static String _cleanText(dynamic value) {
    if (value == null) {
      return '';
    }
    final clean = value.toString().trim();
    if (clean.toLowerCase() == 'null') {
      return '';
    }
    return clean;
  }

  static Map<String, dynamic>? _normalizeProfile(Map<String, dynamic> profile) {
    final uid = _cleanText(profile['uid']);
    if (uid.isEmpty) {
      return null;
    }

    return <String, dynamic>{
      'uid': uid,
      'name': _cleanText(profile['name']),
      'email': _cleanText(profile['email']),
      'phone': _cleanText(profile['phone']),
      'role': _cleanText(profile['role']),
      'branchId': _cleanText(profile['branchId']),
      'branchName': _cleanText(profile['branchName']),
    };
  }

  static Future<Map<String, dynamic>?> loadForUser(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }

      final profile = <String, dynamic>{};
      decoded.forEach((key, value) {
        profile[key.toString()] = value;
      });

      final normalized = _normalizeProfile(profile);
      if (normalized == null || normalized['uid'] != uid) {
        return null;
      }
      return normalized;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(Map<String, dynamic> profile) async {
    final normalized = _normalizeProfile(profile);
    if (normalized == null) {
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheKey, jsonEncode(normalized));
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cacheKey);
  }
}
