import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'controllers/controllers.dart';
import 'views/customer/customer_screens.dart';
import 'utils/utils.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Object? initError;
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    initError = e;
  }
  if (initError != null) {
    runApp(MaterialApp(
      theme: appTheme(),
      home: Scaffold(
        appBar: AppBar(title: const Text('UlamSave')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Firebase is not connected yet.\n\nRun "flutterfire configure" in the project folder, then restart the app.\n\nDetails: $initError'),
        ),
      ),
    ));
    return;
  }
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthController()),
      ChangeNotifierProvider(create: (_) => CartController()),
    ],
    child: MaterialApp(
      title: 'UlamSave',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      home: const CustomerShell(),
    ),
  ));
}
