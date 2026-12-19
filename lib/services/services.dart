import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../utils/utils.dart';

final db = FirebaseFirestore.instance;
typedef Q = Query<Map<String, dynamic>>;

class AuthService {
  static final _auth = FirebaseAuth.instance;

  /// Guests use Firebase Anonymous Auth so their orders are protected by security rules.
  static Future<void> ensureSignedIn() async {
    if (_auth.currentUser == null) await _auth.signInAnonymously();
  }

  static Future<UserCredential?> google() async {
    final g = await GoogleSignIn().signIn();
    if (g == null) return null; // user cancelled
    final a = await g.authentication;
    return _auth.signInWithCredential(GoogleAuthProvider.credential(accessToken: a.accessToken, idToken: a.idToken));
  }

  /// Seller phone + PIN is mapped to an email/password account. Firebase stores only a salted hash.
  static String sellerEmail(String phone) => '${normalizePhone(phone)}@seller.ulamsave.app';
  static Future<UserCredential> signIn(String email, String password) => _auth.signInWithEmailAndPassword(email: email, password: password);
  static Future<UserCredential> signUp(String email, String password) => _auth.createUserWithEmailAndPassword(email: email, password: password);

  /// New accounts always start as role "customer". Rules forbid choosing any other role.
  static Future<void> ensureUserDoc(User u, {String? phone}) async {
    final ref = db.collection('users').doc(u.uid);
    if ((await ref.get()).exists) return;
    await ref.set({
      'uid': u.uid, 'fullName': u.displayName ?? phone ?? '', 'email': u.email ?? '',
      'phoneNumber': phone ?? '', 'role': 'customer', 'shopId': null, 'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> signOut() async {
    try { await GoogleSignIn().signOut(); } catch (_) {}
    await _auth.signOut();
  }
}

/// Free-plan replacement for Firebase Storage: small images are stored inside Firestore as data URLs.
class StorageService {
  static Future<String> upload(File f, String path) async {
    final bytes = await f.readAsBytes();
    if (bytes.length > 400 * 1024) throw AppException('Image is too large. Please choose a smaller image.');
    final type = f.path.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
    return 'data:$type;base64,${base64Encode(bytes)}';
  }
}

/// Reservation and commission logic runs in the app (no Cloud Functions needed).
class OrderService {
  static Future<String> reserve({required String shopId, required List<Map<String, dynamic>> items, required String name, required String phone, required DateTime pickup}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw AppException('Please try again in a moment.');
    final n = name.trim();
    final ph = normalizePhone(phone);
    if (n.isEmpty || !RegExp(r'^(09|\+639)\d{9}$').hasMatch(ph.replaceAll(RegExp(r'[\s-]'), ''))) throw AppException('Enter a valid name and phone number.');
    final now = DateTime.now();
    if (pickup.isBefore(now)) throw AppException('Choose a pickup time in the future.');

    final wanted = <String, int>{};
    for (final i in items) {
      final id = i['dishId'] as String?;
      final q = ((i['quantity'] ?? 0) as num).floor();
      if (id == null || q < 1) throw AppException('Invalid quantity.');
      wanted[id] = (wanted[id] ?? 0) + q;
    }
    if (wanted.isEmpty) throw AppException('Your order is empty.');

    final shop = await db.doc('shops/$shopId').get();
    if (!shop.exists || shop.get('status') != 'active') throw AppException('This carenderia is not available.');
    final dup = await db.collection('orders').where('customerId', isEqualTo: uid).where('shopId', isEqualTo: shopId).where('orderStatus', isEqualTo: 'Pending').get();
    if (dup.docs.any((d) => ((d['expiresAt'] as Timestamp?)?.toDate() ?? now).isAfter(now))) {
      throw AppException('You already have a pending reservation at this carenderia.');
    }
    final settings = await db.doc('settings/app').get();
    final rate = ((settings.data()?['commissionRate'] ?? 2.3) as num).toDouble();
    final orderRef = db.collection('orders').doc();

    await db.runTransaction((tx) async {
      final snaps = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final id in wanted.keys) { snaps.add(await tx.get(db.doc('dishes/$id'))); }
      double subtotal = 0;
      final lines = <Map<String, dynamic>>[];
      for (final s in snaps) {
        final q = wanted[s.id]!;
        if (!s.exists || s.get('shopId') != shopId) throw AppException('A dish is no longer on the menu.');
        final left = (s.get('servingsAvailable') as num).toInt();
        if (q > left) throw AppException('${s.get('dishName')} just sold out or has only $left left.');
        final price = (s.get('price') as num).toDouble();
        subtotal += price * q;
        lines.add({'dishId': s.id, 'dishName': s.get('dishName'), 'price': price, 'quantity': q, 'type': s.get('type'), 'subtotal': price * q});
        tx.update(s.reference, {'servingsAvailable': left - q, 'isAvailable': left - q > 0});
      }
      tx.set(orderRef, {
        'orderId': orderRef.id, 'shopId': shopId, 'shopName': shop.get('shopName'), 'customerId': uid, 'customerName': n, 'customerPhone': ph,
        'items': lines, 'subtotal': subtotal, 'totalAmount': subtotal, 'pickupTime': Timestamp.fromDate(pickup), 'paymentMethod': 'GCash',
        'paymentStatus': 'Unverified', 'orderStatus': 'Pending', 'commissionRate': rate, 'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(now.add(const Duration(minutes: 15))),
      });
    });
    return orderRef.id;
  }

  /// Cancels Pending orders (from [query]) that passed their 15-minute limit and returns the servings once.
  static Future<void> expire(Q query) async {
    final snap = await query.where('orderStatus', isEqualTo: 'Pending').get();
    final now = DateTime.now();
    for (final o in snap.docs) {
      final exp = (o['expiresAt'] as Timestamp?)?.toDate();
      if (exp == null || exp.isAfter(now)) continue;
      try {
        await db.runTransaction((tx) async {
          final fresh = await tx.get(o.reference);
          if (fresh.get('orderStatus') != 'Pending') return; // already handled -> no double restore
          final items = (fresh.get('items') as List).cast<Map>();
          final dishes = <DocumentSnapshot<Map<String, dynamic>>>[];
          for (final i in items) { dishes.add(await tx.get(db.doc('dishes/${i['dishId']}'))); }
          for (var k = 0; k < dishes.length; k++) {
            if (dishes[k].exists) tx.update(dishes[k].reference, {'servingsAvailable': FieldValue.increment((items[k]['quantity'] as num).toInt()), 'isAvailable': true});
          }
          tx.update(o.reference, {'orderStatus': 'Cancelled', 'cancelledAt': FieldValue.serverTimestamp(), 'servingsRestored': true});
        });
      } catch (_) {/* not yet expired on the server clock, or handled by someone else; retried next minute */}
    }
  }

  /// Seller reports the monthly commission (computed from this month's Picked Up viand lines).
  static Future<void> submitCommission(String reference) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw AppException('Please log in.');
    final ref = reference.trim();
    if (ref.length < 4) throw AppException('Enter the payment reference number.');
    final shop = await db.doc('shops/$uid').get();
    if (!shop.exists) throw AppException('No shop found for this account.');

    final ph = DateTime.now().toUtc().add(const Duration(hours: 8)); // Philippine time
    final year = ph.year, month = ph.month;
    final start = DateTime.utc(year, month, 1).subtract(const Duration(hours: 8));
    final snap = await db.collection('orders').where('shopId', isEqualTo: uid).where('orderStatus', isEqualTo: 'Picked Up').get();
    double amount = 0, rate = 0;
    for (final o in snap.docs) {
      final at = (o['pickedUpAt'] as Timestamp?)?.toDate().toUtc();
      if (at == null || at.isBefore(start)) continue;
      rate = ((o['commissionRate'] ?? 2.3) as num).toDouble();
      for (final i in (o['items'] as List).cast<Map>()) {
        if (i['type'] == 'Viand') amount += ((i['subtotal'] ?? 0) as num).toDouble() * rate / 100;
      }
    }
    amount = round2(amount);
    if (amount <= 0) throw AppException('No commission is due for this billing period.');

    final payRef = db.doc('commissionPayments/${uid}_$year-${month.toString().padLeft(2, '0')}');
    final existing = await payRef.get();
    if (existing.exists && existing.get('status') != 'Rejected') throw AppException('A payment for this period is already submitted.');
    final data = {
      'paymentId': payRef.id, 'shopId': uid, 'shopName': shop.get('shopName'), 'ownerId': uid, 'billingMonth': month, 'billingYear': year,
      'commissionRate': rate, 'commissionAmount': amount, 'referenceNumber': ref, 'status': 'To Verify',
      'submittedAt': FieldValue.serverTimestamp(), 'verifiedAt': null, 'rejectionReason': '',
    };
    if (existing.exists) { await payRef.update(data); } else { await payRef.set(data); }
  }
}

