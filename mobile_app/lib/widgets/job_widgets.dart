import 'package:flutter/material.dart';

import '../theme.dart';
import '../utils/format.dart';

// White rounded card used across the driver screens
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: AppColors.borderLight),
    );
    return Material(
      color: Colors.white,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final look = jobStatus(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: look.soft, borderRadius: BorderRadius.circular(999)),
      child: Text(
        look.label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: look.color),
      ),
    );
  }
}

class InfoChip extends StatelessWidget {
  const InfoChip(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)),
    child: Text(text, style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
  );
}

// Pickup → delivery with the dot-and-line marker from the mockup
class RouteView extends StatelessWidget {
  const RouteView({super.key, required this.job});
  final Map<String, dynamic> job;

  @override
  Widget build(BuildContext context) {
    Widget place(String name, String note) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text),
        ),
        Text(note, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Column(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.blue, width: 2.5),
                ),
              ),
              Container(width: 2, height: 30, color: AppColors.border),
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              place(job['pickup_location'] ?? '', 'Pickup · ${friendlyTime(job['pickup_time'])}'),
              const SizedBox(height: 14),
              place(
                job['delivery_location'] ?? '',
                job['delivered_at'] != null ? 'Delivered · ${friendlyTime(job['delivered_at'])}' : 'Delivery',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class EmptyBox extends StatelessWidget {
  const EmptyBox({super.key, required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: AppColors.muted),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
            ],
          ),
        ),
      ],
    ),
  );
}

// Round truck marker for maps: blue when moving, amber when delayed, red when the driver needs help
class TruckDot extends StatelessWidget {
  const TruckDot({super.key, required this.status, this.alert = false, this.selected = false});
  final String status;
  final bool alert;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = alert
        ? AppColors.red
        : status == 'delayed'
        ? AppColors.amber
        : AppColors.blue;
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: selected ? 4 : 3),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: selected ? 12 : 6)],
      ),
      child: Icon(alert ? Icons.priority_high : Icons.local_shipping, color: Colors.white, size: 16),
    );
  }
}
