import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../controllers/controllers.dart';
import '../../utils/utils.dart';
import '../widgets/common_widgets.dart';

final sellerTab = ValueNotifier<int>(0);

/// Decides what the seller portal shows, based on the role stored in Firestore.
class SellerEntry extends StatelessWidget {
  const SellerEntry({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.watch<AuthController>();
    if (a.loading) return const Scaffold(body: Loading());
    if (a.isSeller) return const SellerShell();
    if (!a.isGuest && !a.isAdmin) return const RegisterShopScreen(); // signed in, but no shop yet
    return const SellerLoginScreen();
  }
}

// S1 ---------------------------------------------------------------
class SellerLoginScreen extends StatefulWidget {
  const SellerLoginScreen({super.key});
  @override
  State<SellerLoginScreen> createState() => _SellerLoginScreenState();
}

class _SellerLoginScreenState extends State<SellerLoginScreen> {
  bool _busy = false;

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      final cred = await AuthController.google();
      if (cred != null) {
        await AuthController.ensureUserDoc(cred.user!);
        if (mounted) await context.read<AuthController>().refresh();
      }
    } catch (e) {
      if (mounted) toast(context, authError(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('UlamSave Seller')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 40),
          const Icon(Icons.storefront, size: 80, color: kPrimary),
          const SizedBox(height: 16),
          const Center(child: Text('Carenderia owners', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
          const SizedBox(height: 32),
          _busy
              ? const Loading()
              : ElevatedButton.icon(onPressed: _google, icon: const Icon(Icons.g_mobiledata, size: 30), label: const Text('CONTINUE WITH GOOGLE')),
          const Center(child: Padding(padding: EdgeInsets.all(12), child: Text('Signs you up or logs you in. New accounts go straight to Register Shop.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)))),
        ]),
      );
}

// S2 ---------------------------------------------------------------
class RegisterShopScreen extends StatefulWidget {
  const RegisterShopScreen({super.key});
  @override
  State<RegisterShopScreen> createState() => _RegisterShopScreenState();
}

class _RegisterShopScreenState extends State<RegisterShopScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _hours = TextEditingController(), _dir = TextEditingController();
  String? _landmark;
  File? _qr;
  bool _busy = false;

  Future<void> _pickQr() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 450, imageQuality: 60);
    if (x != null) setState(() => _qr = File(x.path));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _qr == null) {
      if (_qr == null) toast(context, 'Please upload your GCash QR code.', error: true);
      return;
    }
    final uid = context.read<AuthController>().user!.uid;
    setState(() => _busy = true);
    try {
      final url = await SellerController.upload(_qr!, 'shops/$uid/gcash_qr');
      await SellerController.registerShop(uid: uid, name: _name.text, hours: _hours.text, directions: _dir.text, landmarkId: _landmark!, qrUrl: url);
      if (mounted) await context.read<AuthController>().refresh();
    } catch (e) {
      if (mounted) { toast(context, authError(e), error: true); setState(() => _busy = false); }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Register Shop'), actions: const [LogoutButton()]),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Shop name'), validator: (v) => V.req(v, 'Shop name')),
            const SizedBox(height: 10),
            TextFormField(controller: _hours, decoration: const InputDecoration(labelText: 'Open hours', hintText: '7:00 AM - 7:00 PM'), validator: V.hours),
            const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: _pickQr, icon: const Icon(Icons.qr_code), label: Text(_qr == null ? 'Upload GCash QR' : 'QR selected (tap to change)')),
            if (_qr != null) Padding(padding: const EdgeInsets.all(8), child: Image.file(_qr!, height: 160)),
            const SizedBox(height: 10),
            DocsStream<LandmarkModel>(
              query: SellerController.landmarks(),
              map: LandmarkModel.fromDoc,
              builder: (c, list) => DropdownButtonFormField<String>(
                initialValue: _landmark, isExpanded: true,
                decoration: const InputDecoration(labelText: 'Nearest landmark * (required)'),
                items: (list..sort((a, b) => a.name.compareTo(b.name))).map((l) => DropdownMenuItem(value: l.id, child: Text('${l.name} (${l.city})'))).toList(),
                onChanged: (v) => setState(() => _landmark = v),
                validator: (v) => v == null ? 'Choose a landmark' : null,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () async {
                  final f = await showLandmarkDialog(context, title: 'Request a new landmark');
                  if (f == null || !context.mounted) return;
                  try { await SellerController.requestLandmark(context.read<AuthController>().user!.uid, f); if (context.mounted) toast(context, 'Request sent to the administrator.'); }
                  catch (e) { if (context.mounted) toast(context, authError(e), error: true); }
                },
                child: const Text("Can't find it? Request a landmark"),
              ),
            ),
            TextFormField(controller: _dir, decoration: const InputDecoration(labelText: 'Directions', hintText: 'Beside the main gate'), validator: (v) => V.req(v, 'Directions')),
            const SizedBox(height: 20),
            BusyButton('Save & continue', busy: _busy, onPressed: _landmark == null ? null : _save),
            if (_landmark == null) const Center(child: Text('Disabled until a landmark is chosen', style: TextStyle(color: Colors.grey, fontSize: 12))),
          ]),
        ),
      );
}

