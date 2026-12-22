import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../utils/format.dart';

// Alerts (drivers and managers): notifications from the backend (new jobs, verification, emergencies)
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key, required this.onRead});
  final VoidCallback onRead;

  @override
  State<AlertsScreen> createState() => AlertsScreenState();
}

class AlertsScreenState extends State<AlertsScreen> {
  List<Map<String, dynamic>>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  // Loads the list, then marks everything as read
  Future<void> reload() async {
    try {
      final data = await Api.notifications();
      if (!mounted) return;
      setState(() {
        _items = List<Map<String, dynamic>>.from(data['data']);
        _error = null;
      });
      if ((data['unread'] as int) > 0) {
        await Api.markNotificationsRead();
        widget.onRead();
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          children: [
            const Text('Alerts', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            if (_error != null) Text(_error!, style: const TextStyle(color: AppColors.red)),
            if (items == null && _error == null)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (items != null && items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Column(
                  children: [
                    Icon(Icons.notifications_none, size: 40, color: AppColors.muted),
                    SizedBox(height: 10),
                    Text('No alerts yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    SizedBox(height: 4),
                    Text('New jobs and account updates show up here', style: TextStyle(color: AppColors.muted)),
                  ],
                ),
              )
            else if (items != null)
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppColors.borderLight),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: Color(0xFFEEF2F6)),
                      _tile(items[i]),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(Map<String, dynamic> n) {
    final (IconData icon, Color color, Color soft) = switch (n['type']) {
      'job' => (Icons.assignment_outlined, AppColors.blue, AppColors.blueSoft),
      'verification' => (Icons.verified_outlined, AppColors.green, AppColors.greenSoft),
      'emergency' => (Icons.warning_amber_rounded, AppColors.red, AppColors.redSoft),
      'document_expiry' => (Icons.description_outlined, AppColors.amber, AppColors.amberSoft),
      'rating' => (Icons.star_rounded, const Color(0xFFB45309), AppColors.amberSoft),
      _ => (Icons.notifications_none, AppColors.muted, AppColors.background),
    };
    final unread = n['is_read'] != true;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(n['title'] ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                if (n['body'] != null) ...[
                  const SizedBox(height: 2),
                  Text(n['body'], style: const TextStyle(fontSize: 13, height: 1.35, color: Color(0xFF475569))),
                ],
                const SizedBox(height: 4),
                Text(friendlyTime(n['created_at']), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          if (unread)
            Container(
              margin: const EdgeInsets.only(top: 6, left: 8),
              width: 8,
              height: 8,
              decoration: const BoxDecoration(color: AppColors.blue, shape: BoxShape.circle),
            ),
        ],
      ),
    );
  }
}
