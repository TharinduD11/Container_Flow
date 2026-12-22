import 'package:flutter/material.dart';

import '../theme.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _two(int n) => n.toString().padLeft(2, '0');

// "Today 08:30", "Tomorrow 07:00" or "24 Dec 09:15"
String friendlyTime(String? iso) {
  if (iso == null) return '';
  final t = DateTime.parse(iso).toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = DateTime(t.year, t.month, t.day).difference(today).inDays;
  final clock = '${_two(t.hour)}:${_two(t.minute)}';
  if (diff == 0) return 'Today $clock';
  if (diff == 1) return 'Tomorrow $clock';
  if (diff == -1) return 'Yesterday $clock';
  return '${t.day} ${_months[t.month - 1]} $clock';
}

String greeting() {
  final h = DateTime.now().hour;
  return h < 12
      ? 'Good morning'
      : h < 17
      ? 'Good afternoon'
      : 'Good evening';
}

// Job status → label and colours (same names as the admin dashboard)
class StatusLook {
  const StatusLook(this.label, this.color, this.soft);
  final String label;
  final Color color;
  final Color soft;
}

StatusLook jobStatus(String status) => switch (status) {
  'assigned' => const StatusLook('New request', AppColors.blue, AppColors.blueSoft),
  'accepted' => const StatusLook('Accepted', Color(0xFF1059C8), AppColors.blueSoft),
  'on_the_way' => const StatusLook('On the way', Color(0xFF1059C8), AppColors.blueSoft),
  'picked_up' => const StatusLook('Picked up', Color(0xFF1059C8), AppColors.blueSoft),
  'delayed' => const StatusLook('Delayed', AppColors.amber, AppColors.amberSoft),
  'delivered' => const StatusLook('Delivered', AppColors.green, AppColors.greenSoft),
  'completed' => const StatusLook('Completed', AppColors.green, AppColors.greenSoft),
  'cancelled' => const StatusLook('Cancelled', AppColors.red, AppColors.redSoft),
  _ => const StatusLook('Pending', AppColors.muted, Color(0xFFF1F5F9)),
};

// Incident type → title shown to the manager
String incidentTitle(String? type) => switch (type) {
  'accident' => 'Accident reported',
  'breakdown' => 'Breakdown reported',
  'delay' => 'Delay reported',
  'load_issue' => 'Load issue reported',
  _ => 'Issue reported',
};

String incidentStatus(String? status) => switch (status) {
  'in_progress' => 'Being handled',
  'resolved' => 'Resolved',
  _ => 'Open',
};
