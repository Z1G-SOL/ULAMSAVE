import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/models.dart';
import '../../controllers/controllers.dart';
import '../../utils/utils.dart';
import '../widgets/common_widgets.dart';
import '../admin/admin_screens.dart';
import '../seller/seller_screens.dart';

final customerTab = ValueNotifier<int>(0);
final _homeNav = GlobalKey<NavigatorState>();

class CustomerShell extends StatelessWidget {
  const CustomerShell({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: customerTab,
        builder: (c, i, _) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            if (i == 1) { customerTab.value = 0; return; }
            if (await _homeNav.currentState?.maybePop() ?? false) return;
            SystemNavigator.pop();
          },
          child: Scaffold(
          body: IndexedStack(index: i, children: [
            Navigator(key: _homeNav, onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => const LandmarkScreen())),
            const MyOrdersScreen(),
          ]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: i,
            onDestinationSelected: (v) => customerTab.value = v,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
              NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'My Orders'),
            ],
          ),
        ),
        ),
      );
}

// C1 ---------------------------------------------------------------
class LandmarkScreen extends StatefulWidget {
  const LandmarkScreen({super.key});
  @override
  State<LandmarkScreen> createState() => _LandmarkScreenState();
}

class _LandmarkScreenState extends State<LandmarkScreen> {
  String q = '';

  Future<void> _google() async {
    try {
      final cred = await AuthController.google();
      if (cred == null) return; // cancelled: stay on this page
      await AuthController.ensureUserDoc(cred.user!);
      if (!mounted) return;
      await context.read<AuthController>().refresh();
      if (mounted) toast(context, 'Signed in as ${cred.user!.displayName ?? cred.user!.email}');
    } catch (e) {
      if (mounted) toast(context, authError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    return Scaffold(
      appBar: AppBar(title: const Text('UlamSave'), actions: [
        PopupMenuButton<String>(
          onSelected: (v) => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => v == 's' ? const SellerEntry() : const AdminEntry())),
          itemBuilder: (_) => const [PopupMenuItem(value: 's', child: Text('Seller portal')), PopupMenuItem(value: 'a', child: Text('Admin portal'))],
        ),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Where are you near?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextField(decoration: const InputDecoration(hintText: 'Search landmark...', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => q = v)),
          ]),
        ),
        Expanded(
          child: DocsStream<LandmarkModel>(
            query: CustomerController.landmarks(),
            map: LandmarkModel.fromDoc,
            builder: (c, all) {
              if (all.isEmpty) return const EmptyState(Icons.place_outlined, 'No landmarks yet.\nThe administrator needs to add some.');
              final f = all.where((l) => l.name.toLowerCase().contains(q.toLowerCase())).toList()..sort((a, b) => a.name.compareTo(b.name));
              if (f.isEmpty) return const EmptyState(Icons.search_off, 'No landmarks match your search.');
              return ListView(padding: const EdgeInsets.all(16), children: [
                for (final cat in kCategories)
                  if (f.any((l) => l.category == cat)) ...[
                    Padding(padding: const EdgeInsets.only(top: 8, bottom: 6), child: Text(cat.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey))),
                    for (final l in f.where((l) => l.category == cat))
                      AppCard(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ShopListScreen(landmark: l))),
                        child: Row(children: [Expanded(child: Text(l.name)), const Icon(Icons.chevron_right)]),
                      ),
                  ],
              ]);
            },
          ),
        ),
        Container(
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kBorder))),
          padding: const EdgeInsets.all(12),
          child: auth.isGuest
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Sign up or log in (optional)', style: TextStyle(color: Colors.grey, fontSize: 12)),
                  const SizedBox(height: 6),
                  SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: _google, icon: const Icon(Icons.g_mobiledata, size: 30), label: const Text('Continue with Google'))),
                  const Text('or keep browsing as a guest', style: TextStyle(color: Colors.grey, fontSize: 12)),
                ])
              : Row(children: [
                  Expanded(child: Text('Signed in as ${auth.user?.displayName ?? auth.user?.email ?? ''}')),
                  TextButton(onPressed: AuthController.signOut, child: const Text('Sign out')),
                ]),
        ),
      ]),
    );
  }
}

