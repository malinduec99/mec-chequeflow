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
    required String storeId,
    required String email,
    required String password,
  }) async {
    final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    String resolvedStoreId = storeId.trim();
    String storeName = resolvedStoreId;

    if (resolvedStoreId.isEmpty) {
      final snap = await FirebaseFirestore.instance
          .collection('stores')
          .where('ownerEmail', isEqualTo: email.trim())
          .limit(1)
          .get();
      if (snap.docs.isEmpty) {
        throw Exception('No MECPOS store found for this email. Please enter your Store ID.');
      }
      final data = snap.docs.first.data();
      resolvedStoreId = (data['slug'] ?? snap.docs.first.id).toString();
      storeName = (data['name'] ?? resolvedStoreId).toString();
    }

    return AppSession(
      uid: cred.user?.uid ?? '',
      mode: 'mecpos',
      workspaceId: resolvedStoreId,
      businessName: 'MECPOS ($storeName)',
      email: cred.user?.email ?? email.trim(),
      currency: 'LKR',
    );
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
