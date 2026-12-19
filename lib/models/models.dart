import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/utils.dart';

typedef Doc = DocumentSnapshot<Map<String, dynamic>>;
DateTime? _dt(dynamic v) => v is Timestamp ? v.toDate() : null;
double _n(dynamic v) => (v ?? 0).toDouble();

class UserModel {
  final String uid, fullName, email, phoneNumber, role;
  final String? shopId;
  UserModel(this.uid, this.fullName, this.email, this.phoneNumber, this.role, this.shopId);
  factory UserModel.fromDoc(Doc d) {
    final m = d.data() ?? {};
    return UserModel(d.id, m['fullName'] ?? '', m['email'] ?? '', m['phoneNumber'] ?? '', m['role'] ?? 'customer', m['shopId']);
  }
}

class ShopModel {
  final String id, ownerId, name, openHours, directions, landmarkId, gcashQrUrl, status;
  ShopModel(this.id, this.ownerId, this.name, this.openHours, this.directions, this.landmarkId, this.gcashQrUrl, this.status);
  factory ShopModel.fromDoc(Doc d) {
    final m = d.data() ?? {};
    return ShopModel(d.id, m['ownerId'] ?? '', m['shopName'] ?? '', m['openHours'] ?? '', m['directions'] ?? '', m['landmarkId'] ?? '', m['gcashQrUrl'] ?? '', m['status'] ?? 'active');
  }
}

class DishModel {
  final String id, shopId, name, type, imageUrl;
  final double price;
  final int servings;
  final bool isAvailable;
  DishModel(this.id, this.shopId, this.name, this.type, this.price, this.servings, this.isAvailable, [this.imageUrl = '']);
  bool get soldOut => servings <= 0 || !isAvailable;
  factory DishModel.fromDoc(Doc d) {
    final m = d.data() ?? {};
    return DishModel(d.id, m['shopId'] ?? '', m['dishName'] ?? '', m['type'] ?? 'Viand', _n(m['price']), (m['servingsAvailable'] ?? 0).toInt(), m['isAvailable'] ?? true, m['imageUrl'] ?? '');
  }
}

class LandmarkModel {
  final String id, name, city, category;
  LandmarkModel(this.id, this.name, this.city, this.category);
  factory LandmarkModel.fromDoc(Doc d) {
    final m = d.data() ?? {};
    return LandmarkModel(d.id, m['landmarkName'] ?? '', m['city'] ?? '', m['category'] ?? 'Markets/Others');
  }
}

class OrderItem {
  final String dishId, dishName, type;
  final double price, subtotal;
  final int quantity;
  OrderItem(Map m)
      : dishId = m['dishId'] ?? '',
        dishName = m['dishName'] ?? '',
        type = m['type'] ?? 'Viand',
        price = _n(m['price']),
        subtotal = _n(m['subtotal']),
        quantity = (m['quantity'] ?? 0).toInt();
}

class OrderModel {
  final String id, shopId, shopName, customerId, customerName, customerPhone, paymentMethod, paymentStatus, orderStatus;
  final List<OrderItem> items;
  final double totalAmount, commissionRate;
  final DateTime? pickupTime, createdAt, expiresAt, pickedUpAt;
  OrderModel(this.id, this.shopId, this.shopName, this.customerId, this.customerName, this.customerPhone, this.paymentMethod,
      this.paymentStatus, this.orderStatus, this.items, this.totalAmount, this.commissionRate, this.pickupTime, this.createdAt, this.expiresAt, this.pickedUpAt);
  factory OrderModel.fromDoc(Doc d) {
    final m = d.data() ?? {};
    return OrderModel(
      d.id, m['shopId'] ?? '', m['shopName'] ?? '', m['customerId'] ?? '', m['customerName'] ?? '', m['customerPhone'] ?? '',
      m['paymentMethod'] ?? 'GCash', m['paymentStatus'] ?? 'Unverified', m['orderStatus'] ?? kPending,
      ((m['items'] ?? []) as List).map((e) => OrderItem(e as Map)).toList(),
      _n(m['totalAmount']), (m['commissionRate'] ?? 2.3).toDouble(),
      _dt(m['pickupTime']), _dt(m['createdAt']), _dt(m['expiresAt']), _dt(m['pickedUpAt']),
    );
  }
  String get number => id.substring(0, 6).toUpperCase();
  String get summary => items.map((i) => '${i.dishName} x${i.quantity}').join(', ');
  double get viandSales => items.where((i) => i.type == 'Viand').fold(0.0, (s, i) => s + i.subtotal);
  double get addonSales => items.where((i) => i.type != 'Viand').fold(0.0, (s, i) => s + i.subtotal);
  int get viandQty => items.where((i) => i.type == 'Viand').fold(0, (s, i) => s + i.quantity);
}

/// Sales summary. Only Picked Up orders count; commission = viand sales x the rate saved on each order.
class Earnings {
  double total = 0, viand = 0, addon = 0, _comm = 0;
  int viandQty = 0;
  Earnings(Iterable<OrderModel> orders) {
    for (final o in orders.where((o) => o.orderStatus == kPickedUp)) {
      total += o.totalAmount;
      viand += o.viandSales;
      addon += o.addonSales;
      viandQty += o.viandQty;
      _comm += o.viandSales * o.commissionRate / 100;
    }
  }
  double get commission => round2(_comm);
  double get net => total - commission;
}

class PaymentModel {
  final String id, shopId, shopName, ownerId, referenceNumber, status, rejectionReason;
  final int billingMonth, billingYear;
  final double commissionRate, commissionAmount;
  final DateTime? submittedAt, verifiedAt;
  PaymentModel(this.id, this.shopId, this.shopName, this.ownerId, this.referenceNumber, this.status, this.rejectionReason,
      this.billingMonth, this.billingYear, this.commissionRate, this.commissionAmount, this.submittedAt, this.verifiedAt);
  factory PaymentModel.fromDoc(Doc d) {
    final m = d.data() ?? {};
    return PaymentModel(d.id, m['shopId'] ?? '', m['shopName'] ?? '', m['ownerId'] ?? '', m['referenceNumber'] ?? '', m['status'] ?? 'To Verify',
        m['rejectionReason'] ?? '', (m['billingMonth'] ?? 0).toInt(), (m['billingYear'] ?? 0).toInt(), _n(m['commissionRate']), _n(m['commissionAmount']),
        _dt(m['submittedAt']), _dt(m['verifiedAt']));
  }
}
