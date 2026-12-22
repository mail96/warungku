import 'package:csv/csv.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/formatters.dart';
import '../../digital_sales/models/digital_sale.dart';
import '../models/dashboard_models.dart';

class ReportExportService {
  ReportExportService({DateFormat? dateFormat})
      : _dateFormat = dateFormat ?? DateFormat('d MMM yyyy', 'id_ID');

  final DateFormat _dateFormat;
  static const MethodChannel _androidShareChannel =
      MethodChannel('warungku/export');

  Future<void> exportDailyCsv({
    required DailySummary summary,
    required String storeName,
  }) async {
    final rows = <List<dynamic>>[
      ['Warung', storeName],
      ['Tanggal', _dateFormat.format(summary.date)],
      [],
      ['Ringkasan'],
      ['Omzet', summary.totalOmzet],
      ['HPP', summary.totalHpp],
      ['Laba kotor', summary.totalGrossProfit],
      ['Pengeluaran', summary.totalExpenses],
      ['Laba bersih', summary.netProfit],
      ['Kas masuk', summary.totalCashIn],
      ['Kas bersih di laci', summary.netCashInDrawer],
      [],
      ['Transaksi fisik'],
      ['Waktu', 'ID', 'Jenis', 'Pelanggan', 'Total', 'Kas diterima', 'Bon'],
      ...summary.transactions.map(
        (transaction) => [
          DateFormat('HH:mm', 'id_ID').format(transaction.createdAt),
          transaction.id,
          transaction.isKasbon ? 'Kasbon' : 'Tunai',
          transaction.customerName ?? '',
          transaction.totalAmount,
          transaction.cashCollected,
          transaction.unpaidDebt,
        ],
      ),
      [],
      ['Penjualan digital'],
      ['Waktu', 'Kategori', 'Deskripsi', 'Modal', 'Harga jual', 'Metode'],
      ...summary.digitalSales.map(
        (sale) => [
          sale.completedAt == null
              ? ''
              : DateFormat('HH:mm', 'id_ID').format(sale.completedAt!),
          sale.category,
          sale.description,
          sale.costAmount,
          sale.sellAmount,
          sale.paymentMethod.label,
        ],
      ),
      [],
      ['Pelunasan kasbon'],
      ['Waktu', 'Pelanggan', 'Deskripsi', 'Jumlah'],
      ...summary.debtPayments.map(
        (payment) => [
          DateFormat('HH:mm', 'id_ID').format(payment.createdAt),
          payment.customerName,
          payment.debtDescription,
          payment.amount,
        ],
      ),
      [],
      ['Pengeluaran'],
      ['Waktu', 'Keterangan', 'Jumlah'],
      ...summary.expenses.map(
        (expense) => [
          DateFormat('HH:mm', 'id_ID').format(expense.createdAt),
          expense.title,
          expense.amount,
        ],
      ),
    ];

    await _shareCsv(
      rows: rows,
      fileName: 'laporan-harian-${_fileDate(summary.date)}',
      subject: 'Laporan Harian $storeName',
    );
  }

  Future<void> exportMonthlyCsv({
    required MonthlySalesSummary summary,
    required String storeName,
  }) async {
    final rows = <List<dynamic>>[
      ['Warung', storeName],
      ['Bulan', DateFormat('MMMM yyyy', 'id_ID').format(summary.month)],
      [],
      ['Ringkasan'],
      ['Omzet', summary.totalOmzet],
      ['HPP', summary.totalHpp],
      ['Laba kotor', summary.totalGrossProfit],
      ['Pengeluaran', summary.totalExpenses],
      ['Laba bersih', summary.netProfit],
      ['Jumlah transaksi', summary.totalTransactionCount],
      [],
      ['Rekap harian'],
      [
        'Tanggal',
        'Transaksi fisik',
        'Omzet',
        'Tunai',
        'Kasbon',
        'Digital',
        'Omzet digital',
        'Laba kotor',
        'Pengeluaran',
        'Laba bersih',
      ],
      ...summary.days.map(
        (day) => [
          _dateFormat.format(day.date),
          day.transactionCount,
          day.totalOmzet,
          day.cashSales,
          day.kasbonSales,
          day.digitalSaleCount,
          day.digitalOmzet,
          day.totalGrossProfit,
          day.totalExpenses,
          day.netProfit,
        ],
      ),
    ];

    await _shareCsv(
      rows: rows,
      fileName:
          'laporan-bulanan-${DateFormat('yyyy-MM').format(summary.month)}',
      subject: 'Laporan Bulanan $storeName',
    );
  }

