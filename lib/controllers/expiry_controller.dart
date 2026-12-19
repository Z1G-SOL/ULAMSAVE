import 'dart:async';
import '../services/services.dart';

/// Free-plan replacement for the scheduled Cloud Function: while the app is open, expired
/// Pending orders (the user's own, and the shop's for sellers) are cancelled every minute.
class ExpiryController {
  static Timer? _t;

  static void start({required String uid, String? shopId}) {
    _t?.cancel();
    Future<void> run() async {
      try { await OrderService.expire(db.collection('orders').where('customerId', isEqualTo: uid)); } catch (_) {}
      if (shopId != null) {
        try { await OrderService.expire(db.collection('orders').where('shopId', isEqualTo: shopId)); } catch (_) {}
      }
    }
    run();
    _t = Timer.periodic(const Duration(minutes: 1), (_) => run());
  }

  static void stop() => _t?.cancel();
}
