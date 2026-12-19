import '../models/models.dart';
import '../services/services.dart';

/// Seller use-cases: shop, menu, orders, earnings, commission payment.
class SellerController {
  static final landmarks = FirestoreService.landmarks;
  static final dishes = FirestoreService.dishes;
  static final shopOrders = FirestoreService.shopOrders;
  static final paymentId = FirestoreService.paymentId;
  static final registerShop = FirestoreService.registerShop;
  static final requestLandmark = FirestoreService.requestLandmark;
  static final saveDish = FirestoreService.saveDish;
  static final setServings = FirestoreService.setServings;
  static final submitCommission = OrderService.submitCommission;
  static final upload = StorageService.upload;

  static Future<void> updateOrder(String id, Map<String, dynamic> data) => db.doc('orders/$id').update(data);
  static Future<void> deleteDish(String id) => db.doc('dishes/$id').delete();
  static Stream<Doc> paymentStream(String shopId, DateTime d) => db.doc('commissionPayments/${FirestoreService.paymentId(shopId, d)}').snapshots();
  static Stream<Doc> settingsStream() => db.doc('settings/app').snapshots();
}