// Shell ------------------------------------------------------------
class SellerShell extends StatelessWidget {
  const SellerShell({super.key});
  @override
  Widget build(BuildContext context) {
    final shopId = context.watch<AuthController>().profile!.shopId!;
    return ValueListenableBuilder<int>(
      valueListenable: sellerTab,
      builder: (c, i, _) => Scaffold(
        body: IndexedStack(index: i, children: [OrdersTab(shopId: shopId), MenuTab(shopId: shopId), EarningsTab(shopId: shopId), PayUsTab(shopId: shopId)]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: i,
          onDestinationSelected: (v) => sellerTab.value = v,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.receipt_long), label: 'Orders'),
            NavigationDestination(icon: Icon(Icons.restaurant_menu), label: 'Menu'),
            NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Earnings'),
            NavigationDestination(icon: Icon(Icons.payments), label: 'Pay Us'),
          ],
        ),
      ),
    );
  }
}

// S3 ---------------------------------------------------------------
class OrdersTab extends StatefulWidget {
  final String shopId;
  const OrdersTab({super.key, required this.shopId});
  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  int _tab = 0;

  Future<void> _update(OrderModel o, Map<String, dynamic> data, String title, String msg) async {
    if (!await confirm(context, title, msg)) return;
    try {
      await SellerController.updateOrder(o.id, data);
      if (mounted) toast(context, 'Order updated.');
    } catch (e) {
      if (mounted) toast(context, 'Could not update. The order may have expired or been cancelled.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Orders'), actions: const [LogoutButton()]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedButton<int>(
              segments: const [ButtonSegment(value: 0, label: Text('Pending')), ButtonSegment(value: 1, label: Text('Paid')), ButtonSegment(value: 2, label: Text('Done'))],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          Expanded(
            child: DocsStream<OrderModel>(
              query: SellerController.shopOrders(widget.shopId),
              map: OrderModel.fromDoc,
              builder: (c, all) {
                final f = all.where((o) => _tab == 0 ? o.orderStatus == kPending : _tab == 1 ? o.orderStatus == kPaid : (o.orderStatus == kPickedUp || o.orderStatus == kCancelled)).toList();
                f.sort((a, b) => _tab == 0 ? (a.pickupTime ?? DateTime(2000)).compareTo(b.pickupTime ?? DateTime(2000)) : (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
                if (f.isEmpty) return const EmptyState(Icons.inbox_outlined, 'No orders here.');
                return ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                  for (final o in f)
                    AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text('${o.customerName}  ·  ${fmtDateTime(o.pickupTime)}', style: const TextStyle(fontWeight: FontWeight.bold))),
                        ]),
                        Text('#${o.number}  ·  ${o.customerPhone}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                        const SizedBox(height: 4),
                        for (final i in o.items) Text('${i.quantity}x ${i.dishName}'),
                        Text('Total: ${peso(o.totalAmount)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        if (o.orderStatus == kPending && o.expiresAt != null) Countdown(o.expiresAt!),
                        if (o.orderStatus == kPending)
                          Align(alignment: Alignment.centerRight, child: ElevatedButton(style: kSmallBtn, onPressed: () => _update(o, {'orderStatus': kPaid, 'paymentStatus': 'Verified'}, 'Confirm payment', 'Did you receive ${peso(o.totalAmount)} in your GCash?'), child: const Text('Confirm Paid'))),
                        if (o.orderStatus == kPaid)
                          Align(alignment: Alignment.centerRight, child: ElevatedButton(style: kSmallBtn, onPressed: () => _update(o, {'orderStatus': kPickedUp, 'pickedUpAt': FieldValue.serverTimestamp()}, 'Mark picked up', 'Has ${o.customerName} collected the order?'), child: const Text('Picked Up'))),
                      ]),
                    ),
                ]);
              },
            ),
          ),
        ]),
      );
}

