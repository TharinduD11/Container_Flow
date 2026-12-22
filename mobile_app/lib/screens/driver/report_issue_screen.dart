import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../services/api.dart';
import '../../theme.dart';

// SOS / report an issue on a job. The manager and the admin are alerted.
class ReportIssueScreen extends StatefulWidget {
  const ReportIssueScreen({super.key, required this.job, this.position});
  final Map<String, dynamic> job;
  final LatLng? position;

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _IssueType {
  const _IssueType(this.value, this.label, this.icon);
  final String value;
  final String label;
  final IconData icon;
}

const _types = [
  _IssueType('accident', 'Accident', Icons.car_crash_outlined),
  _IssueType('breakdown', 'Breakdown', Icons.build_outlined),
  _IssueType('delay', 'Delay', Icons.schedule),
  _IssueType('load_issue', 'Load issue', Icons.inventory_2_outlined),
  _IssueType('other', 'Other', Icons.more_horiz),
];

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  String? _type;
  final _details = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_type == null) return showMessage(context, 'Choose what happened');
    setState(() => _sending = true);
    try {
      await Api.reportIncident({
        'job_id': widget.job['id'],
        'type': _type,
        'description': _details.text.trim(),
        if (widget.position != null) 'latitude': widget.position!.latitude,
        if (widget.position != null) 'longitude': widget.position!.longitude,
      });
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        showMessage(context, e.message);
        setState(() => _sending = false);
      }
    }
  }

  void _emergencyNumbers() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Emergency numbers'),
        content: const Text('Police: 119\nAmbulance (Suwa Seriya): 1990\nFire and rescue: 110'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Report an issue', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          Text('${job['job_code']} · ${job['pickup_location']} → ${job['delivery_location']}',
              style: const TextStyle(fontSize: 13, color: AppColors.muted), overflow: TextOverflow.ellipsis),
        ]),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  Material(
                    color: AppColors.redSoft,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Color(0xFFFECACA)),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _emergencyNumbers,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        child: Row(children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: AppColors.red,
                            child: Icon(Icons.phone, color: Colors.white, size: 20),
                          ),
                          SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Someone is hurt?',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFFB91C1C))),
                              Text('Call emergency services first',
                                  style: TextStyle(fontSize: 13, color: Color(0xFF7F1D1D))),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const FieldLabel('What happened?'),
                  const SizedBox(height: 4),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.35,
                    children: _types.map(_typeButton).toList(),
                  ),
                  const SizedBox(height: 20),
                  const FieldLabel('Details'),
                  TextField(
                    controller: _details,
                    maxLines: 4,
                    decoration: const InputDecoration(hintText: 'What happened and where are you?'),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: widget.position != null ? AppColors.greenSoft : AppColors.background,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.location_on_outlined,
                          size: 18, color: widget.position != null ? const Color(0xFF0E6B4C) : AppColors.muted),
                      const SizedBox(width: 6),
                      Text(widget.position != null ? 'Your location is added' : 'Location not available',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: widget.position != null ? const Color(0xFF0E6B4C) : AppColors.muted,
                          )),
                    ]),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(children: [
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.red, minimumSize: const Size.fromHeight(56)),
                  onPressed: _sending ? null : _send,
                  child: _sending
                      ? const SizedBox(
                          width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Send report', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 8),
                const Text('Your manager and the admin are alerted at once',
                    style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _typeButton(_IssueType t) {
    final on = _type == t.value;
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? AppColors.redSoft : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: on ? AppColors.red : AppColors.borderLight, width: on ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _type = t.value),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(t.icon, color: on ? const Color(0xFFB91C1C) : const Color(0xFF334155)),
            const SizedBox(height: 6),
            Text(t.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: on ? const Color(0xFFB91C1C) : const Color(0xFF334155),
                )),
          ]),
        ),
      ),
    );
  }
}
