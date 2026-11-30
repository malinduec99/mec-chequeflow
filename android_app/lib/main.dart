import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'app_config.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'services/cheque_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: "AIzaSyCFGweYcgmcfP5zS6M1ytOfKYKUbHfsols",
      appId: "1:721921338336:web:bcd6215a75b163145cd985",
      messagingSenderId: "721921338336",
      projectId: "mec-book-shop",
      authDomain: "mec-book-shop.firebaseapp.com",
      databaseURL: "https://mec-book-shop-default-rtdb.asia-southeast1.firebasedatabase.app",
      storageBucket: "mec-book-shop.firebasestorage.app",
    ),
  );
  runApp(const ChequeFlowApp());
}

class ChequeFlowApp extends StatefulWidget {
  const ChequeFlowApp({super.key});

  @override
  State<ChequeFlowApp> createState() => _ChequeFlowAppState();
}

class _ChequeFlowAppState extends State<ChequeFlowApp> {
  AppSession? _session;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appTitle,
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0B1120),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6366F1),
          secondary: Color(0xFF10B981),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF0B1120),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Colors.white12),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Colors.white12),
          ),
        ),
      ),
      home: _session == null
          ? AuthScreen(onAuthenticated: (s) => setState(() => _session = s))
          : HomeScreen(
              session: _session!,
              onSignOut: () => setState(() => _session = null),
            ),
    );
  }
}