// S4 ---------------------------------------------------------------
class MenuTab extends StatelessWidget {
  final String shopId;
  const MenuTab({super.key, required this.shopId});

  Future<void> _guard(BuildContext c, Future<void> f) async {
    try { await f; } catch (e) { if (c.mounted) toast(c, authError(e), error: true); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('My Menu')),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: kPrimary, foregroundColor: Colors.white,
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DishFormScreen(shopId: shopId))),
          icon: const Icon(Icons.add), label: const Text('Add new dish'),
        ),
        body: DocsStream<DishModel>(
          query: SellerController.dishes(shopId),
          map: DishModel.fromDoc,
          builder: (c, dishes) {
            if (dishes.isEmpty) return const EmptyState(Icons.restaurant_menu, 'No dishes yet. Tap "Add new dish".');
            dishes.sort((a, b) => a.name.compareTo(b.name));
            return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 90), children: [
              for (final d in dishes)
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      if (d.imageUrl.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 10), child: AppImage(d.imageUrl, height: 48)),
                      Expanded(child: Text('${d.name}  ${peso(d.price)}', style: const TextStyle(fontWeight: FontWeight.bold))),
                      StatusChip(d.type, color: Colors.blueGrey),
                    ]),
                    Row(children: [
                      Text(d.soldOut ? 'SOLD OUT' : '${d.servings} left', style: TextStyle(color: d.soldOut ? Colors.red : Colors.grey)),
                      IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: d.servings > 0 ? () => _guard(context, SellerController.setServings(d.id, d.servings - 1)) : null),
                      IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () => _guard(context, SellerController.setServings(d.id, d.servings + 1))),
                      const Spacer(),
                      OutlinedButton(style: kSmallOutline, onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DishFormScreen(shopId: shopId, dish: d))), child: const Text('Edit')),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        style: kSmallOutline.copyWith(foregroundColor: const WidgetStatePropertyAll(Colors.red)),
                        onPressed: () async { if (await confirm(context, 'Delete dish', 'Delete this dish?') && context.mounted) _guard(context, SellerController.deleteDish(d.id)); },
                        child: const Text('Delete'),
                      ),
                    ]),
                  ]),
                ),
            ]);
          },
        ),
      );
}

// S5 ---------------------------------------------------------------
class DishFormScreen extends StatefulWidget {
  final String shopId;
  final DishModel? dish;
  const DishFormScreen({super.key, required this.shopId, this.dish});
  @override
  State<DishFormScreen> createState() => _DishFormScreenState();
}

