import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../app_config.dart';
import '../services/cheque_service.dart';
import '../services/update_service.dart';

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
  bool _obscurePassword = true;
  String? _error;

  // Saved session & PIN/Biometrics state
  AppSession? _savedSession;
  String? _savedPin;
  bool _bioEnabled = false;
  bool _checkingSaved = true;

  final _businessCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _pinUnlockCtrl = TextEditingController();
  String _currency = 'LKR';

  final LocalAuthentication _localAuth = LocalAuthentication();

  @override
  void initState() {
    super.initState();
    _mode = AppConfig.isPro ? 'mecpos' : 'universal';
    _loadSavedState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) UpdateService.checkForUpdate(context);
    });
  }

  Future<void> _loadSavedState() async {
    final sess = await ChequeService.loadSavedSession();
    final pin = await ChequeService.getSavedPin();
    final bio = await ChequeService.isBiometricEnabled();
    if (!mounted) return;
    setState(() {
      _savedSession = sess;
      _savedPin = pin;
      _bioEnabled = bio;
      _checkingSaved = false;
    });

    if (sess != null && bio) {
      _tryBiometricUnlock();
    }
  }

  Future<void> _tryBiometricUnlock() async {
    if (_savedSession == null) return;
    try {
      final canCheck = await _localAuth.canCheckBiometrics ||
          await _localAuth.isDeviceSupported();
      if (!canCheck) return;
      final didAuth = await _localAuth.authenticate(
        localizedReason: 'Unlock ${AppConfig.appTitle}',
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
      if (didAuth && mounted) {
        if (_savedSession!.mode == 'mecpos') {
          AppConfig.runtimeProUnlocked = true;
        }
        widget.onAuthenticated(_savedSession!);
      }
    } catch (_) {}
  }

  void _unlockWithPin() {
    if (_savedSession == null) return;
    if (_savedPin != null && _pinUnlockCtrl.text.trim() != _savedPin) {
      setState(() => _error = 'Incorrect PIN. Please try again.');
      return;
    }
    if (_savedSession!.mode == 'mecpos') {
      AppConfig.runtimeProUnlocked = true;
    }
    widget.onAuthenticated(_savedSession!);
  }

  Future<void> _promptPinSetupAndProceed(AppSession sess) async {
    await ChequeService.saveSession(sess);
    final existingPin = await ChequeService.getSavedPin();
    if (existingPin != null && existingPin.isNotEmpty) {
      widget.onAuthenticated(sess);
      return;
    }

    if (!mounted) return;
    final pinCtrl = TextEditingController();
    bool enableBio = true;
    final canBio = await _localAuth.canCheckBiometrics ||
        await _localAuth.isDeviceSupported();

    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: const Color(0xFF111827),
          title: const Text('Quick Login Setup'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Set a 4-digit PIN or Biometrics so you can unlock faster next time without typing your password.',
                style: TextStyle(fontSize: 13, color: Colors.white70),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '4-Digit PIN (Optional)',
                  counterText: '',
                ),
              ),
              if (canBio)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: enableBio,
                  onChanged: (v) => setS(() => enableBio = v ?? true),
                  title: const Text('Enable Fingerprint / Face Unlock', style: TextStyle(fontSize: 13)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Skip'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (pinCtrl.text.trim().length == 4) {
                  await ChequeService.savePin(pinCtrl.text.trim());
                }
                if (canBio) {
                  await ChequeService.setBiometricEnabled(enableBio);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.black,
              ),
              child: const Text('Save & Continue'),
            ),
          ],
        ),
      ),
    );
    widget.onAuthenticated(sess);
  }

  @override
  void dispose() {
    _businessCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _pinUnlockCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_mode == 'mecpos') {
        final sess = await ChequeService.signInMecpos(
          usernameOrEmail: _emailCtrl.text,
          password: _passCtrl.text,
        );
        AppConfig.runtimeProUnlocked = true;
        await _promptPinSetupAndProceed(sess);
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
        await _promptPinSetupAndProceed(sess);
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

    if (_checkingSaved) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    // QUICK UNLOCK SCREEN (When already logged in previously)
    if (_savedSession != null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.lock_open_rounded, size: 44, color: Color(0xFF10B981)),
                      const SizedBox(height: 12),
                      Text(
                        _savedSession!.businessName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        _savedSession!.email,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 13, color: Colors.white60),
                      ),
                      const SizedBox(height: 18),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFFFDA4AF), fontSize: 13),
                          ),
                        ),
                      if (_savedPin != null && _savedPin!.isNotEmpty) ...[
                        TextField(
                          controller: _pinUnlockCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 4,
                          obscureText: true,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 22, letterSpacing: 10, fontWeight: FontWeight.w800),
                          decoration: const InputDecoration(
                            labelText: 'Enter 4-Digit PIN',
                            counterText: '',
                          ),
                          onSubmitted: (_) => _unlockWithPin(),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: _unlockWithPin,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6366F1),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text('Unlock with PIN', style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ] else ...[
                        ElevatedButton(
                          onPressed: _unlockWithPin,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text('Continue to Account', style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ],
                      if (_bioEnabled) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _tryBiometricUnlock,
                          icon: const Icon(Icons.fingerprint, color: Color(0xFF10B981)),
                          label: const Text('Unlock with Fingerprint / Face'),
                        ),
                      ],
                      const SizedBox(height: 14),
                      TextButton(
                        onPressed: () async {
                          await ChequeService.clearSavedSession();
                          setState(() {
                            _savedSession = null;
                            _error = null;
                          });
                        },
                        child: const Text('Use Different Account'),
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
                              label: 'MECPOS Merchant',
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

                    if (_mode == 'universal') ...[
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
                      decoration: InputDecoration(
                        labelText: _mode == 'mecpos'
                            ? 'System Username or Email'
                            : 'Email Address',
                        hintText: _mode == 'mecpos' ? 'e.g. mec@123 or email' : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passCtrl,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword ? Icons.visibility_off : Icons.visibility,
                            color: Colors.white60,
                          ),
                          onPressed: () =>
                              setState(() => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      onPressed: _loading ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor:
                            _mode == 'mecpos' || isPro
                                ? const Color(0xFF6366F1)
                                : const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                      ),
                      child: Text(
                        _loading
                            ? 'Connecting...'
                            : _mode == 'mecpos'
                                ? 'Sign In & Auto-Configure Store'
                                : _isRegister
                                    ? 'Create Universal Account'
                                    : 'Sign In',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),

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
