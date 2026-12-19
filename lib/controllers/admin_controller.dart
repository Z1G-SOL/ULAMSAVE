import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/models.dart';
import '../services/services.dart';

/// Admin use-cases: shops, commission payments, landmarks, app settings.
class AdminController {
  static final paymentId = FirestoreService.paymentId;
  static final saveLandmark = FirestoreService.saveLandmark;
  static final upload = StorageService.upload;

  static Q shops() => db.collection('shops');
  static Q orders() => db.collection('orders');
  static Q payments() => db.collection('commissionPayments');
  static Q landmarks() => db.collection('landmarks');
  static Q pendingRequests() => db.collection('landmarkRequests').where('status', isEqualTo: 'Pending');

  static Future<void> setShopStatus(String id, bool suspend) =>
      db.doc('shops/$id').update({'status': suspend ? 'suspended' : 'active'});

  static Future<void> markReceived(String id) =>
      db.doc('commissionPayments/$id').update({'status': 'Received', 'verifiedAt': FieldValue.serverTimestamp()});

  static Future<void> rejectPayment(String id, String reason) => db
      .doc('commissionPayments/$id')
      .update({'status': 'Rejected', 'rejectionReason': reason, 'verifiedAt': FieldValue.serverTimestamp()});

  static Future<void> seedLandmarks(List<List<String>> seed) {
    final b = db.batch();
    for (final s in seed) {
      final r = db.collection('landmarks').doc();
      b.set(r, {'landmarkId': r.id, 'landmarkName': s[0], 'city': 'Davao City', 'category': s[1], 'createdAt': FieldValue.serverTimestamp()});
    }
    return b.commit();
  }

  static Future<void> approveRequest(Doc r) {
    final b = db.batch();
    final l = db.collection('landmarks').doc();
    b.set(l, {'landmarkId': l.id, 'landmarkName': r['proposedLandmarkName'], 'city': r['city'], 'category': r['category'], 'createdAt': FieldValue.serverTimestamp()});
    b.update(r.reference, {'status': 'Approved'});
    return b.commit();
  }

  static Future<void> rejectRequest(Doc r) => r.reference.update({'status': 'Rejected'});
  static Future<void> deleteLandmark(String id) => db.doc('landmarks/$id').delete();

  static Future<Map<String, dynamic>> loadSettings() async => (await db.doc('settings/app').get()).data() ?? {};

  static Future<void> saveSettings({required double rate, required String gcash, required String? qrUrl, required String maya, required String bank}) =>
      db.doc('settings/app').set({
        'commissionRate': rate, 'gcashNumber': gcash, 'gcashQrUrl': qrUrl,
        'mayaNumber': maya, 'bankDetails': bank, 'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
}
