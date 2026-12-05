import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_tokens.dart';
import '../state/auth_provider.dart';
import '../widgets/design_components.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _bloodCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _picker = ImagePicker();

  bool _consent = false;
  bool _savingProfile = false;
  bool _uploadingImage = false;
  String? _uploadError;
  String? _lastFailedCropPath;

  @override
  void initState() {
    super.initState();
    final u = context.read<AuthProvider>().currentUser;
    if (u != null) {
      _nameCtrl.text = u.fullName;
      _phoneCtrl.text = u.phone;
      _bloodCtrl.text = u.bloodGroup ?? '';
      _notesCtrl.text = u.medicalNotes ?? '';
      _consent = u.locationConsentGranted;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _bloodCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    setState(() => _uploadError = null);
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
      );
      if (picked == null) return;

      final cropped = await ImageCropper().cropImage(
        sourcePath: picked.path,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 85,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop Profile Photo',
            toolbarColor: AppTokens.primary,
            toolbarWidgetColor: Colors.white,
            statusBarColor: AppTokens.primary,
            activeControlsWidgetColor: AppTokens.accent,
            initAspectRatio: CropAspectRatioPreset.square,
            lockAspectRatio: true,
          ),
        ],
      );
      final finalPath = cropped?.path ?? picked.path;
      if (!mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Confirm Profile Photo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipOval(
                child: Image.file(
                  File(finalPath),
                  width: 140,
                  height: 140,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 12),
              const Text('Upload this cropped photo to your profile?'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Upload'),
            ),
          ],
        ),
      );

      if (confirmed == true) {
        await _performUpload(finalPath);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _uploadError = 'Could not select image: $e');
      }
    }
  }

  Future<void> _performUpload(String path) async {
    setState(() {
      _uploadingImage = true;
      _uploadError = null;
      _lastFailedCropPath = path;
    });
    try {
      await context.read<AuthProvider>().uploadProfileImage(path);
      if (mounted) {
        setState(() {
          _uploadingImage = false;
          _lastFailedCropPath = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile photo updated')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _uploadingImage = false;
          _uploadError = '$e (previous photo preserved)';
        });
      }
    }
  }

  Future<void> _removePhoto() async {
    setState(() {
      _uploadingImage = true;
      _uploadError = null;
    });
    try {
      await context.read<AuthProvider>().deleteProfileImage();
      if (mounted) {
        setState(() => _uploadingImage = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile photo removed')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _uploadingImage = false;
          _uploadError = e.toString();
        });
      }
    }
  }

  void _showPhotoOptions(bool hasPhoto) {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from Gallery'),
                onTap: () {
                  Navigator.pop(context);
                  _pickAndUpload(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Capture with Camera'),
                onTap: () {
                  Navigator.pop(context);
                  _pickAndUpload(ImageSource.camera);
                },
              ),
              if (hasPhoto)
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: AppTokens.emergency),
                  title: const Text('Remove Photo', style: TextStyle(color: AppTokens.emergency)),
                  onTap: () {
                    Navigator.pop(context);
                    _removePhoto();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    final auth = context.read<AuthProvider>();
    setState(() => _savingProfile = true);
    try {
      await auth.apiClient.request('PATCH', '/users/me', body: {
        'full_name': _nameCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'location_consent_granted': _consent,
        'blood_group': _bloodCtrl.text.trim(),
        'medical_notes': _notesCtrl.text.trim(),
      });
      await auth.refreshProfile();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile & privacy consent updated')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final u = auth.currentUser;
    final hasPhoto = u?.profileImageUrl != null && u!.profileImageUrl!.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile & Medical ID'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings & Theme',
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppTokens.s16),
        children: [
          AppCard(
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    UserAvatar(
                      fullName: u?.fullName ?? 'User',
                      profileImageUrl: u?.profileImageUrl,
                      radius: 46,
                      onTap: () => _showPhotoOptions(hasPhoto),
                    ),
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: AppTokens.accent,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.edit, size: 16, color: Colors.white),
                        onPressed: () => _showPhotoOptions(hasPhoto),
                      ),
                    ),
                  ],
                ),
                if (_uploadingImage) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                ],
                const SizedBox(height: 12),
                Text(
                  u?.fullName ?? '',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${u?.email ?? ''} • ID: ${(u?.id ?? '').length > 8 ? u!.id.substring(0, 8) : u?.id ?? ''}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTokens.textSecondary),
                ),
                const SizedBox(height: 8),
                StatusPill(label: u?.role ?? 'USER', color: AppTokens.accent),
                if (_uploadError != null) ...[
                  const SizedBox(height: 10),
                  Text(_uploadError!, style: const TextStyle(color: AppTokens.emergency, fontSize: 12)),
                  if (_lastFailedCropPath != null)
                    TextButton(
                      onPressed: () => _performUpload(_lastFailedCropPath!),
                      child: const Text('Retry Upload'),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Personal & Medical Details', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: AppTokens.s12),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name'),
                ),
                const SizedBox(height: AppTokens.s12),
                TextField(
                  controller: _phoneCtrl,
                  decoration: const InputDecoration(labelText: 'Phone Number'),
                ),
                const SizedBox(height: AppTokens.s12),
                TextField(
                  controller: _bloodCtrl,
                  decoration: const InputDecoration(labelText: 'Blood Group (Optional)'),
                ),
                const SizedBox(height: AppTokens.s12),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Medical Notes / Allergies'),
                ),
                const SizedBox(height: AppTokens.s8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _consent,
                  onChanged: (v) => setState(() => _consent = v),
                  title: const Text('Consent to Emergency Location Sharing'),
                  subtitle: const Text('Data minimization & 30-day retention policy enforced.'),
                ),
                const SizedBox(height: AppTokens.s12),
                FilledButton(
                  onPressed: _savingProfile ? null : _save,
                  child: _savingProfile
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Save Profile Changes'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          AppCard(
            onTap: () => context.push('/contacts'),
            child: const Row(
              children: [
                Icon(Icons.contacts_outlined, color: AppTokens.accent),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Emergency Contacts', style: TextStyle(fontWeight: FontWeight.w600)),
                      Text('Manage trusted contacts notified on SOS', style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
