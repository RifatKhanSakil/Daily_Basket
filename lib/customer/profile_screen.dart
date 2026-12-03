// lib/customer/profile_screen.dart
//
// "My profile": the customer completes their details — name, date of birth,
// gender, blood group, contact number, present and permanent address — and
// uploads a profile picture (kept in the public "avatars" bucket, one folder
// per user; supabase/profile.sql). The present address is the delivery
// address used at checkout.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import '../common.dart';
import '../profile_fields.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';
import 'store_controller.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  RowMap get _profile => store.profile ?? const {};

  late final _name = TextEditingController(text: _text('full_name'));
  late final _phone = TextEditingController(text: _text('phone'));
  late final _present = TextEditingController(text: _text('address'));
  late final _permanent = TextEditingController(
    text: _text('permanent_address'),
  );
  late final _dobField = TextEditingController(
    text: profileDate(_profile['date_of_birth']),
  );

  late DateTime? _dob = _profile['date_of_birth'] == null
      ? null
      : DateTime.tryParse('${_profile['date_of_birth']}');
  late String? _gender = kGenders.containsKey(_profile['gender'])
      ? '${_profile['gender']}'
      : null;
  late String? _blood = kBloodGroups.contains(_profile['blood_group'])
      ? '${_profile['blood_group']}'
      : null;
  late bool _sameAddress =
      _text('address').isNotEmpty &&
      _text('address') == _text('permanent_address');

  XFile? _pickedFile;
  Uint8List? _pickedBytes;
  bool _removePhoto = false;
  bool _saving = false;

  String _text(String key) => '${_profile[key] ?? ''}'.trim();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _present.dispose();
    _permanent.dispose();
    _dobField.dispose();
    super.dispose();
  }

  // ── Photo ────────────────────────────────────────────────────────────────

  Future<void> _choosePhoto() async {
    final hasPhoto =
        _pickedBytes != null ||
        (!_removePhoto && '${_profile['avatar_url'] ?? ''}'.isNotEmpty);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.background,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'remove') {
      setState(() {
        _pickedFile = null;
        _pickedBytes = null;
        _removePhoto = true;
      });
      return;
    }
    try {
      final file = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pickedFile = file;
        _pickedBytes = bytes;
        _removePhoto = false;
      });
    } catch (e) {
      if (mounted) {
        toast(
          context,
          'Could not pick the photo: ${errorText(e)}',
          error: true,
        );
      }
    }
  }

  Future<String> _uploadPhoto(String uid) async {
    final file = _pickedFile!;
    final ext = avatarExtension(file.name);
    final path = '$uid/avatar-${DateTime.now().millisecondsSinceEpoch}.$ext';
    await db.storage
        .from('avatars')
        .uploadBinary(
          path,
          _pickedBytes!,
          fileOptions: FileOptions(
            contentType: file.mimeType ?? avatarMime(ext),
            upsert: false,
          ),
        );
    return db.storage.from('avatars').getPublicUrl(path);
  }

  /// Best-effort removal of an old picture; never throws.
  Future<void> _deletePhoto(String? url) async {
    final path = avatarPathFromUrl(url);
    if (path == null) return;
    try {
      await db.storage.from('avatars').remove([path]);
    } catch (_) {
      // An orphaned picture is harmless.
    }
  }

  // ── Date of birth ────────────────────────────────────────────────────────

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 25, 1, 1),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Date of birth',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dob = picked;
      _dobField.text = profileDate(profileIsoDate(picked));
    });
  }

  // ── Save ─────────────────────────────────────────────────────────────────

  String? _nullIfEmpty(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final uid = db.auth.currentUser?.id;
    if (uid == null) return;
    setState(() => _saving = true);

    final oldUrl = _profile['avatar_url']?.toString();
    String? uploaded;
    try {
      String? avatarUrl = _removePhoto ? null : oldUrl;
      if (_pickedBytes != null) {
        uploaded = await _uploadPhoto(uid);
        avatarUrl = uploaded;
      }
      final present = _present.text.trim();
      await db
          .from('profiles')
          .update({
            'full_name': _name.text.trim(),
            'phone': _nullIfEmpty(_phone.text),
            'date_of_birth': _dob == null ? null : profileIsoDate(_dob!),
            'gender': _gender,
            'blood_group': _blood,
            'address': _nullIfEmpty(present),
            'permanent_address': _sameAddress
                ? _nullIfEmpty(present)
                : _nullIfEmpty(_permanent.text),
            'avatar_url': avatarUrl,
          })
          .eq('id', uid);
      if (oldUrl != null && oldUrl != avatarUrl) await _deletePhoto(oldUrl);
      await store.load(silent: true);
      if (!mounted) return;
      toast(context, 'Profile saved');
      Navigator.of(context).pop();
    } catch (e) {
      // Don't leave an orphaned upload behind if the save failed.
      if (uploaded != null) await _deletePhoto(uploaded);
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, errorText(e), error: true);
    }
  }

  // ── UI ───────────────────────────────────────────────────────────────────

  Widget _avatar() {
    final bytes = _pickedBytes;
    final url = _removePhoto ? null : '${_profile['avatar_url'] ?? ''}';
    return Column(
      children: [
        InkWell(
          onTap: _saving ? null : _choosePhoto,
          customBorder: const CircleBorder(),
          child: Stack(
            children: [
              if (bytes != null)
                ClipOval(
                  child: Image.memory(
                    bytes,
                    width: 104,
                    height: 104,
                    fit: BoxFit.cover,
                  ),
                )
              else
                UserAvatar(url: url, name: _name.text, size: 104),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppColors.primaryFill,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.background, width: 2),
                  ),
                  child: const Icon(
                    Icons.photo_camera_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _saving ? null : _choosePhoto,
          child: const Text('Change profile picture'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final complete = profileCompleteness(store.profile);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('My profile')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.screen),
          children: [
            Center(child: _avatar()),
            const SizedBox(height: 8),
            if (complete < 1) ...[
              Text(
                'Your profile is ${profileCompletenessLabel(store.profile)} complete',
                style: AppText.meta,
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: complete,
                  minHeight: 6,
                  backgroundColor: AppColors.mintLight,
                ),
              ),
            ],
            const SizedBox(height: 18),
            AppTextField(
              label: 'Full name',
              controller: _name,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Enter your full name'
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _dobField,
              readOnly: true,
              enabled: !_saving,
              onTap: _pickDob,
              decoration: const InputDecoration(
                labelText: 'Date of birth',
                suffixIcon: Icon(Icons.calendar_month_outlined),
              ),
            ),
            const SizedBox(height: 16),
            Text('Gender', style: AppText.fieldLabel),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final e in kGenders.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _gender == e.key,
                    showCheckmark: false,
                    onSelected: _saving
                        ? null
                        : (on) => setState(() => _gender = on ? e.key : null),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              initialValue: _blood,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Blood group'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Not set'),
                ),
                for (final g in kBloodGroups)
                  DropdownMenuItem<String?>(value: g, child: Text(g)),
              ],
              onChanged: _saving ? null : (v) => setState(() => _blood = v),
            ),
            const SizedBox(height: 16),
            AppTextField(
              label: 'Contact number',
              controller: _phone,
              enabled: !_saving,
              hint: '01XXXXXXXXX',
              keyboardType: TextInputType.phone,
              inputFormatters: kPhoneFormatters,
              maxLength: 11,
              validator: validatePhone,
            ),
            const SizedBox(height: 16),
            AppTextField(
              label: 'Present address',
              controller: _present,
              enabled: !_saving,
              hint: 'House, road, area, city (also your delivery address)',
              maxLines: 3,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Enter your present address'
                  : null,
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Permanent address is the same'),
              value: _sameAddress,
              onChanged: _saving
                  ? null
                  : (v) => setState(() => _sameAddress = v ?? false),
            ),
            if (!_sameAddress) ...[
              const SizedBox(height: 4),
              AppTextField(
                label: 'Permanent address',
                controller: _permanent,
                enabled: !_saving,
                hint: 'Village / house, upazila, district',
                maxLines: 3,
                textCapitalization: TextCapitalization.words,
              ),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: PrimaryButton(
          label: 'Save profile',
          icon: Icons.check_rounded,
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ),
    );
  }
}
