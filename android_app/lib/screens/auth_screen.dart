import 'package:flutter/material.dart';
import '../app_config.dart';
import '../services/cheque_service.dart';

class AuthScreen extends StatefulWidget {
  final void Function(AppSession session) onAuthenticated;

  const AuthScreen({super.key, required this.onAuthenticated});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late String _mode; // 'universal' | 'mecpos'
  bool _isRegister = true;
  bool _loading = false;
  String? _error;

  final _storeIdCtrl = TextEditingController(text: 'mec-book-shop');
  final _businessCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  String _currency = 'LKR';

  @override
  void initState() {
    super.initState();
    _mode = AppConfig.isPro ? 'mecpos' : 'universal';
  }

  @override
  void dispose() {
    _storeIdCtrl.dispose();
    _businessCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_mode == 'mecpos') {
        if (!AppConfig.allowMecposSync) {
          throw Exception('MECPOS Live Sync is exclusive to MEC ChequeFlow Pro.');
        }
        final sess = await ChequeService.signInMecpos(
          storeId: _storeIdCtrl.text,
          email: _emailCtrl.text,
          password: _passCtrl.text,
        );
        widget.onAuthenticated(sess);
      } else {
        if (_isRegister && _businessCtrl.text.trim().isEmpty) {
          throw Exception('Please enter your Business or Account Name');
        }
        final sess = await ChequeService.signInOrRegisterUniversal(
          isRegister: _isRegister,
          email: _emailCtrl.text,
          password: _passCtrl.text,
          businessName: _businessCtrl.text,
          currency: _currency,
        );
        widget.onAuthenticated(sess);
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPro = AppConfig.isPro;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF111827),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: isPro
                        ? const Color(0xFF7C3AED).withValues(alpha: 0.45)
                        : Colors.white12,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(13),
                            gradient: LinearGradient(
                              colors: isPro
                                  ? [const Color(0xFF6366F1), const Color(0xFFEC4899)]
                                  : [const Color(0xFF0EA5E9), const Color(0xFF10B981)],
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            isPro ? 'PRO' : 'CF',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppConfig.appTitle,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isPro
                                      ? const Color(0xFF7C3AED).withValues(alpha: 0.22)
                                      : const Color(0xFF10B981).withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  AppConfig.editionBadge,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: isPro
                                        ? const Color(0xFFD8B4FE)
                                        : const Color(0xFF6EE7B7),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Mode Tabs
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0B1120),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _ModeTab(
                              label: 'Universal Account',
                              selected: _mode == 'universal',
                              onTap: () => setState(() {
                                _mode = 'universal';
                                _error = null;
                              }),
                            ),
                          ),
                          Expanded(
                            child: _ModeTab(
                              label: isPro ? 'MECPOS Sync' : 'MECPOS (Pro)',
                              selected: _mode == 'mecpos',
                              onTap: () => setState(() {
                                _mode = 'mecpos';
                                _error = null;
                              }),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    if (_error != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF43F5E).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFFF43F5E).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFFECDD3), fontSize: 13),
                        ),
                      ),

                    if (_mode == 'mecpos' && !isPro) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1B4B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.4)),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'MEC ChequeFlow Pro Required',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'MECPOS Store live sync (Supplier Invoices, Bank Management, Overdraft Radar & CSV Export) is exclusive to MEC ChequeFlow Pro for MECPOS merchants.\n\nUse Universal Account on the left for free standalone Cheque Management!',
                              style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ] else ...[
                      if (_mode == 'mecpos') ...[
                        TextField(
                          controller: _storeIdCtrl,
                          decoration: const InputDecoration(
                            labelText: 'MECPOS Store ID',
                            hintText: 'e.g. mec-book-shop',
                          ),
                        ),
                        const SizedBox(height: 12),
                      ] else ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _isRegister ? 'Create Free Universal Account' : 'Sign In',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            TextButton(
                              onPressed: () => setState(() => _isRegister = !_isRegister),
                              child: Text(_isRegister ? 'Have account? Sign In' : 'New? Register'),
                            ),
                          ],
                        ),
                        if (_isRegister) ...[
                          TextField(
                            controller: _businessCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Business / Personal Name',
                            ),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            initialValue: _currency,
                            decoration: const InputDecoration(labelText: 'Currency'),
                            items: const ['LKR', 'USD', 'EUR', 'GBP', 'INR']
                                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                                .toList(),
                            onChanged: (v) => setState(() => _currency = v ?? 'LKR'),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Email Address'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Password'),
                      ),
                      const SizedBox(height: 18),
                      ElevatedButton(
                        onPressed: _loading ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          backgroundColor:
                              isPro ? const Color(0xFF6366F1) : const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                        ),
                        child: Text(
                          _loading
                              ? 'Connecting...'
                              : _mode == 'mecpos'
                                  ? 'Connect MECPOS Store'
                                  : _isRegister
                                      ? 'Create Universal Account'
                                      : 'Sign In',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],

                    const SizedBox(height: 14),
                    const Divider(color: Colors.white12),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        widget.onAuthenticated(
                          const AppSession(
                            mode: 'demo',
                            workspaceId: 'demo',
                            businessName: 'Demo Sandbox',
                            email: 'demo@chequeflow.local',
                            currency: 'LKR',
                          ),
                        );
                      },
                      icon: const Icon(Icons.auto_awesome, size: 18, color: Color(0xFFF59E0B)),
                      label: const Text('Try Instant Offline Demo'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF6366F1) : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: selected ? Colors.white : Colors.white60,
          ),
        ),
      ),
    );
  }
}
