import 'dart:async';
import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../controllers/controllers.dart';
import '../../utils/utils.dart';

class AppCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  const AppCard({super.key, required this.child, this.onTap});
  @override
  Widget build(BuildContext c) => Card(
        margin: const EdgeInsets.only(bottom: 10), color: Colors.white, elevation: 0, clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: kBorder)),
        child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(14), child: child)),
      );
}

class StatusChip extends StatelessWidget {
  final String label;
  final Color? color;
  const StatusChip(this.label, {super.key, this.color});
  @override
  Widget build(BuildContext c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: (color ?? statusColor(label)).withAlpha(30), borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: TextStyle(color: color ?? statusColor(label), fontSize: 11, fontWeight: FontWeight.w600)),
      );
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext c) => const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()));
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState(this.icon, this.text, {super.key});
  @override
  Widget build(BuildContext c) => Center(
        child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 48, color: Colors.black26), const SizedBox(height: 8), Text(text, textAlign: TextAlign.center, style: const TextStyle(color: kMuted)),
        ])),
      );
}

class ErrorView extends StatelessWidget {
  final String msg;
  const ErrorView(this.msg, {super.key});
  @override
  Widget build(BuildContext c) => EmptyState(Icons.error_outline, 'Something went wrong.\n$msg');
}

/// Real-time Firestore list with loading and error handling.
class DocsStream<T> extends StatelessWidget {
  final Query<Map<String, dynamic>> query;
  final T Function(Doc) map;
  final Widget Function(BuildContext, List<T>) builder;
  const DocsStream({super.key, required this.query, required this.map, required this.builder});
  @override
  Widget build(BuildContext c) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: query.snapshots(),
        builder: (c, s) {
          if (s.hasError) return ErrorView(authError(s.error!));
          if (!s.hasData) return const Loading();
          return builder(c, s.data!.docs.map(map).toList());
        },
      );
}

class BusyButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  const BusyButton(this.label, {super.key, this.onPressed, this.busy = false});
  @override
  Widget build(BuildContext c) => SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: busy ? null : onPressed,
          child: busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(label),
        ),
      );
}

class Countdown extends StatelessWidget {
  final DateTime to;
  const Countdown(this.to, {super.key});
  @override
  Widget build(BuildContext c) => StreamBuilder(
        stream: Stream.periodic(const Duration(seconds: 1)),
        builder: (_, __) {
          final d = to.difference(DateTime.now());
          if (d.isNegative) return const Text('Expiring...', style: TextStyle(color: Colors.red, fontSize: 12));
          final s = d.inSeconds;
          return Text('Auto-cancels in ${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}', style: const TextStyle(color: Color(0xFFF08C00), fontSize: 12));
        },
      );
}

class LogoutButton extends StatelessWidget {
  const LogoutButton({super.key});
  @override
  Widget build(BuildContext c) => IconButton(
        icon: const Icon(Icons.logout),
        tooltip: 'Log out',
        onPressed: () async {
          final nav = Navigator.of(c);
          await AuthController.signOut();
          nav.pop();
        },
      );
}

/// Name / city / category form used by admin (add/edit landmark) and sellers (request a landmark).
Future<Map<String, String>?> showLandmarkDialog(BuildContext c, {LandmarkModel? l, String title = 'Landmark'}) {
  final name = TextEditingController(text: l?.name), city = TextEditingController(text: l?.city ?? 'Davao City');
  var cat = l?.category ?? kCategories.first;
  final key = GlobalKey<FormState>();
  return showDialog<Map<String, String>>(
    context: c,
    builder: (_) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(title),
        content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Landmark name'), validator: (v) => V.req(v, 'Name')),
          const SizedBox(height: 8),
          TextFormField(controller: city, decoration: const InputDecoration(labelText: 'City'), validator: (v) => V.req(v, 'City')),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: cat, decoration: const InputDecoration(labelText: 'Category'),
            items: kCategories.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
            onChanged: (v) => set(() => cat = v!),
          ),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, {'name': name.text.trim(), 'city': city.text.trim(), 'category': cat}); }, child: const Text('Save')),
        ],
      ),
    ),
  );
}

/// Shows an image from a data URL (stored in Firestore) or a normal web URL.
class AppImage extends StatelessWidget {
  final String src;
  final double height;
  const AppImage(this.src, {super.key, required this.height});
  @override
  Widget build(BuildContext context) {
    const err = Text('The image could not be loaded.');
    if (src.startsWith('data:')) {
      try {
        return Image.memory(base64Decode(src.substring(src.indexOf(',') + 1)), height: height, errorBuilder: (_, __, ___) => err);
      } catch (_) { return err; }
    }
    return CachedNetworkImage(imageUrl: src, height: height, placeholder: (_, __) => const Loading(), errorWidget: (_, __, ___) => err);
  }
}