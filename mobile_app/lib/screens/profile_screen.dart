import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/rating_widgets.dart';
import '../widgets/user_avatar.dart';
import 'documents_screen.dart';

// Profile tab (drivers and managers): photo, name, stats, details, recent ratings,
// edit profile, documents, password and sign out.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.me, required this.onSignOut});
  final Map<String, dynamic> me;
  final VoidCallback onSignOut;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Map<String, dynamic> _me = widget.me;
  Map<String, dynamic>? _driver; // stats, ratings and documents (drivers only)
  bool _photoBusy = false;

  bool get _isDriver => _me['role'] == 'driver';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final me = await Api.me();
      final driver = me['driver_id'] != null ? await Api.driver(me['driver_id']) : null;
      if (!mounted) return;
      setState(() {
        _me = me;
        _driver = driver;
      });
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  // ---------- Photo ----------
  Future<void> _changePhoto() async {
    final hasPhoto = _me['photo_updated_at'] != null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('Profile photo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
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
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.red),
                title: const Text('Remove photo', style: TextStyle(color: AppColors.red)),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    try {
      if (choice == 'remove') {
        setState(() => _photoBusy = true);
        await Api.removePhoto();
      } else {
        final image = await ImagePicker().pickImage(
          source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
          preferredCameraDevice: CameraDevice.front,
          maxWidth: 800,
          maxHeight: 800,
          imageQuality: 85,
        );
        if (image == null || !mounted) return;
        setState(() => _photoBusy = true);
        await Api.uploadPhoto(image.path, image.name);
      }
      await _load();
      if (mounted) showMessage(context, choice == 'remove' ? 'Photo removed' : 'Profile photo updated');
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } catch (_) {
      if (mounted) showMessage(context, choice == 'camera' ? 'The camera is not available' : 'Could not open photos');
    }
    if (mounted) setState(() => _photoBusy = false);
  }

  // ---------- Edit details / password ----------
  Future<void> _editProfile() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _EditProfileSheet(me: _me),
    );
    if (saved == true) {
      await _load();
      if (mounted) showMessage(context, 'Profile updated');
    }
  }

  Future<void> _changePassword() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => const _PasswordSheet(),
    );
    if (saved == true && mounted) showMessage(context, 'Password changed');
  }

  @override
  Widget build(BuildContext context) {
    // White status bar icons over the blue header
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // Drivers: the stats card overlaps the bottom of the blue header
            if (_isDriver)
              Stack(
                fit: StackFit.passthrough, // full width, like the other list items
                children: [
                  Column(children: [_header(), const SizedBox(height: 44)]),
                  Positioned(left: 20, right: 20, bottom: 0, child: _stats()),
                ],
              )
            else
              _header(),
            Padding(
              padding: EdgeInsets.fromLTRB(20, _isDriver ? 14 : 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _details(),
                  if (_isDriver) ...[const SizedBox(height: 14), _ratings()],
                  const SizedBox(height: 14),
                  _actions(),
                  const SizedBox(height: 20),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.red,
                      side: const BorderSide(color: Color(0xFFFECACA), width: 1.5),
                    ),
                    onPressed: widget.onSignOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final name = _me['full_name'] as String? ?? '';
    final verified = _isDriver ? _me['verification_status'] == 'approved' : _me['company_status'] == 'approved';
    final role = _isDriver
        ? (_me['company_name'] == null ? 'Independent driver' : 'Driver · ${_me['company_name']}')
        : 'Manager · ${_me['company_name'] ?? ''}';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 24, 20, 56),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B5BD3), AppColors.blue],
        ),
      ),
      child: Column(
        children: [
          Semantics(
            button: true,
            label: 'Change profile photo',
            child: GestureDetector(
              onTap: _photoBusy ? null : _changePhoto,
              child: Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: _photoBusy
                        ? const SizedBox(
                            width: 96,
                            height: 96,
                            child: Padding(
                              padding: EdgeInsets.all(34),
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            ),
                          )
                        : UserAvatar(name: name, userId: _me['id'], photoVersion: _me['photo_updated_at'], radius: 48),
                  ),
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.text,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                      child: const Icon(Icons.photo_camera, color: Colors.white, size: 15),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            role,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: Colors.white70),
          ),
          if (verified) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified, color: Colors.white, size: 15),
                  const SizedBox(width: 5),
                  Text(
                    _isDriver ? 'Verified driver' : 'Verified company',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets padding = const EdgeInsets.all(16)}) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.borderLight),
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );

  // Rating, trips and experience, overlapping the blue header
  Widget _stats() {
    final d = _driver;
    final rating = d == null ? '–' : ((d['avg_rating'] as num) == 0 ? 'New' : '${d['avg_rating']}');
    Widget stat(String value, String label, [IconData? icon]) => Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 18, color: const Color(0xFFF59E0B)), const SizedBox(width: 3)],
              Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ),
    );
    Widget divider() => Container(width: 1, height: 34, color: AppColors.borderLight);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Color(0x1A0F172A), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Row(
        children: [
          stat(rating, 'Rating', Icons.star_rounded),
          divider(),
          stat('${d?['completed_trips'] ?? '–'}', 'Trips done'),
          divider(),
          stat(_years(_me['experience_years']), 'Years driving'),
        ],
      ),
    );
  }

  Widget _details() {
    final rows = <(IconData, String, String?)>[
      (Icons.mail_outline, 'Email', _me['email']),
      (Icons.phone_outlined, 'Phone', _me['phone']),
      (Icons.badge_outlined, 'NIC', _me['nic_number']),
      if (_isDriver)
        (
          Icons.credit_card_outlined,
          'Licence',
          [
            _me['licence_number'],
            if (_me['licence_class'] != null) 'Class ${_me['licence_class']}',
          ].whereType<String>().join(' · '),
        ),
      if (!_isDriver) (Icons.business_outlined, 'Company', _me['company_name']),
      if (_me['created_at'] != null) (Icons.event_outlined, 'Member since', _memberSince(_me['created_at'])),
    ];
    return Padding(
      padding: EdgeInsets.zero,
      child: _card(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: Color(0xFFEEF2F6)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  children: [
                    Icon(rows[i].$1, size: 20, color: AppColors.muted),
                    const SizedBox(width: 12),
                    Text(rows[i].$2, style: const TextStyle(fontSize: 14, color: AppColors.muted)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        (rows[i].$3 == null || rows[i].$3!.isEmpty) ? 'Not added' : rows[i].$3!,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: (rows[i].$3 == null || rows[i].$3!.isEmpty) ? AppColors.muted : AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _ratings() {
    final ratings = List<Map<String, dynamic>>.from(_driver?['ratings'] ?? []).take(3).toList();
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Recent ratings', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (ratings.isEmpty)
            const Text(
              'Ratings from managers appear here after your deliveries.',
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          for (final r in ratings)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StarRow(score: r['score'] as int, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        '${r['job_code']} · ${friendlyTime(r['created_at'])}',
                        style: const TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                  if (r['comment'] != null) ...[
                    const SizedBox(height: 2),
                    Text(r['comment'], style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _actions() {
    Widget tile(IconData icon, String title, String? subtitle, VoidCallback onTap) => ListTile(
      leading: Icon(icon, color: AppColors.blue),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: subtitle == null ? null : Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
      onTap: onTap,
    );
    final docs = List<Map<String, dynamic>>.from(_driver?['documents'] ?? []);
    final expired = docs.any((d) => d['expired'] == true);

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.borderLight),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          tile(Icons.edit_outlined, 'Edit profile', 'Name and phone number', _editProfile),
          const Divider(height: 1, color: Color(0xFFEEF2F6)),
          tile(
            Icons.description_outlined,
            _isDriver ? 'My documents' : 'Company documents',
            expired ? 'A document has expired, upload a new one' : 'Upload or replace, see review status',
            () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DocumentsScreen()));
              _load();
            },
          ),
          const Divider(height: 1, color: Color(0xFFEEF2F6)),
          tile(Icons.lock_outline, 'Change password', null, _changePassword),
        ],
      ),
    );
  }

  // "6.0" from the database → "6", "2.5" stays "2.5"
  String _years(dynamic v) {
    final n = num.tryParse('${v ?? 0}') ?? 0;
    return n == n.roundToDouble() ? '${n.round()}' : '$n';
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String _memberSince(String iso) {
    final d = DateTime.parse(iso).toLocal();
    return '${_months[d.month - 1]} ${d.year}';
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.me});
  final Map<String, dynamic> me;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.me['full_name'] ?? '');
  late final _phone = TextEditingController(text: widget.me['phone'] ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await Api.updateProfile(fullName: _name.text.trim(), phone: _phone.text.trim());
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
    child: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Edit profile', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          const FieldLabel('Full name'),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            validator: (v) => v == null || v.trim().length < 2 ? 'Enter your full name' : null,
          ),
          const SizedBox(height: 14),
          const FieldLabel('Phone number'),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(hintText: '07X XXX XXXX'),
            validator: (v) => v != null && v.trim().isNotEmpty && !RegExp(r'^\+?[0-9 ]{9,15}$').hasMatch(v.trim())
                ? 'Enter a valid phone number'
                : null,
          ),
          const SizedBox(height: 8),
          const Text(
            'Email, NIC and licence details are checked by the admin and cannot be changed here.',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

class _PasswordSheet extends StatefulWidget {
  const _PasswordSheet();

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_current, _next, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await Api.changePassword(_current.text, _next.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
    child: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Change password', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          const FieldLabel('Current password'),
          TextFormField(
            controller: _current,
            obscureText: true,
            validator: (v) => v == null || v.isEmpty ? 'Enter your current password' : null,
          ),
          const SizedBox(height: 14),
          const FieldLabel('New password'),
          TextFormField(
            controller: _next,
            obscureText: true,
            validator: (v) => v == null || v.length < 8 ? 'At least 8 characters' : null,
          ),
          const SizedBox(height: 14),
          const FieldLabel('Confirm new password'),
          TextFormField(
            controller: _confirm,
            obscureText: true,
            validator: (v) => v != _next.text ? 'Passwords do not match' : null,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Change password'),
          ),
        ],
      ),
    ),
  );
}
