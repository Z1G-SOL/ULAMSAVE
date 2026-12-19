import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../controllers/controllers.dart';
import '../../utils/utils.dart';
import '../widgets/common_widgets.dart';

final adminTab = ValueNotifier<int>(0);
final paymentFilter = ValueNotifier<int>(0); // 0 To Verify, 1 Received, 2 Unpaid

class AdminEntry extends StatelessWidget {
  const AdminEntry({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.watch<AuthController>();
    if (a.loading) return const Scaffold(body: Loading());
    return a.isAdmin ? const AdminShell() : const AdminLoginScreen();
  }
}

// A1 ---------------------------------------------------------------
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});
  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  bool _busy = false;

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      final cred = await AuthController.google();
      if (!mounted) return;
      if (cred != null) {
        final auth = context.read<AuthController>();
        await auth.refresh();
        if (!auth.isAdmin) {
          final uid = auth.user?.uid;
          await AuthController.signOut();
          if (mounted) toast(context, 'This Google account is not an authorized administrator.\nUID: $uid', error: true);
        }
      }
    } catch (e) {
      if (mounted) toast(context, authError(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('UlamSave Admin')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 40),
          const Icon(Icons.admin_panel_settings, size: 80, color: kPrimary),
          const SizedBox(height: 32),
          _busy
              ? const Loading()
              : ElevatedButton.icon(onPressed: _google, icon: const Icon(Icons.g_mobiledata, size: 30), label: const Text('CONTINUE WITH GOOGLE')),
          const Center(child: Padding(padding: EdgeInsets.all(12), child: Text('Approved administrators only', style: TextStyle(color: Colors.grey, fontSize: 12)))),
        ]),
      );
}

/// Streams every collection the admin tabs need and hands the lists to [builder].
class AdminData extends StatelessWidget {
  final Widget Function(BuildContext, List<ShopModel>, List<OrderModel>, List<PaymentModel>, List<LandmarkModel>) builder;
  const AdminData({super.key, required this.builder});
  @override
  Widget build(BuildContext context) => DocsStream<ShopModel>(
        query: AdminController.shops(), map: ShopModel.fromDoc,
        builder: (c, shops) => DocsStream<OrderModel>(
          query: AdminController.orders(), map: OrderModel.fromDoc,
          builder: (c, orders) => DocsStream<PaymentModel>(
            query: AdminController.payments(), map: PaymentModel.fromDoc,
            builder: (c, pays) => DocsStream<LandmarkModel>(
              query: AdminController.landmarks(), map: LandmarkModel.fromDoc,
              builder: (c, lms) => builder(c, shops, orders, pays, lms),
            ),
          ),
        ),
      );
}

/// Current-month commission per shop, from Picked Up viand lines only.
Map<String, double> monthCommission(List<OrderModel> orders) {
  final start = monthStart(DateTime.now());
  final m = <String, List<OrderModel>>{};
  for (final o in orders.where((o) => o.orderStatus == kPickedUp && o.pickedUpAt != null && !o.pickedUpAt!.isBefore(start))) {
    m.putIfAbsent(o.shopId, () => []).add(o);
  }
  return m.map((k, v) => MapEntry(k, Earnings(v).commission));
}

PaymentModel? paymentThisMonth(List<PaymentModel> pays, String shopId) {
  final id = AdminController.paymentId(shopId, DateTime.now());
  for (final p in pays) { if (p.id == id) return p; }
  return null;
}

class AdminShell extends StatelessWidget {
  const AdminShell({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: adminTab,
        builder: (c, i, _) => Scaffold(
          body: IndexedStack(index: i, children: const [DashboardTab(), ShopsTab(), PaymentsTab(), PlacesTab(), SetupTab()]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: i,
            onDestinationSelected: (v) => adminTab.value = v,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.dashboard), label: 'Home'),
              NavigationDestination(icon: Icon(Icons.storefront), label: 'Shops'),
              NavigationDestination(icon: Icon(Icons.payments), label: 'Payments'),
              NavigationDestination(icon: Icon(Icons.place), label: 'Places'),
              NavigationDestination(icon: Icon(Icons.settings), label: 'Setup'),
            ],
          ),
        ),
      );
}

