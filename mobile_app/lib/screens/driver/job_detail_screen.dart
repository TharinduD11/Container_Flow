import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../../widgets/job_widgets.dart';
import '../../widgets/rating_widgets.dart';
import 'report_issue_screen.dart';

const _activeStatuses = ['accepted', 'on_the_way', 'picked_up', 'delayed'];

// One job: map, details, progress and the button that moves it to the next status.
// While the job is active the driver's location is sent to the backend every 30 seconds.
class JobDetailScreen extends StatefulWidget {
  const JobDetailScreen({super.key, required this.jobId});
  final int jobId;

  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  Map<String, dynamic>? _job;
  String? _error;
  bool _busy = false;
  LatLng? _myPosition;
  bool _sharing = false;
  Timer? _refreshTimer;
  Timer? _locationTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _locationTimer?.cancel();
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
      _updateLocationSharing();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  // ---------- Location ----------
  void _updateLocationSharing() {
    final active = _activeStatuses.contains(_job?['status']);
    if (active && _locationTimer == null) {
      _sendLocation();
      _locationTimer = Timer.periodic(const Duration(seconds: 30), (_) => _sendLocation());
    } else if (!active && _locationTimer != null) {
      _locationTimer?.cancel();
      _locationTimer = null;
      setState(() => _sharing = false);
    }
  }