// C2 ---------------------------------------------------------------
class ShopListScreen extends StatelessWidget {
  final LandmarkModel landmark;
  const ShopListScreen({super.key, required this.landmark});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Near ${landmark.name}')),
        body: DocsStream<ShopModel>(
          query: CustomerController.shopsAt(landmark.id),
          map: ShopModel.fromDoc,
          builder: (c, shops) {
            if (shops.isEmpty) return const EmptyState(Icons.storefront_outlined, 'No carenderias registered near this landmark yet.');
            return ListView(padding: const EdgeInsets.all(16), children: [
              for (final s in shops)
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold))),
                      isOpenNow(s.openHours) ? const StatusChip('Open', color: kSuccess) : const StatusChip('Closed'),
                    ]),
                    const SizedBox(height: 4),
                    Text(s.directions, style: const TextStyle(color: Colors.grey)),
                    Text('Hours: ${s.openHours}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    Align(alignment: Alignment.centerRight, child: OutlinedButton(style: kSmallOutline, onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MenuScreen(shop: s))), child: const Text('View'))),
                  ]),
                ),
            ]);
          },
        ),
      );
}

// C3 ---------------------------------------------------------------
class MenuScreen extends StatefulWidget {
  final ShopModel shop;
  const MenuScreen({super.key, required this.shop});
  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  @override
  void initState() {
    super.initState();
    context.read<CartController>().startShop(widget.shop);
  }

  Widget _control(CartController cart, DishModel d) {
    final q = cart.qty(d.id);
    if (d.soldOut) return const Text('SOLD OUT', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold));
    if (q == 0) return ElevatedButton(style: kSmallBtn, onPressed: () => cart.add(d), child: const Text('+ Add'));
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => cart.remove(d)),
      Text('$q', style: const TextStyle(fontWeight: FontWeight.bold)),
      IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: q < d.servings ? () => cart.add(d) : null),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartController>();
    return Scaffold(
      appBar: AppBar(title: Text(widget.shop.name)),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: Text('Open ${widget.shop.openHours}', style: const TextStyle(color: Colors.grey))),
        Expanded(
          child: DocsStream<DishModel>(
            query: CustomerController.dishes(widget.shop.id),
            map: DishModel.fromDoc,
            builder: (c, dishes) {
              WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) context.read<CartController>().reconcile(dishes); });
              if (dishes.isEmpty) return const EmptyState(Icons.restaurant_menu, 'This carenderia has not added any dishes yet.');
              dishes.sort((a, b) => a.type == b.type ? a.name.compareTo(b.name) : a.type.compareTo(b.type) * -1);
              return ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                for (final d in dishes)
                  Opacity(
                    opacity: d.soldOut ? 0.5 : 1,
                    child: AppCard(
                      child: Row(children: [
                        if (d.imageUrl.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 10), child: AppImage(d.imageUrl, height: 56)),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${d.name}  ${peso(d.price)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text(d.soldOut ? d.type : '${d.servings} left · ${d.type}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                        ])),
                        _control(cart, d),
                      ]),
                    ),
                  ),
              ]);
            },
          ),
        ),
        Container(
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kBorder))),
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [Text('Items: ${cart.count}', style: const TextStyle(fontWeight: FontWeight.bold)), const SizedBox(width: 20), Text('Total: ${peso(cart.total)}', style: const TextStyle(fontWeight: FontWeight.bold))]),
            const SizedBox(height: 8),
            BusyButton('Reserve now', onPressed: cart.count == 0 ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReserveScreen(shop: widget.shop)))),
          ]),
        ),
      ]),
    );
  }
}

// C4 ---------------------------------------------------------------
class ReserveScreen extends StatefulWidget {
  final ShopModel shop;
  const ReserveScreen({super.key, required this.shop});
  @override
  State<ReserveScreen> createState() => _ReserveScreenState();
}