// A2 ---------------------------------------------------------------
class DashboardTab extends StatelessWidget {
  const DashboardTab({super.key});
  Widget _row(String l, String v, {Color? color, bool bold = false, double indent = 0}) => Padding(
        padding: EdgeInsets.fromLTRB(indent, 4, 0, 4),
        child: Row(children: [Expanded(child: Text(l, style: TextStyle(color: color, fontWeight: bold ? FontWeight.bold : null))), Text(v, style: TextStyle(color: color, fontWeight: bold ? FontWeight.bold : null))]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Dashboard'), actions: const [Center(child: Text('This Month  ')), LogoutButton()]),
        body: AdminData(builder: (c, shops, orders, pays, _) {
          final now = DateTime.now();
          final start = monthStart(now);
          final picked = orders.where((o) => o.orderStatus == kPickedUp && o.pickedUpAt != null && !o.pickedUpAt!.isBefore(start)).toList();
          final comm = monthCommission(orders);
          final total = round2(comm.values.fold(0.0, (s, v) => s + v));
          final received = pays.where((p) => p.status == 'Received' && p.billingMonth == now.month && p.billingYear == now.year).fold(0.0, (s, p) => s + p.commissionAmount);
          final unpaidShops = comm.entries.where((e) => e.value > 0 && paymentThisMonth(pays, e.key)?.status != 'Received').length;
          final active = shops.where((s) => s.status == 'active').length;
          final toVerify = pays.where((p) => p.status == 'To Verify').length;
          return ListView(padding: const EdgeInsets.all(16), children: [
            AppCard(child: Column(children: [
              _row('Active carenderias', '$active'),
              _row('Viands picked up', '${picked.fold(0, (s, o) => s + o.viandQty)}'),
              const Divider(),
              _row('Commission earned', peso(total), bold: true),
              _row('Received', peso(received), color: kSuccess, indent: 14),
              _row('Still unpaid', peso((total - received).clamp(0, double.infinity)), color: Colors.red, indent: 14),
              const Divider(),
              _row('Carenderias unpaid', '$unpaidShops of ${comm.length}'),
            ])),
            OutlinedButton(onPressed: () { paymentFilter.value = 2; adminTab.value = 2; }, child: const Text('VIEW UNPAID')),
            const SizedBox(height: 10),
            Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFFFF3E6), borderRadius: BorderRadius.circular(10), border: Border.all(color: kPrimary)), child: Center(child: Text('$toVerify payment(s) to verify', style: const TextStyle(color: kPrimary, fontWeight: FontWeight.bold)))),
            const SizedBox(height: 10),
            BusyButton('Go to payments', onPressed: () { paymentFilter.value = 0; adminTab.value = 2; }),
          ]);
        }),
      );
}

// A3 ---------------------------------------------------------------
class ShopsTab extends StatefulWidget {
  const ShopsTab({super.key});
  @override
  State<ShopsTab> createState() => _ShopsTabState();
}

class _ShopsTabState extends State<ShopsTab> {
  String q = '';

  Future<void> _toggle(ShopModel s) async {
    final suspend = s.status == 'active';
    if (!await confirm(context, suspend ? 'Suspend shop' : 'Activate shop', '${suspend ? 'Suspend' : 'Activate'} ${s.name}?')) return;
    try { await AdminController.setShopStatus(s.id, suspend); }
    catch (e) { if (mounted) toast(context, authError(e), error: true); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Carenderias')),
        body: AdminData(builder: (c, shops, orders, pays, lms) {
          final comm = monthCommission(orders);
          final f = shops.where((s) => s.name.toLowerCase().contains(q.toLowerCase())).toList()..sort((a, b) => a.name.compareTo(b.name));
          String lmName(String id) => lms.where((l) => l.id == id).map((l) => l.name).firstOrNull ?? 'Unknown';
          return Column(children: [
            Padding(padding: const EdgeInsets.all(12), child: TextField(decoration: const InputDecoration(hintText: 'Search shop...', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => q = v))),
            Expanded(
              child: f.isEmpty
                  ? const EmptyState(Icons.storefront_outlined, 'No shops found.')
                  : ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                      for (final s in f)
                        AppCard(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold))), if (s.status != 'active') StatusChip(s.status)]),
                            Text('Near: ${lmName(s.landmarkId)}   Owes ${peso(paymentThisMonth(pays, s.id)?.status == 'Received' ? 0 : (comm[s.id] ?? 0))}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                              OutlinedButton(style: kSmallOutline, onPressed: () {
                                final mine = orders.where((o) => o.shopId == s.id);
                                showDialog(context: context, builder: (_) => AlertDialog(
                                  title: Text(s.name),
                                  content: Text('Landmark: ${lmName(s.landmarkId)}\nDirections: ${s.directions}\nHours: ${s.openHours}\nStatus: ${s.status}\n\nReservations: ${mine.length}\nPicked up: ${mine.where((o) => o.orderStatus == kPickedUp).length}\nCommission this month: ${peso(comm[s.id] ?? 0)}'),
                                  actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
                                ));
                              }, child: const Text('View')),
                              const SizedBox(width: 6),
                              s.status == 'active'
                                  ? OutlinedButton(style: kSmallOutline.copyWith(foregroundColor: const WidgetStatePropertyAll(Colors.red)), onPressed: () => _toggle(s), child: const Text('Suspend'))
                                  : ElevatedButton(style: kSmallBtn.copyWith(backgroundColor: const WidgetStatePropertyAll(kSuccess)), onPressed: () => _toggle(s), child: const Text('Activate')),
                            ]),
                          ]),
                        ),
                    ]),
            ),
          ]);
        }),
      );
}