class FirestoreService {
  static Q landmarks() => db.collection('landmarks');
  static Q shopsAt(String landmarkId) => db.collection('shops').where('landmarkId', isEqualTo: landmarkId).where('status', isEqualTo: 'active');
  static Q dishes(String shopId) => db.collection('dishes').where('shopId', isEqualTo: shopId);
  static Q customerOrders(String uid) => db.collection('orders').where('customerId', isEqualTo: uid);
  static Q shopOrders(String shopId) => db.collection('orders').where('shopId', isEqualTo: shopId);
  static String paymentId(String shopId, DateTime d) => '${shopId}_${monthKey(d)}';

  static Future<void> saveDish({String? id, required String shopId, required String name, required double price, required int servings, required String type, String? imageUrl}) {
    final ref = db.collection('dishes').doc(id);
    final data = <String, dynamic>{
      'dishId': ref.id, 'shopId': shopId, 'dishName': name.trim(), 'price': price, 'servingsAvailable': servings,
      'type': type, 'imageUrl': imageUrl ?? '', 'isAvailable': servings > 0, // zero servings => automatically unavailable
    };
    if (id == null) {
      data['createdAt'] = FieldValue.serverTimestamp();
      return ref.set(data);
    }
    return ref.update(data);
  }

  static Future<void> setServings(String dishId, int n) => db.doc('dishes/$dishId').update({'servingsAvailable': n, 'isAvailable': n > 0});

