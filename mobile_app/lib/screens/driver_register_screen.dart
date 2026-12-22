import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import 'approval_screen.dart';

class DriverRegisterScreen extends StatefulWidget {
  const DriverRegisterScreen({super.key});

  @override
  State<DriverRegisterScreen> createState() => _DriverRegisterScreenState();
}

class _DriverRegisterScreenState extends State<DriverRegisterScreen> {
  static const _licenceClasses = ['B', 'C1', 'C', 'CE'];

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _nic = TextEditingController();
  final _licence = TextEditingController();
  final _experience = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String _licenceClass = 'CE';
  bool _hidePassword = true;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _nic, _licence, _experience, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v) => v == null || v.trim().isEmpty ? 'This field is required' : null;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await Api.register('driver', {
        'full_name': _name.text.trim(),
        'email': _email.text.trim(),
        'phone': _phone.text.trim(),
        'nic_number': _nic.text.trim(),
        'licence_number': _licence.text.trim(),
        'licence_class': _licenceClass,
        'experience_years': int.tryParse(_experience.text.trim()) ?? 0,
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
            textInputAction: TextInputAction.next,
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
        title: const Text('Driver details', style: TextStyle(fontWeight: FontWeight.w700)),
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
                  'An admin checks these details before you can accept jobs.',
                  style: TextStyle(fontSize: 15, height: 1.5, color: AppColors.muted),
                ),
                const SizedBox(height: 16),
                _section('About you'),
                _field('Full name', _name, hint: 'Nimal Silva'),
                _field(
                  'Email',
                  _email,
                  hint: 'you@example.com',
                  type: TextInputType.emailAddress,
                  validator: (v) => v == null || !v.contains('@') ? 'Enter a valid email' : null,
                ),
                _field('Phone number', _phone, hint: '07X XXX XXXX', type: TextInputType.phone),
                _field('NIC number', _nic, hint: '199012345678'),
                _section('Driving licence'),
                _field('Licence number', _licence, hint: 'B1234567'),
                const FieldLabel('Licence class'),
                DropdownButtonFormField<String>(
                  initialValue: _licenceClass,
                  items: _licenceClasses.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setState(() => _licenceClass = v ?? 'CE'),
                ),
                const SizedBox(height: 16),
                _field(
                  'Years of experience',
                  _experience,
                  hint: '5',
                  type: TextInputType.number,
                  validator: (v) => int.tryParse(v?.trim() ?? '') == null ? 'Enter a number' : null,
                ),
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