// A4 ---------------------------------------------------------------
class PaymentsTab extends StatelessWidget {
  const PaymentsTab({super.key});

  Future<void> _receive(BuildContext c, PaymentModel p) async {
    if (!await confirm(c, 'Mark received', 'Confirm ${peso(p.commissionAmount)} from ${p.shopName} (Ref ${p.referenceNumber}) was received?')) return;
    try { await AdminController.markReceived(p.id); if (c.mounted) toast(c, 'Marked as received.'); }
    catch (e) { if (c.mounted) toast(c, authError(e), error: true); }
  }

  Future<void> _reject(BuildContext c, PaymentModel p) async {
    final ctl = TextEditingController();
    final reason = await showDialog<String>(
      context: c,
      builder: (_) => AlertDialog(
        title: const Text('Reject payment'),
        content: TextField(controller: ctl, decoration: const InputDecoration(labelText: 'Reason (required)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () { if (ctl.text.trim().isNotEmpty) Navigator.pop(c, ctl.text.trim()); }, child: const Text('Reject')),
        ],
      ),
    );
    if (reason == null) return;
    try { await AdminController.rejectPayment(p.id, reason); if (c.mounted) toast(c, 'Payment rejected. The seller can resubmit.'); }
    catch (e) { if (c.mounted) toast(c, authError(e), error: true); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Commission Payments')),
        body: ValueListenableBuilder<int>(
          valueListenable: paymentFilter,
          builder: (c, f, _) => AdminData(builder: (c, shops, orders, pays, _) {
            final comm = monthCommission(orders);
            final list = <Widget>[];
            if (f < 2) {
              final status = f == 0 ? 'To Verify' : 'Received';
              final items = pays.where((p) => p.status == status).toList()..sort((a, b) => (b.submittedAt ?? DateTime(2000)).compareTo(a.submittedAt ?? DateTime(2000)));
              for (final p in items) {
                list.add(AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Expanded(child: Text(p.shopName, style: const TextStyle(fontWeight: FontWeight.bold))), StatusChip(p.status)]),
                  Text('${peso(p.commissionAmount)} · ${p.billingMonth}/${p.billingYear} · rate ${p.commissionRate}%'),
                  Text('Ref ${p.referenceNumber} · ${fmtDateTime(p.submittedAt)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  if (status == 'To Verify')
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      ElevatedButton(style: kSmallBtn.copyWith(backgroundColor: const WidgetStatePropertyAll(kSuccess)), onPressed: () => _receive(context, p), child: const Text('Mark Received')),
                      const SizedBox(width: 6),
                      OutlinedButton(style: kSmallOutline.copyWith(foregroundColor: const WidgetStatePropertyAll(Colors.red)), onPressed: () => _reject(context, p), child: const Text('Reject')),
                    ]),
                ])));
              }
            } else {
              for (final s in shops) {
                final owed = comm[s.id] ?? 0;
                final p = paymentThisMonth(pays, s.id);
                if (owed <= 0 || p?.status == 'Received' || p?.status == 'To Verify') continue;
                list.add(AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold))), const StatusChip('Unpaid')]),
                  Text('Owes ${peso(owed)} this month'),
                  if (p?.status == 'Rejected') Text('Last payment rejected: ${p!.rejectionReason}', style: const TextStyle(color: Colors.red, fontSize: 12)),
                ])));
              }
            }
            return Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SegmentedButton<int>(
                  segments: const [ButtonSegment(value: 0, label: Text('To Verify')), ButtonSegment(value: 1, label: Text('Received')), ButtonSegment(value: 2, label: Text('Unpaid'))],
                  selected: {f},
                  onSelectionChanged: (s) => paymentFilter.value = s.first,
                ),
              ),
              Expanded(child: list.isEmpty ? const EmptyState(Icons.inbox_outlined, 'Nothing here.') : ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: list)),
            ]);
          }),
        ),
      );
}

