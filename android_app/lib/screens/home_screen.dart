import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_config.dart';
import '../services/cheque_service.dart';
import '../services/update_service.dart';
import 'upgrade_pro_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppSession session;
  final VoidCallback onSignOut;

  const HomeScreen({
    super.key,
    required this.session,
    required this.onSignOut,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tabIndex = 0;
  String _search = '';
  String _statusFilter = 'All';

  List<Map<String, dynamic>> _bankAccounts = [];
  List<Map<String, dynamic>> _transactions = [];
  List<Map<String, dynamic>> _suppliers = [];
  List<Map<String, dynamic>> _cheques = [];
  List<Map<String, dynamic>> _supplierInvoices = [];

  final List<StreamSubscription> _subs = [];

  @override
  void initState() {
    super.initState();
    _initData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) UpdateService.checkForUpdate(context);
    });
  }

  Future<void> _initData() async {
    if (widget.session.mode == 'demo') {
      final d = await ChequeService.loadDemoData();
      if (!mounted) return;
      setState(() {
        _bankAccounts = List<Map<String, dynamic>>.from(d['bank_accounts'] ?? []);
        _transactions = List<Map<String, dynamic>>.from(d['bank_transactions'] ?? []);
        _suppliers = List<Map<String, dynamic>>.from(d['suppliers'] ?? []);
        _cheques = List<Map<String, dynamic>>.from(d['cheques'] ?? []);
      });
      return;
    }

    final sid = widget.session.workspaceId;
    if (widget.session.uid.isNotEmpty) {
      _subs.add(
        FirebaseFirestore.instance
            .collection('universal_cheque_users')
            .doc(widget.session.uid)
            .snapshots()
            .listen((snap) {
          if (!mounted || !snap.exists) return;
          final tier = (snap.data()?['tier'] ?? 'free').toString().toLowerCase();
          final unlocked = tier == 'pro';
          if (unlocked != AppConfig.runtimeProUnlocked) {
            setState(() => AppConfig.runtimeProUnlocked = unlocked);
            if (unlocked) {
              _toast('MEC ChequeFlow Pro Activated! All features unlocked.');
            }
          }
        }),
      );
    }
    _subs.add(
      ChequeService.col(sid, 'bank_accounts').snapshots().listen((snap) {
        if (!mounted) return;
        setState(() {
          _bankAccounts = snap.docs.map((d) => {...d.data(), 'docId': d.id}).toList();
        });
      }),
    );
    _subs.add(
      ChequeService.col(sid, 'bank_transactions').snapshots().listen((snap) {
        if (!mounted) return;
        final list = snap.docs.map((d) => {...d.data(), 'docId': d.id}).toList();
        list.sort((a, b) => (b['date'] ?? '').toString().compareTo((a['date'] ?? '').toString()));
        setState(() => _transactions = list);
      }),
    );
    _subs.add(
      ChequeService.col(sid, 'suppliers').snapshots().listen((snap) {
        if (!mounted) return;
        setState(() {
          _suppliers = snap.docs.map((d) => {...d.data(), 'docId': d.id}).toList();
        });
      }),
    );
    _subs.add(
      ChequeService.col(sid, 'cheques').snapshots().listen((snap) {
        if (!mounted) return;
        setState(() {
          _cheques = snap.docs
              .map((d) => {...d.data(), 'docId': d.id, 'sourceCollection': 'cheques'})
              .toList();
        });
      }),
    );

    // PRO ONLY: Sync MECPOS supplierInvoices directly
    if (AppConfig.allowMecposSync) {
      _subs.add(
        ChequeService.col(sid, 'supplierInvoices').snapshots().listen((snap) {
          if (!mounted) return;
          setState(() {
            _supplierInvoices = snap.docs.map((d) => {...d.data(), 'docId': d.id}).toList();
          });
        }),
      );
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  List<Map<String, dynamic>> get _allCheques {
    final linkedIds = _cheques.map((c) => c['linkedSupplierInvoiceId']).whereType<String>().toSet();
    final invCheques = <Map<String, dynamic>>[];

    if (AppConfig.allowMecposSync) {
      for (final inv in _supplierInvoices) {
        if (linkedIds.contains(inv['docId'])) continue;
        final pm = (inv['paymentMethod'] ?? '').toString().toLowerCase();
        if (pm == 'cheque' || inv['chequeDate'] != null || inv['chequeNumber'] != null) {
          final invStatus = (inv['status'] ?? '').toString().toLowerCase();
          invCheques.add({
            'docId': inv['docId'],
            'sourceCollection': 'supplierInvoices',
            'direction': 'Issued',
            'chequeNumber': inv['chequeNumber'] ?? inv['chequeNo'] ?? 'N/A',
            'chequeDate': (inv['chequeDate'] ?? '').toString().split('T').first,
            'issueDate': (inv['invoiceDate'] ?? '').toString().split('T').first,
            'amount': (inv['totalAmount'] ?? inv['grandTotal'] ?? inv['amount'] ?? 0).toDouble(),
            'partyName': inv['supplierName'] ?? inv['supplier'] ?? 'Supplier',
            'invoiceNo': inv['invoiceNo'] ?? inv['billNo'] ?? '',
            'bankAccountId': inv['bankAccountId'] ?? '',
            'bankName': inv['bankName'] ?? '',
            'status': inv['chequeStatus'] ??
                ((invStatus == 'paid' || invStatus == 'settled') ? 'Cleared' : 'Pending'),
            'notes': inv['notes'] ?? 'Synced from MECPOS',
          });
        }
      }
    }

    final merged = [..._cheques, ...invCheques];
    merged.sort((a, b) {
      final sA = (a['status'] ?? 'pending').toString().toLowerCase();
      final sB = (b['status'] ?? 'pending').toString().toLowerCase();
      final pA = (sA == 'pending' || sA == 'deposited') ? 0 : 1;
      final pB = (sB == 'pending' || sB == 'deposited') ? 0 : 1;
      if (pA != pB) return pA.compareTo(pB);

      final dA = (a['chequeDate'] ?? '').toString().trim();
      final dB = (b['chequeDate'] ?? '').toString().trim();
      if (pA == 0) {
        // Pending/Payable: earliest date first (empty dates at end of pending)
        final kA = dA.isEmpty ? '9999-99-99' : dA;
        final kB = dB.isEmpty ? '9999-99-99' : dB;
        return kA.compareTo(kB);
      } else {
        // Cleared/Completed: newest date first
        return dB.compareTo(dA);
      }
    });
    return merged;
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? const Color(0xFF9F1239) : const Color(0xFF065F46),
      ),
    );
  }

  Future<void> _saveDemo() async {
    await ChequeService.saveDemoData({
      'bank_accounts': _bankAccounts,
      'bank_transactions': _transactions,
      'suppliers': _suppliers,
      'cheques': _cheques,
    });
  }

  Future<void> _updateChequeStatus(Map<String, dynamic> c, String newStatus) async {
    final prevStatus = (c['status'] ?? 'Pending').toString();
    final amt = ((c['amount'] ?? 0) as num).toDouble();
    final isIssued = (c['direction'] ?? 'Issued') == 'Issued';

    Map<String, dynamic>? bankAcc;
    for (final a in _bankAccounts) {
      if (a['docId'] == c['bankAccountId']) {
        bankAcc = a;
        break;
      }
    }
    bankAcc ??= _bankAccounts.isNotEmpty ? _bankAccounts.first : null;

    if (newStatus == 'Cleared' && bankAcc == null) {
      _toast('Please add a Bank Account first', error: true);
      return;
    }

    if (widget.session.mode == 'demo') {
      setState(() {
        c['status'] = newStatus;
        if (newStatus == 'Cleared' && prevStatus != 'Cleared' && bankAcc != null) {
          final delta = isIssued ? -amt : amt;
          bankAcc['balance'] = ((bankAcc['balance'] ?? 0) as num).toDouble() + delta;
          _transactions.insert(0, {
            'docId': 'tx_${DateTime.now().millisecondsSinceEpoch}',
            'accountId': bankAcc['docId'],
            'bankName': bankAcc['bankName'],
            'accountNo': bankAcc['accountNo'],
            'type': isIssued ? 'Debit' : 'Credit',
            'amount': amt,
            'description': 'Cheque #${c['chequeNumber']} Cleared — ${c['partyName']}',
            'referenceNo': c['chequeNumber'],
            'source': 'Cheque',
            'date': ChequeService.todayStr(),
          });
        } else if (AppConfig.allowBounceAutoReversal &&
            prevStatus == 'Cleared' &&
            newStatus == 'Bounced' &&
            bankAcc != null) {
          final rev = isIssued ? amt : -amt;
          bankAcc['balance'] = ((bankAcc['balance'] ?? 0) as num).toDouble() + rev;
          _transactions.insert(0, {
            'docId': 'tx_${DateTime.now().millisecondsSinceEpoch}',
            'accountId': bankAcc['docId'],
            'bankName': bankAcc['bankName'],
            'accountNo': bankAcc['accountNo'],
            'type': isIssued ? 'Credit' : 'Debit',
            'amount': amt,
            'description': 'Cheque #${c['chequeNumber']} Bounced Reversal',
            'referenceNo': c['chequeNumber'],
            'source': 'Cheque Reversal',
            'date': ChequeService.todayStr(),
          });
        }
      });
      await _saveDemo();
      _toast('Cheque #${c['chequeNumber']} marked $newStatus');
      return;
    }

    final sid = widget.session.workspaceId;
    if (widget.session.uid.isNotEmpty) {
      _subs.add(
        FirebaseFirestore.instance
            .collection('universal_cheque_users')
            .doc(widget.session.uid)
            .snapshots()
            .listen((snap) {
          if (!mounted || !snap.exists) return;
          final tier = (snap.data()?['tier'] ?? 'free').toString().toLowerCase();
          final unlocked = tier == 'pro';
          if (unlocked != AppConfig.runtimeProUnlocked) {
            setState(() => AppConfig.runtimeProUnlocked = unlocked);
            if (unlocked) {
              _toast('MEC ChequeFlow Pro Activated! All features unlocked.');
            }
          }
        }),
      );
    }
    if (c['sourceCollection'] == 'supplierInvoices') {
      await ChequeService.col(sid, 'supplierInvoices').doc(c['docId']).update({
        'chequeStatus': newStatus,
        'status': newStatus == 'Cleared' ? 'Paid' : newStatus,
      });
    } else {
      await ChequeService.col(sid, 'cheques').doc(c['docId']).update({
        'status': newStatus,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    if (newStatus == 'Cleared' && prevStatus != 'Cleared' && bankAcc != null && amt > 0) {
      final delta = isIssued ? -amt : amt;
      await ChequeService.col(sid, 'bank_accounts').doc(bankAcc['docId']).update({
        'balance': FieldValue.increment(delta),
        'lastTransactionAt': FieldValue.serverTimestamp(),
      });
      await ChequeService.col(sid, 'bank_transactions').add({
        'accountId': bankAcc['docId'],
        'bankName': bankAcc['bankName'],
        'accountNo': bankAcc['accountNo'],
        'amount': amt,
        'type': isIssued ? 'Debit' : 'Credit',
        'description': 'Cheque #${c['chequeNumber']} Cleared — ${c['partyName']}',
        'referenceNo': c['chequeNumber'],
        'source': 'Cheque',
        'isReconciled': true,
        'date': ChequeService.todayStr(),
        'timestamp': FieldValue.serverTimestamp(),
        'storeId': sid,
      });
    }
    _toast('Cheque #${c['chequeNumber']} marked $newStatus');
  }

  Future<void> _showAddChequeSheet() async {
    if (_allCheques.length >= AppConfig.maxActiveCheques) {
      _toast(
        'Free Edition limit (${AppConfig.maxActiveCheques} cheques). Upgrade to MEC ChequeFlow Pro for unlimited!',
        error: true,
      );
      return;
    }

    String direction = 'Issued';
    final numCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final partyCtrl = TextEditingController();
    final invCtrl = TextEditingController();
    final dateCtrl = TextEditingController(text: ChequeService.todayStr());
    String selectedBankId = _bankAccounts.isNotEmpty ? _bankAccounts.first['docId'] : '';
    bool syncInv = AppConfig.allowMecposSync;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111827),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'New Cheque & Bill Entry',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'Issued', label: Text('Issued (Supplier)')),
                    ButtonSegment(value: 'Received', label: Text('Received (Customer)')),
                  ],
                  selected: {direction},
                  onSelectionChanged: (v) => setS(() => direction = v.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: numCtrl,
                  decoration: const InputDecoration(labelText: 'Cheque Number *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Amount *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dateCtrl,
                  decoration: const InputDecoration(labelText: 'Cheque Date (YYYY-MM-DD) *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: partyCtrl,
                  decoration: InputDecoration(
                    labelText: direction == 'Issued' ? 'Supplier Name *' : 'Customer Name *',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: invCtrl,
                  decoration: const InputDecoration(labelText: 'Supplier Invoice / Bill No'),
                ),
                const SizedBox(height: 10),
                if (_bankAccounts.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: selectedBankId,
                    decoration: const InputDecoration(labelText: 'Bank Account'),
                    items: _bankAccounts
                        .map(
                          (b) => DropdownMenuItem<String>(
                            value: b['docId'],
                            child: Text('${b['bankName']} (${b['accountNo']})'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setS(() => selectedBankId = v ?? ''),
                  ),
                if (AppConfig.allowMecposSync && direction == 'Issued') ...[
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: syncInv,
                    onChanged: (v) => setS(() => syncInv = v ?? true),
                    title: const Text('Also create MECPOS Supplier Invoice', style: TextStyle(fontSize: 13)),
                  ),
                ],
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: () async {
                    if (numCtrl.text.trim().isEmpty ||
                        amtCtrl.text.trim().isEmpty ||
                        partyCtrl.text.trim().isEmpty) {
                      return;
                    }
                    final bank = _bankAccounts.where((b) => b['docId'] == selectedBankId).firstOrNull;
                    final payload = {
                      'direction': direction,
                      'chequeNumber': numCtrl.text.trim(),
                      'chequeDate': dateCtrl.text.trim(),
                      'issueDate': ChequeService.todayStr(),
                      'amount': double.tryParse(amtCtrl.text.trim()) ?? 0.0,
                      'partyName': partyCtrl.text.trim(),
                      'invoiceNo': invCtrl.text.trim(),
                      'bankAccountId': bank?['docId'] ?? '',
                      'bankName': bank?['bankName'] ?? '',
                      'accountNo': bank?['accountNo'] ?? '',
                      'status': 'Pending',
                      'crossed': true,
                    };

                    if (widget.session.mode == 'demo') {
                      setState(() {
                        _cheques.insert(0, {
                          ...payload,
                          'docId': 'chq_${DateTime.now().millisecondsSinceEpoch}',
                        });
                      });
                      await _saveDemo();
                    } else {
                      final sid = widget.session.workspaceId;
    if (widget.session.uid.isNotEmpty) {
      _subs.add(
        FirebaseFirestore.instance
            .collection('universal_cheque_users')
            .doc(widget.session.uid)
            .snapshots()
            .listen((snap) {
          if (!mounted || !snap.exists) return;
          final tier = (snap.data()?['tier'] ?? 'free').toString().toLowerCase();
          final unlocked = tier == 'pro';
          if (unlocked != AppConfig.runtimeProUnlocked) {
            setState(() => AppConfig.runtimeProUnlocked = unlocked);
            if (unlocked) {
              _toast('MEC ChequeFlow Pro Activated! All features unlocked.');
            }
          }
        }),
      );
    }
                      String linkedInvId = '';
                      if (syncInv && direction == 'Issued') {
                        final invRef = await ChequeService.col(sid, 'supplierInvoices').add({
                          'supplierName': payload['partyName'],
                          'invoiceNo': payload['invoiceNo'],
                          'invoiceDate': payload['issueDate'],
                          'totalAmount': payload['amount'],
                          'paymentMethod': 'Cheque',
                          'chequeNumber': payload['chequeNumber'],
                          'chequeDate': payload['chequeDate'],
                          'chequeStatus': 'Pending',
                          'status': 'Pending',
                          'createdAt': FieldValue.serverTimestamp(),
                        });
                        linkedInvId = invRef.id;
                      }
                      await ChequeService.col(sid, 'cheques').add({
                        ...payload,
                        if (linkedInvId.isNotEmpty) 'linkedSupplierInvoiceId': linkedInvId,
                        'createdAt': FieldValue.serverTimestamp(),
                      });
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                    _toast('Cheque #${payload['chequeNumber']} added');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('Save Cheque', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAddBankSheet() async {
    if (_bankAccounts.length >= AppConfig.maxBankAccounts) {
      _toast(
        'Free Edition allows up to ${AppConfig.maxBankAccounts} bank accounts. Upgrade to MEC ChequeFlow Pro for unlimited!',
        error: true,
      );
      return;
    }

    final bankCtrl = TextEditingController();
    final accCtrl = TextEditingController();
    final balCtrl = TextEditingController(text: '0');

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111827),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Add Bank Account', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(controller: bankCtrl, decoration: const InputDecoration(labelText: 'Bank Name *')),
            const SizedBox(height: 10),
            TextField(controller: accCtrl, decoration: const InputDecoration(labelText: 'Account Number *')),
            const SizedBox(height: 10),
            TextField(
              controller: balCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Opening Balance'),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: () async {
                if (bankCtrl.text.trim().isEmpty || accCtrl.text.trim().isEmpty) return;
                final acc = {
                  'bankName': bankCtrl.text.trim(),
                  'accountNo': accCtrl.text.trim(),
                  'balance': double.tryParse(balCtrl.text.trim()) ?? 0.0,
                  'accountType': 'Current',
                  'isChequeDefault': _bankAccounts.isEmpty,
                };
                if (widget.session.mode == 'demo') {
                  setState(() {
                    _bankAccounts.add({...acc, 'docId': 'acc_${DateTime.now().millisecondsSinceEpoch}'});
                  });
                  await _saveDemo();
                } else {
                  await ChequeService.col(widget.session.workspaceId, 'bank_accounts').add({
                    ...acc,
                    'createdAt': FieldValue.serverTimestamp(),
                  });
                }
                if (ctx.mounted) Navigator.pop(ctx);
                _toast('${acc['bankName']} added');
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('Add Bank Account', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  void _exportCsv() {
    if (!AppConfig.allowCsvExport) {
      _toast('CSV Export is exclusive to MEC ChequeFlow Pro', error: true);
      return;
    }
    final lines = [
      'Direction,ChequeNo,ChequeDate,Party,InvoiceNo,Bank,Amount,Status',
      ..._allCheques.map(
        (c) =>
            '${c['direction']},${c['chequeNumber']},${c['chequeDate']},"${c['partyName']}","${c['invoiceNo']}","${c['bankName']}",${c['amount']},${c['status']}',
      ),
    ];
    Clipboard.setData(ClipboardData(text: lines.join('\n')));
    _toast('CSV copied to clipboard (${_allCheques.length} cheques)');
  }

  @override
  Widget build(BuildContext context) {
    final cur = widget.session.currency;
    final today = ChequeService.todayStr();
    final next7 = ChequeService.addDaysStr(7);
    final cheques = _allCheques;

    final totalBank = _bankAccounts.fold<double>(
      0,
      (s, a) => s + ((a['balance'] ?? 0) as num).toDouble(),
    );
    final pendingIssued = cheques
        .where((c) {
          final st = (c['status'] ?? 'pending').toString().toLowerCase();
          return (c['direction'] ?? 'Issued') == 'Issued' &&
              (st == 'pending' || st == 'deposited');
        })
        .toList();
    final pendingIssuedSum = pendingIssued.fold<double>(0, (s, c) => s + ((c['amount'] ?? 0) as num).toDouble());
    final dueToday = cheques
        .where((c) {
          final st = (c['status'] ?? 'pending').toString().toLowerCase();
          return (st == 'pending' || st == 'deposited') &&
              (c['chequeDate'] ?? '') == today;
        })
        .toList();
    final next7IssuedSum = pendingIssued
        .where((c) => (c['chequeDate'] ?? '9999').toString().compareTo(next7) <= 0)
        .fold<double>(0, (s, c) => s + ((c['amount'] ?? 0) as num).toDouble());

    final filtered = cheques.where((c) {
      final st = (c['status'] ?? 'pending').toString().toLowerCase();
      if (_statusFilter != 'All' && st != _statusFilter.toLowerCase()) return false;
      if (_search.trim().isNotEmpty) {
        final q = _search.toLowerCase();
        final hay = '${c['chequeNumber']} ${c['partyName']} ${c['invoiceNo']} ${c['bankName']}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppConfig.appTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(
              '${widget.session.businessName} • ${AppConfig.isPro ? 'PRO' : 'FREE'}',
              style: const TextStyle(fontSize: 11, color: Colors.white60),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Export CSV (Pro)',
            icon: Icon(Icons.download, color: AppConfig.allowCsvExport ? Colors.white : Colors.white30),
            onPressed: _exportCsv,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              AppConfig.runtimeProUnlocked = false;
              if (widget.session.mode != 'demo') {
                await FirebaseAuth.instance.signOut();
              }
              widget.onSignOut();
            },
          ),
        ],
      ),
      floatingActionButton: _tabIndex == 4
          ? null
          : FloatingActionButton.extended(
              onPressed: _tabIndex == 2 ? _showAddBankSheet : _showAddChequeSheet,
              backgroundColor: AppConfig.isPro ? const Color(0xFF6366F1) : const Color(0xFF10B981),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: Text(_tabIndex == 2 ? 'Add Bank' : 'Add Cheque'),
            ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF111827),
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: dueToday.isNotEmpty,
              label: Text('${dueToday.length}'),
              child: const Icon(Icons.receipt_long_outlined),
            ),
            label: 'Cheques',
          ),
          const NavigationDestination(icon: Icon(Icons.account_balance_outlined), label: 'Banks'),
          const NavigationDestination(icon: Icon(Icons.business_outlined), label: 'Suppliers'),
          NavigationDestination(
            icon: Icon(
              Icons.workspace_premium,
              color: AppConfig.isPro ? Colors.amber : Colors.white70,
            ),
            label: AppConfig.isPro ? 'Pro' : 'Upgrade',
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          // 0: DASHBOARD
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (dueToday.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Color(0xFFF59E0B)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${dueToday.length} cheque(s) due today! Tap Cheques tab to Clear.',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),

              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.45,
                children: [
                  _KpiCard(
                    title: 'Bank Balance',
                    value: ChequeService.fmtMoney(totalBank, cur),
                    color: const Color(0xFF10B981),
                    sub: '${_bankAccounts.length}/${AppConfig.isPro ? "∞" : AppConfig.maxBankAccounts} accounts',
                  ),
                  _KpiCard(
                    title: 'Pending Payable',
                    value: ChequeService.fmtMoney(pendingIssuedSum, cur),
                    color: const Color(0xFFF43F5E),
                    sub: '${pendingIssued.length} cheques',
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // PRO FEATURE: 7-Day Overdraft Radar
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF161F33),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white12),
                ),
                child: AppConfig.allowOverdraftRadar
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.radar, color: Color(0xFF6366F1), size: 18),
                              SizedBox(width: 8),
                              Text(
                                '7-Day Overdraft Risk Radar (Pro)',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Next 7 Days Payable: ${ChequeService.fmtMoney(next7IssuedSum, cur)}',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: next7IssuedSum > totalBank
                                  ? const Color(0xFFF43F5E)
                                  : const Color(0xFF10B981),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            next7IssuedSum > totalBank
                                ? 'WARNING: Upcoming cheques exceed your bank balance!'
                                : 'Healthy coverage — bank balance covers next 7 days.',
                            style: const TextStyle(fontSize: 12, color: Colors.white60),
                          ),
                        ],
                      )
                    : const Row(
                        children: [
                          Icon(Icons.lock_outline, color: Colors.white38),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '7-Day Overdraft Risk Radar is available in MEC ChequeFlow Pro.',
                              style: TextStyle(color: Colors.white60, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 18),
              const Text('Upcoming Cheques', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              ...cheques
                  .where((c) => c['status'] == 'Pending' || c['status'] == 'Deposited')
                  .take(5)
                  .map((c) => _ChequeCard(
                        cheque: c,
                        currency: cur,
                        onClear: () => _updateChequeStatus(c, 'Cleared'),
                        onBounce: () => _updateChequeStatus(c, 'Bounced'),
                      )),
            ],
          ),

          // 1: CHEQUES REGISTER
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _search = v),
                        decoration: const InputDecoration(
                          hintText: 'Search cheque #, supplier, bill #...',
                          prefixIcon: Icon(Icons.search),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: _statusFilter,
                      items: const ['All', 'Pending', 'Deposited', 'Cleared', 'Bounced']
                          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                          .toList(),
                      onChanged: (v) => setState(() => _statusFilter = v ?? 'All'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) => _ChequeCard(
                    cheque: filtered[i],
                    currency: cur,
                    onClear: () => _updateChequeStatus(filtered[i], 'Cleared'),
                    onBounce: () => _updateChequeStatus(filtered[i], 'Bounced'),
                  ),
                ),
              ),
            ],
          ),

          // 2: BANK MANAGEMENT SYSTEM
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            children: [
              ..._bankAccounts.map((acc) => Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161F33),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(acc['bankName'] ?? 'Bank', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            if (acc['isChequeDefault'] == true)
                              const Chip(
                                label: Text('Default Cheque', style: TextStyle(fontSize: 10)),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                        Text('A/C: ${acc['accountNo'] ?? ''}', style: const TextStyle(color: Colors.white60, fontSize: 13)),
                        const SizedBox(height: 8),
                        Text(
                          ChequeService.fmtMoney((acc['balance'] ?? 0) as num, cur),
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF10B981)),
                        ),
                      ],
                    ),
                  )),
              const SizedBox(height: 10),
              const Text('Recent Bank Transactions', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              ..._transactions.take(15).map((tx) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tx['description'] ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text('${tx['bankName']} • ${tx['date']}', style: const TextStyle(fontSize: 11, color: Colors.white54)),
                    trailing: Text(
                      '${tx['type'] == 'Credit' ? '+' : '-'}${ChequeService.fmtMoney((tx['amount'] ?? 0) as num, cur)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: tx['type'] == 'Credit' ? const Color(0xFF10B981) : const Color(0xFFFDA4AF),
                      ),
                    ),
                  )),
            ],
          ),

          // 3: SUPPLIERS
          ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _suppliers.length,
            itemBuilder: (_, i) {
              final s = _suppliers[i];
              return Card(
                color: const Color(0xFF161F33),
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.business)),
                  title: Text(s['name'] ?? 'Supplier', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(s['phone'] ?? 'No phone'),
                ),
              );
            },
          ),

          // 4: UPGRADE PRO
          UpgradeProScreen(session: widget.session),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final Color color;
  final String sub;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.color,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF161F33),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: const TextStyle(fontSize: 12, color: Colors.white60, fontWeight: FontWeight.w600)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color)),
          ),
          Text(sub, style: const TextStyle(fontSize: 11, color: Colors.white38)),
        ],
      ),
    );
  }
}

