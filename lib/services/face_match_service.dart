import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class FaceLivenessResult {
  final bool hasFace;
  final bool isLive;
  final int faceCount;
  final double score;
  final String reason;

  const FaceLivenessResult({
    required this.hasFace,
    required this.isLive,
    required this.faceCount,
    required this.score,
    required this.reason,
  });
}

class FaceMatchService {
  static double _clamp01(num? value) {
    final raw = (value ?? 0).toDouble();
    if (raw < 0) {
      return 0;
    }
    if (raw > 1) {
      return 1;
    }
    return raw;
  }

  static Future<bool> detectFace(File imageFile) async {
    final result = await evaluateLiveness(imageFile);
    return result.hasFace;
  }

  static Future<FaceLivenessResult> evaluateLiveness(File imageFile) async {
    // ML Kit face detector plugin web par supported nahi hai.
    // Web preview me liveness ko bypass karke app flow stable rakhein.
    if (kIsWeb) {
      return const FaceLivenessResult(
        hasFace: true,
        isLive: true,
        faceCount: 1,
        score: 1.0,
        reason: 'Web liveness bypass',
      );
    }

    final options = FaceDetectorOptions(
      performanceMode: FaceDetectorMode.accurate,
      enableLandmarks: true,
      enableClassification: true,
    );

    final faceDetector = FaceDetector(options: options);

    try {
      final inputImage = InputImage.fromFile(imageFile);
      final faces = await faceDetector.processImage(inputImage);

      if (faces.isEmpty) {
        return const FaceLivenessResult(
          hasFace: false,
          isLive: false,
          faceCount: 0,
          score: 0,
          reason: 'No face detected.',
        );
      }

      if (faces.length > 1) {
        return FaceLivenessResult(
          hasFace: true,
          isLive: false,
          faceCount: faces.length,
          score: 0,
          reason: 'Multiple faces detected. Sirf ek face frame me rakhein.',
        );
      }

      final face = faces.first;

      var score = 0.0;
      var signals = 0;

      final leftEye = face.leftEyeOpenProbability;
      final rightEye = face.rightEyeOpenProbability;
      if (leftEye != null && rightEye != null) {
        final eyeScore = (_clamp01(leftEye) + _clamp01(rightEye)) / 2.0;
        score += eyeScore * 0.45;
        signals += 1;
      }

      final smile = face.smilingProbability;
      if (smile != null) {
        score += _clamp01(smile) * 0.2;
        signals += 1;
      }

      final yawAbs = (face.headEulerAngleY ?? 0).abs();
      final pitchAbs = (face.headEulerAngleX ?? 0).abs();
      final rollAbs = (face.headEulerAngleZ ?? 0).abs();
      final maxPose = [yawAbs, pitchAbs, rollAbs].reduce(
        (a, b) => a > b ? a : b,
      );

      if (maxPose >= 3) {
        final poseScore = maxPose >= 12
            ? 1.0
            : maxPose >= 7
                ? 0.7
                : 0.45;
        score += poseScore * 0.35;
        signals += 1;
      }

      final finalScore = score.clamp(0.0, 1.0).toDouble();
      final passed = signals >= 2 && finalScore >= 0.55;

      if (!passed) {
        final reason = signals < 2
            ? 'Liveness cues kam mile. Thoda head move karke dubara selfie lein.'
            : 'Liveness confidence low hai. Better lighting me selfie lein.';

        return FaceLivenessResult(
          hasFace: true,
          isLive: false,
          faceCount: 1,
          score: finalScore,
          reason: reason,
        );
      }

      return FaceLivenessResult(
        hasFace: true,
        isLive: true,
        faceCount: 1,
        score: finalScore,
        reason: 'Liveness verified',
      );
    } finally {
      try {
        await faceDetector.close();
      } catch (_) {
        // Detector close failure should not block attendance flow.
      }
    }
  }
}
