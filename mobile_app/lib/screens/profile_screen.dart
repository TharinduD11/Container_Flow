import 'package:flutter/material.dart';

import '../theme.dart';
import 'documents_screen.dart';

// Profile tab (drivers and managers): name, contact details and sign out
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.me, required this.onSignOut});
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(me['full_name'] ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(me['email'] ?? '', style: const TextStyle(color: AppColors.muted)),
                if (me['phone'] != null) Text(me['phone'], style: const TextStyle(color: AppColors.muted)),
                if (me['company_name'] != null) ...[
                  const SizedBox(height: 8),
                  Text(me['company_name'], style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.borderLight),
            ),
            child: ListTile(
              leading: const Icon(Icons.description_outlined, color: AppColors.blue),
              title: Text(
                me['role'] == 'manager' ? 'Company documents' : 'My documents',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Upload or replace, see review status'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DocumentsScreen())),
            ),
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
