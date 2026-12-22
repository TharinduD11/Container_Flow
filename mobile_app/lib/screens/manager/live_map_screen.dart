import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/job_widgets.dart';
import 'job_detail_screen.dart';

// Live map: every truck on an active job at its latest position, refreshed every 15 seconds.
// Red = the driver reported an open incident, amber = delayed, blue = moving.
class LiveMapScreen extends StatefulWidget {
  const LiveMapScreen({super.key});

  @override
  State<LiveMapScreen> createState() => LiveMapScreenState();
}

class LiveMapScreenState extends State<LiveMapScreen> {
  static const _sriLanka = LatLng(7.8731, 80.7718);

  final _map = MapController();
  List<Map<String, dynamic>>? _jobs;
  Set<int> _alertJobs = {};
  int? _selected;
  String? _error;
  Timer? _timer;
  bool _fitted = false;

  @override
  void initState() {
    super.initState();
    reload();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => reload());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> reload() async {
    try {
      final results = await Future.wait([Api.liveJobs(), Api.openIncidents()]);
      if (!mounted) return;
      setState(() {
        _jobs = results[0];
        _alertJobs = results[1].map((i) => i['job_id']).whereType<int>().toSet();
        _error = null;
      });
      if (!_fitted) _fitAll();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  LatLng? _position(Map<String, dynamic> job) => job['latitude'] == null || job['longitude'] == null
      ? null
      : LatLng(double.parse('${job['latitude']}'), double.parse('${job['longitude']}'));

  // Zoom the map so every truck is visible
  void _fitAll() {
    final points = (_jobs ?? []).map(_position).whereType<LatLng>().toList();
    if (points.isEmpty) return;
    _fitted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (points.length == 1) {
        _map.move(points.first, 13);
      } else {
        _map.fitCamera(CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(60)));
      }
    });
  }

  void _focus(Map<String, dynamic> job) {
    final p = _position(job);
    setState(() => _selected = job['id']);
    if (p != null) _map.move(p, 14);
  }

  Future<void> _open(Map<String, dynamic> job) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ManagerJobDetailScreen(jobId: job['id'])));
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final jobs = _jobs ?? [];
    final onMap = jobs.where((j) => _position(j) != null).toList();

    return Column(
      children: [
        Expanded(
          flex: 6,
          child: Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _sriLanka,
                  initialZoom: 7,
                  onTap: (_, _) => setState(() => _selected = null),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'lk.containerflow.containerflow_mobile',
                  ),
                  MarkerLayer(
                    markers: [
                      for (final job in onMap)
                        Marker(
                          point: _position(job)!,
                          width: _selected == job['id'] ? 42 : 34,
                          height: _selected == job['id'] ? 42 : 34,
                          child: GestureDetector(
                            onTap: () => _focus(job),
                            child: TruckDot(
                              status: job['status'],
                              alert: _alertJobs.contains(job['id']),
                              selected: _selected == job['id'],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              Positioned(
                top: MediaQuery.of(context).padding.top + 10,
                left: 16,
                right: 16,
                child: Row(
                  children: [
                    _chip(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${onMap.length} live',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: _floating,
                      child: IconButton(
                        tooltip: 'Show all trucks',
                        onPressed: () {
                          setState(() => _selected = null);
                          _fitAll();
                        },
                        icon: const Icon(Icons.fit_screen_outlined, color: AppColors.text),
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 12,
                  child: _chip(Text(_error!, style: const TextStyle(color: AppColors.red, fontSize: 13))),
                ),
            ],
          ),
        ),
        Expanded(
          flex: 5,
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.borderLight)),
            ),
            child: _jobs == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: reload,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                      children: [
                        const Text('Trucks on the road', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        if (jobs.isEmpty)
                          const EmptyBox(
                            icon: Icons.map_outlined,
                            title: 'No trucks on the road',
                            text: 'Trucks appear here when a driver starts a job',
                          )
                        else
                          for (final job in jobs) _row(job),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  static final _floating = BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(12),
    boxShadow: const [BoxShadow(color: Color(0x260F172A), blurRadius: 8)],
  );

  Widget _chip(Widget child) =>
      Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: _floating, child: child);

  Widget _row(Map<String, dynamic> job) {
    final alert = _alertJobs.contains(job['id']);
    final hasPosition = _position(job) != null;
    final selected = _selected == job['id'];
    final seen = [
      if (job['speed_kmh'] != null) '${double.parse('${job['speed_kmh']}').round()} km/h',
      if (job['recorded_at'] != null) friendlyTime(job['recorded_at']) else if (!hasPosition) 'No location yet',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.blueSoft : AppColors.background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: hasPosition ? () => _focus(job) : () => _open(job),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  height: 34,
                  child: TruckDot(status: job['status'], alert: alert),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${job['driver_name'] ?? 'Driver'} · ${job['truck_plate'] ?? job['job_code']}',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        alert
                            ? 'Needs help · ${job['job_code']}'
                            : '${jobStatus(job['status']).label} · ${job['delivery_location']}',
                        style: TextStyle(
                          fontSize: 13,
                          color: alert ? AppColors.red : AppColors.muted,
                          fontWeight: alert ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                      if (seen.isNotEmpty) Text(seen, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Job details',
                  onPressed: () => _open(job),
                  icon: const Icon(Icons.chevron_right, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
