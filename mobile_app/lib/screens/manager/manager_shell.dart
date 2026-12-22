import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../login_screen.dart';
import '../profile_screen.dart';
import 'fleet_screen.dart';
import 'home_screen.dart';
import 'jobs_screen.dart';
import 'live_map_screen.dart';

// Manager app frame: bottom navigation with Home, Jobs, Live map, Fleet and Profile
class ManagerShell extends StatefulWidget {
  const ManagerShell({super.key, required this.me});
  final Map<String, dynamic> me;

  @override
  State<ManagerShell> createState() => _ManagerShellState();
}

class _ManagerShellState extends State<ManagerShell> {
  int _tab = 0;
  final Set<int> _opened = {0}; // tabs are built the first time they are opened
  final _jobsKey = GlobalKey<ManagerJobsScreenState>();
  final _mapKey = GlobalKey<LiveMapScreenState>();
  final _fleetKey = GlobalKey<FleetScreenState>();

  void _select(int i) {
    setState(() {
      _tab = i;
      _opened.add(i);
    });
    if (i == 1) _jobsKey.currentState?.reload();
    if (i == 2) _mapKey.currentState?.reload();
    if (i == 3) _fleetKey.currentState?.reload();
  }

  Future<void> _signOut() async {
    await Api.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      ManagerHomeScreen(me: widget.me),
      ManagerJobsScreen(key: _jobsKey),
      LiveMapScreen(key: _mapKey),
      FleetScreen(key: _fleetKey),
      ProfileScreen(me: widget.me, onSignOut: _signOut),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(
        index: _tab,
        children: [for (var i = 0; i < pages.length; i++) _opened.contains(i) ? pages[i] : const SizedBox.shrink()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _select,
        backgroundColor: Colors.white,
        indicatorColor: AppColors.blueSoft,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'Jobs',
          ),
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Live map'),
          NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            selectedIcon: Icon(Icons.local_shipping),
            label: 'Fleet',
          ),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}
