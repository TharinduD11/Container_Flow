import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/job_widgets.dart';
import 'assign_driver_screen.dart';
import 'create_job_screen.dart';
import 'job_detail_screen.dart';

// Jobs tab: Waiting (no driver yet or not accepted), Active and Done, with search
class ManagerJobsScreen extends StatefulWidget {
  const ManagerJobsScreen({super.key});

  @override
  State<ManagerJobsScreen> createState() => ManagerJobsScreenState();
}

class ManagerJobsScreenState extends State<ManagerJobsScreen> {
  List<Map<String, dynamic>>? _jobs;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final jobs = await Api.jobs('');
      if (!mounted) return;
      setState(() {
        _jobs = jobs;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(Map<String, dynamic> job) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ManagerJobDetailScreen(jobId: job['id'])));
    reload();
  }

  Future<void> _newJob() async {
    final job = await Navigator.of(context)
        .push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => const CreateJobScreen()));
    if (job == null || !mounted) return;
    showMessage(context, 'Job ${job['job_code']} created');
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AssignDriverScreen(job: job)));
    reload();
  }

  List<Map<String, dynamic>>? _filter(List<String> statuses) {
    final q = _search.toLowerCase();
    return _jobs
        ?.where((j) => statuses.contains(j['status']))
        .where(
          (j) =>
              q.isEmpty ||
              [
                j['job_code'],
                j['pickup_location'],
                j['delivery_location'],
                j['container_number'],
                j['driver_name'],
              ].any((v) => v != null && '$v'.toLowerCase().contains(q)),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _filter(['pending', 'assigned']);
    final active = _filter(['accepted', 'on_the_way', 'picked_up', 'delayed']);
    final done = _filter(['delivered', 'completed', 'cancelled']);
    String label(String name, List? list) => list == null || list.isEmpty ? name : '$name (${list.length})';

    return DefaultTabController(
      length: 3,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Jobs', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  ),
                  TextButton.icon(onPressed: _newJob, icon: const Icon(Icons.add), label: const Text('New job')),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: TextField(
                onChanged: (v) => setState(() => _search = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'Search job, place, container or driver',
                  prefixIcon: Icon(Icons.search),
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            TabBar(
              labelColor: AppColors.blue,
              unselectedLabelColor: AppColors.muted,
              indicatorColor: AppColors.blue,
              labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: label('Waiting', waiting)),
                Tab(text: label('Active', active)),
                const Tab(text: 'Done'),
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
                  _list(waiting, Icons.inbox_outlined, 'Nothing waiting', 'Jobs without a driver or not accepted yet'),
                  _list(active, Icons.local_shipping_outlined, 'No active jobs', 'Jobs on the road show up here'),
                  _list(done, Icons.check_circle_outline, 'No finished jobs yet', 'Delivered and cancelled jobs'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(List<Map<String, dynamic>>? jobs, IconData icon, String title, String text) {
    if (jobs == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: jobs.isEmpty
            ? [EmptyBox(icon: icon, title: _search.isEmpty ? title : 'No matching jobs', text: text)]
            : jobs.map((job) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _jobCard(job))).toList(),
      ),
    );
  }

  Widget _jobCard(Map<String, dynamic> job) => AppCard(
    onTap: () => _open(job),
    padding: const EdgeInsets.all(16),
    child: Column(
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
            const SizedBox(width: 8),
            StatusBadge(job['status']),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${job['job_code']} · ${friendlyTime(job['pickup_time'])} · ${job['container_size_ft']} ft',
          style: const TextStyle(fontSize: 13, color: AppColors.muted),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.person_outline, size: 16, color: job['driver_name'] == null ? AppColors.amber : AppColors.muted),
            const SizedBox(width: 4),
            Text(
              job['driver_name'] ?? 'No driver yet',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: job['driver_name'] == null ? AppColors.amber : const Color(0xFF475569),
              ),
            ),
            if (job['truck_plate'] != null) ...[
              const SizedBox(width: 12),
              const Icon(Icons.local_shipping_outlined, size: 16, color: AppColors.muted),
              const SizedBox(width: 4),
              Text(job['truck_plate'], style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
            ],
          ],
        ),
      ],
    ),
  );
}
