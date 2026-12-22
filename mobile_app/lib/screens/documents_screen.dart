import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api.dart';
import '../theme.dart';
import '../utils/format.dart';

const documentNames = {
  'driving_licence': 'Driving licence',
  'nic': 'National identity card (NIC)',
  'port_entry_pass': 'Port entry pass',
  'experience_record': 'Experience record',
  'company_registration': 'Business registration',
  'tax_document': 'Tax registration',
};

const _maxBytes = 5 * 1024 * 1024;

// The documents the admin checks before approving a driver (or a manager's company).
// Each one can be photographed, chosen from photos or picked as a PDF, and replaced later.
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key, this.onChanged});
  final VoidCallback? onChanged;

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  List<Map<String, dynamic>>? _required;
  List<Map<String, dynamic>> _docs = [];
  String? _error;
  String? _uploading; // document type being uploaded

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.myDocuments();
      if (!mounted) return;
      setState(() {
        _required = List<Map<String, dynamic>>.from(r['required']);
        _docs = List<Map<String, dynamic>>.from(r['data']);
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  // Newest upload of this type (the server sends newest first)
  Map<String, dynamic>? _latest(String type) => _docs.where((d) => d['type'] == type).firstOrNull;

  Future<void> _upload(Map<String, dynamic> slot) async {
    final type = slot['type'] as String;
    final source = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                documentNames[type] ?? type,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from photos'),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('Choose a PDF file'),
              onTap: () => Navigator.pop(context, 'pdf'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    String? path;
    String? name;
    try {
      if (source == 'pdf') {
        final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
        path = picked.firstOrNull?.path;
        name = picked.firstOrNull?.name;
      } else {
        final image = await ImagePicker().pickImage(
          source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 2200,
          imageQuality: 80,
        );
        path = image?.path;
        name = image?.name;
      }
    } catch (_) {
      if (mounted) showMessage(context, source == 'camera' ? 'The camera is not available' : 'Could not open the file');
      return;
    }
    if (path == null || name == null || !mounted) return;
    if (await File(path).length() > _maxBytes) {
      if (mounted) showMessage(context, 'The file is larger than 5 MB');
      return;
    }

    String? expiry;
    if (slot['expiry'] == true) {
      if (!mounted) return;
      final now = DateTime.now();
      final date = await showDatePicker(
        context: context,
        helpText: 'Expiry date on the document',
        initialDate: now.add(const Duration(days: 365)),
        firstDate: now,
        lastDate: DateTime(now.year + 15),
      );
      if (date == null) return;
      expiry = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    }

    setState(() => _uploading = type);
    try {
      await Api.uploadDocument(type, path, name, expiryDate: expiry);
      if (mounted) showMessage(context, '${documentNames[type]} uploaded');
      widget.onChanged?.call();
      await _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
    if (mounted) setState(() => _uploading = null);
  }

  @override
  Widget build(BuildContext context) {
    final slots = _required;
    final needed = slots?.where((s) => s['required'] == true && _latest(s['type']) == null).length ?? 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text('Documents', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: slots == null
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
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: needed > 0 ? AppColors.amberSoft : AppColors.blueSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      needed > 0
                          ? '$needed required document${needed == 1 ? '' : 's'} still to upload. '
                                'The admin checks these before approving your account.'
                          : 'All required documents are uploaded. The admin checks them before approval. '
                                'You can replace a document at any time.',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: needed > 0 ? const Color(0xFF92400E) : const Color(0xFF1E3A5F),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final slot in slots) _slot(slot),
                  const SizedBox(height: 8),
                  const Text(
                    'PDF, JPG or PNG, up to 5 MB. Make sure the whole document is clear and readable.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _slot(Map<String, dynamic> slot) {
    final type = slot['type'] as String;
    final doc = _latest(type);
    final busy = _uploading == type;

    final (String label, Color color, Color soft) = switch (doc) {
      null =>
        slot['required'] == true
            ? ('Needed', AppColors.amber, AppColors.amberSoft)
            : ('Optional', AppColors.muted, const Color(0xFFF1F5F9)),
      _ when doc['expired'] == true => ('Expired', AppColors.red, AppColors.redSoft),
      _ when doc['status'] == 'accepted' => ('Accepted', AppColors.green, AppColors.greenSoft),
      _ when doc['status'] == 'rejected' => ('Rejected', AppColors.red, AppColors.redSoft),
      _ => ('Waiting for review', AppColors.amber, AppColors.amberSoft),
    };

    final details = doc == null
        ? (slot['expiry'] == true ? 'Photo or PDF · expiry date needed' : 'Photo or PDF')
        : [
            doc['original_name'],
            'uploaded ${friendlyTime(doc['uploaded_at'])}',
            if (doc['expiry_date'] != null) 'expires ${_date(doc['expiry_date'])}',
          ].whereType<String>().join(' · ');
    final hint = doc == null
        ? null
        : doc['expired'] == true
        ? 'Upload a valid one. Expired documents stop you getting jobs.'
        : doc['status'] == 'rejected'
        ? 'The admin could not accept this. Please upload a clearer or correct copy.'
        : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.borderLight),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
              child: Icon(
                doc == null ? Icons.upload_file_outlined : Icons.description_outlined,
                color: color,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(documentNames[type] ?? type, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999)),
                    child: Text(
                      label,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(details, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  if (hint != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      hint,
                      style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            busy
                ? const Padding(
                    padding: EdgeInsets.all(10),
                    child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : TextButton(
                    onPressed: _uploading == null ? () => _upload(slot) : null,
                    child: Text(doc == null ? 'Upload' : 'Replace'),
                  ),
          ],
        ),
      ),
    );
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  String _date(String iso) {
    final d = DateTime.parse(iso).toLocal();
    return '${d.day} ${_months[d.month - 1]} ${d.year}';
  }
}