// A5 ---------------------------------------------------------------
class PlacesTab extends StatefulWidget {
  const PlacesTab({super.key});
  @override
  State<PlacesTab> createState() => _PlacesTabState();
}

class _PlacesTabState extends State<PlacesTab> {
  String q = '';

  Future<void> _guard(Future<void> f, [String? ok]) async {
    try { await f; if (ok != null && mounted) toast(context, ok); } catch (e) { if (mounted) toast(context, authError(e), error: true); }
  }

  Future<void> _seed() async {
    const seed = [
      ['Davao City National High School', 'Schools'], ['Ateneo de Davao University', 'Schools'], ['University of Mindanao', 'Schools'],
      ['Davao City Hall', 'Government'], ['Hall of Justice', 'Government'],
      ['Southern Philippines Medical Center', 'Hospitals'], ['Davao Doctors Hospital', 'Hospitals'],
      ['Bankerohan Public Market', 'Markets/Others'],
    ];
    await _guard(AdminController.seedLandmarks(seed), 'Sample landmarks added.');
  }

  void _requests() => showModalBottomSheet(
        context: context,
        builder: (_) => DocsStream<Doc>(
          query: AdminController.pendingRequests(),
          map: (d) => d,
          builder: (c, reqs) => reqs.isEmpty
              ? const EmptyState(Icons.inbox_outlined, 'No pending requests.')
              : ListView(padding: const EdgeInsets.all(16), children: [
                  for (final r in reqs)
                    AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r['proposedLandmarkName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text('${r['city']} · ${r['category']}'),
                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        ElevatedButton(style: kSmallBtn, onPressed: () async {
                          await _guard(AdminController.approveRequest(r), 'Landmark approved and added.');
                        }, child: const Text('Approve')),
                        const SizedBox(width: 6),
                        OutlinedButton(style: kSmallOutline, onPressed: () => _guard(AdminController.rejectRequest(r)), child: const Text('Reject')),
                      ]),
                    ])),
                ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Landmarks')),
        body: AdminData(builder: (c, shops, _, __, lms) {
          final f = lms.where((l) => l.name.toLowerCase().contains(q.toLowerCase())).toList()..sort((a, b) => a.name.compareTo(b.name));
          return Column(children: [
            Padding(padding: const EdgeInsets.all(12), child: TextField(decoration: const InputDecoration(hintText: 'Search landmark...', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => q = v))),
            Expanded(
              child: ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                if (lms.isEmpty) OutlinedButton(onPressed: _seed, child: const Text('ADD SAMPLE DAVAO LANDMARKS')),
                for (final l in f)
                  AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text('${l.category} · ${l.city} · Shops: ${shops.where((s) => s.landmarkId == l.id).length}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      OutlinedButton(style: kSmallOutline, onPressed: () async {
                        final r = await showLandmarkDialog(context, l: l, title: 'Edit landmark');
                        if (r != null) _guard(AdminController.saveLandmark(l.id, r), 'Landmark updated.');
                      }, child: const Text('Edit')),
                      const SizedBox(width: 6),
                      OutlinedButton(style: kSmallOutline.copyWith(foregroundColor: const WidgetStatePropertyAll(Colors.red)), onPressed: () async {
                        if (shops.any((s) => s.landmarkId == l.id)) { toast(context, 'Cannot delete: shops are still attached to this landmark.', error: true); return; }
                        if (await confirm(context, 'Delete landmark', 'Delete ${l.name}?')) _guard(AdminController.deleteLandmark(l.id), 'Landmark deleted.');
                      }, child: const Text('Delete')),
                    ]),
                  ])),
                OutlinedButton(onPressed: () async {
                  final r = await showLandmarkDialog(context, title: 'Add landmark');
                  if (r != null) _guard(AdminController.saveLandmark(null, r), 'Landmark added.');
                }, child: const Text('+ ADD LANDMARK')),
                const SizedBox(height: 8),
                DocsStream<Doc>(
                  query: AdminController.pendingRequests(),
                  map: (d) => d,
                  builder: (c, r) => ListTile(tileColor: const Color(0xFFFFF3E6), title: Text('Requests (${r.length})', style: const TextStyle(color: kPrimary, fontWeight: FontWeight.bold)), trailing: ElevatedButton(style: kSmallBtn, onPressed: _requests, child: const Text('View'))),
                ),
                const SizedBox(height: 20),
              ]),
            ),
          ]);
        }),
      );
}

