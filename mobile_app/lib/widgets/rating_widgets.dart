import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';

const ratingWords = ['', 'Poor', 'Fair', 'Good', 'Very good', 'Excellent'];
const _starColor = Color(0xFFF59E0B);

// Row of stars; tappable when onChanged is given
class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.score, this.size = 20, this.onChanged});
  final int score;
  final double size;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          onChanged == null
              ? Icon(i <= score ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: _starColor)
              : IconButton(
                  tooltip: '$i star${i > 1 ? 's' : ''} · ${ratingWords[i]}',
                  onPressed: () => onChanged!(i),
                  iconSize: size,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints.tight(Size(size + 12, size + 12)),
                  icon: Icon(i <= score ? Icons.star_rounded : Icons.star_outline_rounded, color: _starColor),
                ),
      ],
    );
  }
}

// Bottom sheet where the manager rates the driver of a delivered job.
// Returns true when the rating was saved.
Future<bool?> showRateDriverSheet(BuildContext context, Map<String, dynamic> job) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => _RateDriverSheet(job: job),
  );
}

class _RateDriverSheet extends StatefulWidget {
  const _RateDriverSheet({required this.job});
  final Map<String, dynamic> job;

  @override
  State<_RateDriverSheet> createState() => _RateDriverSheetState();
}

class _RateDriverSheetState extends State<_RateDriverSheet> {
  static const _quick = ['On time', 'Careful driving', 'Good communication', 'Late', 'Cargo issue'];
  late int _score = (widget.job['rating']?['score'] as int?) ?? 0;
  late final _comment = TextEditingController(text: widget.job['rating']?['comment'] ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  // Quick tags are added to (or removed from) the comment
  void _toggle(String tag) {
    final parts = _comment.text.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    parts.contains(tag) ? parts.remove(tag) : parts.add(tag);
    setState(() => _comment.text = parts.join(', '));
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await Api.rateDriver(widget.job['id'], _score, _comment.text.trim());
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
    final name = widget.job['driver_name'] ?? 'the driver';
    final tags = _comment.text.split(',').map((p) => p.trim()).toSet();
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Rate $name', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              '${widget.job['job_code']} · ${widget.job['pickup_location']} → ${widget.job['delivery_location']}',
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            Center(
              child: StarRow(score: _score, size: 40, onChanged: (s) => setState(() => _score = s)),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                _score == 0 ? 'Tap a star' : ratingWords[_score],
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _score == 0 ? AppColors.muted : AppColors.text,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in _quick)
                  FilterChip(
                    label: Text(t),
                    selected: tags.contains(t),
                    showCheckmark: false,
                    onSelected: (_) => _toggle(t),
                    selectedColor: AppColors.blueSoft,
                    side: BorderSide(color: tags.contains(t) ? AppColors.blue : AppColors.border),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const FieldLabel('Comment (optional)'),
            TextField(
              controller: _comment,
              maxLines: 3,
              maxLength: 500,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: 'How did the trip go?'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _score == 0 || _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Save rating'),
            ),
          ],
        ),
      ),
    );
  }
}
