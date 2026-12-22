import 'package:flutter/material.dart';

import '../theme.dart';
import 'driver_register_screen.dart';
import 'manager/manager_register_screen.dart';

enum _Role { manager, driver }

class RoleScreen extends StatefulWidget {
  const RoleScreen({super.key});

  @override
  State<RoleScreen> createState() => _RoleScreenState();
}

class _RoleScreenState extends State<RoleScreen> {
  _Role _role = _Role.driver;

  void _continue() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _role == _Role.manager ? const ManagerRegisterScreen() : const DriverRegisterScreen(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Create your account',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: AppColors.text)),
              const SizedBox(height: 8),
              const Text(
                'Tell us how you will use ContainerFlow. An admin checks every new account before it goes live.',
                style: TextStyle(fontSize: 15, height: 1.5, color: AppColors.muted),
              ),
              const SizedBox(height: 28),
              _RoleCard(
                icon: Icons.business_center_outlined,
                iconColor: AppColors.blue,
                iconBg: AppColors.blueSoft,
                title: "I'm a Manager",
                text: 'Register your transport company, create jobs and assign drivers.',
                selected: _role == _Role.manager,
                onTap: () => setState(() => _role = _Role.manager),
              ),
              const SizedBox(height: 16),
              _RoleCard(
                icon: Icons.person_pin_circle_outlined,
                iconColor: AppColors.green,
                iconBg: AppColors.greenSoft,
                title: "I'm a Driver",
                text: 'Join a company or work on your own. Accept jobs and update their progress.',
                selected: _role == _Role.driver,
                onTap: () => setState(() => _role = _Role.driver),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppColors.borderLight),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('You will need', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    SizedBox(height: 10),
                    _Need('NIC number and phone number'),
                    _Need('Company registration (managers)'),
                    _Need('Driving licence details (drivers)'),
                  ],
                ),
              ),
              const Spacer(),
              FilledButton(onPressed: _continue, child: const Text('Continue')),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Already have an account?', style: TextStyle(fontSize: 14, color: AppColors.muted)),
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Sign in')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: selected ? AppColors.blue : AppColors.borderLight, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: iconColor, size: 26),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(text, style: const TextStyle(fontSize: 14, height: 1.45, color: AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Need extends StatelessWidget {
  const _Need(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(color: AppColors.blue, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Text(text, style: const TextStyle(fontSize: 14, color: Color(0xFF475569))),
          ],
        ),
      );
}
