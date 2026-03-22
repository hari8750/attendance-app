import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import 'face_match_service.dart';

class SelfieVerificationResult {
  final String selfieUrl;
  final double livenessScore;
  final String livenessReason;
  final int detectedFaceCount;

  const SelfieVerificationResult({
    required this.selfieUrl,
    required this.livenessScore,
    required this.livenessReason,
    required this.detectedFaceCount,
  });
}

class SelfieService {
  static final ImagePicker _picker = ImagePicker();

  static String _normalizeBucket(String raw) {
    var bucket = raw.trim();
    if (bucket.startsWith('gs://')) {
      bucket = bucket.substring(5);
    }
    if (bucket.startsWith('https://')) {
      bucket = bucket.replaceFirst('https://', '');
    }
    if (bucket.startsWith('http://')) {
      bucket = bucket.replaceFirst('http://', '');
    }
    if (bucket.contains('/')) {
      bucket = bucket.split('/').first;
    }
    return bucket.trim().toLowerCase();
  }

  static List<FirebaseStorage> _storageCandidates() {
    final app = FirebaseAuth.instance.app;
    final configuredBucket = _normalizeBucket(app.options.storageBucket ?? '');
    final projectId = app.options.projectId.trim().toLowerCase();

    final bucketCandidates = <String>{
      if (configuredBucket.isNotEmpty) configuredBucket,
      if (projectId.isNotEmpty) '$projectId.firebasestorage.app',
      if (projectId.isNotEmpty) '$projectId.appspot.com',
    };

    return bucketCandidates
        .map((bucket) =>
            FirebaseStorage.instanceFor(app: app, bucket: 'gs://$bucket'))
        .toList();
  }

  static String _selfieFileName() {
    return '${DateTime.now().millisecondsSinceEpoch}.jpg';
  }

  static String _fallbackSelfieUrl(String uid) {
    return 'local-selfie://$uid/${DateTime.now().millisecondsSinceEpoch}';
  }

  static String _friendlyStorageError(FirebaseException error) {
    switch (error.code) {
      case 'unauthorized':
      case 'permission-denied':
        return 'Storage permission denied. Firebase Storage rules check karein.';
      case 'retry-limit-exceeded':
        return 'Storage timeout. Network ya bucket config check karein.';
      case 'network-request-failed':
        return 'Network issue ki wajah se selfie upload fail hua.';
      default:
        return error.message ?? 'Selfie upload failed.';
    }
  }

  static Future<String> _uploadSelfieWithFallbackBuckets({
    required String uid,
    required Future<void> Function(Reference ref) uploadAction,
  }) async {
    final fileName = _selfieFileName();
    Object? lastError;

    for (final storage in _storageCandidates()) {
      final ref = storage.ref().child('selfies').child(uid).child(fileName);
      try {
        await uploadAction(ref);
        return await ref.getDownloadURL();
      } catch (error) {
        lastError = error;
      }
    }

    if (lastError != null) {
      throw lastError;
    }
    throw Exception('Selfie upload failed.');
  }

  static Future<String?> captureAndUploadSelfie() async {
    final result = await captureAndUploadVerifiedSelfie();
    return result?.selfieUrl;
  }

  static Future<SelfieVerificationResult?>
      captureAndUploadVerifiedSelfie() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;

    if (kIsWeb) {
      XFile? image;
      try {
        image = await _picker
            .pickImage(
              source: ImageSource.camera,
              imageQuality: 70,
            )
            .timeout(const Duration(seconds: 30));
      } on TimeoutException {
        throw Exception(
          'Selfie capture timeout. Camera permission allow karke dobara try karein.',
        );
      } catch (_) {
        throw Exception(
            'Camera access required hai. Selfie capture allow karein.');
      }

      if (image == null) {
        throw Exception(
            'Selfie required hai. Punch continue karne ke liye selfie lein.');
      }

      final bytes = await image.readAsBytes();
      if (bytes.isEmpty) {
        throw Exception('Selfie capture failed. Dobara try karein.');
      }

      try {
        final selfieUrl = await _uploadSelfieWithFallbackBuckets(
          uid: uid,
          uploadAction: (ref) => ref.putData(
            bytes,
            SettableMetadata(contentType: 'image/jpeg'),
          ),
        );

        return SelfieVerificationResult(
          selfieUrl: selfieUrl,
          livenessScore: 1.0,
          livenessReason: 'Web liveness bypass',
          detectedFaceCount: 1,
        );
      } on FirebaseException catch (e) {
        return SelfieVerificationResult(
          selfieUrl: _fallbackSelfieUrl(uid),
          livenessScore: 1.0,
          livenessReason: 'Web liveness bypass (storage fallback: ${e.code})',
          detectedFaceCount: 1,
        );
      }
    }

    final XFile? image = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 70,
    );

    if (image == null) {
      return null;
    }

    final file = File(image.path);
    final liveness = await FaceMatchService.evaluateLiveness(file);

    if (!liveness.hasFace) {
      throw Exception('No face detected. Try again.');
    }

    if (!liveness.isLive) {
      final scorePercent = (liveness.score * 100).toStringAsFixed(0);
      throw Exception('${liveness.reason} (Score: $scorePercent%)');
    }

    try {
      final selfieUrl = await _uploadSelfieWithFallbackBuckets(
        uid: uid,
        uploadAction: (ref) => ref.putFile(file),
      );

      return SelfieVerificationResult(
        selfieUrl: selfieUrl,
        livenessScore: liveness.score,
        livenessReason: liveness.reason,
        detectedFaceCount: liveness.faceCount,
      );
    } on FirebaseException catch (e) {
      throw Exception(_friendlyStorageError(e));
    }
  }
}
