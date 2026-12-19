import '../models/models.dart';
import '../services/services.dart';

/// Customer use-cases: browse landmarks/shops/menus, reserve, track orders.
class CustomerController {
  static final landmarks = FirestoreService.landmarks;
  static final shopsAt = FirestoreService.shopsAt;
  static final dishes = FirestoreService.dishes;
  static final customerOrders = FirestoreService.customerOrders;
  static final reserve = OrderService.reserve;

  static Stream<Doc> orderStream(String orderId) => db.doc('orders/$orderId').snapshots();
}
