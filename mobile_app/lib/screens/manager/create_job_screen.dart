import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../services/api.dart';
import '../../theme.dart';
import 'map_picker_screen.dart';

// New transport job. Returns the created job so the manager can assign a driver next.
class CreateJobScreen extends StatefulWidget {
  const CreateJobScreen({super.key});

  @override
  State<CreateJobScreen> createState() => _CreateJobScreenState();
}

class _CreateJobScreenState extends State<CreateJobScreen> {
  final _formKey = GlobalKey<FormState>();
  final _pickup = TextEditingController();
  final _delivery = TextEditingController();
  final _container = TextEditingController();
  final _weight = TextEditingController();
  final _cargo = TextEditingController();
  final _price = TextEditingController();
  final _notes = TextEditingController();
  LatLng? _pickupPoint;
  LatLng? _deliveryPoint;
  DateTime? _pickupTime;
  int _size = 40;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_pickup, _delivery, _container, _weight, _cargo, _price, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _choosePoint(bool pickup) async {
    final point = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => MapPickerScreen(
          title: pickup ? 'Pickup location' : 'Delivery location',
          initial: pickup ? _pickupPoint : _deliveryPoint,
        ),
      ),
    );
    if (point != null) setState(() => pickup ? _pickupPoint = point : _deliveryPoint = point);
  }

  Future<void> _chooseTime() async {
    final now = DateTime.now();
    final start = _pickupTime ?? now.add(const Duration(hours: 2));
    final date = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(start));
    if (time == null) return;
    setState(() => _pickupTime = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  String _timeLabel(DateTime t) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.day} ${months[t.month - 1]} ${t.year}, ${two(t.hour)}:${two(t.minute)}';
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_pickupTime == null) return showMessage(context, 'Choose the pickup date and time');
    setState(() => _saving = true);
    try {
      final job = await Api.createJob({
        'pickup_location': _pickup.text.trim(),
        'delivery_location': _delivery.text.trim(),
        'pickup_time': _pickupTime!.toUtc().toIso8601String(),
        'container_size_ft': _size,
        if (_pickupPoint != null) 'pickup_latitude': _pickupPoint!.latitude,
        if (_pickupPoint != null) 'pickup_longitude': _pickupPoint!.longitude,
        if (_deliveryPoint != null) 'delivery_latitude': _deliveryPoint!.latitude,
        if (_deliveryPoint != null) 'delivery_longitude': _deliveryPoint!.longitude,
        if (_container.text.trim().isNotEmpty) 'container_number': _container.text.trim().toUpperCase(),
        if (int.tryParse(_weight.text.trim()) != null) 'load_weight_kg': int.parse(_weight.text.trim()),
        if (_cargo.text.trim().isNotEmpty) 'cargo_description': _cargo.text.trim(),
        if (double.tryParse(_price.text.trim()) != null) 'price_lkr': double.parse(_price.text.trim()),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(job);
    } on ApiException catch (e) {
      if (mounted) {
        showMessage(context, e.message);
        setState(() => _saving = false);
      }
    }
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 14),
    child: Text(
      title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text),
    ),
  );

  Widget _place(String label, TextEditingController c, String hint, LatLng? point, bool pickup) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(label),
          TextFormField(
            controller: c,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(hintText: hint),
            validator: (v) => v == null || v.trim().isEmpty ? 'This field is required' : null,
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _choosePoint(pickup),
              icon: Icon(
                point == null ? Icons.add_location_alt_outlined : Icons.check_circle,
                size: 18,
                color: point == null ? AppColors.blue : AppColors.green,
              ),
              label: Text(
                point == null ? 'Choose on map' : 'Map point set · change',
                style: TextStyle(color: point == null ? AppColors.blue : AppColors.green),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _input(
    String label,
    TextEditingController c,
    String hint, {
    TextInputType? type,
    int maxLines = 1,
    String? suffix,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(label),
          TextFormField(
            controller: c,
            keyboardType: type,
            maxLines: maxLines,
            decoration: InputDecoration(hintText: hint, suffixText: suffix),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New job', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _section('Route'),
                _place('Pickup location', _pickup, 'Colombo Port, Gate 3', _pickupPoint, true),
                _place('Delivery location', _delivery, 'Kandy Warehouse Complex', _deliveryPoint, false),
                const FieldLabel('Pickup date and time'),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _pickupTime == null ? AppColors.muted : AppColors.text,
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    alignment: Alignment.centerLeft,
                    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w400),
                  ),
                  onPressed: _chooseTime,
                  icon: const Icon(Icons.event_outlined, size: 20),
                  label: Text(_pickupTime == null ? 'Choose date and time' : _timeLabel(_pickupTime!)),
                ),
                const SizedBox(height: 16),
                _section('Container'),
                const FieldLabel('Container size'),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 20, label: Text('20 ft')),
                    ButtonSegment(value: 40, label: Text('40 ft')),
                    ButtonSegment(value: 45, label: Text('45 ft')),
                  ],
                  selected: {_size},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _size = s.first),
                ),
                const SizedBox(height: 16),
                _input('Container number (optional)', _container, 'MSKU 482193 7'),
                _input('Load weight (optional)', _weight, '24000', type: TextInputType.number, suffix: 'kg'),
                _input('Cargo description (optional)', _cargo, 'Garments for export'),
                _section('Other'),
                _input(
                  'Price (optional)',
                  _price,
                  '85000',
                  type: const TextInputType.numberWithOptions(decimal: true),
                  suffix: 'LKR',
                ),
                _input('Notes for the driver (optional)', _notes, 'Gate pass is with the security office', maxLines: 3),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Create job'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
