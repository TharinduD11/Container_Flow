import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/job_widgets.dart';
import 'job_detail_screen.dart';

// Jobs tab: New requests, Active jobs and Completed jobs
class DriverJobsScreen extends StatefulWidget {
  const DriverJobsScreen({super.key});

  @override
  State<DriverJobsScreen> createState() => DriverJobsScreenState();
}

class DriverJobsScreenState extends State<DriverJobsScreen> {
  List<Map<String, dynamic>>? _active;
  List<Map<String, dynamic>>? _completed;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final results = await Future.wait([Api.jobs('active'), Api.jobs('completed')]);
      if (!mounted) return;
      setState(() {
        _active = results[0];
        _completed = results[1];
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(Map<String, dynamic> job) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: job['id'])));
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final requests = _active?.where((j) => j['status'] == 'assigned').toList();
    final active = _active?.where((j) => j['status'] != 'assigned').toList();

    return DefaultTabController(
      length: 3,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text('My jobs', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            ),
            TabBar(
              labelColor: AppColors.blue,
              unselectedLabelColor: AppColors.muted,
              indicatorColor: AppColors.blue,
              labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: requests == null || requests.isEmpty ? 'New' : 'New (${requests.length})'),
                const Tab(text: 'Active'),
                const Tab(text: 'Completed'),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!, style: const TextStyle(color: AppColors.red)),
              ),
            Expanded(
              child: TabBarView(children: [
                _list(requests, Icons.inbox_outlined, 'No new requests', 'New jobs from managers show up here'),
                _list(active, Icons.local_shipping_outlined, 'No active jobs', 'Jobs you accept show up here'),
                _list(_completed, Icons.check_circle_outline, 'No completed jobs yet', 'Delivered jobs show up here'),
              ]),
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
            ? [EmptyBox(icon: icon, title: title, text: text)]
            : jobs.map((job) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _jobCard(job))).toList(),
      ),
    );
  }

  Widget _jobCard(Map<String, dynamic> job) => AppCard(
        onTap: () => _open(job),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('${job['pickup_location']} → ${job['delivery_location']}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
            StatusBadge(job['status']),
          ]),
          const SizedBox(height: 4),
          Text(
            '${job['job_code']} · ${friendlyTime(job['pickup_time'])} · ${job['container_size_ft']} ft · ${job['company_name']}',
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ]),
      );
}
