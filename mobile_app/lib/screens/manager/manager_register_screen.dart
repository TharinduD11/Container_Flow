import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../approval_screen.dart';

// Manager sign-up: the manager's details plus the transport company they register
class ManagerRegisterScreen extends StatefulWidget {
  const ManagerRegisterScreen({super.key});

  @override
  State<ManagerRegisterScreen> createState() => _ManagerRegisterScreenState();
}

class _ManagerRegisterScreenState extends State<ManagerRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _nic = TextEditingController();
  final _company = TextEditingController();
  final _registration = TextEditingController();
  final _address = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _hidePassword = true;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _nic, _company, _registration, _address, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v) => v == null || v.trim().isEmpty ? 'This field is required' : null;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await Api.register('manager', {
        'full_name': _name.text.trim(),
        'email': _email.text.trim(),
        'phone': _phone.text.trim(),
        'nic_number': _nic.text.trim(),
        'company_name': _company.text.trim(),
        'registration_number': _registration.text.trim(),
        'company_address': _address.text.trim(),
        'password': _password.text,
      });
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const ApprovalScreen()), (_) => false);
    } on ApiException catch (e) {
      if (mounted) {
        showMessage(context, e.message);
        setState(() => _loading = false);
      }
    }
  }

  Widget _field(
    String label,
    TextEditingController c, {
    String? hint,
    TextInputType? type,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(label),
          TextFormField(
            controller: c,
            keyboardType: type,
            maxLines: maxLines,
            textInputAction: maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
            decoration: InputDecoration(hintText: hint),
            validator: validator ?? _required,
          ),
        ],
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 14),
    child: Text(
      title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manager details', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'An admin checks your company before you can create jobs.',
                  style: TextStyle(fontSize: 15, height: 1.5, color: AppColors.muted),
                ),
                const SizedBox(height: 16),
                _section('About you'),
                _field('Full name', _name, hint: 'Amal Perera'),
                _field(
                  'Email',
                  _email,
                  hint: 'you@company.lk',
                  type: TextInputType.emailAddress,
                  validator: (v) => v == null || !v.contains('@') ? 'Enter a valid email' : null,
                ),
                _field('Phone number', _phone, hint: '07X XXX XXXX', type: TextInputType.phone),
                _field('NIC number', _nic, hint: '198512345678'),
                _section('Company'),
                _field('Company name', _company, hint: 'Colombo Logistics (Pvt) Ltd'),
                _field('Business registration number', _registration, hint: 'PV-00123'),
                _field('Company address', _address, hint: 'No. 12, Port Access Rd, Colombo 15', maxLines: 2),
                _section('Password'),
                const FieldLabel('Password'),
                TextFormField(
                  controller: _password,
                  obscureText: _hidePassword,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    hintText: 'At least 8 characters',
                    suffixIcon: IconButton(
                      tooltip: _hidePassword ? 'Show password' : 'Hide password',
                      icon: Icon(
                        _hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        color: AppColors.muted,
                      ),
                      onPressed: () => setState(() => _hidePassword = !_hidePassword),
                    ),
                  ),
                  validator: (v) => (v ?? '').length < 8 ? 'Use at least 8 characters' : null,
                ),
                const SizedBox(height: 16),
                const FieldLabel('Confirm password'),
                TextFormField(
                  controller: _confirm,
                  obscureText: _hidePassword,
                  decoration: const InputDecoration(hintText: 'Type it again'),
                  validator: (v) => v != _password.text ? 'Passwords do not match' : null,
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: _loading ? null : _submit,
                  child: _loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Create account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