// A6 ---------------------------------------------------------------
class SetupTab extends StatefulWidget {
  const SetupTab({super.key});
  @override
  State<SetupTab> createState() => _SetupTabState();
}

class _SetupTabState extends State<SetupTab> {
  final _form = GlobalKey<FormState>();
  final _rate = TextEditingController(text: '2.3'), _gcash = TextEditingController(), _maya = TextEditingController(), _bank = TextEditingController();
  String _qrUrl = '';
  bool _busy = false, _loaded = false;

  @override
  void initState() {
    super.initState();
    AdminController.loadSettings().then((m) {
      if (!mounted) return;
      setState(() {
        _rate.text = '${m['commissionRate'] ?? 2.3}';
        _gcash.text = m['gcashNumber'] ?? '';
        _maya.text = m['mayaNumber'] ?? '';
        _bank.text = m['bankDetails'] ?? '';
        _qrUrl = m['gcashQrUrl'] ?? '';
        _loaded = true;
      });
    }).catchError((e) { if (mounted) setState(() => _loaded = true); });
  }

  Future<void> _uploadQr() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 450, imageQuality: 60);
    if (x == null) return;
    setState(() => _busy = true);
    try {
      final url = await AdminController.upload(File(x.path), 'settings/gcash_qr');
      setState(() => _qrUrl = url);
      if (mounted) toast(context, 'QR uploaded. Tap Save changes to apply.');
    } catch (e) { if (mounted) toast(context, authError(e), error: true); }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AdminController.saveSettings(rate: double.parse(_rate.text), gcash: _gcash.text.trim(), qrUrl: _qrUrl, maya: _maya.text.trim(), bank: _bank.text.trim());
      if (mounted) toast(context, 'Settings saved.');
    } catch (e) { if (mounted) toast(context, authError(e), error: true); }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: !_loaded
            ? const Loading()
            : Form(
                key: _form,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  TextFormField(controller: _rate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Commission (%)', helperText: 'Applies to new orders. Past orders keep the rate they were made with.'), validator: (v) { final d = double.tryParse(v ?? ''); return (d == null || d < 0 || d > 100) ? 'Enter a rate from 0 to 100' : null; }),
                  const SizedBox(height: 12),
                  const Text('Shown on sellers\' Pay Us tab:', style: TextStyle(color: Colors.grey)),
                  const SizedBox(height: 6),
                  TextFormField(controller: _gcash, decoration: const InputDecoration(labelText: 'GCash number'), validator: (v) => V.req(v, 'GCash number')),
                  OutlinedButton(onPressed: _busy ? null : _uploadQr, child: Text(_qrUrl.isEmpty ? 'UPLOAD GCASH QR' : 'CHANGE GCASH QR (uploaded)')),
                  const SizedBox(height: 10),
                  TextFormField(controller: _maya, decoration: const InputDecoration(labelText: 'Maya number')),
                  const SizedBox(height: 10),
                  TextFormField(controller: _bank, decoration: const InputDecoration(labelText: 'Bank details')),
                  const SizedBox(height: 16),
                  BusyButton('Save changes', busy: _busy, onPressed: _save),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red, side: const BorderSide(color: Colors.red)),
                    onPressed: () async { final nav = Navigator.of(context); await AuthController.signOut(); nav.pop(); },
                    child: const Text('LOG OUT'),
                  ),
                ]),
              ),
      );
}