class _ChequeCard extends StatelessWidget {
  final Map<String, dynamic> cheque;
  final String currency;
  final VoidCallback onClear;
  final VoidCallback onBounce;

  const _ChequeCard({
    required this.cheque,
    required this.currency,
    required this.onClear,
    required this.onBounce,
  });

  @override
  Widget build(BuildContext context) {
    final statusRaw = (cheque['status'] ?? 'Pending').toString();
    final statusLower = statusRaw.toLowerCase();
    final status = statusLower == 'cleared' || statusLower == 'paid'
        ? 'Cleared'
        : statusLower == 'bounced'
            ? 'Bounced'
            : statusLower == 'deposited'
                ? 'Deposited'
                : statusLower == 'cancelled' || statusLower == 'void'
                    ? 'Cancelled'
                    : 'Pending';
    final isPending = status == 'Pending' || status == 'Deposited';
    final isIssued = (cheque['direction'] ?? 'Issued') == 'Issued';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF161F33),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '#${cheque['chequeNumber']} • ${cheque['partyName']}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: status == 'Cleared'
                      ? const Color(0xFF10B981).withValues(alpha: 0.2)
                      : status == 'Bounced'
                          ? const Color(0xFFF43F5E).withValues(alpha: 0.2)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: status == 'Cleared'
                        ? const Color(0xFF6EE7B7)
                        : status == 'Bounced'
                            ? const Color(0xFFFDA4AF)
                            : const Color(0xFFFCD34D),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Date: ${cheque['chequeDate'] ?? '—'} • ${isIssued ? 'Issued' : 'Received'}${(cheque['invoiceNo'] ?? '').toString().isNotEmpty ? ' • Bill: ${cheque['invoiceNo']}' : ''}',
            style: const TextStyle(fontSize: 12, color: Colors.white60),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                ChequeService.fmtMoney((cheque['amount'] ?? 0) as num, currency),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              if (isPending)
                Row(
                  children: [
                    TextButton(
                      onPressed: onBounce,
                      style: TextButton.styleFrom(foregroundColor: const Color(0xFFFDA4AF)),
                      child: const Text('Bounce'),
                    ),
                    ElevatedButton(
                      onPressed: onClear,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.black,
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Clear'),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
