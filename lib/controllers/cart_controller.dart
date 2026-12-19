import 'package:flutter/material.dart';
import '../models/models.dart';

class CartItem {
  DishModel dish;
  int qty;
  CartItem(this.dish, this.qty);
}

class CartController extends ChangeNotifier {
  ShopModel? shop;
  final Map<String, CartItem> items = {};

  void startShop(ShopModel s) {
    if (shop?.id != s.id) { shop = s; items.clear(); }
  }
  int qty(String id) => items[id]?.qty ?? 0;
  int get count => items.values.fold(0, (s, i) => s + i.qty);
  double get total => items.values.fold(0.0, (s, i) => s + i.qty * i.dish.price);

  void add(DishModel d) {
    final q = qty(d.id);
    if (d.soldOut || q >= d.servings) return;
    items[d.id] = CartItem(d, q + 1);
    notifyListeners();
  }
  void remove(DishModel d) {
    final q = qty(d.id);
    if (q <= 1) { items.remove(d.id); } else { items[d.id] = CartItem(d, q - 1); }
    notifyListeners();
  }
  /// Keeps the cart in line with live stock (sold-out dishes are removed, quantities capped).
  void reconcile(List<DishModel> dishes) {
    var changed = false;
    for (final d in dishes) {
      final it = items[d.id];
      if (it == null) continue;
      if (d.soldOut) { items.remove(d.id); changed = true; }
      else if (it.qty > d.servings) { items[d.id] = CartItem(d, d.servings); changed = true; }
      else if (it.dish.price != d.price) { it.dish = d; changed = true; }
    }
    if (changed) notifyListeners();
  }
  void clear() { items.clear(); notifyListeners(); }
}
