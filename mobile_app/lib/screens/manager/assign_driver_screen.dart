import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../../utils/format.dart';

enum _Sort { best, nearest, rating }

// Choose a driver (and truck) for a job. The backend recommendation service ranks the drivers
// who can take the job (0–100 score with strengths and concerns) and lists who was left out and why.
// Changing the truck reloads the ranking, because the truck decides the licence class needed.
class AssignDriverScreen extends StatefulWidget {
  const AssignDriverScreen({super.key, required this.job});
  final Map<String, dynamic> job;

  @override
  State<AssignDriverScreen> createState() => _AssignDriverScreenState();
}

class _AssignDriverScreenState extends State<AssignDriverScreen> {
  List<Map<String, dynamic>>? _drivers;
  List<Map<String, dynamic>> _notEligible = [];
  Map<String, dynamic> _weights = {};
  String _licence = '';
  List<Map<String, dynamic>> _trucks = [];
  int? _driverId;
  int? _truckId;
  _Sort _sort = _Sort.best;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final trucks = await Api.trucks('available');
      if (!mounted) return;
      _trucks = trucks;
      _truckId = widget.job['truck_id'] ?? _matchingTruck(trucks);
      await _rank();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  // Ask the backend for the ranking for the chosen truck
  Future<void> _rank() async {
    try {
      final r = await Api.recommendations(widget.job['id'], _truckId);
      if (!mounted) return;
      final drivers = List<Map<String, dynamic>>.from(r['data']);
      setState(() {
        _drivers = drivers;
        _notEligible = List<Map<String, dynamic>>.from(r['not_eligible']);
        _weights = Map<String, dynamic>.from(r['weights']);
        _licence = r['required_licence'] ?? '';
        _error = null;
        if (!drivers.any((d) => d['id'] == _driverId)) _driverId = drivers.isEmpty ? null : drivers.first['id'];
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  // First available truck that can carry this container size
  int? _matchingTruck(List<Map<String, dynamic>> trucks) {
    final size = widget.job['container_size_ft'] as int? ?? 40;
    final fit = trucks.where((t) => (t['container_capacity_ft'] as int) >= size);
    return fit.isEmpty ? null : fit.first['id'];
  }

  List<Map<String, dynamic>> _sorted(List<Map<String, dynamic>> list) {
    final copy = [...list]; // the backend already sends them best first
    switch (_sort) {
      case _Sort.best:
        break;
      case _Sort.nearest:
        copy.sort((a, b) => ((a['distance_km'] as num?) ?? 9999).compareTo((b['distance_km'] as num?) ?? 9999));
      case _Sort.rating:
        copy.sort((a, b) => (b['avg_rating'] as num).compareTo(a['avg_rating'] as num));
    }
    return copy;
  }

  Future<void> _assign() async {
    final driver = _drivers!.firstWhere((d) => d['id'] == _driverId);
    setState(() => _saving = true);
    try {
      await Api.assignJob(widget.job['id'], _driverId!, _truckId);
      if (!mounted) return;
      showMessage(context, '${widget.job['job_code']} sent to ${driver['full_name']}');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        showMessage(context, e.message);
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _chooseTruck() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Choose a truck', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            ListTile(
              leading: const Icon(Icons.block),
              title: const Text('No truck for now'),
              onTap: () => Navigator.pop(context, -1),
            ),
            ..._trucks.map(
              (t) => ListTile(
                leading: const Icon(Icons.local_shipping_outlined),
                title: Text(t['plate_number']),
                subtitle: Text(
                  '${t['container_capacity_ft']} ft · licence ${t['required_licence_class']}'
                  '${t['model'] != null ? ' · ${t['model']}' : ''}',
                ),
                trailing: t['id'] == _truckId ? const Icon(Icons.check, color: AppColors.blue) : null,
                onTap: () => Navigator.pop(context, t['id'] as int),
              ),
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _truckId = picked == -1 ? null : picked);
    _rank();
  }

  // Explains the score: the six criteria and their weights
  void _explain() {
    const names = {
      'distance': ('Distance to pickup', 'Closer drivers reach the port sooner'),
      'rating': ('Rating', 'Average rating from managers'),
      'on_time': ('On-time pickups', 'Pickups within 15 minutes of the time'),
      'experience': ('Experience', 'Years of driving and completed trips'),
      'safety': ('Safety', 'Few accidents, load issues and complaints'),
      'acceptance': ('Acceptance', 'Accepts the jobs that are sent'),
    };
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          children: [
            const Text('How drivers are ranked', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              'Only drivers who are verified, available, not on a trip, hold licence $_licence or higher and have '
              'no expired documents are ranked. Each one gets a score out of 100 from these criteria:',
              style: const TextStyle(fontSize: 14, height: 1.4, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            for (final e in names.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 48,
                      child: Text(
                        '${(((_weights[e.key] as num?) ?? 0) * 100).round()}%',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.blue),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.value.$1, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          Text(e.value.$2, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            const Text(
              'New drivers start from a fair middle value, so they are not always last.',
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final drivers = _drivers;
    final chosen = drivers?.where((d) => d['id'] == _driverId).firstOrNull;
    final best = drivers == null || drivers.isEmpty ? null : drivers.first['id'];
    final truck = _trucks.where((t) => t['id'] == _truckId).firstOrNull;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text('Assign a driver', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'How drivers are ranked',
            onPressed: drivers == null ? null : _explain,
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: drivers == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, textAlign: TextAlign.center),
                    ),
            )
          : RefreshIndicator(
              onRefresh: _rank,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                children: [
                  _box(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${job['pickup_location']} → ${job['delivery_location']}',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                              ),
                            ),
                            Text(job['job_code'], style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${friendlyTime(job['pickup_time'])} · ${job['container_size_ft']} ft container · '
                          'needs licence $_licence',
                          style: const TextStyle(fontSize: 13, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: AppColors.borderLight),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      leading: const Icon(Icons.local_shipping_outlined, color: AppColors.muted),
                      title: const Text('Truck', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      subtitle: Text(
                        truck == null
                            ? (_trucks.isEmpty ? 'No available trucks (add them in Fleet)' : 'No truck selected')
                            : '${truck['plate_number']} · ${truck['container_capacity_ft']} ft · '
                                  'licence ${truck['required_licence_class']}',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.text),
                      ),
                      trailing: _trucks.isEmpty
                          ? null
                          : TextButton(onPressed: _chooseTruck, child: const Text('Change')),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    children: [
                      _sortChip('Best match', _Sort.best),
                      _sortChip('Nearest', _Sort.nearest),
                      _sortChip('Top rated', _Sort.rating),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (drivers.isEmpty)
                    _box(
                      const Text(
                        'No driver can take this job right now. Drivers appear here when they turn on Available '
                        'in their app and hold the licence needed.',
                        style: TextStyle(fontSize: 14, height: 1.45, color: AppColors.muted),
                      ),
                    )
                  else
                    ..._sorted(drivers).map((d) => _driverRow(d, d['id'] == best)),
                  if (_notEligible.isNotEmpty) ...[const SizedBox(height: 6), _notEligibleBox()],
                ],
              ),
            ),
      bottomNavigationBar: drivers == null || drivers.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: FilledButton(
                  onPressed: _saving || chosen == null ? null : _assign,
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(
                          chosen == null
                              ? 'Choose a driver'
                              : 'Assign ${(chosen['full_name'] as String).split(' ').first}',
                        ),
                ),
              ),
            ),
    );
  }

  Widget _box(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.borderLight),
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );

  Widget _sortChip(String label, _Sort value) => ChoiceChip(
    label: Text(label),
    selected: _sort == value,
    showCheckmark: false,
    onSelected: (_) => setState(() => _sort = value),
    selectedColor: AppColors.text,
    labelStyle: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: _sort == value ? Colors.white : const Color(0xFF334155),
    ),
    backgroundColor: Colors.white,
    side: BorderSide(color: _sort == value ? AppColors.text : AppColors.border),
    shape: const StadiumBorder(),
  );

  Widget _tag(String text, Color color, Color soft) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999)),
    child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color)),
  );

  Widget _reason(IconData icon, String text, Color color) => Padding(
    padding: const EdgeInsets.only(top: 3),
    child: Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
        ),
      ],
    ),
  );

  Widget _driverRow(Map<String, dynamic> d, bool recommended) {
    final on = d['id'] == _driverId;
    final name = d['full_name'] as String;
    final score = d['score'] as int;
    final scoreColor = score >= 80
        ? AppColors.green
        : score >= 60
        ? AppColors.blue
        : AppColors.amber;
    final details = [
      'Class ${d['licence_class']}',
      if (d['phone'] != null) d['phone'],
      d['company_name'] ?? 'Independent',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: on,
        button: true,
        label: '$name, match $score out of 100',
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: on ? AppColors.blue : AppColors.borderLight, width: on ? 2 : 1),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _driverId = d['id']),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Match score ring
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: score / 100,
                            strokeWidth: 4,
                            color: scoreColor,
                            backgroundColor: AppColors.borderLight,
                          ),
                        ),
                        Text(
                          '$score',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: scoreColor),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                            if (recommended) _tag('BEST MATCH', const Color(0xFF0E6B4C), AppColors.greenSoft),
                            if (d['is_new'] == true) _tag('NEW', const Color(0xFF1059C8), AppColors.blueSoft),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(details, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                        for (final s in List<String>.from(d['strengths']))
                          _reason(Icons.check_circle, s, AppColors.green),
                        for (final c in List<String>.from(d['concerns']))
                          _reason(Icons.error_outline, c, AppColors.amber),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Icon(
                      on ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: on ? AppColors.blue : AppColors.border,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Drivers who were left out, with the reason
  Widget _notEligibleBox() => Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.borderLight),
        borderRadius: BorderRadius.circular(16),
      ),
      child: ExpansionTile(
        shape: const RoundedRectangleBorder(),
        title: Text(
          '${_notEligible.length} driver${_notEligible.length == 1 ? '' : 's'} not eligible',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          for (final d in _notEligible)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(child: Text(d['full_name'], style: const TextStyle(fontSize: 14))),
                  Text(d['reason'], style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