  Future<void> _sendLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return _stopSharing();
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        return _stopSharing();
      }
      final pos = await Geolocator.getCurrentPosition();
      final speed = pos.speed >= 0 ? pos.speed * 3.6 : null; // m/s → km/h
      await Api.sendLocation(widget.jobId, pos.latitude, pos.longitude, speed);
      if (mounted) {
        setState(() {
          _myPosition = LatLng(pos.latitude, pos.longitude);
          _sharing = true;
        });
      }
    } catch (_) {
      _stopSharing();
    }
  }

  void _stopSharing() {
    if (mounted && _sharing) setState(() => _sharing = false);
  }

  // ---------- Status changes ----------
  Future<void> _setStatus(String status, [Map<String, dynamic>? extra]) async {
    setState(() => _busy = true);
    try {
      await Api.setJobStatus(widget.jobId, status, extra);
      if (status == 'declined') {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  // Asks for one value (seal number or receiver name) before changing the status
  Future<String?> _ask(String title, String label, String hint) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FieldLabel(label),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(hintText: hint),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  Future<void> _next(Map<String, dynamic> job) async {
    final status = job['status'];
    final pickedUp = job['picked_up_at'] != null;
    if (status == 'accepted') return _setStatus('on_the_way');
    if (status == 'on_the_way' || (status == 'delayed' && !pickedUp)) {
      final seal = await _ask('Confirm pickup', 'Container seal number', 'e.g. SL-482193');
      if (seal == null || !mounted) return;
      if (seal.isEmpty) return showMessage(context, 'Enter the seal number to confirm pickup');
      return _setStatus('picked_up', {'seal_number': seal});
    }
    if (status == 'picked_up' || status == 'delayed') {
      final receiver = await _ask('Mark as delivered', 'Received by', 'Name of the person who received it');
      if (receiver == null || !mounted) return;
      if (receiver.isEmpty) return showMessage(context, 'Enter the receiver\'s name');
      return _setStatus('delivered', {'receiver_name': receiver});
    }
  }

  Future<void> _report(Map<String, dynamic> job) async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReportIssueScreen(job: job, position: _myPosition),
      ),
    );
    if (sent == true) {
      if (mounted) showMessage(context, 'Report sent. Your manager has been alerted.');
      _load();
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final job = _job;
    if (job == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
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
        ),
      );
    }

    final active = _activeStatuses.contains(job['status']);
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          SizedBox(height: 300, child: _mapArea(job, active)),
          Expanded(
            child: Container(
              transform: Matrix4.translationValues(0, -18, 0),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.fromLTRB(20, 22, 20, 16), children: _details(job)),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: _actions(job)),
          ),
        ],
      ),
    );
  }

  Widget _mapArea(Map<String, dynamic> job, bool active) {
    LatLng? point(dynamic lat, dynamic lng) =>
        lat == null || lng == null ? null : LatLng(double.parse('$lat'), double.parse('$lng'));
    final pickup = point(job['pickup_latitude'], job['pickup_longitude']);
    final drop = point(job['delivery_latitude'], job['delivery_longitude']);
    final last = job['last_location'];
    final truck = _myPosition ?? (last == null ? null : point(last['latitude'], last['longitude']));
    final points = [pickup, drop, truck].whereType<LatLng>().toList();

    final Widget map = points.isEmpty
        ? Container(
            color: const Color(0xFFE6ECF2),
            alignment: Alignment.center,
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.map_outlined, size: 40, color: AppColors.muted),
                SizedBox(height: 6),
                Text('No map points for this job', style: TextStyle(color: AppColors.muted)),
              ],
            ),
          )
        : FlutterMap(
            options: MapOptions(
              initialCameraFit: points.length > 1
                  ? CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.fromLTRB(40, 100, 40, 50))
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
                    Polyline(points: [pickup, drop], strokeWidth: 5, color: AppColors.blue.withValues(alpha: 0.8)),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (pickup != null)
                    Marker(
                      point: pickup,
                      width: 22,
                      height: 22,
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
                      width: 36,
                      height: 36,
                      alignment: Alignment.topCenter,
                      child: const Icon(Icons.location_on, color: AppColors.green, size: 36),
                    ),
                  if (truck != null)
                    Marker(
                      point: truck,
                      width: 36,
                      height: 36,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.blue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                        child: const Icon(Icons.local_shipping, color: Colors.white, size: 16),
                      ),
                    ),
                ],
              ),
            ],
          );

    return Stack(
      children: [
        Positioned.fill(child: map),
        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          left: 16,
          right: 16,
          child: Row(
            children: [
              _floatingButton(
                child: IconButton(
                  tooltip: 'Back',
                  icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: AppColors.text),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const Spacer(),
              if (active)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.red,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => _report(job),
                  icon: const Icon(Icons.warning_amber_rounded, size: 20),
                  label: const Text('SOS', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
            ],
          ),
        ),
        if (active)
          Positioned(
            left: 16,
            bottom: 30,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                boxShadow: const [BoxShadow(color: Color(0x1F0F172A), blurRadius: 8)],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _sharing ? AppColors.green : AppColors.muted,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _sharing ? 'Sharing your location' : 'Location not shared',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _sharing ? const Color(0xFF0E6B4C) : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _floatingButton({required Widget child}) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: const [BoxShadow(color: Color(0x260F172A), blurRadius: 8)],
    ),
    child: child,
  );

  List<Widget> _details(Map<String, dynamic> job) {
    final company = [
      job['company_name'],
      if (job['load_weight_kg'] != null) '${job['load_weight_kg']} kg',
    ].whereType<String>().join(' · ');

    Widget info(String label, String? value) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 2),
          Text(value ?? '—', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        ],
      ),
    );

    return [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(job['job_code'], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                Text(company, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
              ],
            ),
          ),
          StatusBadge(job['status']),
        ],
      ),
      const SizedBox(height: 16),
      RouteView(job: job),
      const SizedBox(height: 16),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.6,
        children: [
          info('Container', job['container_number']),
          info('Size', '${job['container_size_ft']} ft'),
          info('Truck', job['truck_plate']),
          info('Manager', job['manager_name']),
        ],
      ),
      if (job['cargo_description'] != null || job['notes'] != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.blueSoft, borderRadius: BorderRadius.circular(12)),
          child: Text(
            [job['cargo_description'], job['notes']].whereType<String>().join('\n'),
            style: const TextStyle(fontSize: 14, height: 1.4, color: Color(0xFF1E3A5F)),
          ),
        ),
      ],
      if (job['seal_number'] != null || job['receiver_name'] != null) ...[
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (job['seal_number'] != null) InfoChip('Seal ${job['seal_number']}'),
            if (job['receiver_name'] != null) InfoChip('Received by ${job['receiver_name']}'),
          ],
        ),
      ],
      if (job['rating'] != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.amberSoft, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StarRow(score: job['rating']['score'] as int, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    '${ratingWords[job['rating']['score'] as int]} · from ${job['manager_name']}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              if (job['rating']['comment'] != null) ...[
                const SizedBox(height: 4),
                Text(job['rating']['comment'], style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
              ],
            ],
          ),
        ),
      ],
      const SizedBox(height: 18),
      _progress(job),
    ];
  }

  Widget _progress(Map<String, dynamic> job) {
    const names = ['Accepted', 'On the way', 'Picked up', 'Delivered'];
    final step = switch (job['status']) {
      'accepted' => 0,
      'on_the_way' => 1,
      'delayed' => job['picked_up_at'] != null ? 2 : 1,
      'picked_up' => 2,
      'delivered' || 'completed' => 3,
      _ => -1,
    };
    return Row(
      children: [
        for (var i = 0; i < names.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: i <= step ? AppColors.blue : AppColors.borderLight,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  names[i],
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: i <= step ? AppColors.text : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _actions(Map<String, dynamic> job) {
    final status = job['status'];
    final loader = const SizedBox(
      width: 22,
      height: 22,
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
    );

    if (status == 'assigned') {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.text,
                side: const BorderSide(color: AppColors.border, width: 1.5),
              ),
              onPressed: _busy ? null : () => _setStatus('declined'),
              child: const Text('Decline'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.green),
              onPressed: _busy ? null : () => _setStatus('accepted'),
              child: _busy ? loader : const Text('Accept job'),
            ),
          ),
        ],
      );
    }

    if (status == 'delivered' || status == 'completed') {
      return FilledButton.icon(
        style: FilledButton.styleFrom(
          disabledBackgroundColor: AppColors.greenSoft,
          disabledForegroundColor: const Color(0xFF0E6B4C),
        ),
        onPressed: null,
        icon: const Icon(Icons.check_circle_outline),
        label: const Text('Job delivered'),
      );
    }

    if (status == 'cancelled') {
      return const Text(
        'This job was cancelled by the manager.',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.red, fontWeight: FontWeight.w600),
      );
    }

    final pickedUp = job['picked_up_at'] != null;
    final label = switch (status) {
      'accepted' => 'Start trip',
      'on_the_way' => 'Confirm pickup',
      'delayed' => pickedUp ? 'Mark as delivered' : 'Confirm pickup',
      _ => 'Mark as delivered',
    };
    return FilledButton(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
      onPressed: _busy ? null : () => _next(job),
      child: _busy ? loader : Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
    );
  }
}