  Future<void> exportDailyPdf({
    required DailySummary summary,
    required String storeName,
  }) async {
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Text(
            storeName,
            style: pw.TextStyle(
              fontSize: 20,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Text(
            'Laporan Harian - ${_dateFormat.format(summary.date)}',
            style: const pw.TextStyle(fontSize: 12),
          ),
          pw.SizedBox(height: 18),
          pw.TableHelper.fromTextArray(
            headers: ['Ringkasan', 'Nilai'],
            data: [
              ['Omzet', AppFormatters.rupiah(summary.totalOmzet)],
              ['HPP', AppFormatters.rupiah(summary.totalHpp)],
              ['Laba kotor', AppFormatters.rupiah(summary.totalGrossProfit)],
              ['Pengeluaran', AppFormatters.rupiah(summary.totalExpenses)],
              ['Laba bersih', AppFormatters.rupiah(summary.netProfit)],
              ['Kas masuk', AppFormatters.rupiah(summary.totalCashIn)],
              [
                'Kas bersih di laci',
                AppFormatters.rupiah(summary.netCashInDrawer),
              ],
            ],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'Transaksi Fisik',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Waktu', 'Jenis', 'Total', 'Kas', 'Bon'],
            data: summary.transactions
                .map(
                  (transaction) => [
                    DateFormat('HH:mm', 'id_ID').format(transaction.createdAt),
                    transaction.isKasbon ? 'Kasbon' : 'Tunai',
                    AppFormatters.rupiah(transaction.totalAmount),
                    AppFormatters.rupiah(transaction.cashCollected),
                    AppFormatters.rupiah(transaction.unpaidDebt),
                  ],
                )
                .toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'Pengeluaran',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Waktu', 'Keterangan', 'Jumlah'],
            data: summary.expenses
                .map(
                  (expense) => [
                    DateFormat('HH:mm', 'id_ID').format(expense.createdAt),
                    expense.title,
                    AppFormatters.rupiah(expense.amount),
                  ],
                )
                .toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
          ),
        ],
      ),
    );

    await _shareBytes(
      bytes: await document.save(),
      fileName: 'laporan-harian-${_fileDate(summary.date)}',
      mimeType: 'application/pdf',
      subject: 'Laporan Harian $storeName',
    );
  }

  Future<void> exportMonthlyPdf({
    required MonthlySalesSummary summary,
    required String storeName,
  }) async {
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Text(
            storeName,
            style: pw.TextStyle(
              fontSize: 20,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Text(
            'Laporan Bulanan - '
            '${DateFormat('MMMM yyyy', 'id_ID').format(summary.month)}',
            style: const pw.TextStyle(fontSize: 12),
          ),
          pw.SizedBox(height: 18),
          pw.TableHelper.fromTextArray(
            headers: ['Ringkasan', 'Nilai'],
            data: [
              ['Omzet', AppFormatters.rupiah(summary.totalOmzet)],
              ['HPP', AppFormatters.rupiah(summary.totalHpp)],
              ['Laba kotor', AppFormatters.rupiah(summary.totalGrossProfit)],
              ['Pengeluaran', AppFormatters.rupiah(summary.totalExpenses)],
              ['Laba bersih', AppFormatters.rupiah(summary.netProfit)],
              [
                'Jumlah transaksi',
                summary.totalTransactionCount.toString(),
              ],
            ],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 18),
          pw.TableHelper.fromTextArray(
            headers: ['Tanggal', 'Omzet', 'Tunai', 'Kasbon', 'Digital', 'Laba'],
            data: summary.days
                .map(
                  (day) => [
                    _dateFormat.format(day.date),
                    AppFormatters.rupiah(day.totalOmzet),
                    AppFormatters.rupiah(day.cashSales),
                    AppFormatters.rupiah(day.kasbonSales),
                    AppFormatters.rupiah(day.digitalOmzet),
                    AppFormatters.rupiah(day.netProfit),
                  ],
                )
                .toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 8),
          ),
        ],
      ),
    );

    await _shareBytes(
      bytes: await document.save(),
      fileName:
          'laporan-bulanan-${DateFormat('yyyy-MM').format(summary.month)}',
      mimeType: 'application/pdf',
      subject: 'Laporan Bulanan $storeName',
    );
  }

  Future<void> _shareCsv({
    required List<List<dynamic>> rows,
    required String fileName,
    required String subject,
  }) async {
    final csvText = csv.encode(rows);
    final bytes = Uint8List.fromList(
      [0xef, 0xbb, 0xbf, ...csvText.codeUnits],
    );
    await _shareBytes(
      bytes: bytes,
      fileName: fileName,
      mimeType: 'text/csv',
      subject: subject,
    );
  }

  Future<void> _shareBytes({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    required String subject,
  }) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _androidShareChannel.invokeMethod<void>('shareFile', {
        'bytes': bytes,
        'fileName':
            '$fileName.${mimeType == 'application/pdf' ? 'pdf' : 'csv'}',
        'mimeType': mimeType,
        'subject': subject,
        'text': 'Laporan dibuat oleh Warungku.',
      });
      return;
    }

    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            name: '$fileName.${mimeType == 'application/pdf' ? 'pdf' : 'csv'}',
            mimeType: mimeType,
          ),
        ],
        subject: subject,
        text: 'Laporan dibuat oleh Warungku.',
      ),
    );
  }

  String _fileDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);
}
