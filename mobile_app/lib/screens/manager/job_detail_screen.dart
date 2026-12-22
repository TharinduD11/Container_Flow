import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/job_widgets.dart';
import '../../widgets/rating_widgets.dart';
import 'assign_driver_screen.dart';

// One job as the manager sees it: map with the driver's last position, details,
// driver, timeline and incidents. Actions depend on the status:
// pending → assign, assigned → reassign or cancel, accepted → cancel, delivered → complete.
class ManagerJobDetailScreen extends StatefulWidget {
  const ManagerJobDetailScreen({super.key, required this.jobId});
  final int jobId;

  @override
  State<ManagerJobDetailScreen> createState() => _ManagerJobDetailScreenState();
}

class _ManagerJobDetailScreenState extends State<ManagerJobDetailScreen> {
  Map<String, dynamic>? _job;
  String? _error;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final job = await Api.job(widget.jobId);
      if (!mounted) return;
      setState(() {
        _job = job;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _assign(Map<String, dynamic> job) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AssignDriverScreen(job: job)));
    _load();
  }

  Future<void> _setStatus(String status) async {
    if (status == 'cancelled') {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel this job?'),
          content: const Text('The driver will be told that the job was cancelled. This cannot be undone.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep job')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cancel job'),
            ),
          ],
        ),
      );
      if (sure != true) return;
    }
    setState(() => _busy = true);
    try {
      await Api.managerJobStatus(widget.jobId, status);
      if (mounted) showMessage(context, status == 'completed' ? 'Job marked as completed' : 'Job cancelled');
      await _load();
      // Straight after completing, ask for the driver's rating if it is not given yet
      if (status == 'completed' && mounted && _job != null && _job!['rating'] == null) await _rate(_job!);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _rate(Map<String, dynamic> job) async {
    final saved = await showRateDriverSheet(context, job);
    if (saved != true) return;
    if (mounted) showMessage(context, 'Rating saved');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: Text(job?['job_code'] ?? 'Job', style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: job == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton(onPressed: _load, child: const Text('Try again')),
                        ],
                      ),
                    ),
            )
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: SizedBox(height: 200, child: _map(job)),
                        ),
                        const SizedBox(height: 12),
                        _summary(job),
                        const SizedBox(height: 12),
                        _driverCard(job),
                        if (job['driver_id'] != null && ['delivered', 'completed'].contains(job['status'])) ...[
                          const SizedBox(height: 12),
                          _ratingCard(job),
                        ],
                        if ((job['incidents'] as List).isNotEmpty) ...[const SizedBox(height: 12), _incidents(job)],
                        const SizedBox(height: 12),
                        _timeline(job),
                      ],
                    ),
                  ),
                ),
                _actions(job),
              ],
            ),
    );
  }

  Widget _map(Map<String, dynamic> job) {
    LatLng? point(dynamic lat, dynamic lng) =>
        lat == null || lng == null ? null : LatLng(double.parse('$lat'), double.parse('$lng'));
    final pickup = point(job['pickup_latitude'], job['pickup_longitude']);
    final drop = point(job['delivery_latitude'], job['delivery_longitude']);
    final last = job['last_location'];
    final showTruck = ['accepted', 'on_the_way', 'picked_up', 'delayed'].contains(job['status']);
    final truck = last == null || !showTruck ? null : point(last['latitude'], last['longitude']);
    final points = [pickup, drop, truck].whereType<LatLng>().toList();

    if (points.isEmpty) {
      return Container(
        color: const Color(0xFFE6ECF2),
        alignment: Alignment.center,
        child: const Text('No map points for this job', style: TextStyle(color: AppColors.muted)),
      );
    }
    return FlutterMap(
      options: MapOptions(
        initialCameraFit: points.length > 1
            ? CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(36))
            : null,
        initialCenter: points.first,
        initialZoom: 12,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'lk.containerflow.containerflow_mobile',
        ),
        if (pickup != null && drop != null)
          PolylineLayer(
            polylines: [
              Polyline(points: [pickup, drop], strokeWidth: 4, color: AppColors.blue.withValues(alpha: 0.8)),
            ],
          ),
        MarkerLayer(
          markers: [
            if (pickup != null)
              Marker(
                point: pickup,
                width: 20,
                height: 20,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.blue, width: 4),
                  ),
                ),
              ),
            if (drop != null)
              Marker(
                point: drop,
                width: 32,
                height: 32,
                alignment: Alignment.topCenter,
                child: const Icon(Icons.location_on, color: AppColors.green, size: 32),
              ),
            if (truck != null)
              Marker(
                point: truck,
                width: 34,
                height: 34,
                child: TruckDot(status: job['status']),
              ),
          ],
        ),
      ],
    );
  }

  Widget _summary(Map<String, dynamic> job) {
    final details = [
      if (job['container_number'] != null) job['container_number'],
      '${job['container_size_ft']} ft',
      if (job['load_weight_kg'] != null) '${job['load_weight_kg']} kg',
      if (job['truck_plate'] != null) job['truck_plate'],
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  job['cargo_description'] ?? 'Container transport',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              StatusBadge(job['status']),
            ],
          ),
          const SizedBox(height: 14),
          RouteView(job: job),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in details) InfoChip('$d'),
              if (job['seal_number'] != null) InfoChip('Seal ${job['seal_number']}'),
              if (job['receiver_name'] != null) InfoChip('Received by ${job['receiver_name']}'),
            ],
          ),
          if (job['notes'] != null) ...[
            const SizedBox(height: 12),
            Text(job['notes'], style: const TextStyle(fontSize: 14, color: Color(0xFF475569))),
          ],
        ],
      ),
    );
  }

  Widget _driverCard(Map<String, dynamic> job) {
    final name = job['driver_name'] as String?;
    final last = job['last_location'];
    final seen = last == null
        ? null
        : [
            if (last['speed_kmh'] != null) '${double.parse('${last['speed_kmh']}').round()} km/h',
            'seen ${friendlyTime(last['recorded_at'])}',
          ].join(' · ');
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.blueSoft,
            child: name == null
                ? const Icon(Icons.person_outline, color: AppColors.blue)
                : Text(
                    name.substring(0, 1).toUpperCase(),
                    style: const TextStyle(color: AppColors.blue, fontWeight: FontWeight.w700),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name ?? 'No driver yet', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text(
                  name == null
                      ? 'Assign a driver to start this job'
                      : [job['driver_phone'], seen].whereType<String>().join(' · '),
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ratingCard(Map<String, dynamic> job) {
    final rating = job['rating'] as Map<String, dynamic>?;
    final first = (job['driver_name'] as String? ?? 'driver').split(' ').first;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: rating == null
          ? Row(
              children: [
                const Icon(Icons.star_outline_rounded, color: Color(0xFFF59E0B), size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'How did $first do? Your rating helps rank drivers for future jobs.',
                    style: const TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: () => _rate(job),
                  child: const Text('Rate'),
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Your rating', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          StarRow(score: rating['score'] as int),
                          const SizedBox(width: 6),
                          Text(
                            ratingWords[rating['score'] as int],
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      if (rating['comment'] != null) ...[
                        const SizedBox(height: 4),
                        Text(rating['comment'], style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
                      ],
                    ],
                  ),
                ),
                TextButton(onPressed: () => _rate(job), child: const Text('Edit')),
              ],
            ),
    );
  }

  Widget _incidents(Map<String, dynamic> job) {
    final list = List<Map<String, dynamic>>.from(job['incidents']);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Incidents', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          for (final i in list) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: i['status'] == 'resolved' ? AppColors.muted : AppColors.red,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${incidentTitle(i['type'])} · ${incidentStatus(i['status'])}',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        [i['description'], friendlyTime(i['created_at'])].whereType<String>().join(' · '),
                        style: const TextStyle(fontSize: 13, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _timeline(Map<String, dynamic> job) {
    final events = List<Map<String, dynamic>>.from(job['events']).reversed.toList();
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Timeline', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (events.isEmpty) const Text('No updates yet', style: TextStyle(color: AppColors.muted)),
          for (var i = 0; i < events.length; i++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          color: i == 0 ? jobStatus(events[i]['status']).color : AppColors.border,
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (i < events.length - 1) Expanded(child: Container(width: 2, color: AppColors.borderLight)),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            jobStatus(events[i]['status']).label,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            [
                              events[i]['note'],
                              events[i]['by_name'],
                              friendlyTime(events[i]['created_at']),
                            ].whereType<String>().join(' · '),
                            style: const TextStyle(fontSize: 12, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget? _button(Map<String, dynamic> job) {
    final status = job['status'];
    final cancel = OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.red,
        side: const BorderSide(color: Color(0xFFFECACA), width: 1.5),
      ),
      onPressed: _busy ? null : () => _setStatus('cancelled'),
      child: const Text('Cancel job'),
    );
    return switch (status) {
      'pending' => Row(
        children: [
          Expanded(child: cancel),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(onPressed: _busy ? null : () => _assign(job), child: const Text('Assign driver')),
          ),
        ],
      ),
      'assigned' => Row(
        children: [
          Expanded(child: cancel),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(onPressed: _busy ? null : () => _assign(job), child: const Text('Reassign')),
          ),
        ],
      ),
      'accepted' => cancel,
      'delivered' => FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: AppColors.green),
        onPressed: _busy ? null : () => _setStatus('completed'),
        icon: const Icon(Icons.check_circle_outline),
        label: const Text('Mark as completed'),
      ),
      _ => null,
    };
  }

  Widget _actions(Map<String, dynamic> job) {
    final button = _button(job);
    if (button == null) return const SizedBox.shrink();
    return Container(
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 12), child: button),
      ),
    );
  }
}
