import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../services/phone_alerts.dart';
import '../../theme.dart';
import '../login_screen.dart';
import '../profile_screen.dart';
import '../alerts_screen.dart';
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

  @override
  void initState() {
    super.initState();
    // Phone banners for new notifications; also keeps the Alerts badge up to date
    PhoneAlerts.start(
      userId: widget.me['id'] as int,
      onUnread: (n) {
        if (mounted) setState(() => _unread = n);
      },
      onTap: _openFromBanner,
    );
  }

  @override
  void dispose() {
    PhoneAlerts.stop();
    super.dispose();
  }

  // Tapping a banner: job news opens Jobs, everything else opens Alerts
  void _openFromBanner(String type) {
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    _select(type == 'job' ? 1 : 2);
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
    PhoneAlerts.stop();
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
      ProfileScreen(me: widget.me, onSignOut: _signOut),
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
