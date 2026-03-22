import 'dart:async';
import 'dart:io';

import 'dart:convert';

import 'package:http/http.dart' as http;

class SmartfloAiPhase1StartRequest {
  final String leadId;
  final String customerName;
  final String customerNumber;
  final String agentNumber;
  final String callerId;
  final String agentUid;
  final String agentName;
  final String obType;
  final String status;
  final String priority;
  final String voiceId;
  final String voiceName;
  final String language;
  final String ttsProvider;
  final Map<String, dynamic> extraPayload;

  const SmartfloAiPhase1StartRequest({
    required this.leadId,
    required this.customerName,
    required this.customerNumber,
    required this.agentNumber,
    this.callerId = '',
    this.agentUid = '',
    this.agentName = '',
    this.obType = 'ALL',
    this.status = 'NEW',
    this.priority = 'MEDIUM',
    this.voiceId = '',
    this.voiceName = '',
    this.language = '',
    this.ttsProvider = '',
    this.extraPayload = const <String, dynamic>{},
  });

  Map<String, dynamic> toJson() {
    final payload = <String, dynamic>{
      'leadId': leadId.trim(),
      'customerName': customerName.trim(),
      'customerNumber': customerNumber.trim(),
      'agentNumber': agentNumber.trim(),
      if (callerId.trim().isNotEmpty) 'callerId': callerId.trim(),
      if (agentUid.trim().isNotEmpty) 'agentUid': agentUid.trim(),
      if (agentName.trim().isNotEmpty) 'agentName': agentName.trim(),
      'obType': obType.trim().isEmpty ? 'ALL' : obType.trim(),
      'status': status.trim().isEmpty ? 'NEW' : status.trim(),
      'priority': priority.trim().isEmpty ? 'MEDIUM' : priority.trim(),
    };
    payload.addAll(_normalizedMap(extraPayload));
    final normalizedLanguage = language.trim();
    if (normalizedLanguage.isNotEmpty) {
      payload['language'] = normalizedLanguage;
      payload['languageCode'] = normalizedLanguage;
    }
    final normalizedVoice = voiceId.trim();
    if (normalizedVoice.isNotEmpty) {
      payload['voiceId'] = normalizedVoice;
      payload['voice'] = normalizedVoice;
    }
    final normalizedVoiceName = voiceName.trim();
    if (normalizedVoiceName.isNotEmpty) {
      payload['voiceName'] = normalizedVoiceName;
      payload['assistantVoice'] = normalizedVoiceName;
    }
    final normalizedProvider = ttsProvider.trim();
    if (normalizedProvider.isNotEmpty) {
      payload['ttsProvider'] = normalizedProvider;
      payload['speechProvider'] = normalizedProvider;
    }
    return payload;
  }

  static Map<String, dynamic> _normalizedMap(Map<String, dynamic> raw) {
    final clean = <String, dynamic>{};
    raw.forEach((key, value) {
      final cleanKey = key.trim();
      if (cleanKey.isEmpty || value == null) {
        return;
      }
      clean[cleanKey] = value;
    });
    return clean;
  }
}

class SmartfloAiPhase1StartResult {
  final bool success;
  final String message;
  final int? statusCode;
  final int attempts;
  final String sessionId;
  final String callId;
  final String script;
  final Map<String, dynamic>? responseBody;

  const SmartfloAiPhase1StartResult({
    required this.success,
    required this.message,
    required this.statusCode,
    this.attempts = 1,
    this.sessionId = '',
    this.callId = '',
    this.script = '',
    this.responseBody,
  });
}

class SmartfloAiAgentService {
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

  static Map<String, dynamic>? _decodeBody(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {
      // Ignore non-json responses.
    }
    return null;
  }

  static bool _looksSuccess(Map<String, dynamic>? body) {
    if (body == null) {
      return true;
    }
    final flag = body['success'];
    if (flag is bool) {
      return flag;
    }
    if (flag is num) {
      return flag != 0;
    }
    if (flag is String) {
      final token = flag.trim().toLowerCase();
      if (token == 'true' || token == 'success' || token == 'ok') {
        return true;
      }
      if (token == 'false' || token == 'failed' || token == 'error') {
        return false;
      }
    }
    final status = _text(body['status']).toLowerCase();
    if (status == 'success' || status == 'ok') {
      return true;
    }
    if (status == 'failed' || status == 'error') {
      return false;
    }
    return true;
  }

  static String _extractScript(Map<String, dynamic>? body) {
    if (body == null) {
      return '';
    }
    final direct = _text(body['script']);
    if (direct.isNotEmpty) {
      return direct;
    }
    final plan = body['agentPlan'];
    if (plan is Map) {
      return _text(plan['script']);
    }
    return '';
  }

  static bool _shouldRetryByStatus(int statusCode) {
    return statusCode >= 500 && statusCode < 600;
  }

  static Future<SmartfloAiPhase1StartResult> startPhase1Call({
    required Uri endpoint,
    required SmartfloAiPhase1StartRequest payload,
    String apiKey = '',
    Duration timeout = const Duration(seconds: 20),
    int maxRetries = 2,
    Duration retryDelay = const Duration(seconds: 2),
  }) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (apiKey.trim().isNotEmpty) 'x-api-key': apiKey.trim(),
    };
    final maxAttempts = maxRetries < 0 ? 1 : (maxRetries + 1);
    Exception? lastError;

    for (var attempt = 1; attempt <= maxAttempts; attempt += 1) {
      try {
        final response = await http
            .post(
              endpoint,
              headers: headers,
              body: jsonEncode(payload.toJson()),
            )
            .timeout(timeout);
        final decoded = _decodeBody(response.body);
        final okStatus =
            response.statusCode >= 200 && response.statusCode < 300;
        final okBody = _looksSuccess(decoded);

        if (!okStatus || !okBody) {
          final shouldRetry = _shouldRetryByStatus(response.statusCode) &&
              attempt < maxAttempts;
          if (shouldRetry) {
            await Future.delayed(retryDelay * attempt);
            continue;
          }

          final message = _text(
            decoded?['message'],
            fallback: 'AI phase-1 call start failed.',
          );
          return SmartfloAiPhase1StartResult(
            success: false,
            attempts: attempt,
            message: message,
            statusCode: response.statusCode,
            responseBody: decoded,
          );
        }

        return SmartfloAiPhase1StartResult(
          success: true,
          attempts: attempt,
          message: _text(
            decoded?['message'],
            fallback: 'AI phase-1 call started.',
          ),
          statusCode: response.statusCode,
          sessionId: _text(decoded?['sessionId']),
          callId: _text(decoded?['callId']),
          script: _extractScript(decoded),
          responseBody: decoded,
        );
      } on TimeoutException catch (error) {
        lastError = error;
        if (attempt >= maxAttempts) {
          break;
        }
        await Future.delayed(retryDelay * attempt);
      } on SocketException catch (error) {
        lastError = error;
        if (attempt >= maxAttempts) {
          break;
        }
        await Future.delayed(retryDelay * attempt);
      } catch (error) {
        lastError = error is Exception ? error : Exception(error.toString());
        if (attempt >= maxAttempts) {
          break;
        }
        await Future.delayed(retryDelay * attempt);
      }
    }

    final fallbackMessage = _text(
      lastError?.toString(),
      fallback: 'AI phase-1 call start failed.',
    );
    return SmartfloAiPhase1StartResult(
      success: false,
      attempts: maxAttempts,
      message: fallbackMessage.replaceFirst('Exception: ', ''),
      statusCode: null,
      responseBody: <String, dynamic>{
        'errorType': 'NETWORK_ERROR',
      },
    );
  }
}
