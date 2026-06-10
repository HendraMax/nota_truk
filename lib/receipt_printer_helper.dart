import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'product_model.dart';

class ReceiptPrinterHelper {
  static Future<void> printReceipt(
    material.BuildContext context, {
    required String notaNo,
    required String tuanToko,
    required String driver,
    required String tujuan,
    required List<Product> items,
  }) async {
    final doc = pw.Document();
    final today = DateFormat('dd/MM/yyyy').format(DateTime.now());
    final currencyFormat = NumberFormat("#,##0", "id_ID");

    // Hitung Total Belanja
    double totalBelanja = 0;
    for (var item in items) {
      totalBelanja += item.total;
    }

    // Memuat gambar logo SATU HATI OLIF
    final ByteData logoData = await rootBundle.load(
      'assets/logo_satu_hati_olif.png',
    );
    final pw.ImageProvider logoImage = pw.MemoryImage(
      logoData.buffer.asUint8List(),
    );

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(
          32,
        ), // Margin kertas yang ideal & bersih
        build: (pw.Context pdfContext) {
          return pw.Container(
            color: PdfColors.white,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // ================= HEADER NOTA =================
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    // Kiri: Logo dan Info Detail Toko
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Image(logoImage, width: 75, height: 75),
                        pw.SizedBox(height: 6),
                        pw.Text(
                          "SATU HATI OLIF",
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 16,
                            color: PdfColors.blueGrey800,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          "Lawawoi, SIDRAP",
                          style: const pw.TextStyle(
                            fontSize: 10,
                            color: PdfColors.grey700,
                          ),
                        ),
                        pw.Text(
                          "Tlp: 085343856345",
                          style: const pw.TextStyle(
                            fontSize: 10,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ),
                    // Kanan: Info Administrasi Nota & Distribusi Sopir/Tujuan
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          "NOTA No.  $notaNo",
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 14,
                            color: PdfColors.blueGrey900,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          "Tanggal:   $today",
                          style: const pw.TextStyle(
                            fontSize: 10,
                            color: PdfColors.grey700,
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: const pw.BoxDecoration(
                            color: PdfColors
                                .blue50, // Perubahan: Warna latar belakang biru lembut untuk info toko & sopir
                          ),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.end,
                            children: [
                              pw.Text(
                                "Toko: ${tuanToko.isEmpty || tuanToko == '-' ? 'Pelanggan Umum' : tuanToko}",
                                style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                              if (driver.isNotEmpty && driver != "-") ...[
                                pw.SizedBox(height: 2),
                                pw.Text(
                                  "Sopir: $driver",
                                  style: const pw.TextStyle(fontSize: 10),
                                ),
                              ],
                              if (tujuan.isNotEmpty && tujuan != "-") ...[
                                pw.SizedBox(height: 2),
                                pw.Text(
                                  "Tujuan: $tujuan",
                                  style: const pw.TextStyle(fontSize: 10),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 25),

                // ================= TABEL BARANG MODERN =================
                pw.Table(
                  columnWidths: {
                    0: const pw.FlexColumnWidth(1.2), // Banyaknya
                    1: const pw.FlexColumnWidth(3.5), // Nama Barang
                    2: const pw.FlexColumnWidth(1.5), // Harga
                    3: const pw.FlexColumnWidth(1.8), // Jumlah
                  },
                  border: pw.TableBorder.all(
                    color: PdfColors.grey300,
                    width: 0.8,
                  ),
                  children: [
                    // Header Tabel dengan Background Soft Grey
                    pw.TableRow(
                      decoration: const pw.BoxDecoration(
                        color: PdfColors.grey100,
                      ),
                      children: [
                        _buildHeaderCell("BANYAKNYA", align: pw.TextAlign.left),
                        _buildHeaderCell(
                          "NAMA BARANG",
                          align: pw.TextAlign.left,
                        ),
                        _buildHeaderCell(
                          "HARGA (Rp)",
                          align: pw.TextAlign.right,
                        ),
                        _buildHeaderCell(
                          "JUMLAH (Rp)",
                          align: pw.TextAlign.right,
                        ),
                      ],
                    ),

                    // Isian Item Dinamis
                    ...items.map((item) {
                      return pw.TableRow(
                        children: [
                          _buildDataCell(
                            currencyFormat.format(item.quantity),
                            align: pw.TextAlign.left,
                          ),
                          _buildDataCell(item.name, align: pw.TextAlign.left),
                          _buildDataCell(
                            currencyFormat.format(item.price),
                            align: pw.TextAlign.right,
                          ),
                          _buildDataCell(
                            currencyFormat.format(item.total),
                            align: pw.TextAlign.right,
                            isBold: true,
                          ),
                        ],
                      );
                    }),

                    // Baris Kosong Penyeimbang agar struktur struk konsisten
                    for (var i = 0; i < (12 - items.length).clamp(0, 12); i++)
                      pw.TableRow(
                        children: [
                          _buildDataCell(""),
                          _buildDataCell(""),
                          _buildDataCell(""),
                          _buildDataCell(""),
                        ],
                      ),
                  ],
                ),
                pw.SizedBox(height: 15),

                // ================= RINGKASAN TOTAL (BARIS ATAS) =================
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.end,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(
                          color: PdfColors.grey400,
                          width: 1,
                        ),
                        color: PdfColors
                            .amber100, // Perubahan: Warna latar belakang kuning bersih yang enak dipandang
                      ),
                      child: pw.Row(
                        mainAxisSize: pw.MainAxisSize.min,
                        children: [
                          pw.Text(
                            "Jumlah Rp. ",
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          pw.Text(
                            currencyFormat.format(totalBelanja),
                            style: pw.TextStyle(
                              fontSize: 13,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blueGrey900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 20),

                // ================= TANDA TANGAN SELURUS (BARIS BAWAH) =================
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    // Sisi Kiri: Slot Tanda Terima
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(left: 8),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            "Tanda Terima,",
                            style: const pw.TextStyle(fontSize: 10),
                          ),
                          pw.SizedBox(height: 45),
                          pw.Text(
                            "( ............................... )",
                            style: const pw.TextStyle(fontSize: 10),
                          ),
                        ],
                      ),
                    ),

                    // Sisi Kanan: Hormat Kami (Sekarang Sejajar Horizontal dengan Kiri)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(right: 8),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text(
                            "Hormat kami,",
                            style: const pw.TextStyle(fontSize: 10),
                          ),
                          pw.SizedBox(height: 45),
                          pw.Text(
                            "SATU HATI OLIF",
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );

    // Menampilkan preview cetak PDF bawaan device
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => doc.save(),
      name: 'Nota_SatuHatiOlif_$notaNo'.replaceAll('/', '_'),
    );
  }

  // Helper membuat cell header tabel
  static pw.Widget _buildHeaderCell(
    String text, {
    required pw.TextAlign align,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontWeight: pw.FontWeight.bold,
          fontSize: 9,
          color: PdfColors.blueGrey900,
        ),
      ),
    );
  }

  // Helper membuat cell data tabel
  static pw.Widget _buildDataCell(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
    bool isBold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 6),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 9.5,
          fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: PdfColors.grey900,
        ),
      ),
    );
  }
}
