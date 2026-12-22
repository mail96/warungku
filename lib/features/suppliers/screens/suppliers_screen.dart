import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../models/supplier.dart';
import '../repositories/supplier_repository.dart';
import '../../store/store_access_scope.dart';

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  final SupplierRepository _repository = SupplierRepository();
  final TextEditingController _searchController = TextEditingController();

  List<Supplier> _suppliers = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadSuppliers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSuppliers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final suppliers = await _repository.fetchSuppliers();
      if (!mounted) return;
      setState(() {
        _suppliers = suppliers;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal memuat data supplier: $error';
        _isLoading = false;
      });
    }
  }

  List<Supplier> get _visibleSuppliers {
    if (_searchQuery.isEmpty) return _suppliers;
    final query = _searchQuery.toLowerCase();
    return _suppliers
        .where(
          (supplier) =>
              supplier.name.toLowerCase().contains(query) ||
              supplier.category.toLowerCase().contains(query) ||
              (supplier.whatsappNumber?.contains(query) ?? false),
        )
        .toList();
  }

  Future<void> _showSupplierForm({Supplier? supplier}) async {
    final draft = await showDialog<_SupplierDraft>(
      context: context,
      builder: (_) => _SupplierFormDialog(supplier: supplier),
    );
    if (draft == null || !mounted) return;

    try {
      final savedSupplier = supplier == null
          ? await _repository.createSupplier(
              name: draft.name,
              category: draft.category,
              whatsappNumber: draft.whatsappNumber,
              leadTimeDays: draft.leadTimeDays,
              notes: draft.notes,
            )
          : await _repository.updateSupplier(
              id: supplier.id,
              name: draft.name,
              category: draft.category,
              whatsappNumber: draft.whatsappNumber,
              leadTimeDays: draft.leadTimeDays,
              notes: draft.notes,
            );
      if (!mounted) return;
      setState(() {
        final index =
            _suppliers.indexWhere((item) => item.id == savedSupplier.id);
        if (index < 0) {
          _suppliers.add(savedSupplier);
        } else {
          _suppliers[index] = savedSupplier;
        }
        _suppliers.sort((a, b) => a.name.compareTo(b.name));
      });
      _showMessage(
        supplier == null
            ? 'Supplier berhasil ditambahkan.'
            : 'Informasi supplier berhasil diperbarui.',
      );
    } catch (error) {
      if (mounted) _showMessage('Gagal menyimpan supplier: $error');
    }
  }

  Future<void> _toggleActive(Supplier supplier) async {
    try {
      final updated = await _repository.setActive(
        id: supplier.id,
        isActive: !supplier.isActive,
      );
      if (!mounted) return;
      setState(() {
        final index = _suppliers.indexWhere((item) => item.id == updated.id);
        if (index >= 0) _suppliers[index] = updated;
      });
      _showMessage(
        updated.isActive
            ? 'Supplier diaktifkan kembali.'
            : 'Supplier dinonaktifkan dan tidak dipakai oleh rekomendasi AI.',
      );
    } catch (error) {
      if (mounted) _showMessage('Gagal mengubah status supplier: $error');
    }
  }

  Future<void> _openWhatsApp(Supplier supplier) async {
    final input = supplier.whatsappNumber;
    if (input == null || input.trim().isEmpty) {
      _showMessage('Nomor WhatsApp supplier belum diisi.');
      return;
    }

    var number = input.replaceAll(RegExp(r'\D'), '');
    if (number.startsWith('00')) {
      number = number.substring(2);
    } else if (number.startsWith('0')) {
      number = '62${number.substring(1)}';
    } else if (number.startsWith('8')) {
      number = '62$number';
    }
    if (number.length < 8) {
      _showMessage('Nomor WhatsApp supplier tidak valid.');
      return;
    }

    final uri = Uri.https('wa.me', '/$number');
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        _showMessage('WhatsApp tidak dapat dibuka di perangkat ini.');
      }
    } catch (error) {
      if (mounted) _showMessage('Gagal membuka WhatsApp: $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final access = StoreAccessScope.of(context);
    final activeCount =
        _suppliers.where((supplier) => supplier.isActive).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('DATA SUPPLIER'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _isLoading ? null : _loadSuppliers,
            icon: const Icon(Icons.refresh_sharp),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: AppColors.ink,
            padding: const EdgeInsets.all(16),
            child: Text(
              '$activeCount supplier aktif • AI menggunakan supplier aktif saat membuat rekomendasi kulakan.',
              style: const TextStyle(
                color: AppColors.surface,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value.trim()),
              decoration: InputDecoration(
                hintText: 'Cari nama, kategori, atau WhatsApp...',
                prefixIcon: const Icon(Icons.search_sharp),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                        icon: const Icon(Icons.close_sharp),
                      ),
              ),
            ),
          ),
          Expanded(child: _buildSupplierList()),
        ],
      ),
      floatingActionButton: access.isOwner
          ? FloatingActionButton.extended(
              heroTag: 'suppliers_add',
              onPressed: () => _showSupplierForm(),
              backgroundColor: AppColors.ink,
              foregroundColor: AppColors.surface,
              shape:
                  const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
              icon: const Icon(Icons.add_sharp),
              label: const Text(
                'TAMBAH SUPPLIER',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            )
          : null,
    );
  }

  Widget _buildSupplierList() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.ink),
      );
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _loadSuppliers,
                child: const Text('COBA LAGI'),
              ),
            ],
          ),
        ),
      );
    }

    final suppliers = _visibleSuppliers;
    if (suppliers.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _suppliers.isEmpty
                ? 'Belum ada supplier. Tambahkan informasi supplier agar mudah dihubungi dan dapat dipakai AI saat menyusun rekomendasi.'
                : 'Supplier tidak ditemukan.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.inkSecondary,
              height: 1.4,
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
      itemCount: suppliers.length,
      separatorBuilder: (_, __) => const Divider(color: AppColors.rule),
      itemBuilder: (context, index) => _buildSupplierTile(suppliers[index]),
    );
  }

  Widget _buildSupplierTile(Supplier supplier) {
    final canManage = StoreAccessScope.of(context).isOwner;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  supplier.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                color:
                    supplier.isActive ? AppColors.emeraldTint : AppColors.rule,
                child: Text(
                  supplier.isActive ? 'AKTIF' : 'NONAKTIF',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: supplier.isActive
                        ? AppColors.emerald
                        : AppColors.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Kategori: ${supplier.category}'
            '${supplier.leadTimeDays == null ? '' : ' • Estimasi kirim ${supplier.leadTimeDays} hari'}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.inkSecondary,
            ),
          ),
          const SizedBox(height: 4),
          if (supplier.whatsappNumber == null ||
              supplier.whatsappNumber!.trim().isEmpty)
            const Text(
              'Nomor WhatsApp belum diisi',
              style: TextStyle(fontSize: 12, color: AppColors.inkSecondary),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _openWhatsApp(supplier),
                icon: const Icon(Icons.chat_sharp, size: 18),
                label: Text(supplier.whatsappNumber!),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.emerald,
                  padding: EdgeInsets.zero,
                  alignment: Alignment.centerLeft,
                ),
              ),
            ),
          if (supplier.notes != null && supplier.notes!.trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              supplier.notes!,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.inkSecondary,
              ),
            ),
          ],
          const SizedBox(height: 4),
          if (canManage)
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => _showSupplierForm(supplier: supplier),
                  icon: const Icon(Icons.edit_sharp, size: 16),
                  label: const Text('UBAH'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    padding: EdgeInsets.zero,
                  ),
                ),
                const SizedBox(width: 14),
                TextButton(
                  onPressed: () => _toggleActive(supplier),
                  style: TextButton.styleFrom(
                    foregroundColor: supplier.isActive
                        ? AppColors.signalRed
                        : AppColors.emerald,
                    padding: EdgeInsets.zero,
                  ),
                  child: Text(supplier.isActive ? 'NONAKTIFKAN' : 'AKTIFKAN'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SupplierDraft {
  final String name;
  final String category;
  final String? whatsappNumber;
  final int? leadTimeDays;
  final String? notes;

  const _SupplierDraft({
    required this.name,
    required this.category,
    required this.whatsappNumber,
    required this.leadTimeDays,
    required this.notes,
  });
}

class _SupplierFormDialog extends StatefulWidget {
  final Supplier? supplier;

  const _SupplierFormDialog({this.supplier});

  @override
  State<_SupplierFormDialog> createState() => _SupplierFormDialogState();
}

class _SupplierFormDialogState extends State<_SupplierFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _categoryController;
  late final TextEditingController _whatsappController;
  late final TextEditingController _leadTimeController;
  late final TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    final supplier = widget.supplier;
    _nameController = TextEditingController(text: supplier?.name ?? '');
    _categoryController =
        TextEditingController(text: supplier?.category ?? 'Umum');
    _whatsappController =
        TextEditingController(text: supplier?.whatsappNumber ?? '');
    _leadTimeController = TextEditingController(
      text: supplier?.leadTimeDays?.toString() ?? '',
    );
    _notesController = TextEditingController(text: supplier?.notes ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _categoryController.dispose();
    _whatsappController.dispose();
    _leadTimeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      _SupplierDraft(
        name: _nameController.text.trim(),
        category: _categoryController.text.trim(),
        whatsappNumber: _whatsappController.text.trim(),
        leadTimeDays: int.tryParse(_leadTimeController.text.trim()),
        notes: _notesController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title:
          Text(widget.supplier == null ? 'TAMBAH SUPPLIER' : 'UBAH SUPPLIER'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Nama supplier'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Wajib diisi'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _categoryController,
                  decoration: const InputDecoration(
                    labelText: 'Kategori barang (contoh: sembako, minuman)',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _whatsappController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Nomor WhatsApp',
                    hintText: '08xx atau +62xx',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    final digits = value.replaceAll(RegExp(r'\D'), '');
                    return digits.length < 8 ? 'Nomor belum valid' : null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _leadTimeController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Estimasi waktu kirim (hari)',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _notesController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('BATAL'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: const Text('SIMPAN'),
        ),
      ],
    );
  }
}
