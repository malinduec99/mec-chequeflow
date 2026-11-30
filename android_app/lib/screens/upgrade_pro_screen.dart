import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_config.dart';
import '../services/cheque_service.dart';

class UpgradeProScreen extends StatefulWidget {
  final AppSession session;

  const UpgradeProScreen({super.key, required this.session});

  @override
  State<UpgradeProScreen> createState() => _UpgradeProScreenState();
}

class _UpgradeProScreenState extends State<UpgradeProScreen> {
  final _refCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String? _fileName;
  String? _fileType; // 'image' | 'pdf'
  String? _fileBase64;
  bool _submitting = false;

  @override
  void dispose() {
    _refCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickSlipOrPdf() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final file = res.files.first;
    final bytes = file.bytes;
    if (bytes == null) return;

    if (bytes.length > 720 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('File too large! Please upload a slip/PDF under 700 KB.'),
          backgroundColor: Color(0xFF9F1239),
        ),
      );
      return;
    }

    final ext = (file.extension ?? '').toLowerCase();
    setState(() {
      _fileName = file.name;
      _fileType = ext == 'pdf' ? 'pdf' : 'image';
      _fileBase64 = base64Encode(bytes);
    });
  }

  Future<void> _submitRequest(num amount) async {
    if (widget.session.mode == 'demo' || widget.session.uid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please register/sign in with a Universal Account first to upgrade.'),
          backgroundColor: Color(0xFF9F1239),
        ),
      );
      return;
    }
    if (_refCtrl.text.trim().isEmpty || _fileBase64 == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter Reference No and upload Bank Slip or PDF.'),
          backgroundColor: Color(0xFF9F1239),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await FirebaseFirestore.instance.collection('chequeflow_upgrade_requests').add({
        'uid': widget.session.uid,
        'workspaceId': widget.session.workspaceId,
        'email': widget.session.email,
        'businessName': widget.session.businessName,
        'amount': amount,
        'referenceNo': _refCtrl.text.trim(),
        'notes': _notesCtrl.text.trim(),
        'fileName': _fileName ?? 'slip',
        'fileType': _fileType ?? 'image',
        'fileBase64': _fileBase64,
        'status': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      setState(() {
        _refCtrl.clear();
        _notesCtrl.clear();
        _fileName = null;
        _fileBase64 = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Payment slip submitted! Super Admin will activate Pro shortly.'),
          backgroundColor: Color(0xFF065F46),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (AppConfig.isPro) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF4F46E5), Color(0xFF9333EA)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.workspace_premium, color: Colors.amber, size: 28),
                    SizedBox(width: 10),
                    Text(
                      'MEC ChequeFlow Pro Active!',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                SizedBox(height: 10),
                Text(
                  'All Pro features are unlocked on your account:\n• Unlimited Bank Accounts & Cheques\n• 7-Day Overdraft Risk Radar\n• Bounce Auto-Reversal & Audit Trail\n• CSV Export & MECPOS Live Sync',
                  style: TextStyle(color: Colors.white, height: 1.5, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('system')
          .doc('chequeflow_billing')
          .snapshots(),
      builder: (context, billingSnap) {
        final b = billingSnap.data?.data() ?? {};
        final bankName = b['bankName'] ?? 'Bank of Ceylon (BOC)';
        final accName = b['accountName'] ?? 'MEC Global Solutions';
        final accNo = b['accountNumber'] ?? 'Contact Admin / Check Super Admin';
        final branch = b['branch'] ?? 'Colombo';
        final price = (b['proPriceLkr'] ?? 2500) as num;
        final cycle = b['billingCycle'] ?? 'Annual / Pro License';

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF312E81), Color(0xFF1E1B4B)],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.workspace_premium, color: Colors.amber, size: 24),
                      SizedBox(width: 8),
                      Text(
                        'Upgrade to MEC ChequeFlow Pro',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'LKR ${price.toStringAsFixed(0)} ($cycle)',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF10B981),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Unlock Unlimited Cheques, Unlimited Banks, 7-Day Overdraft Radar, Bounce Auto-Reversal, CSV Export & MECPOS Sync instantly.',
                    style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // BOC Bank Details Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF161F33),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'BOC Bank Transfer Details',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFFFCD34D)),
                  ),
                  const SizedBox(height: 10),
                  _BankRow('Bank', bankName),
                  _BankRow('Branch', branch),
                  _BankRow('Account Name', accName),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: _BankRow('Account No', accNo)),
                      IconButton(
                        icon: const Icon(Icons.copy, size: 18, color: Color(0xFF6366F1)),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: accNo.toString()));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('BOC Account No copied')),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Upload Slip / PDF Form
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF161F33),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Upload Bank Slip or Online Transfer PDF',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _refCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Transfer / Slip Reference No *',
                      hintText: 'e.g. BOC-992817',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notes (Optional)',
                      hintText: 'Phone number or remarks',
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _pickSlipOrPdf,
                    icon: Icon(
                      _fileType == 'pdf' ? Icons.picture_as_pdf : Icons.upload_file,
                      color: const Color(0xFF10B981),
                    ),
                    label: Text(
                      _fileName ?? 'Select Slip Image (JPG/PNG) or PDF',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: _submitting ? null : () => _submitRequest(price),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(
                      _submitting ? 'Submitting...' : 'Submit Payment for Activation',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Live Request Status
            if (widget.session.uid.isNotEmpty)
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('chequeflow_upgrade_requests')
                    .where('uid', isEqualTo: widget.session.uid)
                    .snapshots(),
                builder: (context, reqSnap) {
                  final docs = reqSnap.data?.docs ?? [];
                  if (docs.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Your Upgrade Requests',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      ...docs.map((d) {
                        final r = d.data();
                        final st = (r['status'] ?? 'Pending').toString();
                        return Card(
                          color: const Color(0xFF161F33),
                          child: ListTile(
                            title: Text('Ref: ${r['referenceNo']} (${r['fileName']})'),
                            subtitle: Text('Amount: LKR ${r['amount']} • Status: $st'),
                            trailing: Icon(
                              st == 'Approved'
                                  ? Icons.check_circle
                                  : st == 'Rejected'
                                      ? Icons.cancel
                                      : Icons.hourglass_top,
                              color: st == 'Approved'
                                  ? const Color(0xFF10B981)
                                  : st == 'Rejected'
                                      ? const Color(0xFFF43F5E)
                                      : const Color(0xFFF59E0B),
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _BankRow extends StatelessWidget {
  final String label;
  final String value;
  const _BankRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 13)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        ],
      ),
    );
  }
}
