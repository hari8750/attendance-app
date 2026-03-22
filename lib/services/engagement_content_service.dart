import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class EngagementBanner {
  final String id;
  final String title;
  final String message;
  final String type;
  final bool isActive;
  final DateTime? startAt;
  final DateTime? endAt;
  final DateTime? createdAt;
  final String createdByName;

  const EngagementBanner({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    required this.isActive,
    required this.startAt,
    required this.endAt,
    required this.createdAt,
    required this.createdByName,
  });
}

class TrainingContentItem {
  final String id;
  final String title;
  final String summary;
  final String contentType;
  final String contentText;
  final String contentUrl;
  final bool isActive;
  final DateTime? createdAt;
  final String createdByName;

  const TrainingContentItem({
    required this.id,
    required this.title,
    required this.summary,
    required this.contentType,
    required this.contentText,
    required this.contentUrl,
    required this.isActive,
    required this.createdAt,
    required this.createdByName,
  });
}

class EngagementContentService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static const String _bannerCollection = 'dashboard_announcements';
  static const String _trainingCollection = 'dashboard_training_content';

  static String _text(dynamic value, {String fallback = ''}) {
    if (value is String) {
      final clean = value.trim();
      if (clean.isNotEmpty) {
        return clean;
      }
    }
    return fallback;
  }

  static DateTime? _toDate(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    if (value is String) {
      return DateTime.tryParse(value.trim());
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    return null;
  }

  static bool isBannerVisibleNow(EngagementBanner item, {DateTime? now}) {
    if (!item.isActive) {
      return false;
    }
    final current = now ?? DateTime.now();
    final start = item.startAt;
    final end = item.endAt;
    if (start != null && current.isBefore(start)) {
      return false;
    }
    if (end != null && current.isAfter(end)) {
      return false;
    }
    return true;
  }

  static EngagementBanner _bannerFromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    return EngagementBanner(
      id: doc.id,
      title: _text(data['title'], fallback: 'Announcement'),
      message: _text(data['message'], fallback: '-'),
      type: _text(data['type'], fallback: 'ANNOUNCEMENT').toUpperCase(),
      isActive: data['isActive'] != false,
      startAt: _toDate(data['startAt']),
      endAt: _toDate(data['endAt']),
      createdAt: _toDate(data['createdAt']),
      createdByName: _text(data['createdByName'], fallback: 'Admin'),
    );
  }

  static TrainingContentItem _trainingFromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    return TrainingContentItem(
      id: doc.id,
      title: _text(data['title'], fallback: 'Training'),
      summary: _text(data['summary'], fallback: '-'),
      contentType: _text(data['contentType'], fallback: 'TEXT').toUpperCase(),
      contentText: _text(data['contentText']),
      contentUrl: _text(data['contentUrl']),
      isActive: data['isActive'] != false,
      createdAt: _toDate(data['createdAt']),
      createdByName: _text(data['createdByName'], fallback: 'Admin'),
    );
  }

  static Stream<List<EngagementBanner>> bannersStream() {
    return _db
        .collection(_bannerCollection)
        .orderBy('createdAt', descending: true)
        .limit(80)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(_bannerFromDoc).toList());
  }

  static Stream<List<TrainingContentItem>> trainingStream() {
    return _db
        .collection(_trainingCollection)
        .orderBy('createdAt', descending: true)
        .limit(120)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(_trainingFromDoc).toList());
  }

  static Future<void> addBanner({
    required String title,
    required String message,
    required String type,
    DateTime? startAt,
    DateTime? endAt,
    bool isActive = true,
  }) async {
    final actor = _auth.currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final cleanTitle = title.trim();
    final cleanMessage = message.trim();
    if (cleanTitle.isEmpty || cleanMessage.isEmpty) {
      throw Exception('Title aur message required hain.');
    }

    await _db.collection(_bannerCollection).add({
      'title': cleanTitle,
      'message': cleanMessage,
      'type': type.trim().isEmpty ? 'ANNOUNCEMENT' : type.trim().toUpperCase(),
      'isActive': isActive,
      'startAt': startAt == null ? null : Timestamp.fromDate(startAt),
      'endAt': endAt == null ? null : Timestamp.fromDate(endAt),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'createdByUid': actor.uid,
      'createdByName': _text(
        actor.displayName,
        fallback: _text(actor.email, fallback: actor.uid),
      ),
    });
  }

  static Future<void> setBannerActive({
    required String id,
    required bool isActive,
  }) async {
    await _db.collection(_bannerCollection).doc(id).set({
      'isActive': isActive,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> updateBanner({
    required String id,
    required String title,
    required String message,
    required String type,
    DateTime? startAt,
    DateTime? endAt,
    required bool isActive,
  }) async {
    final cleanId = id.trim();
    if (cleanId.isEmpty) {
      throw Exception('Banner id missing hai.');
    }
    final cleanTitle = title.trim();
    final cleanMessage = message.trim();
    if (cleanTitle.isEmpty || cleanMessage.isEmpty) {
      throw Exception('Title aur message required hain.');
    }
    await _db.collection(_bannerCollection).doc(cleanId).set({
      'title': cleanTitle,
      'message': cleanMessage,
      'type': type.trim().isEmpty ? 'ANNOUNCEMENT' : type.trim().toUpperCase(),
      'isActive': isActive,
      'startAt': startAt == null ? null : Timestamp.fromDate(startAt),
      'endAt': endAt == null ? null : Timestamp.fromDate(endAt),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> deleteBanner({required String id}) async {
    final cleanId = id.trim();
    if (cleanId.isEmpty) {
      throw Exception('Banner id missing hai.');
    }
    await _db.collection(_bannerCollection).doc(cleanId).delete();
  }

  static Future<void> repostBanner({
    required EngagementBanner item,
    bool activateNow = true,
  }) async {
    await addBanner(
      title: item.title,
      message: item.message,
      type: item.type,
      startAt: activateNow ? null : item.startAt,
      endAt: item.endAt,
      isActive: true,
    );
  }

  static Future<void> addTraining({
    required String title,
    required String summary,
    String contentType = 'TEXT',
    String contentText = '',
    String contentUrl = '',
    bool isActive = true,
  }) async {
    final actor = _auth.currentUser;
    if (actor == null) {
      throw Exception('Login required.');
    }

    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw Exception('Training title required hai.');
    }

    final cleanSummary = summary.trim();
    final cleanText = contentText.trim();
    final cleanUrl = contentUrl.trim();
    final safeType =
        contentType.trim().isEmpty ? 'TEXT' : contentType.trim().toUpperCase();

    await _db.collection(_trainingCollection).add({
      'title': cleanTitle,
      'summary': cleanSummary,
      'contentType': safeType,
      'contentText': cleanText,
      'contentUrl': cleanUrl,
      'isActive': isActive,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'createdByUid': actor.uid,
      'createdByName': _text(
        actor.displayName,
        fallback: _text(actor.email, fallback: actor.uid),
      ),
    });
  }

  static Future<void> setTrainingActive({
    required String id,
    required bool isActive,
  }) async {
    await _db.collection(_trainingCollection).doc(id).set({
      'isActive': isActive,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> updateTraining({
    required String id,
    required String title,
    required String summary,
    required String contentType,
    required String contentText,
    required String contentUrl,
    required bool isActive,
  }) async {
    final cleanId = id.trim();
    if (cleanId.isEmpty) {
      throw Exception('Training id missing hai.');
    }
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw Exception('Training title required hai.');
    }
    await _db.collection(_trainingCollection).doc(cleanId).set({
      'title': cleanTitle,
      'summary': summary.trim(),
      'contentType': contentType.trim().isEmpty
          ? 'TEXT'
          : contentType.trim().toUpperCase(),
      'contentText': contentText.trim(),
      'contentUrl': contentUrl.trim(),
      'isActive': isActive,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> deleteTraining({required String id}) async {
    final cleanId = id.trim();
    if (cleanId.isEmpty) {
      throw Exception('Training id missing hai.');
    }
    await _db.collection(_trainingCollection).doc(cleanId).delete();
  }

  static Future<void> repostTraining({
    required TrainingContentItem item,
  }) async {
    await addTraining(
      title: item.title,
      summary: item.summary,
      contentType: item.contentType,
      contentText: item.contentText,
      contentUrl: item.contentUrl,
      isActive: true,
    );
  }
}