class _DishFormScreenState extends State<DishFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.dish?.name);
  late final _price = TextEditingController(text: widget.dish?.price.toString());
  late final _serv = TextEditingController(text: widget.dish?.servings.toString());
  late String _type = widget.dish?.type ?? 'Viand';
  bool _busy = false;
  File? _image;

  Future<void> _pickImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 450, imageQuality: 60);
    if (x != null) setState(() => _image = File(x.path));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final url = _image == null ? widget.dish?.imageUrl : await SellerController.upload(_image!, 'dishes');
      await SellerController.saveDish(imageUrl: url, id: widget.dish?.id, shopId: widget.shopId, name: _name.text, price: double.parse(_price.text), servings: int.parse(_serv.text), type: _type);
      if (mounted) { toast(context, 'Dish saved.'); Navigator.pop(context); }
    } catch (e) {
      if (mounted) { toast(context, authError(e), error: true); setState(() => _busy = false); }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.dish == null ? 'Add Dish' : 'Edit Dish')),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Dish name'), validator: (v) => V.req(v, 'Dish name')),
            const SizedBox(height: 10),
            TextFormField(controller: _price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Price (₱)'), validator: V.price),
            const SizedBox(height: 10),
            TextFormField(controller: _serv, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Servings (0 = sold out)'), validator: V.servings),
            const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: _pickImage, icon: const Icon(Icons.image), label: Text(_image == null ? 'Choose dish photo' : 'Photo selected (tap to change)')),
            if (_image != null) Padding(padding: const EdgeInsets.all(8), child: Image.file(_image!, height: 120))
            else if ((widget.dish?.imageUrl ?? '').isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: AppImage(widget.dish!.imageUrl, height: 120)),
            const SizedBox(height: 14),
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'Viand', label: Text('Viand')), ButtonSegment(value: 'Add-on', label: Text('Add-on'))],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 20),
            BusyButton('Save dish', busy: _busy, onPressed: _save),
          ]),
        ),
      );
}

// S6 ---------------------------------------------------------------
class EarningsTab extends StatefulWidget {
  final String shopId;
  const EarningsTab({super.key, required this.shopId});
  @override
  State<EarningsTab> createState() => _EarningsTabState();
}

class _EarningsTabState extends State<EarningsTab> {
  bool _today = false;

  Widget _row(String l, String v, {Color? color, bool bold = false, double indent = 0}) => Padding(
        padding: EdgeInsets.fromLTRB(indent, 4, 0, 4),
        child: Row(children: [Expanded(child: Text(l, style: TextStyle(color: color, fontWeight: bold ? FontWeight.bold : null))), Text(v, style: TextStyle(color: color, fontWeight: bold ? FontWeight.bold : null))]),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = _today ? DateTime(now.year, now.month, now.day) : monthStart(now);
    return Scaffold(
      appBar: AppBar(title: const Text('Earnings')),
      body: DocsStream<OrderModel>(
        query: SellerController.shopOrders(widget.shopId),
        map: OrderModel.fromDoc,
        builder: (c, all) {
          final e = Earnings(all.where((o) => o.orderStatus == kPickedUp && o.pickedUpAt != null && !o.pickedUpAt!.isBefore(start)));
          return ListView(padding: const EdgeInsets.all(16), children: [
            SegmentedButton<bool>(
              segments: const [ButtonSegment(value: true, label: Text('Today')), ButtonSegment(value: false, label: Text('This Month'))],
              selected: {_today},
              onSelectionChanged: (s) => setState(() => _today = s.first),
            ),
            const SizedBox(height: 12),
            AppCard(child: Column(children: [
              _row('Total sales (picked-up orders)', peso(e.total), bold: true),
              _row('Viand sales', peso(e.viand), indent: 14),
              _row('Rice / add-ons', peso(e.addon), indent: 14),
              const Divider(),
              _row('Commission to UlamSave (viands only)', peso(e.commission), color: Colors.red),
              const Divider(),
              _row('YOU KEEP', peso(e.net), color: kSuccess, bold: true),
            ])),
            StreamBuilder<Doc>(
              stream: SellerController.paymentStream(widget.shopId, now),
              builder: (c, s) {
                final status = (s.hasData && s.data!.exists) ? (s.data!.data()!['status'] as String) : 'Unpaid';
                return Row(children: [const Text('Commission status (this month): '), StatusChip(status == 'Unpaid' ? 'Unpaid' : status, color: status == 'Unpaid' ? const Color(0xFFF08C00) : null)]);
              },
            ),
            const SizedBox(height: 14),
            BusyButton('Go to Pay Us', onPressed: () => sellerTab.value = 3),
          ]);
        },
      ),
    );
  }
}

