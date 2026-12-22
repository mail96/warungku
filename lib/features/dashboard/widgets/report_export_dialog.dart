import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/dashboard_models.dart';
import '../services/report_export_service.dart';

enum ReportExportFormat { csv, pdf }

class ReportExportDialog extends StatefulWidget {
  const ReportExportDialog({
    super.key,
    required this.storeName,
    this.dailySummary,
    this.monthlySummary,
  });

  final String storeName;
  final DailySummary? dailySummary;
  final MonthlySalesSummary? monthlySummary;

  @override
  State<ReportExportDialog> createState() => _ReportExportDialogState();
}

class _ReportExportDialogState extends State<ReportExportDialog> {
  final _exportService = ReportExportService();
  ReportExportFormat _format = ReportExportFormat.csv;
  bool _isExporting = false;

  Future<void> _export() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      final daily = widget.dailySummary;
      final monthly = widget.monthlySummary;
      if (daily != null) {
        if (_format == ReportExportFormat.csv) {
          await _exportService.exportDailyCsv(
            summary: daily,
            storeName: widget.storeName,
          );
        } else {
          await _exportService.exportDailyPdf(
            summary: daily,
            storeName: widget.storeName,
          );
        }
      } else if (monthly != null) {
        if (_format == ReportExportFormat.csv) {
          await _exportService.exportMonthlyCsv(
            summary: monthly,
            storeName: widget.storeName,
          );
        } else {
          await _exportService.exportMonthlyPdf(
            summary: monthly,
            storeName: widget.storeName,
          );
        }
      } else {
        throw StateError('Data laporan belum tersedia.');
      }

      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengekspor laporan: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      title: const Text(
        'EKSPOR LAPORAN',
        style: TextStyle(fontWeight: FontWeight.w900),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pilih format. File akan dibagikan melalui aplikasi perangkat Anda.',
          ),
          const SizedBox(height: 16),
          RadioGroup<ReportExportFormat>(
            groupValue: _format,
            onChanged: (value) {
              if (_isExporting || value == null) return;
              setState(() => _format = value);
            },
            child: const Column(
              children: [
                RadioListTile<ReportExportFormat>(
                  contentPadding: EdgeInsets.zero,
                  value: ReportExportFormat.csv,
                  title: Text('CSV / Excel'),
                  subtitle: Text('Untuk backup dan pengolahan data'),
                ),
                RadioListTile<ReportExportFormat>(
                  contentPadding: EdgeInsets.zero,
                  value: ReportExportFormat.pdf,
                  title: Text('PDF'),
                  subtitle: Text('Untuk laporan yang mudah dibaca'),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isExporting ? null : () => Navigator.of(context).pop(),
          child: const Text('BATAL'),
        ),
        FilledButton(
          onPressed: _isExporting ? null : _export,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.ink,
            foregroundColor: AppColors.surface,
          ),
          child: Text(_isExporting ? 'MENYIAPKAN...' : 'EKSPOR'),
        ),
      ],
    );
  }
}
