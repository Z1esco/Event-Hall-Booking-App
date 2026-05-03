import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// On-device checks for the host application flow (not regulated KYC).
/// Runs OCR on an ID photo and face detection on selfie + ID image.
class HostMlVerificationResult {
  final String ocrTextPreview;
  final int selfieFaceCount;
  final int idFaceCount;
  final bool businessNameMatched;
  final bool registrationMatched;
  final List<String> failureReasons;

  HostMlVerificationResult({
    required this.ocrTextPreview,
    required this.selfieFaceCount,
    required this.idFaceCount,
    required this.businessNameMatched,
    required this.registrationMatched,
    required this.failureReasons,
  });

  factory HostMlVerificationResult.unsupported(String message) {
    return HostMlVerificationResult(
      ocrTextPreview: '',
      selfieFaceCount: 0,
      idFaceCount: 0,
      businessNameMatched: false,
      registrationMatched: false,
      failureReasons: [message],
    );
  }

  bool get passed => failureReasons.isEmpty;
}

class HostMlVerificationService {
  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static String _normalizeKey(String input) {
    return input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  static bool _ocrMatchesBusiness(String ocrText, String businessName) {
    final ocr = _normalizeKey(ocrText);
    final biz = _normalizeKey(businessName);
    if (biz.isEmpty) return false;
    if (ocr.contains(biz)) return true;
    final tokens = businessName
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.length >= 3)
        .toList();
    if (tokens.isEmpty) {
      return ocr.contains(biz);
    }
    var hits = 0;
    for (final t in tokens) {
      if (ocr.contains(_normalizeKey(t))) hits++;
    }
    return hits >= (tokens.length / 2).ceil();
  }

  static bool _ocrContainsRegistration(String ocrText, String registration) {
    final reg = _normalizeKey(registration);
    if (reg.isEmpty) return true;
    return _normalizeKey(ocrText).contains(reg);
  }

  static String _previewOcr(String text) {
    final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.length <= 120) return t;
    return '${t.substring(0, 120)}…';
  }

  static Future<HostMlVerificationResult> verify({
    required File idCardImage,
    required File selfieImage,
    required String businessName,
    String? businessRegistration,
  }) async {
    if (!isSupported) {
      return HostMlVerificationResult.unsupported(
        'Automated document checks require the Android or iOS app.',
      );
    }

    final failures = <String>[];
    var ocrPreview = '';
    var bizMatch = false;
    var regMatch = true;
    var selfieCount = 0;
    var idCount = 0;

    final textRecognizer =
        TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final idInput = InputImage.fromFilePath(idCardImage.path);
      final recognized = await textRecognizer.processImage(idInput);
      final ocrText = recognized.text;
      ocrPreview = _previewOcr(ocrText);

      bizMatch = _ocrMatchesBusiness(ocrText, businessName);
      if (!bizMatch) {
        failures.add(
          'We could not match your business name on the ID photo. Use a sharp, well-lit image.',
        );
      }

      final reg = businessRegistration?.trim();
      if (reg != null && reg.isNotEmpty) {
        regMatch = _ocrContainsRegistration(ocrText, reg);
        if (!regMatch) {
          failures.add(
            'Your registration number was not found on the uploaded ID image.',
          );
        }
      }
    } finally {
      await textRecognizer.close();
    }

    final faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.fast,
        enableLandmarks: false,
        enableContours: false,
        enableClassification: false,
      ),
    );
    try {
      final selfieInput = InputImage.fromFilePath(selfieImage.path);
      final selfieFaces = await faceDetector.processImage(selfieInput);
      selfieCount = selfieFaces.length;
      if (selfieCount < 1) {
        failures.add('Your selfie must clearly show a face.');
      }

      final idInput = InputImage.fromFilePath(idCardImage.path);
      final idFaces = await faceDetector.processImage(idInput);
      idCount = idFaces.length;
      if (idCount < 1) {
        failures.add(
          'The ID photo should show the document portrait (full card, in focus).',
        );
      }
    } finally {
      await faceDetector.close();
    }

    return HostMlVerificationResult(
      ocrTextPreview: ocrPreview,
      selfieFaceCount: selfieCount,
      idFaceCount: idCount,
      businessNameMatched: bizMatch,
      registrationMatched: regMatch,
      failureReasons: failures,
    );
  }
}