  static Future<void> registerShop({required String uid, required String name, required String hours, required String directions, required String landmarkId, required String qrUrl}) {
    final b = db.batch();
    b.set(db.doc('shops/$uid'), {
      'shopId': uid, 'ownerId': uid, 'shopName': name.trim(), 'openHours': hours.trim(), 'directions': directions.trim(),
      'landmarkId': landmarkId, 'gcashQrUrl': qrUrl, 'status': 'active', 'createdAt': FieldValue.serverTimestamp(),
    });
    b.update(db.doc('users/$uid'), {'role': 'seller', 'shopId': uid}); // allowed by rules only together with the shop above
    return b.commit();
  }

  static Future<void> requestLandmark(String sellerId, Map<String, String> f) {
    final ref = db.collection('landmarkRequests').doc();
    return ref.set({'requestId': ref.id, 'sellerId': sellerId, 'proposedLandmarkName': f['name'], 'city': f['city'], 'category': f['category'], 'status': 'Pending', 'createdAt': FieldValue.serverTimestamp()});
  }

  static Future<void> saveLandmark(String? id, Map<String, String> f) {
    final ref = db.collection('landmarks').doc(id);
    final data = <String, dynamic>{'landmarkId': ref.id, 'landmarkName': f['name'], 'city': f['city'], 'category': f['category']};
    if (id == null) {
      data['createdAt'] = FieldValue.serverTimestamp();
      return ref.set(data);
    }
    return ref.update(data);
  }
}
