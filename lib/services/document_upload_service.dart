import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

class DocumentUploadService {
  static const List<String> defaultAllowedExtensions = <String>[
    'jpg',
    'jpeg',
    'png',
    'pdf',
    'doc',
    'docx',
  ];

  static Future<Map<String, dynamic>?> pickAndUploadDocument({
    required String folder,
    List<String>? allowedExtensions,
    int maxBytes = 10 * 1024 * 1024,
  }) async {
    final allowed = _normalizedExtensions(
      allowedExtensions ?? defaultAllowedExtensions,
    );
    if (allowed.isEmpty) {
      throw Exception('Allowed extensions list empty hai.');
    }

    final result = await FilePicker.platform.pickFiles(
      allowMultiple: false,
      withData: true,
      type: FileType.custom,
      allowedExtensions: allowed,
    );

    if (result == null || result.files.isEmpty) {
      return null;
    }

    final picked = result.files.single;
    final fileName = _safeFileName(picked.name);
    final extension = _resolvedExtension(picked.extension, fileName);
    if (!allowed.contains(extension)) {
      throw Exception('Unsupported file type: .$extension');
    }

    if (picked.size <= 0) {
      throw Exception('Selected file empty hai.');
    }

    if (picked.size > maxBytes) {
      throw Exception(
        'File size ${_sizeLabel(picked.size)} hai. Maximum ${_sizeLabel(maxBytes)} allowed hai.',
      );
    }

    final bytes = picked.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw Exception('File read nahi ho payi. Dobara try karo.');
    }

    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'anonymous';
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final safeFolder = folder.trim().isEmpty ? 'documents' : folder.trim();
    final path = '$safeFolder/$uid/${timestamp}_$fileName';
    final contentType = _contentType(extension);

    final ref = FirebaseStorage.instance.ref().child(path);
    final metadata = SettableMetadata(contentType: contentType);

    await ref.putData(Uint8List.fromList(bytes), metadata);
    final url = await ref.getDownloadURL();

    return <String, dynamic>{
      'fileName': fileName,
      'url': url,
      'extension': extension,
      'sizeBytes': picked.size,
      'contentType': contentType,
      'storagePath': path,
      'uploadedAt': DateTime.now().toIso8601String(),
      'uploadedBy': uid,
    };
  }

  static List<Map<String, dynamic>> normalizeAttachmentList(dynamic raw) {
    if (raw is! List) {
      return <Map<String, dynamic>>[];
    }

    final list = <Map<String, dynamic>>[];

    for (final item in raw) {
      if (item is! Map) {
        continue;
      }

      final url = _safeText(item['url']);
      if (url.isEmpty) {
        continue;
      }

      list.add(<String, dynamic>{
        'fileName': _safeText(item['fileName'], fallback: 'document'),
        'url': url,
        'extension': _safeText(item['extension']),
        'sizeBytes': _safeInt(item['sizeBytes']),
        'contentType': _safeText(item['contentType']),
        'storagePath': _safeText(item['storagePath']),
        'uploadedAt': _safeText(item['uploadedAt']),
        'uploadedBy': _safeText(item['uploadedBy']),
      });
    }

    return list;
  }

  static List<String> _normalizedExtensions(List<String> raw) {
    final set = <String>{};
    for (final item in raw) {
      final ext = item.trim().toLowerCase().replaceFirst('.', '');
      if (ext.isNotEmpty) {
        set.add(ext);
      }
    }
    return set.toList();
  }

  static String _resolvedExtension(String? rawExt, String fileName) {
    final ext = (rawExt ?? '').trim().toLowerCase().replaceFirst('.', '');
    if (ext.isNotEmpty) {
      return ext;
    }

    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex < 0 || dotIndex >= fileName.length - 1) {
      return '';
    }
    return fileName.substring(dotIndex + 1).trim().toLowerCase();
  }

  static String _safeFileName(String raw) {
    final trimmed = raw.trim();
    final base = trimmed.isEmpty ? 'document' : trimmed;
    return base.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  }

  static String _contentType(String extension) {
    switch (extension) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'pdf':
        return 'application/pdf';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'm4a':
        return 'audio/mp4';
      case 'aac':
        return 'audio/aac';
      case 'ogg':
        return 'audio/ogg';
      case 'webm':
        return 'audio/webm';
      default:
        return 'application/octet-stream';
    }
  }

  static String _sizeLabel(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String _safeText(dynamic value, {String fallback = ''}) {
    if (value is String) {
      final text = value.trim();
      if (text.isNotEmpty) {
        return text;
      }
    }
    return fallback;
  }

  static int _safeInt(dynamic value, {int fallback = 0}) {
    if (value is num) {
      return value.toInt();
    }
    return fallback;
  }
}
