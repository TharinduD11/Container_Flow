import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../../widgets/job_widgets.dart';

// Fleet tab: the drivers the manager can use and the company's trucks.
// Trucks can be added and their status changed (available / on a trip / maintenance).
class FleetScreen extends StatefulWidget {
  const FleetScreen({super.key});

  @override
  State<FleetScreen> createState() => FleetScreenState();
}

class FleetScreenState extends State<FleetScreen> {
  List<Map<String, dynamic>>? _drivers;
  List<Map<String, dynamic>>? _trucks;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final results = await Future.wait([Api.fleetDrivers(), Api.trucks()]);
      if (!mounted) return;
      setState(() {
        _drivers = results[0];
        _trucks = results[1];
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Fleet', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  ),
                  TextButton.icon(onPressed: _addTruck, icon: const Icon(Icons.add), label: const Text('Add truck')),
                ],
              ),
            ),
            TabBar(
              labelColor: AppColors.blue,
              unselectedLabelColor: AppColors.muted,
              indicatorColor: AppColors.blue,
              labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: _drivers == null ? 'Drivers' : 'Drivers (${_drivers!.length})'),
                Tab(text: _trucks == null ? 'Trucks' : 'Trucks (${_trucks!.length})'),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!, style: const TextStyle(color: AppColors.red)),
              ),
            Expanded(
              child: TabBarView(
                children: [
                  _list(
                    _drivers,
                    _driverRow,
                    const EmptyBox(
                      icon: Icons.badge_outlined,
                      title: 'No drivers yet',
                      text: 'Drivers appear here after the admin verifies them',
                    ),
                  ),
                  _list(
                    _trucks,
                    _truckRow,
                    const EmptyBox(
                      icon: Icons.local_shipping_outlined,
                      title: 'No trucks yet',
                      text: 'Tap Add truck to add your first truck',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(List<Map<String, dynamic>>? items, Widget Function(Map<String, dynamic>) row, Widget empty) {
    if (items == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: items.isEmpty
            ? [empty]
            : items.map((i) => Padding(padding: const EdgeInsets.only(bottom: 10), child: row(i))).toList(),
      ),
    );
  }

  Widget _pill(String text, Color color, Color soft) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999)),
    child: Text(
      text,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
    ),
  );

  // ---------- Drivers ----------
  Widget _driverRow(Map<String, dynamic> d) {
    final name = d['full_name'] as String? ?? '';
    final rating = (d['avg_rating'] as num?) ?? 0;
    final pill = d['on_trip'] == true
        ? _pill('On a trip', const Color(0xFF1059C8), AppColors.blueSoft)
        : d['is_available'] == true
        ? _pill('Available', AppColors.green, AppColors.greenSoft)
        : _pill('Off duty', AppColors.muted, const Color(0xFFF1F5F9));
    final details = [
      rating > 0 ? '★ ${rating.toStringAsFixed(1)}' : 'No ratings yet',
      '${d['completed_trips']} trips',
      'Licence ${d['licence_class'] ?? '—'}',
    ].join(' · ');

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.blueSoft,
            child: Text(
              name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
              style: const TextStyle(color: AppColors.blue, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text(details, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                Text(
                  [d['phone'], d['company_id'] == null ? 'Independent driver' : null].whereType<String>().join(' · '),
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          pill,
        ],
      ),
    );
  }

  // ---------- Trucks ----------
  static const _truckStatuses = {'available': 'Available', 'on_trip': 'On a trip', 'maintenance': 'Maintenance'};

  Widget _truckPill(String status) => switch (status) {
    'on_trip' => _pill('On a trip', const Color(0xFF1059C8), AppColors.blueSoft),
    'maintenance' => _pill('Maintenance', AppColors.amber, AppColors.amberSoft),
    _ => _pill('Available', AppColors.green, AppColors.greenSoft),
  };

  Widget _truckRow(Map<String, dynamic> t) => AppCard(
    onTap: () => _changeTruckStatus(t),
    padding: const EdgeInsets.all(14),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.local_shipping_outlined, color: AppColors.text),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t['plate_number'], style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              Text(
                [
                  t['model'],
                  '${t['container_capacity_ft']} ft',
                  'Licence ${t['required_licence_class']}',
                ].whereType<String>().join(' · '),
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _truckPill(t['status']),
      ],
    ),
  );

  Future<void> _changeTruckStatus(Map<String, dynamic> truck) async {
    final status = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  '${truck['plate_number']} status',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              for (final entry in _truckStatuses.entries)
                ListTile(
                  title: Text(entry.value),
                  trailing: truck['status'] == entry.key ? const Icon(Icons.check, color: AppColors.blue) : null,
                  onTap: () => Navigator.pop(context, entry.key),
                ),
            ],
          ),
        ),
      ),
    );
    if (status == null || status == truck['status']) return;
    try {
      await Api.updateTruck(truck['id'], {'status': status});
      if (mounted) showMessage(context, '${truck['plate_number']} is now ${_truckStatuses[status]!.toLowerCase()}');
      reload();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _addTruck() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => const _AddTruckSheet(),
    );
    if (added == true) {
      if (mounted) showMessage(context, 'Truck added');
      reload();
    }
  }
}

class _AddTruckSheet extends StatefulWidget {
  const _AddTruckSheet();

  @override
  State<_AddTruckSheet> createState() => _AddTruckSheetState();
}

class _AddTruckSheetState extends State<_AddTruckSheet> {
  final _form = GlobalKey<FormState>();
  final _plate = TextEditingController();
  final _model = TextEditingController();
  int _size = 40;
  String _licence = 'CE';
  bool _saving = false;

  @override
  void dispose() {
    _plate.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await Api.addTruck({
        'plate_number': _plate.text.trim(),
        'model': _model.text.trim().isEmpty ? null : _model.text.trim(),
        'container_capacity_ft': _size,
        'required_licence_class': _licence,
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Add truck', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              const FieldLabel('Plate number'),
              TextFormField(
                controller: _plate,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(hintText: 'e.g. WP LK-4821'),
                validator: (v) => v == null || v.trim().length < 4 ? 'Enter the plate number' : null,
              ),
              const SizedBox(height: 14),
              const FieldLabel('Model (optional)'),
              TextFormField(
                controller: _model,
                decoration: const InputDecoration(hintText: 'e.g. Isuzu Giga'),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Container size it can carry'),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 20, label: Text('20 ft')),
                  ButtonSegment(value: 40, label: Text('40 ft')),
                  ButtonSegment(value: 45, label: Text('45 ft')),
                ],
                selected: {_size},
                onSelectionChanged: (s) => setState(() => _size = s.first),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Licence class needed'),
              DropdownButtonFormField<String>(
                initialValue: _licence,
                items: const [
                  DropdownMenuItem(value: 'B', child: Text('B – light vehicle')),
                  DropdownMenuItem(value: 'C1', child: Text('C1 – medium lorry')),
                  DropdownMenuItem(value: 'C', child: Text('C – heavy vehicle')),
                  DropdownMenuItem(value: 'CE', child: Text('CE – heavy with trailer')),
                ],
                onChanged: (v) => setState(() => _licence = v ?? 'CE'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Save truck'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