class _ReserveScreenState extends State<ReserveScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _phone = TextEditingController();
  DateTime? _pickup;
  bool _busy = false;
  late final List<DateTime> _slots;

  @override
  void initState() {
    super.initState();
    final t = DateTime.now().add(const Duration(minutes: 15));
    final start = DateTime(t.year, t.month, t.day, t.hour, (t.minute ~/ 15 + 1) * 15);
    final hours = parseHours(widget.shop.openHours);
    final endOfDay = start.add(const Duration(hours: 24));
    final all = <DateTime>[];
    for (var d = start; d.isBefore(endOfDay); d = d.add(const Duration(minutes: 15))) { all.add(d); }
    // only offer pickup times inside the shop's opening hours
    _slots = all.where((d) => hours == null || isWithinHours(d, hours)).take(48).toList();
    _prefill();
  }

  @override
  void dispose() { _name.dispose(); _phone.dispose(); super.dispose(); }

  String _slotLabel(DateTime t) {
    final n = DateTime.now();
    final day = DateTime(t.year, t.month, t.day).difference(DateTime(n.year, n.month, n.day)).inDays;
    return '${day == 0 ? 'Today' : day == 1 ? 'Tomorrow' : DateFormat('MMM d').format(t)}, ${fmtTime(t)}';
  }

  Future<void> _prefill() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    final profileName = context.read<AuthController>().profile?.fullName ?? '';
    setState(() {
      _name.text = profileName.isNotEmpty ? profileName : (p.getString('name') ?? '');
      _phone.text = p.getString('phone') ?? '';
    });
  }

  Future<void> _pay() async {
    final cart = context.read<CartController>();
    if (!_form.currentState!.validate()) return;
    if (_pickup == null) { toast(context, 'Please choose a pickup time.', error: true); return; }
    if (!await confirm(context, 'Confirm payment', 'Have you paid ${peso(cart.total)} to ${widget.shop.name} through GCash?')) return;
    setState(() => _busy = true);
    try {
      final id = await CustomerController.reserve(
        shopId: widget.shop.id,
        items: cart.items.values.map((i) => {'dishId': i.dish.id, 'quantity': i.qty}).toList(),
        name: _name.text, phone: _phone.text, pickup: _pickup!,
      );
      final p = await SharedPreferences.getInstance();
      await p.setStringList('orderIds', [id, ...(p.getStringList('orderIds') ?? [])]);
      await p.setString('name', _name.text.trim());
      await p.setString('phone', _phone.text.trim());
      cart.clear();
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ConfirmationScreen(orderId: id)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, authError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartController>();
    final qr = widget.shop.gcashQrUrl;
    return Scaffold(
      appBar: AppBar(title: const Text('Reserve & Pay')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.shop.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            for (final i in cart.items.values) Row(children: [Expanded(child: Text('${i.qty}x ${i.dish.name}')), Text(peso(i.qty * i.dish.price))]),
            const Divider(),
            Row(children: [const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.bold))), Text(peso(cart.total), style: const TextStyle(color: kPrimary, fontWeight: FontWeight.bold))]),
          ])),
          TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Name'), validator: (v) => V.req(v, 'Name')),
          const SizedBox(height: 10),
          TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone', hintText: '09XX XXX XXXX'), validator: V.phone),
          const SizedBox(height: 10),
          if (_slots.isEmpty)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Text("No pickup times available within this carenderia's hours (${widget.shop.openHours}).", style: const TextStyle(color: Colors.red))),
          DropdownButtonFormField<DateTime>(
            initialValue: _pickup, decoration: const InputDecoration(labelText: 'Pickup time'),
            items: _slots.map((t) => DropdownMenuItem(value: t, child: Text(_slotLabel(t)))).toList(),
            onChanged: (v) => setState(() => _pickup = v),
            validator: (v) => v == null ? 'Choose a pickup time' : null,
          ),
          const SizedBox(height: 16),
          const Text('Scan to pay via GCash:', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (qr.isEmpty)
            const Text('This shop has not uploaded a GCash QR code yet.')
          else
            Center(child: AppImage(qr, height: 260)),
          const SizedBox(height: 20),
          BusyButton("I've paid", busy: _busy, onPressed: _pay),
          const SizedBox(height: 6),
          const Text('Your payment is verified manually by the seller. Unconfirmed reservations are cancelled after 15 minutes.', style: TextStyle(color: Colors.grey, fontSize: 12), textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

// C5 ---------------------------------------------------------------
class ConfirmationScreen extends StatelessWidget {
  final String orderId;
  const ConfirmationScreen({super.key, required this.orderId});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Confirmation'), automaticallyImplyLeading: false),
        body: StreamBuilder<Doc>(
          stream: CustomerController.orderStream(orderId),
          builder: (c, s) {
            if (s.hasError) return ErrorView(authError(s.error!));
            if (!s.hasData || !s.data!.exists) return const Loading();
            final o = OrderModel.fromDoc(s.data!);
            final msg = o.orderStatus == kPending ? 'Waiting for seller to confirm' : o.orderStatus;
            return ListView(padding: const EdgeInsets.all(20), children: [
              const Icon(Icons.check_circle, color: kSuccess, size: 72),
              const Center(child: Text('Reserved!', style: TextStyle(color: kSuccess, fontSize: 24, fontWeight: FontWeight.bold))),
              const SizedBox(height: 12),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Reservation #${o.number}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Text(o.shopName, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                for (final i in o.items) Text('${i.quantity}x ${i.dishName}  ${peso(i.subtotal)}'),
                const Divider(),
                Text('Pickup: ${fmtDateTime(o.pickupTime)}'),
                Text('Total: ${peso(o.totalAmount)}'),
                Row(children: [const Text('Status: '), StatusChip(o.orderStatus)]),
                Text(msg, style: TextStyle(color: statusColor(o.orderStatus))),
                if (o.orderStatus == kPending && o.expiresAt != null) Countdown(o.expiresAt!),
              ])),
              BusyButton('View my orders', onPressed: () { Navigator.popUntil(context, (r) => r.isFirst); customerTab.value = 1; }),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: () { Navigator.popUntil(context, (r) => r.isFirst); customerTab.value = 0; }, child: const Text('BACK TO HOME')),
            ]);
          },
        ),
      );
}

