import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class SmartfloClickToCallConfig {
  final Uri endpoint;
  final String agentNumber;
  final String customerNumber;
  final String callerId;
  final String authToken;
  final String authHeaderName;
  final Map<String, String> extraHeaders;
  final Map<String, dynamic> extraPayload;
  final Duration timeout;

  const SmartfloClickToCallConfig({
    required this.endpoint,
    required this.agentNumber,
    required this.customerNumber,
    this.callerId = '',
    this.authToken = '',
    this.authHeaderName = 'Authorization',
    this.extraHeaders = const <String, String>{},
    this.extraPayload = const <String, dynamic>{},
    this.timeout = const Duration(seconds: 15),
  });
}

class SmartfloClickToCallResult {
  final bool success;
  final String message;
  final int? statusCode;
  final Map<String, dynamic>? responseBody;
  final Map<String, dynamic>? attemptedPayload;

  const SmartfloClickToCallResult({
    required this.success,
    required this.message,
    required this.statusCode,
    this.responseBody,
    this.attemptedPayload,
  });
}

class SmartfloCallRecord {
  final String recordId;
  final String fromNumber;
  final String toNumber;
  final String agentNumber;
  final String status;
  final String disposition;
  final String direction;
  final int durationSec;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final Map<String, dynamic> raw;

  const SmartfloCallRecord({
    required this.recordId,
    required this.fromNumber,
    required this.toNumber,
    required this.agentNumber,
    required this.status,
    required this.disposition,
    required this.direction,
    required this.durationSec,
    required this.startedAt,
    required this.endedAt,
    required this.raw,
  });
}

class SmartfloCallRecordsResult {
  final bool success;
  final String message;
  final int? statusCode;
  final List<SmartfloCallRecord> records;
  final Map<String, dynamic>? responseBody;

  const SmartfloCallRecordsResult({
    required this.success,
    required this.message,
    required this.statusCode,
    required this.records,
    this.responseBody,
  });
}

class SmartfloAuthLoginResult {
  final bool success;
  final String message;
  final int? statusCode;
  final String token;
  final String refreshToken;
  final Map<String, dynamic>? responseBody;

  const SmartfloAuthLoginResult({
    required this.success,
    required this.message,
    required this.statusCode,
    required this.token,
    required this.refreshToken,
    this.responseBody,
  });
}

class SmartfloClickToCallService {
  static const String defaultClickToCallUrl =
      'https://api-smartflo.tatateleservices.com/v1/click_to_call';
  static const String defaultCallRecordsUrl =
      'https://api-smartflo.tatateleservices.com/v1/call/records';
  static const String defaultLiveCallsUrl =
      'https://api-smartflo.tatateleservices.com/v1/live_calls';
  static const String defaultRecordingsUrl =
      'https://api-smartflo.tatateleservices.com/v1/recordings';
  static const String defaultHangupUrl =
      'https://api-smartflo.tatateleservices.com/v1/call/hangup';
  static const String defaultAuthLoginUrl =
      'https://api-smartflo.tatateleservices.com/v1/auth/login';

  static String _text(dynamic value, {String fallback = ''}) {
    if (value is String) {
      final clean = value.trim();
      if (clean.isNotEmpty) {
        return clean;
      }
    }
    return fallback;
  }

