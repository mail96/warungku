import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/store_access.dart';
import '../repositories/store_access_repository.dart';

class StoreSettingsScreen extends StatefulWidget {
  const StoreSettingsScreen({
    super.key,
    required this.access,
  });

  final StoreAccess access;

  @override
  State<StoreSettingsScreen> createState() => _StoreSettingsScreenState();
}

class _StoreSettingsScreenState extends State<StoreSettingsScreen> {
  final _repository = StoreAccessRepository();
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _storeNameController;
  late final TextEditingController _ownerNameController;
  late final TextEditingController _addressController;
  late final TextEditingController _phoneController;
  late StoreAccess _access;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _access = widget.access;
    _storeNameController = TextEditingController(text: _access.storeName);
    _ownerNameController = TextEditingController(text: _access.ownerName ?? '');
    _addressController = TextEditingController(text: _access.address ?? '');
    _phoneController = TextEditingController(text: _access.phone ?? '');
  }

  @override
  void dispose() {
    _storeNameController.dispose();
    _ownerNameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      final updated = await _repository.updateProfile(
        access: _access,
        storeName: _storeNameController.text,
        ownerName: _ownerNameController.text,
        address: _addressController.text,
        phone: _phoneController.text,
      );
      if (!mounted) return;
      setState(() => _access = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil warung diperbarui.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan profil: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final readOnly = !_access.isOwner;

    return Scaffold(
      appBar: AppBar(title: const Text('PROFIL WARUNG')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            color: AppColors.paper,
            child: Text(
              readOnly
                  ? 'Anda masuk sebagai kasir. Profil warung dapat dilihat tetapi hanya pemilik yang dapat mengubahnya.'
                  : 'Data ini digunakan sebagai identitas warung pada aplikasi dan struk.',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(height: 20),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _storeNameController,
                  readOnly: readOnly,
                  decoration: const InputDecoration(labelText: 'Nama warung'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Nama warung wajib diisi'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _ownerNameController,
                  readOnly: readOnly,
                  decoration: const InputDecoration(labelText: 'Nama pemilik'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _addressController,
                  readOnly: readOnly,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Alamat'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  readOnly: readOnly,
                  keyboardType: TextInputType.phone,
                  decoration:
                      const InputDecoration(labelText: 'Nomor WhatsApp'),
                ),
                if (!readOnly) ...[
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _isSaving ? null : _save,
                    child: Text(_isSaving ? 'MENYIMPAN...' : 'SIMPAN'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
