import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../models/digital_sale.dart';
import '../repositories/digital_sales_repository.dart';

class DigitalSalesScreen extends StatefulWidget {
  final VoidCallback? onSuccessfulSale;

  const DigitalSalesScreen({super.key, this.onSuccessfulSale});

  @override
  State<DigitalSalesScreen> createState() => _DigitalSalesScreenState();
}

class _DigitalSalesScreenState extends State<DigitalSalesScreen> {
  final DigitalSalesRepository _repository = DigitalSalesRepository();
  List<DigitalSale> _sales = [];
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSales();
  }

  Future<void> _loadSales() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final sales = await _repository.fetchRecent();
      if (!mounted) return;
      setState(() {
        _sales = sales;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal memuat riwayat penjualan digital: $error';
        _isLoading = false;
      });
    }
  }

  Future<void> _showSaleForm() async {
    final draft = await showModalBottomSheet<_DigitalSaleDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (context) => const _DigitalSaleForm(),
    );
    if (draft == null || !mounted) return;

    setState(() => _isSaving = true);
    try {
      final sale = await _repository.createSale(
        category: draft.category,
        description: draft.description,
        provider: draft.provider,
        customerReference: draft.customerReference,
        providerReference: draft.providerReference,
        costAmount: draft.costAmount,
        sellAmount: draft.sellAmount,
        paymentMethod: draft.paymentMethod,
        status: draft.status,
        notes: draft.notes,
      );
      if (!mounted) return;
      setState(() {
        _sales.insert(0, sale);
        _isSaving = false;
      });
      if (sale.status == DigitalSaleStatus.success) {
        widget.onSuccessfulSale?.call();
      }
      _showMessage('Penjualan berhasil dicatat.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage('Gagal menyimpan penjualan: $error');
    }
  }

  Future<void> _updatePendingSale(
    DigitalSale sale,
    DigitalSaleStatus status,
  ) async {
    try {
      final updated = await _repository.updateStatus(
        saleId: sale.id,
        status: status,
      );
      if (!mounted) return;
      setState(() {
        final index = _sales.indexWhere((item) => item.id == sale.id);
        if (index >= 0) _sales[index] = updated;
      });
      if (updated.status == DigitalSaleStatus.success) {
        widget.onSuccessfulSale?.call();
      }
      _showMessage('Status transaksi diperbarui menjadi ${status.label}.');
    } catch (error) {
      if (!mounted) return;
      _showMessage('Gagal memperbarui status: $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PENJUALAN DIGITAL/JASA'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _isLoading ? null : _loadSales,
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
            child: const Text(
              'Catat pulsa, token, tagihan, dan jasa tanpa mengurangi stok barang. Hanya transaksi berhasil yang masuk ke laporan.',
              style: TextStyle(
                color: AppColors.surface,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
          Expanded(child: _buildHistory()),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'digital_sales_add',
        onPressed: _isSaving ? null : _showSaleForm,
        backgroundColor: AppColors.signalRed,
        foregroundColor: AppColors.surface,
        icon: _isSaving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.surface,
                ),
              )
            : const Icon(Icons.add_sharp),
        label: const Text('CATAT PENJUALAN'),
      ),
    );
  }

  Widget _buildHistory() {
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
                onPressed: _loadSales,
                child: const Text('COBA LAGI'),
              ),
            ],
          ),
        ),
      );
    }
    if (_sales.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Belum ada riwayat penjualan digital atau jasa.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.inkSecondary),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: _sales.length,
      separatorBuilder: (_, __) => const Divider(color: AppColors.rule),
      itemBuilder: (context, index) => _buildSaleTile(_sales[index]),
    );
  }

  Widget _buildSaleTile(DigitalSale sale) {
    final timestamp = sale.completedAt ?? sale.createdAt;
    final date = MaterialLocalizations.of(context).formatShortDate(timestamp);
    final time = TimeOfDay.fromDateTime(timestamp).format(context);
    final references = <String>[
      if (sale.customerReference != null)
        'Pelanggan: ${sale.customerReference}',
      if (sale.providerReference != null) 'Provider: ${sale.providerReference}',
    ].join(' • ');
    final statusColor = switch (sale.status) {
      DigitalSaleStatus.success => AppColors.emerald,
      DigitalSaleStatus.pending => AppColors.signalRed,
      DigitalSaleStatus.failed => AppColors.inkSecondary,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sale.description,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${sale.category}${sale.provider == null ? '' : ' • ${sale.provider}'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                AppFormatters.rupiah(sale.sellAmount),
                style: AppTheme.numberMedium.copyWith(fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _SaleTag(
                label: sale.status.label,
                color: statusColor,
              ),
              _SaleTag(
                label: '${sale.paymentMethod.label} • $date $time',
                color: AppColors.inkSecondary,
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Modal ${AppFormatters.rupiah(sale.costAmount)}'
            '${sale.status == DigitalSaleStatus.success ? ' • Laba ${AppFormatters.rupiah(sale.grossProfit)}' : ''}',
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.inkSecondary,
            ),
          ),
          if (references.isNotEmpty || (sale.notes?.isNotEmpty ?? false)) ...[
            const SizedBox(height: 3),
            Text(
              [
                if (references.isNotEmpty) references,
                if (sale.notes?.isNotEmpty ?? false) sale.notes!,
              ].join(' • '),
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.inkSecondary,
              ),
            ),
          ],
          if (sale.status == DigitalSaleStatus.pending) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => _updatePendingSale(
                    sale,
                    DigitalSaleStatus.success,
                  ),
                  child: const Text('TANDAI BERHASIL'),
                ),
                TextButton(
                  onPressed: () =>
                      _updatePendingSale(sale, DigitalSaleStatus.failed),
                  child: const Text('TANDAI GAGAL'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SaleTag extends StatelessWidget {
  final String label;
  final Color color;

  const _SaleTag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      color: color.withValues(alpha: 0.12),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _DigitalSaleDraft {
  final String category;
  final String description;
  final String? provider;
  final String? customerReference;
  final String? providerReference;
  final int costAmount;
  final int sellAmount;
  final DigitalPaymentMethod paymentMethod;
  final DigitalSaleStatus status;
  final String? notes;

  const _DigitalSaleDraft({
    required this.category,
    required this.description,
    required this.provider,
    required this.customerReference,
    required this.providerReference,
    required this.costAmount,
    required this.sellAmount,
    required this.paymentMethod,
    required this.status,
    required this.notes,
  });
}

class _DigitalSaleForm extends StatefulWidget {
  const _DigitalSaleForm();

  @override
  State<_DigitalSaleForm> createState() => _DigitalSaleFormState();
}

class _DigitalSaleFormState extends State<_DigitalSaleForm> {
  static const _categories = [
    'Pulsa',
    'Paket data',
    'Token listrik',
    'E-wallet',
    'Tagihan',
    'Jasa',
    'Lainnya',
  ];

  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _providerController = TextEditingController();
  final _customerReferenceController = TextEditingController();
  final _providerReferenceController = TextEditingController();
  final _costController = TextEditingController();
  final _sellController = TextEditingController();
  final _notesController = TextEditingController();

  String _category = _categories.first;
  DigitalPaymentMethod _paymentMethod = DigitalPaymentMethod.cash;
  DigitalSaleStatus _status = DigitalSaleStatus.success;

  @override
  void dispose() {
    _descriptionController.dispose();
    _providerController.dispose();
    _customerReferenceController.dispose();
    _providerReferenceController.dispose();
    _costController.dispose();
    _sellController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  int? _amount(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty ? null : int.tryParse(digits);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final cost = _amount(_costController.text);
    final sell = _amount(_sellController.text);
    if (cost == null || sell == null) return;

    Navigator.of(context).pop(
      _DigitalSaleDraft(
        category: _category,
        description: _descriptionController.text.trim(),
        provider: _providerController.text.trim(),
        customerReference: _customerReferenceController.text.trim(),
        providerReference: _providerReferenceController.text.trim(),
        costAmount: cost,
        sellAmount: sell,
        paymentMethod: _paymentMethod,
        status: _status,
        notes: _notesController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'CATAT PENJUALAN',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: _categories
                      .map((category) => DropdownMenuItem(
                            value: category,
                            child: Text(category),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _category = value);
                  },
                ),
                const SizedBox(height: 12),
                _textField(
                  _descriptionController,
                  label: 'Rincian produk/jasa',
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Rincian wajib diisi'
                      : null,
                ),
                const SizedBox(height: 12),
                _textField(_providerController, label: 'Provider (opsional)'),
                const SizedBox(height: 12),
                _textField(
                  _customerReferenceController,
                  label: 'Nomor pelanggan (opsional)',
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 12),
                _textField(
                  _providerReferenceController,
                  label: 'Nomor referensi provider (opsional)',
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _textField(
                        _costController,
                        label: 'Modal (Rp)',
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        validator: (value) {
                          final amount = value == null ? null : _amount(value);
                          if (amount == null) return 'Wajib diisi';
                          if (amount < 0) return 'Tidak valid';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _textField(
                        _sellController,
                        label: 'Harga jual (Rp)',
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        validator: (value) {
                          final amount = value == null ? null : _amount(value);
                          if (amount == null || amount <= 0) {
                            return 'Isi harga jual';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<DigitalPaymentMethod>(
                  initialValue: _paymentMethod,
                  decoration: const InputDecoration(labelText: 'Metode bayar'),
                  items: DigitalPaymentMethod.values
                      .map((method) => DropdownMenuItem(
                            value: method,
                            child: Text(method.label),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _paymentMethod = value);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<DigitalSaleStatus>(
                  initialValue: _status,
                  decoration:
                      const InputDecoration(labelText: 'Status transaksi'),
                  items: DigitalSaleStatus.values
                      .map((status) => DropdownMenuItem(
                            value: status,
                            child: Text(status.label),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _status = value);
                  },
                ),
                const SizedBox(height: 12),
                _textField(_notesController, label: 'Catatan (opsional)'),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.signalRed,
                  ),
                  child: const Text('SIMPAN TRANSAKSI'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _textField(
    TextEditingController controller, {
    required String label,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      decoration: InputDecoration(labelText: label),
    );
  }
}
