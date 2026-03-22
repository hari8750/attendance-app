import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class InteraktSendResult {
  final bool success;
  final int statusCode;
  final String responseBody;
  final String message;

  const InteraktSendResult({
    required this.success,
    required this.statusCode,
    required this.responseBody,
    required this.message,
  });
}

class InteraktWhatsAppService {
  static const String defaultMessageApiUrl =
      'https://api.interakt.ai/v1/public/message/';
  static const Duration _timeout = Duration(seconds: 30);

  static Future<InteraktSendResult> sendTemplateMessage({
    required String apiKey,
    required String phoneNumber,
    required String templateName,
    String languageCode = 'en',
    List<String> bodyValues = const <String>[],
    String callbackData = 'attendance-crm-pre-ob',
    String endpoint = defaultMessageApiUrl,
  }) async {
    final secret = apiKey.trim();
    if (secret.isEmpty) {
      throw Exception('Interakt API key missing hai.');
    }

    final normalizedTemplate = templateName.trim();
    if (normalizedTemplate.isEmpty) {
      throw Exception('Interakt template name missing hai.');
    }

    final normalizedPhone = _digitsOnly(phoneNumber);
    final parsedPhone = _splitPhone(normalizedPhone);
    if (parsedPhone == null) {
      throw Exception('Interakt ke liye valid phone number nahi mila.');
    }

    final uri = Uri.tryParse(
        endpoint.trim().isEmpty ? defaultMessageApiUrl : endpoint.trim());
    if (uri == null) {
      throw Exception('Interakt API endpoint invalid hai.');
    }

    final payload = <String, dynamic>{
      'countryCode': '+${parsedPhone.countryCode}',
      'phoneNumber': parsedPhone.phone,
      'callbackData': callbackData,
      'type': 'Template',
      'template': <String, dynamic>{
        'name': normalizedTemplate,
        'languageCode':
            languageCode.trim().isEmpty ? 'en' : languageCode.trim(),
        'bodyValues': bodyValues.map((item) => item.trim()).toList(),
      },
    };

    final response = await http
        .post(
          uri,
          headers: <String, String>{
            'Authorization': 'Basic $secret',
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode(payload),
        )
        .timeout(_timeout);

    final body = response.body;
    final data = _safeMap(body);
    final apiMessage = _text(
      data['message'],
      fallback: _text(data['error']),
    );

    return InteraktSendResult(
      success: response.statusCode >= 200 && response.statusCode < 300,
      statusCode: response.statusCode,
      responseBody: body,
      message: apiMessage,
    );
  }

  static String _digitsOnly(String raw) {
    return raw.trim().replaceAll(RegExp(r'[^0-9]'), '');
  }

  static _ParsedPhone? _splitPhone(String digitsRaw) {
    var digits = digitsRaw;
    if (digits.isEmpty) {
      return null;
    }

    if (digits.startsWith('00') && digits.length > 2) {
      digits = digits.substring(2);
    }
    if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }

    if (digits.length == 10) {
      return _ParsedPhone(countryCode: '91', phone: digits);
    }
    if (digits.length > 10) {
      final local = digits.substring(digits.length - 10);
      final country = digits.substring(0, digits.length - 10);
      if (country.isEmpty) {
        return _ParsedPhone(countryCode: '91', phone: local);
      }
      return _ParsedPhone(countryCode: country, phone: local);
    }
    return null;
  }

  static Map<String, dynamic> _safeMap(String body) {
    if (body.trim().isEmpty) {
      return const <String, dynamic>{};
    }
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {
      // non-json body
    }
    return const <String, dynamic>{};
  }

  static String _text(dynamic value, {String fallback = ''}) {
    if (value is String) {
      final clean = value.trim();
      if (clean.isNotEmpty) {
        return clean;
      }
    }
    return fallback;
  }
}

class _ParsedPhone {
  final String countryCode;
  final String phone;

  const _ParsedPhone({required this.countryCode, required this.phone});
}
