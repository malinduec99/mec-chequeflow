import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSession {
  final String uid;
  final String mode; // 'demo' | 'universal' | 'mecpos'
  final String workspaceId;
  final String businessName;
  final String email;
  final String currency;

  const AppSession({
    this.uid = '',
    required this.mode,
    required this.workspaceId,
    required this.businessName,
    required this.email,
    this.currency = 'LKR',
  });

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'mode': mode,
        'workspaceId': workspaceId,
        'businessName': businessName,
        'email': email,
        'currency': currency,
      };

  factory AppSession.fromJson(Map<String, dynamic> j) => AppSession(
        uid: (j['uid'] ?? '').toString(),
        mode: (j['mode'] ?? 'universal').toString(),
        workspaceId: (j['workspaceId'] ?? 'default').toString(),
        businessName: (j['businessName'] ?? 'Business').toString(),
        email: (j['email'] ?? '').toString(),
        currency: (j['currency'] ?? 'LKR').toString(),
      );
}

class ChequeService {
  static const String _demoKey = 'mec_chequeflow_android_demo_v1';

  static String todayStr() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  static String addDaysStr(int days) =>
      DateFormat('yyyy-MM-dd').format(DateTime.now().add(Duration(days: days)));

  static String fmtMoney(num value, [String currency = 'LKR']) {
    final f = NumberFormat('#,##0.00', 'en_US');
    return '$currency ${f.format(value)}';
  }

  static CollectionReference<Map<String, dynamic>> col(
    String workspaceId,
    String name,
  ) {
    return FirebaseFirestore.instance
        .collection('stores')
        .doc(workspaceId.trim().isEmpty ? 'default' : workspaceId.trim())
        .collection(name);
  }

  static Future<AppSession> signInMecpos({
    required String usernameOrEmail,
    required String password,
  }) async {
    final userInput = usernameOrEmail.trim().toLowerCase();
    final passInput = password;
    if (userInput.isEmpty || passInput.isEmpty) {
      throw Exception('Please enter Username and Password');
    }

    final db = FirebaseFirestore.instance;
    Map<String, dynamic>? matchedStaff;

    // 1. Check root `employees` by username or email (same as MECPOS auth.js)
    final rootByUser = await db
        .collection('employees')
        .where('username', isEqualTo: userInput)
        .limit(1)
        .get();
    if (rootByUser.docs.isNotEmpty) {
      final d = rootByUser.docs.first.data();
      if ((d['password'] ?? '').toString().trim() == passInput) {
        matchedStaff = {...d, 'docId': rootByUser.docs.first.id};
      }
    }

    if (matchedStaff == null) {
      final rootByEmail = await db
          .collection('employees')
          .where('email', isEqualTo: userInput)
          .limit(1)
          .get();
      if (rootByEmail.docs.isNotEmpty) {
        final d = rootByEmail.docs.first.data();
        if ((d['password'] ?? '').toString().trim() == passInput) {
          matchedStaff = {...d, 'docId': rootByEmail.docs.first.id};
        }
      }
    }

    // 2. Check across all stores `collectionGroup('employees')`
    if (matchedStaff == null) {
      try {
        final cgUser = await db
            .collectionGroup('employees')
            .where('username', isEqualTo: userInput)
            .limit(5)
            .get();
        for (final doc in cgUser.docs) {
          final d = doc.data();
          if ((d['password'] ?? '').toString().trim() == passInput) {
            final storeIdFromPath = doc.reference.parent.parent?.id ?? 'default';
            matchedStaff = {
              ...d,
              'docId': doc.id,
              'storeId': (d['storeId'] ?? '').toString().isNotEmpty
                  ? d['storeId']
                  : storeIdFromPath,
            };
            break;
          }
        }
      } catch (_) {}
    }

    if (matchedStaff == null) {
      try {
        final cgEmail = await db
            .collectionGroup('employees')
            .where('email', isEqualTo: userInput)
            .limit(5)
            .get();
        for (final doc in cgEmail.docs) {
          final d = doc.data();
          if ((d['password'] ?? '').toString().trim() == passInput) {
            final storeIdFromPath = doc.reference.parent.parent?.id ?? 'default';
            matchedStaff = {
              ...d,
              'docId': doc.id,
              'storeId': (d['storeId'] ?? '').toString().isNotEmpty
                  ? d['storeId']
                  : storeIdFromPath,
            };
            break;
          }
        }
      } catch (_) {}
    }

    if (matchedStaff != null) {
      if ((matchedStaff['role_access'] ?? '') == 'none') {
        throw Exception('This merchant/staff account is disabled.');
      }
      final storeId = (matchedStaff['storeId'] ?? 'default').toString().trim();
      final displayName = (matchedStaff['storeName'] ??
              matchedStaff['branchName'] ??
              matchedStaff['name'] ??
              storeId)
          .toString();
      return AppSession(
        uid: (matchedStaff['docId'] ?? userInput).toString(),
        mode: 'mecpos',
        workspaceId: storeId.isEmpty ? 'default' : storeId,
        businessName: 'MECPOS ($displayName)',
        email: (matchedStaff['email'] ?? userInput).toString(),
        currency: 'LKR',
      );
    }

    // 3. Fallback: Firebase Auth email + stores lookup
    final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: usernameOrEmail.trim(),
      password: passInput,
    );
    final snap = await db
        .collection('stores')
        .where('ownerEmail', isEqualTo: usernameOrEmail.trim())
        .limit(1)
        .get();
    final resolvedStoreId = snap.docs.isNotEmpty
        ? (snap.docs.first.data()['slug'] ?? snap.docs.first.id).toString()
        : 'default';
    final storeName = snap.docs.isNotEmpty
        ? (snap.docs.first.data()['name'] ?? resolvedStoreId).toString()
        : resolvedStoreId;