// C6 ---------------------------------------------------------------
class MyOrdersScreen extends StatelessWidget {
  const MyOrdersScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    return Scaffold(
      appBar: AppBar(title: const Text('My Orders')),
      body: auth.user == null
          ? (auth.loading ? const Loading() : const EmptyState(Icons.cloud_off, 'Could not sign in.\nEnable Anonymous sign-in in Firebase Authentication, then restart the app.'))
          : Column(children: [
              if (auth.isGuest) const Padding(padding: EdgeInsets.all(8), child: Text('Guest orders are tied to this device. Sign in with Google to keep them on your account.', style: TextStyle(color: Colors.grey, fontSize: 12), textAlign: TextAlign.center)),
              Expanded(
                child: DocsStream<OrderModel>(
                  query: CustomerController.customerOrders(auth.user!.uid),
                  map: OrderModel.fromDoc,
                  builder: (c, orders) {
                    if (orders.isEmpty) return const EmptyState(Icons.receipt_long_outlined, 'No orders yet.\nReserve a meal to see it here.');
                    orders.sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
                    return ListView(padding: const EdgeInsets.all(16), children: [
                      for (final o in orders)
                        AppCard(
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ConfirmationScreen(orderId: o.id))),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [Expanded(child: Text(o.shopName, style: const TextStyle(fontWeight: FontWeight.bold))), StatusChip(o.orderStatus)]),
                            Text('${o.summary}  ·  ${peso(o.totalAmount)}'),
                            Text('Pickup: ${fmtDateTime(o.pickupTime)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                            if (o.orderStatus == kPending && o.expiresAt != null) Countdown(o.expiresAt!),
                          ]),
                        ),
                    ]);
                  },
                ),
              ),
            ]),
    );
  }
}