import 'package:flutter/material.dart';

import '../services/api.dart';
import '../services/phone_alerts.dart';
import '../theme.dart';
import 'documents_screen.dart';
import 'driver/driver_shell.dart';
import 'manager/manager_shell.dart';
import 'login_screen.dart';

// Shows the approval status until an admin approves the driver (or the manager's company)
class ApprovalScreen extends StatefulWidget {
  const ApprovalScreen({super.key});

  @override
  State<ApprovalScreen> createState() => _ApprovalScreenState();
}

class _ApprovalScreenState extends State<ApprovalScreen> {
  Map<String, dynamic>? _me;
  int? _docsNeeded; // required documents not uploaded yet
  String? _error;
  bool _loading = true;
  bool _alertsOn = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final me = await Api.me();
      // Approved drivers go straight to the driver app
      final isManager = me['role'] == 'manager';
      final approved = (isManager ? me['company_status'] : me['verification_status']) == 'approved';
      if (approved && mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => isManager ? ManagerShell(me: me) : DriverShell(me: me),
          ),
        );
        return;
      }
      // Phone banner when the admin approves or asks for more information; tapping it re-checks
      if (!_alertsOn) {
        _alertsOn = true;
        PhoneAlerts.start(userId: me['id'] as int, onTap: (_) => _load());
      }
      final docs = await Api.myDocuments();
      final uploaded = List<Map<String, dynamic>>.from(docs['data']).map((d) => d['type']).toSet();
      final needed = List<Map<String, dynamic>>.from(docs['required'])
          .where((r) => r['required'] == true && !uploaded.contains(r['type']))
          .length;
      if (mounted) {
        setState(() {
          _me = me;
          _docsNeeded = needed;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (!await Api.hasSavedLogin()) return _signOut();
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _signOut() async {
    PhoneAlerts.stop();
    await Api.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: _me == null
            ? Center(
                child: _loading
                    ? const CircularProgressIndicator()
                    : Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error ?? '', textAlign: TextAlign.center),
                            const SizedBox(height: 16),
                            FilledButton(onPressed: _load, child: const Text('Try again')),
                          ],
                        ),
                      ),
              )
            : RefreshIndicator(onRefresh: _load, child: _content(_me!)),
      ),
    );
  }

  Widget _content(Map<String, dynamic> me) {
    final isManager = me['role'] == 'manager';
    final status = ((isManager ? me['company_status'] : me['verification_status']) ?? 'pending') as String;
    final note = (isManager ? me['company_note'] : me['verification_note']) as String?;
    final look = _looks[status] ?? _looks['pending']!;

    return LayoutBuilder(
      builder: (context, box) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight - 80),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(color: look.soft, shape: BoxShape.circle),
                      child: Icon(look.icon, color: look.color, size: 44),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    look.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: AppColors.text),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    status == 'approved' && isManager
                        ? 'Your company is verified. You can start creating jobs.'
                        : look.text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15, height: 1.55, color: AppColors.muted),
                  ),
                  if (note != null && (status == 'info_requested' || status == 'rejected')) ...[
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: look.soft, borderRadius: BorderRadius.circular(14)),
                      child: Text(
                        'Admin note: $note',
                        style: TextStyle(fontSize: 14, height: 1.45, color: look.color, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _documentsCard(),
                  const SizedBox(height: 16),
                  _Steps(status: status, isManager: isManager, docsNeeded: _docsNeeded ?? 0),
                  const Spacer(),
                  const SizedBox(height: 24),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.text,
                      side: const BorderSide(color: AppColors.border, width: 1.5),
                    ),
                    onPressed: _loading ? null : _load,
                    child: Text(_loading ? 'Checking…' : 'Check status'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _signOut,
                    child: const Text('Sign out', style: TextStyle(fontSize: 15)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension on _ApprovalScreenState {
  Widget _documentsCard() {
    final needed = _docsNeeded ?? 0;
    return Material(
      color: needed > 0 ? AppColors.blue : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: needed > 0 ? AppColors.blue : AppColors.borderLight),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DocumentsScreen(onChanged: _load))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.upload_file_outlined, color: needed > 0 ? Colors.white : AppColors.blue),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      needed > 0 ? 'Upload your documents' : 'Your documents',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: needed > 0 ? Colors.white : AppColors.text,
                      ),
                    ),
                    Text(
                      needed > 0 ? '$needed required · needed for approval' : 'All required documents uploaded',
                      style: TextStyle(fontSize: 13, color: needed > 0 ? Colors.white70 : AppColors.muted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: needed > 0 ? Colors.white : AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _Look {
  const _Look(this.icon, this.color, this.soft, this.title, this.text);
  final IconData icon;
  final Color color;
  final Color soft;
  final String title;
  final String text;
}

const _looks = {
  'pending': _Look(
    Icons.schedule,
    AppColors.amber,
    AppColors.amberSoft,
    'Your account is under review',
    'An admin is checking your details. We will let you know as soon as it is approved.',
  ),
  'under_review': _Look(
    Icons.schedule,
    AppColors.amber,
    AppColors.amberSoft,
    'Your account is under review',
    'An admin is checking your details now. We will let you know as soon as it is approved.',
  ),
  'info_requested': _Look(
    Icons.info_outline,
    AppColors.amber,
    AppColors.amberSoft,
    'More information needed',
    'The admin needs something more before approving your account.',
  ),
  'rejected': _Look(
    Icons.block,
    AppColors.red,
    AppColors.redSoft,
    'Application not approved',
    'Your account was not approved. Contact the admin if you think this is a mistake.',
  ),
  'approved': _Look(
    Icons.verified_outlined,
    AppColors.green,
    AppColors.greenSoft,
    'You are approved',
    'Your account is verified. You can start accepting jobs.',
  ),
};

// Progress list: account created → details sent → admin review → ready to work
class _Steps extends StatelessWidget {
  const _Steps({required this.status, required this.isManager, required this.docsNeeded});
  final String status;
  final bool isManager;
  final int docsNeeded;

  @override
  Widget build(BuildContext context) {
    final approved = status == 'approved';
    final reviewText = switch (status) {
      'approved' => 'Done',
      'rejected' => 'Not approved',
      'info_requested' => 'Waiting for your reply',
      'under_review' => 'In progress',
      _ => 'Waiting in queue',
    };
    final reviewColor = status == 'rejected' ? AppColors.red : AppColors.amber;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.borderLight),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          const _Step(state: _StepState.done, title: 'Account created', text: 'Your details were saved'),
          _Step(
            state: approved || docsNeeded == 0 ? _StepState.done : _StepState.current,
            title: 'Documents uploaded',
            text: approved || docsNeeded == 0
                ? (isManager ? 'Company registration' : 'Licence, NIC and port pass')
                : '$docsNeeded still needed',
          ),
          _Step(
            state: approved ? _StepState.done : _StepState.current,
            title: 'Admin review',
            text: reviewText,
            currentColor: reviewColor,
          ),
          _Step(
            state: approved ? _StepState.done : _StepState.todo,
            title: 'Ready to work',
            text: isManager
                ? (approved ? 'You can create jobs' : 'You can create jobs after approval')
                : (approved ? 'You can accept jobs' : 'You can accept jobs after approval'),
            last: true,
          ),
        ],
      ),
    );
  }
}

enum _StepState { done, current, todo }

class _Step extends StatelessWidget {
  const _Step({
    required this.state,
    required this.title,
    required this.text,
    this.currentColor = AppColors.amber,
    this.last = false,
  });

  final _StepState state;
  final String title;
  final String text;
  final Color currentColor;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final Widget dot = switch (state) {
      _StepState.done => Container(
        width: 28,
        height: 28,
        decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
        child: const Icon(Icons.check, color: Colors.white, size: 16),
      ),
      _StepState.current => Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: currentColor.withValues(alpha: 0.1),
          shape: BoxShape.circle,
          border: Border.all(color: currentColor, width: 2),
        ),
      ),
      _StepState.todo => Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border, width: 2),
        ),
      ),
    };

    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          dot,
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: state == _StepState.todo ? AppColors.muted : AppColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: state == _StepState.current ? FontWeight.w600 : FontWeight.w400,
                    color: state == _StepState.current ? currentColor : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
