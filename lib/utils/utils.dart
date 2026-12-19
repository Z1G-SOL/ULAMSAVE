import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const kPrimary = Color(0xFFE64A00);
const kBg = Color(0xFFFAFAFA);
const kText = Color(0xFF171717);
const kBorder = Color(0xFFEAEAEA);
const kMuted = Color(0xFF737373);
const kSuccess = Color(0xFF2E9D50);
const kCategories = ['Schools', 'Government', 'Hospitals', 'Markets/Others'];
const kPending = 'Pending', kPaid = 'Paid', kPickedUp = 'Picked Up', kCancelled = 'Cancelled';

final kSmallBtn = ElevatedButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14));
final kSmallOutline = OutlinedButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14));

ThemeData appTheme() {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  final field = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kBorder));
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: kPrimary, surface: Colors.white).copyWith(primary: kPrimary),
    scaffoldBackgroundColor: kBg,
    dividerTheme: const DividerThemeData(color: kBorder, thickness: 1, space: 1),
    textTheme: ThemeData.light().textTheme.apply(bodyColor: kText, displayColor: kText),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white, foregroundColor: kText, elevation: 0, scrolledUnderElevation: 0.5,
      surfaceTintColor: Colors.transparent, centerTitle: false,
      titleTextStyle: TextStyle(color: kText, fontSize: 18, fontWeight: FontWeight.w600),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: Colors.white, border: field, enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: const BorderSide(color: kPrimary, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(backgroundColor: kPrimary, foregroundColor: Colors.white, elevation: 0, minimumSize: const Size(64, 48), shape: shape, textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(foregroundColor: kText, side: const BorderSide(color: kBorder), minimumSize: const Size(64, 48), shape: shape, textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: kPrimary)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(elevation: 1, shape: shape),
    dialogTheme: DialogThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16)))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: shape),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white, surfaceTintColor: Colors.transparent, elevation: 0, height: 64,
      indicatorColor: kPrimary.withAlpha(28),
      labelTextStyle: WidgetStatePropertyAll(const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
    ),
  );
}

class V {
  static String? req(String? v, [String f = 'This field']) => (v == null || v.trim().isEmpty) ? '$f is required' : null;
  static String? phone(String? v) => RegExp(r'^(09|\+639)\d{9}$').hasMatch((v ?? '').replaceAll(RegExp(r'[\s-]'), '')) ? null : 'Enter a valid mobile number (09XXXXXXXXX)';
  static String? pin(String? v) => RegExp(r'^\d{6}$').hasMatch(v ?? '') ? null : 'PIN must be 6 digits';
  static String? price(String? v) {
    final p = double.tryParse(v ?? '');
    return (p == null || p <= 0) ? 'Enter a price above 0' : null;
  }
  static String? servings(String? v) {
    final s = int.tryParse(v ?? '');
    return (s == null || s < 0) ? 'Enter a whole number (0 or more)' : null;
  }
  static String? hours(String? v) => RegExp(r'^\s*\d{1,2}(:\d{2})?\s*[AaPp][Mm]\s*-\s*\d{1,2}(:\d{2})?\s*[AaPp][Mm]\s*$').hasMatch(v ?? '') ? null : 'Use the format 7:00 AM - 7:00 PM';
}

String normalizePhone(String p) => p.replaceAll(RegExp(r'[\s-]'), '').replaceFirst('+63', '0');
String peso(num v) => NumberFormat.currency(symbol: '₱', decimalDigits: v % 1 == 0 ? 0 : 2).format(v);
String fmtDateTime(DateTime? d) => d == null ? '-' : DateFormat('MMM d, h:mm a').format(d);
String fmtTime(DateTime? d) => d == null ? '-' : DateFormat('h:mm a').format(d);
String monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
DateTime monthStart(DateTime d) => DateTime(d.year, d.month);
double round2(double v) => (v * 100).roundToDouble() / 100;

bool isOpenNow(String hours) {
  final m = RegExp(r'(\d{1,2})(?::(\d{2}))?\s*([AaPp])[Mm]\s*-\s*(\d{1,2})(?::(\d{2}))?\s*([AaPp])[Mm]').firstMatch(hours);
  if (m == null) return true;
  int mins(String h, String? mi, String ap) {
    var hh = int.parse(h) % 12;
    if (ap.toLowerCase() == 'p') hh += 12;
    return hh * 60 + int.parse(mi ?? '0');
  }
  final a = mins(m[1]!, m[2], m[3]!), b = mins(m[4]!, m[5], m[6]!);
  final now = DateTime.now();
  final n = now.hour * 60 + now.minute;
  return a <= b ? (n >= a && n <= b) : (n >= a || n <= b);
}

Color statusColor(String s) {
  switch (s) {
    case kPaid: case 'Received': case 'Verified': case 'Approved': case 'active': return kSuccess;
    case kPickedUp: return const Color(0xFF1E7BD8);
    case kPending: case 'To Verify': return const Color(0xFFF08C00);
    case 'Rejected': case 'suspended': return Colors.red;
    default: return Colors.grey;
  }
}

class AppException implements Exception {
  final String message;
  AppException(this.message);
  @override
  String toString() => message;
}

String authError(Object e) {
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'invalid-credential': case 'wrong-password': case 'user-not-found': return 'Wrong phone number/email or PIN/password.';
      case 'email-already-in-use': return 'This phone number is already registered. Please log in.';
      case 'network-request-failed': return 'No internet connection.';
      case 'operation-not-allowed': return 'This sign-in method is not enabled in Firebase Authentication.';
      default: return e.message ?? e.code;
    }
  }
  if (e is AppException) return e.message;
  if (e is FirebaseException) return e.code == 'permission-denied' ? 'You do not have permission to do that.' : (e.message ?? e.code);
  return e.toString();
}

void toast(BuildContext c, String m, {bool error = false}) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? Colors.red[700] : kText));
}

Future<bool> confirm(BuildContext c, String title, String msg) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (d) => AlertDialog(title: Text(title), content: Text(msg), actions: [
      TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('No')),
      TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Yes')),
    ]),
  );
  return r ?? false;
}

/// Parses "7:00 AM - 7:00 PM" into [openMinutes, closeMinutes] since midnight, or null.
List<int>? parseHours(String h) {
  final m = RegExp(r'(\d{1,2})(?::(\d{2}))?\s*([AaPp])[Mm]\s*-\s*(\d{1,2})(?::(\d{2}))?\s*([AaPp])[Mm]').firstMatch(h);
  if (m == null) return null;
  int mins(String hh, String? mm, String ap) => ((int.parse(hh) % 12) + (ap.toLowerCase() == 'p' ? 12 : 0)) * 60 + int.parse(mm ?? '0');
  return [mins(m[1]!, m[2], m[3]!), mins(m[4]!, m[5], m[6]!)];
}

bool isWithinHours(DateTime t, List<int> h) {
  final x = t.hour * 60 + t.minute;
  return h[0] <= h[1] ? (x >= h[0] && x <= h[1]) : (x >= h[0] || x <= h[1]);
}