    return AppSession(
      uid: cred.user?.uid ?? '',
      mode: 'mecpos',
      workspaceId: resolvedStoreId,
      businessName: 'MECPOS ($storeName)',
      email: cred.user?.email ?? usernameOrEmail.trim(),
      currency: 'LKR',
    );
  }

  // ─── Session, PIN & Biometrics Persistence ──────────────────
  static const String _sessionKey = 'mec_cf_saved_session_v1';
  static const String _pinKey = 'mec_cf_user_pin_v1';
  static const String _bioKey = 'mec_cf_bio_enabled_v1';

  static Future<void> saveSession(AppSession s) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(s.toJson()));
  }

  static Future<AppSession?> loadSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return AppSession.fromJson(Map<String, dynamic>.from(jsonDecode(raw)));
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }

  static Future<void> savePin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinKey, pin);
  }

  static Future<String?> getSavedPin() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_pinKey);
  }

  static Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_bioKey, enabled);
  }

  static Future<bool> isBiometricEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_bioKey) ?? false;
  }

  static Future<AppSession> signInOrRegisterUniversal({
    required bool isRegister,
    required String email,
    required String password,
    String businessName = '',
    String currency = 'LKR',
  }) async {
    UserCredential cred;
    if (isRegister) {
      cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final uid = cred.user!.uid;
      final workspaceId = 'univ_${uid.substring(0, 12)}';
      await FirebaseFirestore.instance
          .collection('universal_cheque_users')
          .doc(uid)
          .set({
        'uid': uid,
        'workspaceId': workspaceId,
        'businessName': businessName.trim(),
        'email': cred.user?.email ?? email.trim(),
        'currency': currency,
        'accountMode': 'universal',
        'tier': 'free',
        'createdAt': FieldValue.serverTimestamp(),
      });
      return AppSession(
        uid: uid,
        mode: 'universal',
        workspaceId: workspaceId,
        businessName: businessName.trim(),
        email: cred.user?.email ?? email.trim(),
        currency: currency,
      );
    } else {
      cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final uid = cred.user!.uid;
      final doc = await FirebaseFirestore.instance
          .collection('universal_cheque_users')
          .doc(uid)
          .get();
      if (doc.exists) {
        final d = doc.data()!;
        return AppSession(
          uid: uid,
          mode: 'universal',
          workspaceId: d['workspaceId'] ?? 'univ_${uid.substring(0, 12)}',
          businessName: d['businessName'] ?? 'Universal Account',
          email: d['email'] ?? email.trim(),
          currency: d['currency'] ?? 'LKR',
        );
      }
      final workspaceId = 'univ_${uid.substring(0, 12)}';
      return AppSession(
        uid: uid,
        mode: 'universal',
        workspaceId: workspaceId,
        businessName: email.split('@').first,
        email: cred.user?.email ?? email.trim(),
        currency: 'LKR',
      );
    }
  }

  static Map<String, dynamic> _initialDemoData() {
    final today = todayStr();
    return {
      'bank_accounts': [
        {
          'docId': 'demo_acc_1',
          'bankName': 'Commercial Bank',
          'branch': 'Colombo Fort',
          'accountNo': '1004589201',
          'holderName': 'Main Operations',
          'accountType': 'Current',
          'balance': 1450000.0,
          'isChequeDefault': true,
        },
        {
          'docId': 'demo_acc_2',
          'bankName': 'Sampath Bank',
          'branch': 'Kandy City',
          'accountNo': '002910048821',
          'holderName': 'Supplier A/C',
          'accountType': 'Current',
          'balance': 685000.0,
          'isChequeDefault': false,
        },
      ],
      'suppliers': [
        {
          'docId': 'demo_sup_1',
          'name': 'Lanka Distributors (Pvt) Ltd',
          'phone': '077-4521890',
        },
        {
          'docId': 'demo_sup_2',
          'name': 'Atlas Stationery & Paper Co.',
          'phone': '011-2698541',
        },
      ],
      'cheques': [
        {
          'docId': 'demo_chq_1',
          'direction': 'Issued',
          'chequeNumber': '482910',
          'chequeDate': today,
          'issueDate': addDaysStr(-14),
          'amount': 185000.0,
          'partyName': 'Lanka Distributors (Pvt) Ltd',
          'invoiceNo': 'INV-2026-0891',
          'bankAccountId': 'demo_acc_1',
          'bankName': 'Commercial Bank',
          'accountNo': '1004589201',
          'status': 'Pending',
          'crossed': true,
          'notes': 'Monthly stock settlement',
        },
        {
          'docId': 'demo_chq_2',
          'direction': 'Issued',
          'chequeNumber': '482914',
          'chequeDate': addDaysStr(3),
          'issueDate': addDaysStr(-7),
          'amount': 94500.0,
          'partyName': 'Atlas Stationery & Paper Co.',
          'invoiceNo': 'ATL-9942',
          'bankAccountId': 'demo_acc_2',
          'bankName': 'Sampath Bank',
          'accountNo': '002910048821',
          'status': 'Pending',
          'crossed': true,
          'notes': 'Stationery batch',
        },
        {
          'docId': 'demo_chq_3',
          'direction': 'Received',
          'chequeNumber': '771023',
          'chequeDate': today,
          'issueDate': addDaysStr(-5),
          'amount': 120000.0,
          'partyName': 'Kandy Supermart',
          'invoiceNo': 'POS-4410',
          'bankAccountId': 'demo_acc_1',
          'bankName': 'Commercial Bank',
          'accountNo': '1004589201',
          'status': 'Deposited',
          'crossed': true,
          'notes': 'Customer credit settlement',
        },
      ],
      'bank_transactions': [
        {
          'docId': 'demo_tx_1',
          'accountId': 'demo_acc_1',
          'bankName': 'Commercial Bank',
          'accountNo': '1004589201',
          'type': 'Credit',
          'amount': 450000.0,
          'description': 'Daily Cash Deposit',
          'referenceNo': 'DEP-1120',
          'source': 'Deposit',
          'date': addDaysStr(-2),
        },
      ],
    };
  }

  static Future<Map<String, dynamic>> loadDemoData() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_demoKey);
    if (raw != null) {
      return Map<String, dynamic>.from(jsonDecode(raw));
    }
    final init = _initialDemoData();
    await prefs.setString(_demoKey, jsonEncode(init));
    return init;
  }

  static Future<void> saveDemoData(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_demoKey, jsonEncode(data));
  }
}
