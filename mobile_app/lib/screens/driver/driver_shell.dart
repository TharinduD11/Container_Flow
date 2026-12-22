import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../login_screen.dart';
import 'alerts_screen.dart';
import 'home_screen.dart';
import 'jobs_screen.dart';

// Driver app frame: bottom navigation with Home, Jobs, Alerts and Profile
class DriverShell extends StatefulWidget {
  const DriverShell({super.key, required this.me});
  final Map<String, dynamic> me;

  @override
  State<DriverShell> createState() => _DriverShellState();
}

class _DriverShellState extends State<DriverShell> {
  int _tab = 0;
  int _unread = 0;
  final Set<int> _opened = {0}; // tabs are built the first time they are opened
  final _jobsKey = GlobalKey<DriverJobsScreenState>();
  final _alertsKey = GlobalKey<AlertsScreenState>();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _checkUnread();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _checkUnread());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _checkUnread() async {
    try {
      final data = await Api.notifications();
      if (mounted) setState(() => _unread = data['unread'] as int);
    } on ApiException {
      // keep the last count
    }
  }

  void _select(int i) {
    setState(() {
      _tab = i;
      _opened.add(i);
    });
    if (i == 1) _jobsKey.currentState?.reload();
    if (i == 2) _alertsKey.currentState?.reload();
  }

  Future<void> _signOut() async {
    await Api.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DriverHomeScreen(me: widget.me, onOpenAlerts: () => _select(2)),
      DriverJobsScreen(key: _jobsKey),
      AlertsScreen(key: _alertsKey, onRead: () => setState(() => _unread = 0)),
      _Profile(me: widget.me, onSignOut: _signOut),
    ];

    Widget alertsIcon(IconData icon) => Badge(
          isLabelVisible: _unread > 0,
          label: Text('$_unread'),
          child: Icon(icon),
        );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(
        index: _tab,
        children: [for (var i = 0; i < pages.length; i++) _opened.contains(i) ? pages[i] : const SizedBox()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _select,
        backgroundColor: Colors.white,
        indicatorColor: AppColors.blueSoft,
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          const NavigationDestination(
              icon: Icon(Icons.assignment_outlined), selectedIcon: Icon(Icons.assignment), label: 'Jobs'),
          NavigationDestination(
              icon: alertsIcon(Icons.notifications_none),
              selectedIcon: alertsIcon(Icons.notifications),
              label: 'Alerts'),
          const NavigationDestination(
              icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}

class _Profile extends StatelessWidget {
  const _Profile({required this.me, required this.onSignOut});
  final Map<String, dynamic> me;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Profile', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppColors.borderLight),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(me['full_name'] ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(me['email'] ?? '', style: const TextStyle(color: AppColors.muted)),
                  if (me['phone'] != null) Text(me['phone'], style: const TextStyle(color: AppColors.muted)),
                ]),
              ),
              const Spacer(),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.red,
                  side: const BorderSide(color: AppColors.red, width: 1.5),
                ),
                onPressed: onSignOut,
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      );
}
