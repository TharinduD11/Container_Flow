import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/job_widgets.dart';
import '../alerts_screen.dart';
import 'assign_driver_screen.dart';
import 'create_job_screen.dart';
import 'incidents_screen.dart';
import 'job_detail_screen.dart';

// Manager home: company stats, latest alert, new job button and today's jobs
class ManagerHomeScreen extends StatefulWidget {
  const ManagerHomeScreen({super.key, required this.me});
  final Map<String, dynamic> me;

  @override
  State<ManagerHomeScreen> createState() => _ManagerHomeScreenState();
}

class _ManagerHomeScreenState extends State<ManagerHomeScreen> {
  List<Map<String, dynamic>>? _jobs;
  List<Map<String, dynamic>> _incidents = [];
  int _availableDrivers = 0;
  int _unread = 0;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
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
        Api.jobs(''),
        Api.openIncidents(),
        Api.availableDrivers(),
        Api.notifications(),
      ]);
      if (!mounted) return;
      setState(() {
        _jobs = results[0] as List<Map<String, dynamic>>;
        _incidents = results[1] as List<Map<String, dynamic>>;
        _availableDrivers = (results[2] as Map<String, dynamic>)['total'] as int;
        _unread = (results[3] as Map<String, dynamic>)['unread'] as int;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _openJob(Map<String, dynamic> job) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ManagerJobDetailScreen(jobId: job['id'])));
    _load();
  }

  Future<void> _openIncidents() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const IncidentsScreen()));
    _load();
  }

  // New job → straight on to choosing its driver
  Future<void> _newJob() async {
    final job = await Navigator.of(context)
        .push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => const CreateJobScreen()));
    if (job == null || !mounted) return;
    showMessage(context, 'Job ${job['job_code']} created');
    await _assign(job);
  }

  Future<void> _assign(Map<String, dynamic> job) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AssignDriverScreen(job: job)));
    _load();
  }

  Future<void> _openAlerts() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(backgroundColor: AppColors.background),
          body: AlertsScreen(onRead: () {}),
        ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final jobs = _jobs ?? [];
    const inProgress = ['assigned', 'accepted', 'on_the_way', 'picked_up', 'delayed'];
    final active = jobs.where((j) => inProgress.contains(j['status'])).length;
    final delayed = jobs.where((j) => j['status'] == 'delayed').length;

    // Today's pickups plus any job still waiting for a driver
    final now = DateTime.now();
    bool isToday(String iso) {
      final t = DateTime.parse(iso).toLocal();
      return t.year == now.year && t.month == now.month && t.day == now.day;
    }

    final today = jobs.where((j) => isToday(j['pickup_time']) || j['status'] == 'pending').toList()
      ..sort((a, b) => (a['pickup_time'] as String).compareTo(b['pickup_time']));

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            _header(),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: AppColors.red)),
              const SizedBox(height: 12),
            ],
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.9,
              children: [
                _stat('Active jobs', active, AppColors.blue),
                _stat('Delayed', delayed, AppColors.amber),
                _stat('Drivers available', _availableDrivers, AppColors.green),
                _stat('Open incidents', _incidents.length, AppColors.red),
              ],
            ),
            if (_incidents.isNotEmpty) ...[const SizedBox(height: 16), _alertCard(_incidents.first)],
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: _newJob, icon: const Icon(Icons.add), label: const Text('New job')),
            const SizedBox(height: 20),
            const Text("Today's jobs", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            if (_jobs == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (today.isEmpty)
              const EmptyBox(
                icon: Icons.event_available_outlined,
                title: 'No jobs today',
                text: 'Tap New job to create a transport job',
              )
            else
              _todayList(today),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final first = (widget.me['full_name'] as String? ?? '').split(' ').first;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.me['company_name'] ?? '', style: const TextStyle(fontSize: 14, color: AppColors.muted)),
              const SizedBox(height: 2),
              Text(
                'Hello, $first',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.text),
              ),
            ],
          ),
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
            tooltip: _unread > 0 ? 'Notifications, $_unread new' : 'Notifications',
            onPressed: _openAlerts,
            icon: Badge(
              isLabelVisible: _unread > 0,
              label: Text('$_unread'),
              child: const Icon(Icons.notifications_none, color: AppColors.text, size: 22),
            ),
          ),
        ),
      ],
    );
  }

  Widget _stat(String label, int value, Color color) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.borderLight),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
        Text(
          '$value',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: color),
        ),
      ],
    ),
  );

  Widget _alertCard(Map<String, dynamic> incident) {
    final title = incidentTitle(incident['type']);
    final more = _incidents.length > 1 ? ' · +${_incidents.length - 1} more' : '';
    return Material(
      color: AppColors.redSoft,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFFECACA)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _openIncidents,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFFB91C1C)),
                    ),
                    Text(
                      '${incident['reported_by_name']} · ${incident['job_code'] ?? 'No job'} · ${friendlyTime(incident['created_at'])}$more',
                      style: const TextStyle(fontSize: 13, color: Color(0xFF7F1D1D)),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Color(0xFFB91C1C)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _todayList(List<Map<String, dynamic>> jobs) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.borderLight),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var i = 0; i < jobs.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Color(0xFFEEF2F6)),
            _jobRow(jobs[i]),
          ],
        ],
      ),
    );
  }

  Widget _jobRow(Map<String, dynamic> job) {
    final noDriver = job['status'] == 'pending';
    return InkWell(
      onTap: () => _openJob(job),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${job['pickup_location']} → ${job['delivery_location']}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${job['job_code']} · ${job['driver_name'] ?? 'No driver yet'} · ${friendlyTime(job['pickup_time'])}',
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            noDriver
                ? FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () => _assign(job),
                    child: const Text('Assign'),
                  )
                : StatusBadge(job['status']),
          ],
        ),
      ),
    );
  }
}