  static bool _looksSuccessResponse(Map<String, dynamic> response) {
    final success = response['success'] ?? response['ok'];
    if (success is bool) {
      return success;
    }
    if (success is num) {
      return success != 0;
    }
    if (success is String) {
      final value = success.trim().toLowerCase();
      if (value == 'true' || value == 'success' || value == 'ok') {
        return true;
      }
      if (value == 'false' || value == 'error' || value == 'failed') {
        return false;
      }
    }

    final statusValue = _text(response['status']).toLowerCase();
    if (statusValue == 'success' || statusValue == 'ok') {
      return true;
    }
    if (statusValue == 'failed' || statusValue == 'error') {
      return false;
    }

    final message = _text(response['message']).toLowerCase();
    if (message.contains('success')) {
      return true;
    }
    if (message.contains('failed') || message.contains('error')) {
      return false;
    }
    return true;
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
      // Non JSON response.
    }
    return null;
  }

  static String _firstNonEmptyToken(Map<String, dynamic> source) {
    for (final key in const <String>[
      'access_token',
      'token',
      'auth_token',
      'authorization',
      'jwt',
      'id_token',
    ]) {
      final value = _text(source[key]);
      if (value.isNotEmpty) {
        return value;
      }
    }
    return '';
  }

  static String _extractToken(Map<String, dynamic>? body) {
    if (body == null) {
      return '';
    }
    final direct = _firstNonEmptyToken(body);
    if (direct.isNotEmpty) {
      return direct;
    }
    for (final key in const <String>['data', 'result', 'response', 'payload']) {
      final nested = body[key];
      if (nested is Map) {
        final map = nested.cast<String, dynamic>();
        final nestedToken = _firstNonEmptyToken(map);
        if (nestedToken.isNotEmpty) {
          return nestedToken;
        }
      }
    }
    return '';
  }

  static String _extractRefreshToken(Map<String, dynamic>? body) {
    if (body == null) {
      return '';
    }
    final direct = _text(
      body['refresh_token'],
      fallback: _text(body['refreshToken']),
    );
    if (direct.isNotEmpty) {
      return direct;
    }
    for (final key in const <String>['data', 'result', 'response', 'payload']) {
      final nested = body[key];
      if (nested is Map) {
        final map = nested.cast<String, dynamic>();
        final nestedRefresh = _text(
          map['refresh_token'],
          fallback: _text(map['refreshToken']),
        );
        if (nestedRefresh.isNotEmpty) {
          return nestedRefresh;
        }
      }
    }
    return '';
  }

  static List<Map<String, dynamic>> _authLoginPayloadCandidates(
    String loginId,
    String password,
  ) {
    final candidates = <Map<String, dynamic>>[
      <String, dynamic>{'email': loginId, 'password': password},
      <String, dynamic>{'email_id': loginId, 'password': password},
      <String, dynamic>{'emailId': loginId, 'password': password},
      <String, dynamic>{'username': loginId, 'password': password},
      <String, dynamic>{'user_name': loginId, 'password': password},
      <String, dynamic>{'userName': loginId, 'password': password},
      <String, dynamic>{'login_id': loginId, 'password': password},
      <String, dynamic>{'loginId': loginId, 'password': password},
      <String, dynamic>{'login': loginId, 'password': password},
    ];
    final unique = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final candidate in candidates) {
      final signature = candidate.keys.join('|');
      if (seen.add(signature)) {
        unique.add(candidate);
      }
    }
    return unique;
  }

  static int _intValue(dynamic value, {int fallback = 0}) {
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      final parsed = int.tryParse(value.trim());
      if (parsed != null) {
        return parsed;
      }
    }
    return fallback;
  }

  static DateTime? _toDate(dynamic value) {
    if (value is DateTime) {
      return value;
    }
    if (value is int) {
      if (value > 1000000000000) {
        return DateTime.fromMillisecondsSinceEpoch(value);
      }
      if (value > 1000000000) {
        return DateTime.fromMillisecondsSinceEpoch(value * 1000);
      }
    }
    if (value is num) {
      final intValue = value.toInt();
      if (intValue > 1000000000000) {
        return DateTime.fromMillisecondsSinceEpoch(intValue);
      }
      if (intValue > 1000000000) {
        return DateTime.fromMillisecondsSinceEpoch(intValue * 1000);
      }
    }
    if (value is String) {
      final clean = value.trim();
      if (clean.isEmpty) {
        return null;
      }
      final parsed = DateTime.tryParse(clean);
      if (parsed != null) {
        return parsed;
      }
      final asInt = int.tryParse(clean);
      if (asInt != null) {
        if (asInt > 1000000000000) {
          return DateTime.fromMillisecondsSinceEpoch(asInt);
        }
        if (asInt > 1000000000) {
          return DateTime.fromMillisecondsSinceEpoch(asInt * 1000);
        }
      }
    }
    return null;
  }

  static List<Map<String, dynamic>> _extractRecordRows(
    Map<String, dynamic> body,
  ) {
    Iterable<dynamic> maybeRows = const <dynamic>[];
    final directKeys = <String>[
      'records',
      'call_records',
      'cdrs',
      'result',
      'results',
      'data',
    ];
    for (final key in directKeys) {
      final value = body[key];
      if (value is Iterable) {
        maybeRows = value;
        break;
      }
      if (value is Map) {
        for (final nestedKey in directKeys) {
          final nestedValue = value[nestedKey];
          if (nestedValue is Iterable) {
            maybeRows = nestedValue;
            break;
          }
        }
      }
    }

    return maybeRows
        .whereType<Map>()
        .map((item) => item.cast<String, dynamic>())
        .toList();
  }

  static SmartfloCallRecord _mapRecord(Map<String, dynamic> item) {
    final durationSec = _intValue(
      item['duration'],
      fallback: _intValue(
        item['duration_sec'],
        fallback: _intValue(item['billsec']),
      ),
    );
    return SmartfloCallRecord(
      recordId: _text(
        item['call_id'],
        fallback: _text(item['id'], fallback: _text(item['uuid'])),
      ),
      fromNumber: _text(
        item['from'],
        fallback: _text(
          item['from_number'],
          fallback: _text(item['customer_number']),
        ),
      ),
      toNumber: _text(
        item['to'],
        fallback: _text(
          item['to_number'],
          fallback: _text(item['destination_number']),
        ),
      ),
      agentNumber: _text(item['agent_number'], fallback: _text(item['agent'])),
      status: _text(item['status'], fallback: _text(item['call_status'])),
      disposition: _text(
        item['disposition'],
        fallback: _text(item['hangup_cause']),
      ),
      direction: _text(
        item['direction'],
        fallback: _text(item['call_direction']),
      ),
      durationSec: durationSec,
      startedAt: _toDate(
        item['start_time'] ??
            item['started_at'] ??
            item['startTime'] ??
            item['call_time'],
      ),
      endedAt: _toDate(item['end_time'] ?? item['ended_at'] ?? item['endTime']),
      raw: item,
    );
  }

  static List<Map<String, dynamic>> _buildPayloadCandidates(
    SmartfloClickToCallConfig config,
  ) {
    final callerId = _text(config.callerId);
    final baseCandidates = <Map<String, dynamic>>[
      <String, dynamic>{
        'destination_number': config.customerNumber,
        'agent_number': config.agentNumber,
        if (callerId.isNotEmpty) 'caller_id': callerId,
      },
      <String, dynamic>{
        'agent_number': config.agentNumber,
        'customer_number': config.customerNumber,
        if (callerId.isNotEmpty) 'caller_id': callerId,
      },
      <String, dynamic>{
        'agent_number': config.agentNumber,
        'call_to_number': config.customerNumber,
        if (callerId.isNotEmpty) 'caller_id_number': callerId,
      },
      <String, dynamic>{
        'from': config.agentNumber,
        'to': config.customerNumber,
        if (callerId.isNotEmpty) 'caller_id': callerId,
      },
    ];

    final uniqueJson = <String>{};
    final uniquePayloads = <Map<String, dynamic>>[];
    for (final candidate in baseCandidates) {
      final payload = <String, dynamic>{...candidate, ...config.extraPayload};
      final encoded = jsonEncode(payload);
      if (uniqueJson.add(encoded)) {
        uniquePayloads.add(payload);
      }
    }
    return uniquePayloads;
  }

  static List<Map<String, dynamic>> _buildHangupPayloadCandidates(
    SmartfloClickToCallConfig config,
    String callId,
  ) {
    final cleanCallId = callId.trim();
    final baseCandidates = <Map<String, dynamic>>[
      <String, dynamic>{'call_id': cleanCallId},
      <String, dynamic>{'callId': cleanCallId},
      <String, dynamic>{'id': cleanCallId},
      <String, dynamic>{'uuid': cleanCallId},
    ];
    final uniqueJson = <String>{};
    final uniquePayloads = <Map<String, dynamic>>[];
    for (final candidate in baseCandidates) {
      final payload = <String, dynamic>{...candidate, ...config.extraPayload};
      final encoded = jsonEncode(payload);
      if (uniqueJson.add(encoded)) {
        uniquePayloads.add(payload);
      }
    }
    return uniquePayloads;
  }

  static Map<String, String> _headers(SmartfloClickToCallConfig config) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    config.extraHeaders.forEach((key, value) {
      final cleanKey = key.trim();
      final cleanValue = value.trim();
      if (cleanKey.isEmpty || cleanValue.isEmpty) {
        return;
      }
      headers[cleanKey] = cleanValue;
    });

    // Some gateways are strict with Authorization header name casing.
    final extraAuthValue = headers.entries
        .firstWhere(
          (entry) => entry.key.toLowerCase() == 'authorization',
          orElse: () => const MapEntry<String, String>('', ''),
        )
        .value;
    final token = _text(config.authToken);
    if (token.isNotEmpty) {
      final key = _text(config.authHeaderName, fallback: 'Authorization');
      final value = token;
      if (key.toLowerCase() == 'authorization') {
        headers.removeWhere((name, _) => name.toLowerCase() == 'authorization');
        headers['Authorization'] = value;
      } else {
        headers[key] = value;
      }
    } else if (extraAuthValue.isNotEmpty) {
      headers.removeWhere((name, _) => name.toLowerCase() == 'authorization');
      headers['Authorization'] = extraAuthValue;
    }
    return headers;
  }

  static List<String> _authorizationCandidates(String rawAuthorization) {
    final raw = rawAuthorization.trim();
    if (raw.isEmpty) {
      return const <String>[];
    }
    if (raw.toLowerCase().startsWith('bearer ')) {
      return <String>[raw];
    }
    return <String>[raw, 'Bearer $raw'];
  }

  static Future<SmartfloClickToCallResult> initiateCall({
    required SmartfloClickToCallConfig config,
  }) async {
    if (config.agentNumber.trim().isEmpty) {
      return const SmartfloClickToCallResult(
        success: false,
        message: 'Agent number missing.',
        statusCode: null,
      );
    }
    if (config.customerNumber.trim().isEmpty) {
      return const SmartfloClickToCallResult(
        success: false,
        message: 'Customer number missing.',
        statusCode: null,
      );
    }

    final headers = _headers(config);
    final authorization = _text(headers['Authorization']);
    if (authorization.isEmpty) {
      return const SmartfloClickToCallResult(
        success: false,
        message: 'Smartflo Authorization token missing.',
        statusCode: null,
      );
    }
    final payloads = _buildPayloadCandidates(config);
    final authCandidates = _authorizationCandidates(authorization);

    Object? lastError;
    int? lastStatusCode;
    Map<String, dynamic>? lastBody;
    Map<String, dynamic>? lastPayload;
    String? lastAuthorization;

    for (final authValue in authCandidates) {
      final requestHeaders = <String, String>{
        ...headers,
        'Authorization': authValue,
      };
      for (final payload in payloads) {
        lastPayload = payload;
        lastAuthorization = authValue;
        try {
          final response = await http
              .post(
                config.endpoint,
                headers: requestHeaders,
                body: jsonEncode(payload),
              )
              .timeout(config.timeout);
          lastStatusCode = response.statusCode;
          final decoded = _decodeBody(response.body);
          lastBody = decoded;
          final okStatus =
              response.statusCode >= 200 && response.statusCode < 300;
          if (!okStatus) {
            continue;
          }
          if (decoded != null && !_looksSuccessResponse(decoded)) {
            continue;
          }

          final message = _text(
            decoded?['message'],
            fallback: 'CRM click-to-call initiated.',
          );
          return SmartfloClickToCallResult(
            success: true,
            message: message,
            statusCode: response.statusCode,
            responseBody: decoded,
            attemptedPayload: payload,
          );
        } catch (e) {
          lastError = e;
        }
      }
    }

    var message = 'Smartflo click-to-call failed.';
    if (lastBody != null) {
      final bodyMsg = _text(lastBody['message']);
      if (bodyMsg.isNotEmpty) {
        message = bodyMsg;
      } else {
        message = jsonEncode(lastBody);
      }
    } else if (lastError != null) {
      message = lastError.toString().replaceFirst('Exception: ', '');
    }
    if ((lastAuthorization ?? '').isNotEmpty) {
      message = '$message | tried Authorization variants.';
    }

    return SmartfloClickToCallResult(
      success: false,
      message: message,
      statusCode: lastStatusCode,
      responseBody: lastBody,
      attemptedPayload: lastPayload,
    );
  }

  static Future<SmartfloCallRecordsResult> _fetchRecordsLikeEndpoint({
    required SmartfloClickToCallConfig config,
    required String successFallbackMessage,
    required String failureFallbackMessage,
  }) async {
    final headers = _headers(config);
    final authorization = _text(headers['Authorization']);
    if (authorization.isEmpty) {
      return const SmartfloCallRecordsResult(
        success: false,
        message: 'Smartflo Authorization token missing.',
        statusCode: null,
        records: <SmartfloCallRecord>[],
      );
    }

    final authCandidates = _authorizationCandidates(authorization);
    Object? lastError;
    int? lastStatusCode;
    Map<String, dynamic>? lastBody;

    for (final authValue in authCandidates) {
      final requestHeaders = <String, String>{
        ...headers,
        'Authorization': authValue,
      };
      try {
        final response = await http
            .get(config.endpoint, headers: requestHeaders)
            .timeout(config.timeout);
        lastStatusCode = response.statusCode;
        final decoded = _decodeBody(response.body);
        lastBody = decoded;
        final okStatus =
            response.statusCode >= 200 && response.statusCode < 300;
        if (!okStatus) {
          continue;
        }

        final rows = decoded == null
            ? const <Map<String, dynamic>>[]
            : _extractRecordRows(decoded);
        final records = rows.map(_mapRecord).toList();
        final message = _text(
          decoded?['message'],
          fallback: '$successFallbackMessage (${records.length}).',
        );
        return SmartfloCallRecordsResult(
          success: true,
          message: message,
          statusCode: response.statusCode,
          records: records,
          responseBody: decoded,
        );
      } catch (e) {
        lastError = e;
      }
    }

    var message = failureFallbackMessage;
    if (lastBody != null) {
      final bodyMsg = _text(lastBody['message']);
      if (bodyMsg.isNotEmpty) {
        message = bodyMsg;
      } else {
        message = jsonEncode(lastBody);
      }
    } else if (lastError != null) {
      message = lastError.toString().replaceFirst('Exception: ', '');
    }
    return SmartfloCallRecordsResult(
      success: false,
      message: message,
      statusCode: lastStatusCode,
      records: const <SmartfloCallRecord>[],
      responseBody: lastBody,
    );
  }

  static Future<SmartfloCallRecordsResult> fetchCallRecords({
    required SmartfloClickToCallConfig config,
  }) async {
    return _fetchRecordsLikeEndpoint(
      config: config,
      successFallbackMessage: 'Smartflo call records fetched',
      failureFallbackMessage: 'Smartflo call records fetch failed.',
    );
  }

  static Future<SmartfloCallRecordsResult> fetchLiveCalls({
    required SmartfloClickToCallConfig config,
  }) async {
    return _fetchRecordsLikeEndpoint(
      config: config,
      successFallbackMessage: 'Smartflo live calls fetched',
      failureFallbackMessage: 'Smartflo live calls fetch failed.',
    );
  }

  static Future<SmartfloCallRecordsResult> fetchRecordings({
    required SmartfloClickToCallConfig config,
  }) async {
    return _fetchRecordsLikeEndpoint(
      config: config,
      successFallbackMessage: 'Smartflo recordings fetched',
      failureFallbackMessage: 'Smartflo recordings fetch failed.',
    );
  }

  static Future<SmartfloAuthLoginResult> loginWithEmailPassword({
    required Uri endpoint,
    required String email,
    required String password,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final cleanEmail = email.trim();
    final cleanPassword = password.trim();
    if (cleanEmail.isEmpty || cleanPassword.isEmpty) {
      return const SmartfloAuthLoginResult(
        success: false,
        message: 'Smartflo login email/password missing.',
        statusCode: null,
        token: '',
        refreshToken: '',
      );
    }

    final payloadCandidates = _authLoginPayloadCandidates(
      cleanEmail,
      cleanPassword,
    );

    Object? lastError;
    int? lastStatusCode;
    Map<String, dynamic>? lastBody;

    for (final payload in payloadCandidates) {
      for (final sendAsForm in const <bool>[false, true]) {
        final requestHeaders = <String, String>{
          'Accept': 'application/json',
          'Content-Type': sendAsForm
              ? 'application/x-www-form-urlencoded'
              : 'application/json',
        };
        final requestBody = sendAsForm
            ? Uri(
                queryParameters: payload.map(
                  (key, value) => MapEntry(key, value.toString()),
                ),
              ).query
            : jsonEncode(payload);
        try {
          final response = await http
              .post(endpoint, headers: requestHeaders, body: requestBody)
              .timeout(timeout);
          lastStatusCode = response.statusCode;
          final decoded = _decodeBody(response.body);
          lastBody = decoded;
          final okStatus =
              response.statusCode >= 200 && response.statusCode < 300;
          if (!okStatus) {
            continue;
          }

          final token = _extractToken(decoded);
          final refreshToken = _extractRefreshToken(decoded);
          if (token.isEmpty) {
            continue;
          }
          final message = _text(
            decoded?['message'],
            fallback: 'Smartflo login success.',
          );
          return SmartfloAuthLoginResult(
            success: true,
            message: message,
            statusCode: response.statusCode,
            token: token,
            refreshToken: refreshToken,
            responseBody: decoded,
          );
        } catch (e) {
          lastError = e;
        }
      }
    }

    var message = 'Smartflo login failed.';
    if (lastBody != null) {
      final bodyMsg = _text(
        lastBody['message'],
        fallback: _text(lastBody['error']),
      );
      if (bodyMsg.isNotEmpty) {
        message = bodyMsg;
      } else {
        message = jsonEncode(lastBody);
      }
    } else if (lastError != null) {
      message = lastError.toString().replaceFirst('Exception: ', '');
    }
    return SmartfloAuthLoginResult(
      success: false,
      message: message,
      statusCode: lastStatusCode,
      token: '',
      refreshToken: '',
      responseBody: lastBody,
    );
  }

  static Future<SmartfloClickToCallResult> hangupCall({
    required SmartfloClickToCallConfig config,
    required String callId,
  }) async {
    final cleanCallId = callId.trim();
    if (cleanCallId.isEmpty) {
      return const SmartfloClickToCallResult(
        success: false,
        message: 'Call ID missing.',
        statusCode: null,
      );
    }

    final headers = _headers(config);
    final authorization = _text(headers['Authorization']);
    if (authorization.isEmpty) {
      return const SmartfloClickToCallResult(
        success: false,
        message: 'Smartflo Authorization token missing.',
        statusCode: null,
      );
    }

    final payloads = _buildHangupPayloadCandidates(config, cleanCallId);
    final authCandidates = _authorizationCandidates(authorization);
    Object? lastError;
    int? lastStatusCode;
    Map<String, dynamic>? lastBody;
    Map<String, dynamic>? lastPayload;

    for (final authValue in authCandidates) {
      final requestHeaders = <String, String>{
        ...headers,
        'Authorization': authValue,
      };
      for (final payload in payloads) {
        lastPayload = payload;
        try {
          final response = await http
              .post(
                config.endpoint,
                headers: requestHeaders,
                body: jsonEncode(payload),
              )
              .timeout(config.timeout);
          lastStatusCode = response.statusCode;
          final decoded = _decodeBody(response.body);
          lastBody = decoded;
          final okStatus =
              response.statusCode >= 200 && response.statusCode < 300;
          if (!okStatus) {
            continue;
          }
          if (decoded != null && !_looksSuccessResponse(decoded)) {
            continue;
          }

          final message = _text(
            decoded?['message'],
            fallback: 'Smartflo call hangup request submitted.',
          );
          return SmartfloClickToCallResult(
            success: true,
            message: message,
            statusCode: response.statusCode,
            responseBody: decoded,
            attemptedPayload: payload,
          );
        } catch (e) {
          lastError = e;
        }
      }
    }

    var message = 'Smartflo call hangup failed.';
    if (lastBody != null) {
      final bodyMsg = _text(lastBody['message']);
      if (bodyMsg.isNotEmpty) {
        message = bodyMsg;
      } else {
        message = jsonEncode(lastBody);
      }
    } else if (lastError != null) {
      message = lastError.toString().replaceFirst('Exception: ', '');
    }

    return SmartfloClickToCallResult(
      success: false,
      message: message,
      statusCode: lastStatusCode,
      responseBody: lastBody,
      attemptedPayload: lastPayload,
    );
  }
}