// S7 ---------------------------------------------------------------
class PayUsTab extends StatefulWidget {
  final String shopId;
  const PayUsTab({super.key, required this.shopId});
  @override
  State<PayUsTab> createState() => _PayUsTabState();
}

class _PayUsTabState extends State<PayUsTab> {
  final _ref = TextEditingController();
  bool _busy = false;

  Future<void> _submit() async {
    final r = _ref.text.trim();
    if (r.length < 4) { toast(context, 'Enter the payment reference number.', error: true); return; }
    setState(() => _busy = true);
    try {
      await SellerController.submitCommission(r);
      _ref.clear();
      if (mounted) toast(context, 'Payment reported. UlamSave will verify it shortly.');
    } catch (e) {
      if (mounted) toast(context, authError(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _info(String t) => Container(width: double.infinity, margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFFFF3E6), borderRadius: BorderRadius.circular(10)), child: Text(t));

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Pay UlamSave')),
      body: DocsStream<OrderModel>(
        query: SellerController.shopOrders(widget.shopId),
        map: OrderModel.fromDoc,
        builder: (c, all) {
          final owed = Earnings(all.where((o) => o.orderStatus == kPickedUp && o.pickedUpAt != null && !o.pickedUpAt!.isBefore(monthStart(now)))).commission;
          return StreamBuilder<Doc>(
            stream: SellerController.settingsStream(),
            builder: (c, ss) {
              final st = (ss.data?.data()) ?? {};
              return StreamBuilder<Doc>(
                stream: SellerController.paymentStream(widget.shopId, now),
                builder: (c, ps) {
                  final pay = (ps.hasData && ps.data!.exists) ? PaymentModel.fromDoc(ps.data!) : null;
                  final locked = pay != null && pay.status != 'Rejected';
                  final qr = (st['gcashQrUrl'] ?? '') as String;
                  return ListView(padding: const EdgeInsets.all(16), children: [
                    Text('Billing period: ${DateFormat('MMMM yyyy').format(now)}', style: const TextStyle(color: Colors.grey)),
                    const Text('Commission owed', style: TextStyle(color: Colors.grey)),
                    Text(peso(owed), style: const TextStyle(color: kPrimary, fontSize: 34, fontWeight: FontWeight.bold)),
                    const Text('Due: end of the month', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    const SizedBox(height: 12),
                    if (qr.isNotEmpty) Center(child: AppImage(qr, height: 200)),
                    _info('GCash: ${st['gcashNumber'] ?? 'Not set yet'}'),
                    _info('Maya: ${st['mayaNumber'] ?? 'Not set yet'}'),
                    _info('Bank: ${st['bankDetails'] ?? 'Not set yet'}'),
                    if (pay != null)
                      AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [const Expanded(child: Text('Your submission', style: TextStyle(fontWeight: FontWeight.bold))), StatusChip(pay.status)]),
                        Text('${peso(pay.commissionAmount)} · Ref ${pay.referenceNumber}'),
                        if (pay.status == 'Rejected') Text('Rejected: ${pay.rejectionReason}. You may submit again.', style: const TextStyle(color: Colors.red)),
                      ])),
                    TextField(controller: _ref, enabled: !locked, decoration: const InputDecoration(labelText: 'Reference no.')),
                    const SizedBox(height: 12),
                    BusyButton("I've paid us", busy: _busy, onPressed: (locked || owed <= 0) ? null : _submit),
                    if (owed <= 0) const Center(child: Padding(padding: EdgeInsets.all(8), child: Text('Nothing to pay yet this month.', style: TextStyle(color: Colors.grey)))),
                  ]);
                },
              );
            },
          );
        },
      ),
    );
  }
}