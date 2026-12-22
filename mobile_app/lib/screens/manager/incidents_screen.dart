import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/job_widgets.dart';
import 'job_detail_screen.dart';

// Incidents drivers reported on the company's jobs.
// Open → the manager marks it "being handled" → resolved.
class IncidentsScreen extends StatefulWidget {
  const IncidentsScreen({super.key});

  @override
  State<IncidentsScreen> createState() => _IncidentsScreenState();
}

class _IncidentsScreenState extends State<IncidentsScreen> {
  List<Map<String, dynamic>>? _open;
  List<Map<String, dynamic>>? _resolved;
  String? _error;
  int? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([Api.incidents('open'), Api.incidents('resolved')]);
      if (!mounted) return;
      setState(() {
        _open = results[0];
        _resolved = results[1];
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _setStatus(Map<String, dynamic> incident, String status) async {
    setState(() => _busyId = incident['id']);
    try {
      await Api.setIncidentStatus(incident['id'], status);
      if (mounted) showMessage(context, status == 'resolved' ? 'Incident resolved' : 'Marked as being handled');
      await _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
    if (mounted) setState(() => _busyId = null);
  }

  Future<void> _openJob(int jobId) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ManagerJobDetailScreen(jobId: jobId)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          title: const Text('Incidents', style: TextStyle(fontWeight: FontWeight.w700)),
          bottom: TabBar(
            labelColor: AppColors.blue,
            unselectedLabelColor: AppColors.muted,
            indicatorColor: AppColors.blue,
            labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            tabs: [
              Tab(text: _open == null || _open!.isEmpty ? 'Open' : 'Open (${_open!.length})'),
              const Tab(text: 'Resolved'),
            ],
          ),
        ),
        body: Column(
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!, style: const TextStyle(color: AppColors.red)),
              ),
            Expanded(
              child: TabBarView(
                children: [
                  _list(_open, 'No open incidents', 'Reports from drivers show up here'),
                  _list(_resolved, 'Nothing resolved yet', 'Incidents you resolve move here'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(List<Map<String, dynamic>>? items, String title, String text) {
    if (items == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: items.isEmpty
            ? [EmptyBox(icon: Icons.verified_outlined, title: title, text: text)]
            : items.map((i) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _card(i))).toList(),
      ),
    );
  }

  Widget _card(Map<String, dynamic> i) {
    final status = i['status'] as String;
    final resolved = status == 'resolved';
    final color = resolved
        ? AppColors.green
        : status == 'in_progress'
        ? AppColors.amber
        : AppColors.red;
    final soft = resolved
        ? AppColors.greenSoft
        : status == 'in_progress'
        ? AppColors.amberSoft
        : AppColors.redSoft;
    final busy = _busyId == i['id'];

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
                child: Icon(resolved ? Icons.check_circle_outline : Icons.warning_amber_rounded, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(incidentTitle(i['type']), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    Text(
                      '${i['reported_by_name']} · ${friendlyTime(i['created_at'])}',
                      style: const TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999)),
                child: Text(
                  incidentStatus(status),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
                ),
              ),
            ],
          ),
          if (i['description'] != null && '${i['description']}'.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(i['description'], style: const TextStyle(fontSize: 14, height: 1.4, color: Color(0xFF334155))),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (i['job_code'] != null)
                ActionChip(
                  avatar: const Icon(Icons.assignment_outlined, size: 16),
                  label: Text(i['job_code']),
                  onPressed: () => _openJob(i['job_id']),
                ),
              if (i['latitude'] != null)
                InfoChip(
                  'At ${double.parse('${i['latitude']}').toStringAsFixed(4)}, '
                  '${double.parse('${i['longitude']}').toStringAsFixed(4)}',
                ),
              if (resolved && i['resolved_at'] != null) InfoChip('Resolved ${friendlyTime(i['resolved_at'])}'),
            ],
          ),
          if (!resolved) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (status == 'open') ...[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                      onPressed: busy ? null : () => _setStatus(i, 'in_progress'),
                      child: const Text('Handling it'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: busy ? null : () => _setStatus(i, 'resolved'),
                    child: const Text('Resolve'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
