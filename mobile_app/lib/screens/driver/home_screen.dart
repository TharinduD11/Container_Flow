import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/job_widgets.dart';
import 'job_detail_screen.dart';

// Driver home: availability switch, current job, stats and new job requests
class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key, required this.me, required this.onOpenAlerts});
  final Map<String, dynamic> me;
  final VoidCallback onOpenAlerts;

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  Map<String, dynamic>? _driver;
  List<Map<String, dynamic>> _active = [];
  List<Map<String, dynamic>> _requests = [];
  String? _error;
  bool _available = false;
  bool _saving = false;
  final Set<int> _busyJobs = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _available = widget.me['is_available'] == true;
    _load();
    // New job requests show up without pulling to refresh
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        Api.driver(widget.me['driver_id']),
        Api.jobs('active'),
      ]);
      if (!mounted) return;
      final driver = results[0] as Map<String, dynamic>;
      final jobs = results[1] as List<Map<String, dynamic>>;
      setState(() {
        _driver = driver;
        _available = driver['is_available'] == true;
        _requests = jobs.where((j) => j['status'] == 'assigned').toList();
        _active = jobs.where((j) => j['status'] != 'assigned').toList();
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _toggleAvailable(bool value) async {
    setState(() {
      _available = value;
      _saving = true;
    });
    try {
      await Api.setAvailable(value);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _available = !value);
        showMessage(context, e.message);
      }
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _answer(Map<String, dynamic> job, bool accept) async {
    setState(() => _busyJobs.add(job['id']));
    try {
      await Api.setJobStatus(job['id'], accept ? 'accepted' : 'declined');
      if (mounted) showMessage(context, accept ? 'Job ${job['job_code']} accepted' : 'Job declined');
      await _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
    if (mounted) setState(() => _busyJobs.remove(job['id']));
  }

  Future<void> _openJob(Map<String, dynamic> job) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: job['id'])));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final current = _active.isEmpty ? null : _active.first;

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            _header(),
            const SizedBox(height: 16),
            _availabilityCard(),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.red)),
            ],
            const SizedBox(height: 16),
            current == null ? _noJobCard() : _currentJobCard(current),
            const SizedBox(height: 16),
            _stats(),
            const SizedBox(height: 20),
            Text(_requests.length > 1 ? 'New job requests (${_requests.length})' : 'New job request',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            if (_requests.isEmpty)
              EmptyBox(
                icon: Icons.inbox_outlined,
                title: 'No new requests',
                text: _available ? 'New jobs from managers will show up here' : 'Turn on Available to get new jobs',
              )
            else
              ..._requests.map(_requestCard),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final name = (widget.me['full_name'] as String? ?? '').trim();
    return Row(
      children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(greeting(), style: const TextStyle(fontSize: 14, color: AppColors.muted)),
            const SizedBox(height: 2),
            Text(name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.text)),
          ]),
        ),
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppColors.borderLight),
            borderRadius: BorderRadius.circular(12),
          ),
          child: IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none, color: AppColors.text, size: 22),
            onPressed: widget.onOpenAlerts,
          ),
        ),
      ],
    );
  }

  Widget _availabilityCard() {
    final on = _available;
    final text = on ? const Color(0xFF0E6B4C) : const Color(0xFF475569);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
      decoration: BoxDecoration(
        color: on ? AppColors.greenSoft : const Color(0xFFEEF2F6),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(on ? 'You are available' : 'You are offline',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: text)),
              const SizedBox(height: 2),
              Text(on ? 'Managers can send you new jobs' : 'You will not get new job requests',
                  style: TextStyle(fontSize: 13, color: text)),
            ]),
          ),
          Switch(
            value: on,
            activeTrackColor: AppColors.green,
            onChanged: _saving ? null : _toggleAvailable,
          ),
        ],
      ),
    );
  }

  Widget _currentJobCard(Map<String, dynamic> job) {
    return AppCard(
      onTap: () => _openJob(job),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('CURRENT JOB',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted, letterSpacing: .8)),
              StatusBadge(job['status']),
            ],
          ),
          const SizedBox(height: 14),
          RouteView(job: job),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            InfoChip(job['job_code']),
            InfoChip('${job['container_size_ft']} ft container'),
            if (job['truck_plate'] != null) InfoChip(job['truck_plate']),
          ]),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => _openJob(job),
            child: const Text('Open job'),
          ),
        ],
      ),
    );
  }

  Widget _noJobCard() => const EmptyBox(
      icon: Icons.local_shipping_outlined, title: 'No active job', text: 'When you accept a job it shows here');

  Widget _stats() {
    final d = _driver;
    final rating = d == null ? '–' : ((d['avg_rating'] as num) == 0 ? 'New' : '${d['avg_rating']}');
    final done = d == null ? '–' : '${d['completed_trips']}';
    final years = d == null ? '–' : '${d['experience_years'] ?? 0} yrs';

    Widget stat(String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.borderLight),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
        );

    return Row(children: [
      stat(rating, 'Rating'),
      const SizedBox(width: 10),
      stat(done, 'Jobs done'),
      const SizedBox(width: 10),
      stat(years, 'Experience'),
    ]);
  }

  Widget _requestCard(Map<String, dynamic> job) {
    final busy = _busyJobs.contains(job['id']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => _openJob(job),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${job['pickup_location']} → ${job['delivery_location']}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              '${friendlyTime(job['pickup_time'])} · ${job['container_size_ft']} ft · ${job['company_name']}',
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    foregroundColor: AppColors.text,
                    side: const BorderSide(color: AppColors.border, width: 1.5),
                  ),
                  onPressed: busy ? null : () => _answer(job, false),
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44), backgroundColor: AppColors.green),
                  onPressed: busy ? null : () => _answer(job, true),
                  child: const Text('Accept'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
