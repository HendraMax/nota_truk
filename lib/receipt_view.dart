import 'dart:convert'; // Untuk jsonEncode dan jsonDecode
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart'; // Untuk simpan data permanen
import 'package:collection/collection.dart'; // BARU: Dipakai untuk fungsi compareNatural (Besi 6 sebelum Besi 13)

import 'product_model.dart';
import 'receipt_printer_helper.dart';

// --- EXTENSION UNTUK FIX ERROR SERIALISASI PRODUCT ---
// Menambahkan fungsi toJson dan fromJson ke class Product tanpa mengubah file aslinya
extension ProductJsonExtension on Product {
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'price': price,
    'quantity': quantity,
    'imagePath': imagePath,
  };
}

// Menambahkan static/factory method tiruan untuk Product.fromJson
class ProductParser {
  static Product fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      quantity: json['quantity'] ?? 0,
      imagePath: json['imagePath'],
    );
  }
}

// Model internal untuk menyimpan data history nota
class SavedReceipt {
  String id;
  String notaNo;
  String toko;
  String sopir;
  List<Product> items;
  DateTime date;
  bool isLocked;

  SavedReceipt({
    required this.id,
    required this.notaNo,
    required this.toko,
    required this.sopir,
    required this.items,
    required this.date,
    this.isLocked = false,
  });

  // Metode untuk konversi objek ke JSON agar bisa disimpan di SharedPreferences
  Map<String, dynamic> toJson() => {
    'id': id,
    'notaNo': notaNo,
    'toko': toko,
    'sopir': sopir,
    'items': items.map((i) => i.toJson()).toList(),
    'date': date.toIso8601String(),
    'isLocked': isLocked,
  };

  // Factory untuk membaca kembali data JSON dari SharedPreferences menjadi objek
  factory SavedReceipt.fromJson(Map<String, dynamic> json) => SavedReceipt(
    id: json['id'],
    notaNo: json['notaNo'],
    toko: json['toko'],
    sopir: json['sopir'],
    // Menggunakan ProductParser.fromJson untuk menggantikan Product.fromJson yang error
    items: (json['items'] as List)
        .map((i) => ProductParser.fromJson(i))
        .toList(),
    date: DateTime.parse(json['date']),
    isLocked: json['isLocked'] ?? false,
  );
}

// Data history dipindahkan menjadi list biasa agar sinkron dengan SharedPreferences
List<SavedReceipt> _globalSavedReceiptsHistory = [];

class ReceiptSelectionPage extends StatefulWidget {
  final List<Product> products;
  const ReceiptSelectionPage({super.key, required this.products});

  @override
  State<ReceiptSelectionPage> createState() => _ReceiptSelectionPageState();
}

class _ReceiptSelectionPageState extends State<ReceiptSelectionPage> {
  final Map<String, Product> _selectedProducts = {};

  // Controller Inputan Utama
  final TextEditingController _notaNoController = TextEditingController();
  final TextEditingController _tokoController = TextEditingController();

  // State untuk Manajemen Sopir
  String? _selectedSopirPreset;
  final TextEditingController _sopirManualController = TextEditingController();

  // Daftar Nama Sopir Tetap (Preset)
  final List<String> _daftarSopirPreset = [
    "Ancha",
    "Bolong",
    "Hengki",
    "Rudi",
    "Sopir Cadangan (Manual)",
  ];

  // Controller & State Tambahan untuk Fitur Pencarian & Filter
  final TextEditingController _searchController = TextEditingController();
  String _selectedCategory = "Semua";

  @override
  void initState() {
    super.initState();
    _loadHistoryFromStorage(); // Memuat history lama dari HP saat halaman pertama kali dibuka
  }

  // --- FUNGSI BARU: SINKRONISASI MEMORI HP (SHARED PREFERENCES) ---

  // Fungsi 1: Amankan data ke penyimpanan lokal HP
  Future<void> _saveHistoryToStorage() async {
    final prefs = await SharedPreferences.getInstance();
    List<String> encoded = _globalSavedReceiptsHistory
        .map((r) => jsonEncode(r.toJson()))
        .toList();
    await prefs.setStringList('sho_receipt_history', encoded);
  }

  // Fungsi 2: Ambil kembali data dari penyimpanan lokal HP
  Future<void> _loadHistoryFromStorage() async {
    final prefs = await SharedPreferences.getInstance();
    List<String>? data = prefs.getStringList('sho_receipt_history');
    if (data != null) {
      setState(() {
        _globalSavedReceiptsHistory = data
            .map((item) => SavedReceipt.fromJson(jsonDecode(item)))
            .toList();
      });
    }
    _initNotaNumber(); // Jalankan inisialisasi nomor setelah data ter-load
  }

  // Helper untuk mengubah format mata uang ke format rupiah dengan titik (.)
  String _formatRupiah(double value) {
    String moneyStr = value.toStringAsFixed(0);
    RegExp reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    String result = moneyStr.replaceAllMapped(
      reg,
      (Match match) => '${match[1]}.',
    );
    return 'Rp $result';
  }

  // HELPER BARU: Memformat angka murni (rit, pcs) ke format ribuan bertitik tanpa simbol mata uang
  String _formatRibuan(int value) {
    String numStr = value.toString();
    RegExp reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return numStr.replaceAllMapped(reg, (Match match) => '${match[1]}.');
  }

  // Helper internal untuk konversi angka bulan ke format Romawi
  String _toRoman(int month) {
    const romanMonths = [
      "I",
      "II",
      "III",
      "IV",
      "V",
      "VI",
      "VII",
      "VIII",
      "IX",
      "X",
      "XI",
      "XII",
    ];
    if (month >= 1 && month <= 12) {
      return romanMonths[month - 1];
    }
    return month.toString();
  }

  // Logika penomoran otomatis yang akurat dari index history berjalan
  void _initNotaNumber() {
    final now = DateTime.now();
    final currentYear = now.year;
    final currentMonth = now.month;

    int currentMonthCount = _globalSavedReceiptsHistory.where((receipt) {
      return receipt.date.month == currentMonth &&
          receipt.date.year == currentYear;
    }).length;

    int nextIndex = currentMonthCount + 1;
    String formattedIndex = nextIndex.toString().padLeft(2, '0');
    String romanMonth = _toRoman(currentMonth);

    _notaNoController.text = "$formattedIndex/$romanMonth/$currentYear";
  }

  // Mengurutkan ulang urutan nomor nota secara konsisten jika ada data history yang dihapus
  void _reorderReceiptNumbers() {
    Map<String, int> monthlyCounters = {};

    for (int i = 0; i < _globalSavedReceiptsHistory.length; i++) {
      final receipt = _globalSavedReceiptsHistory[i];

      if (receipt.isLocked) {
        continue;
      }

      final receiptDate = receipt.date;
      String monthKey = "${receiptDate.month}-${receiptDate.year}";

      if (!monthlyCounters.containsKey(monthKey)) {
        monthlyCounters[monthKey] = 1;
      } else {
        monthlyCounters[monthKey] = monthlyCounters[monthKey]! + 1;
      }

      String formattedIndex = monthlyCounters[monthKey]!.toString().padLeft(
        2,
        '0',
      );
      String romanMonth = _toRoman(receiptDate.month);

      _globalSavedReceiptsHistory[i].notaNo =
          "$formattedIndex/$romanMonth/${receiptDate.year}";
    }
    _initNotaNumber();
    _saveHistoryToStorage(); // Sinkronkan ke memori jika ada pengurutan ulang nomor
  }

  void _updateQuantity(Product product, int newQty) {
    setState(() {
      _selectedProducts[product.id] = Product(
        id: product.id,
        name: product.name,
        price: product.price,
        quantity: newQty,
        imagePath: product.imagePath,
      );
    });
  }

  void _removeProductFromNota(String productId) {
    setState(() {
      _selectedProducts.remove(productId);
    });
  }

  Future<void> _printNotaDirectly({
    required String notaNo,
    required String toko,
    required String sopir,
    required List<Product> items,
  }) async {
    await ReceiptPrinterHelper.printReceipt(
      context,
      notaNo: notaNo,
      tuanToko: toko,
      driver: sopir,
      tujuan: "",
      items: items,
    );
  }

  // Helper internal untuk otomatis merapikan kapitalisasi teks menjadi Title Case
  String _autoFormatText(String text) {
    if (text.trim().isEmpty) return "-";
    return text
        .trim()
        .split(RegExp(r'\s+')) // Memisah kata walaupun spasi berlebih
        .map((word) {
          if (word.isEmpty) return '';
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');
  }

  void _saveNotaToHistory() {
    List<Product> itemsToSave = _selectedProducts.values
        .where((item) => item.quantity > 0)
        .toList();

    if (itemsToSave.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pilih minimal satu barang dengan jumlah valid untuk disimpan',
          ),
        ),
      );
      return;
    }

    String finalSopirName = "-";
    if (_selectedSopirPreset != null) {
      if (_selectedSopirPreset == "Sopir Cadangan (Manual)") {
        // PERBAIKAN & KOREKSI OTOMATIS: Merapikan ejaan Nama Sopir Cadangan murni ke Title Case sebelum disimpan
        finalSopirName = _sopirManualController.text.trim().isEmpty
            ? "Cadangan"
            : _autoFormatText(_sopirManualController.text);
      } else {
        finalSopirName = _selectedSopirPreset!;
      }
    }

    // KOREKSI OTOMATIS: Merapikan ejaan Nama Toko ke Title Case sebelum disimpan
    String finalTokoName = _tokoController.text.trim().isEmpty
        ? "-"
        : _autoFormatText(_tokoController.text);

    setState(() {
      _globalSavedReceiptsHistory.add(
        SavedReceipt(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          notaNo: _notaNoController.text,
          toko: finalTokoName,
          sopir: finalSopirName,
          items: itemsToSave,
          date: DateTime.now(),
        ),
      );

      _selectedProducts.clear();
      _tokoController.clear();
      _selectedSopirPreset = null;
      _sopirManualController.clear();

      _initNotaNumber();
      _saveHistoryToStorage(); // BARU: Simpan langsung ke memori HP saat klik tombol simpan
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Nota Berhasil Disimpan ke History!')),
    );
  }

  String _getCategoryName(String fullName) {
    List<String> words = fullName.trim().split(' ');
    if (words.isEmpty) return fullName;
    return words[0];
  }

  void _showAddProductBottomSheet() {
    _searchController.clear();
    _selectedCategory = "Semua";

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            List<String> modalCategories = ["Semua"];
            for (var product in widget.products) {
              String cat = _getCategoryName(product.name);
              if (!modalCategories.contains(cat) && cat.isNotEmpty) {
                modalCategories.add(cat);
              }
            }

            final String searchQuery = _searchController.text.toLowerCase();
            List<Product> modalFilteredProducts = widget.products.where((
              product,
            ) {
              final matchesSearch = product.name.toLowerCase().contains(
                searchQuery,
              );
              final matchesCategory =
                  _selectedCategory == "Semua" ||
                  _getCategoryName(product.name) == _selectedCategory;
              return matchesSearch && matchesCategory;
            }).toList();

            // --- PERBAIKAN FITUR: MENGURUTKAN PRODUK DI PENCARIAN BERDASARKAN ABJAD & ANGKA ALAMI ---
            modalFilteredProducts.sort(
              (a, b) =>
                  compareNatural(a.name.toLowerCase(), b.name.toLowerCase()),
            );

            return Container(
              height: MediaQuery.of(context).size.height * 0.70,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Ketuk Barang Utama Untuk Menambahkan',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.grey),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) {
                        setModalState(() {});
                      },
                      decoration: InputDecoration(
                        hintText: 'Cari barang...',
                        prefixIcon: const Icon(
                          Icons.search,
                          color: Colors.blue,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 0,
                          horizontal: 16,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                        filled: true,
                        fillColor: Colors.grey[50],
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 38,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: modalCategories.length,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      itemBuilder: (context, idx) {
                        final catName = modalCategories[idx];
                        final isSelected = _selectedCategory == catName;
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            label: Text(catName),
                            selected: isSelected,
                            selectedColor: Colors.blue,
                            labelStyle: TextStyle(
                              color: isSelected ? Colors.white : Colors.black87,
                            ),
                            backgroundColor: Colors.grey[100],
                            onSelected: (bool selected) {
                              setModalState(() {
                                _selectedCategory = catName;
                              });
                            },
                          ),
                        );
                      },
                    ),
                  ),
                  const Divider(height: 15),
                  Expanded(
                    child: modalFilteredProducts.isEmpty
                        ? Center(
                            child: Text(
                              'Barang tidak ditemukan',
                              style: TextStyle(color: Colors.grey[500]),
                            ),
                          )
                        : ListView.builder(
                            itemCount: modalFilteredProducts.length,
                            itemBuilder: (context, index) {
                              final product = modalFilteredProducts[index];
                              final isAdded = _selectedProducts.containsKey(
                                product.id,
                              );

                              return ListTile(
                                title: Text(
                                  product.name,
                                  style: const TextStyle(fontSize: 14),
                                ),
                                subtitle: Text(_formatRupiah(product.price)),
                                trailing: isAdded
                                    ? const Icon(
                                        Icons.check_circle,
                                        color: Colors.green,
                                      )
                                    : const Icon(
                                        Icons.add_circle_outline,
                                        color: Colors.blue,
                                      ),
                                onTap: () {
                                  if (!isAdded) {
                                    _updateQuantity(product, 1);
                                  } else {
                                    _selectedProducts.remove(product.id);
                                  }
                                  setModalState(() {});
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).then((_) {
      setState(() {});
    });
  }

  void _openHistoryMenu() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setHistoryState) {
            Map<String, Map<String, Map<String, dynamic>>> complexSummary = {};

            for (var receipt in _globalSavedReceiptsHistory) {
              final date = receipt.date;
              String monthKey = "${_toRoman(date.month)}/${date.year}";
              String driverKey = receipt.sopir;

              double receiptRevenue = 0;
              for (var item in receipt.items) {
                receiptRevenue += (item.price * item.quantity);
              }

              if (!complexSummary.containsKey(monthKey)) {
                complexSummary[monthKey] = {};
              }

              if (!complexSummary[monthKey]!.containsKey("Semua Sopir")) {
                complexSummary[monthKey]!["Semua Sopir"] = {
                  "revenue": 0.0,
                  "receipt_count": 0,
                  "item_details": <String, int>{},
                };
              }

              if (!complexSummary[monthKey]!.containsKey(driverKey)) {
                complexSummary[monthKey]![driverKey] = {
                  "revenue": 0.0,
                  "receipt_count": 0,
                  "item_details": <String, int>{},
                };
              }

              void dataFiller(String targetKey) {
                complexSummary[monthKey]![targetKey]!["revenue"] +=
                    receiptRevenue;
                complexSummary[monthKey]![targetKey]!["receipt_count"] += 1;

                Map<String, int> details =
                    complexSummary[monthKey]![targetKey]!["item_details"];
                for (var item in receipt.items) {
                  details[item.name] =
                      (details[item.name] ?? 0) + item.quantity;
                }
              }

              dataFiller("Semua Sopir");
              dataFiller(driverKey);
            }

            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'History Nota (${_globalSavedReceiptsHistory.length})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text(
                            'Tutup',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  if (complexSummary.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Card(
                        color: Colors.blue[50],
                        child: ExpansionTile(
                          leading: const Icon(
                            Icons.analytics,
                            color: Colors.blue,
                          ),
                          title: const Text(
                            'Lihat Rekapan Bulanan & Sopir',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: Colors.blue,
                            ),
                          ),
                          children: complexSummary.entries.map((monthEntry) {
                            String currentMonth = monthEntry.key;
                            Map<String, Map<String, dynamic>> driversData =
                                monthEntry.value;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      "Periode Bulan: $currentMonth",
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black87,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  ...driversData.entries.map((driverEntry) {
                                    String driverName = driverEntry.key;
                                    double revenue =
                                        driverEntry.value["revenue"];
                                    int count =
                                        driverEntry.value["receipt_count"];
                                    Map<String, int> items =
                                        driverEntry.value["item_details"];

                                    String breakdown = items.entries
                                        .map(
                                          (e) =>
                                              "${e.key}: ${_formatRibuan(e.value)}",
                                        )
                                        .join(", ");
                                    bool isAllDriver =
                                        driverName == "Semua Sopir";
                                    String formattedCount = _formatRibuan(
                                      count,
                                    );

                                    return Container(
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 2,
                                      ),
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: isAllDriver
                                            ? Colors.amber[50]
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: isAllDriver
                                              ? Colors.orange[200]!
                                              : Colors.grey[200]!,
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  isAllDriver
                                                      ? "📊 $driverName (Gabungan)"
                                                      : "🚛 Sopir: $driverName",
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 12,
                                                    color: isAllDriver
                                                        ? Colors.orange[900]
                                                        : Colors.blue[900],
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  "Nota Terbit: $formattedCount rit | Muatan: ${breakdown.isEmpty ? '-' : breakdown}",
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: Colors.black54,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Text(
                                            _formatRupiah(revenue),
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                              color: isAllDriver
                                                  ? Colors.deepOrange
                                                  : Colors.green[700],
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }),
                                  const Divider(height: 10),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                  ],

                  Expanded(
                    child: _globalSavedReceiptsHistory.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.history,
                                  size: 48,
                                  color: Colors.grey[400],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Belum ada nota yang disimpan',
                                  style: TextStyle(color: Colors.grey[500]),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            itemCount: _globalSavedReceiptsHistory.length,
                            itemBuilder: (context, index) {
                              final receipt =
                                  _globalSavedReceiptsHistory[index];

                              final String formattedDate =
                                  "${receipt.date.day.toString().padLeft(2, '0')}/"
                                  "${receipt.date.month.toString().padLeft(2, '0')}/"
                                  "${receipt.date.year} "
                                  "${receipt.date.hour.toString().padLeft(2, '0')}:"
                                  "${receipt.date.minute.toString().padLeft(2, '0')}";

                              return Card(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                child: ExpansionTile(
                                  title: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        receipt.notaNo,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.blue,
                                        ),
                                      ),
                                      Text(
                                        formattedDate,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey[600],
                                          fontWeight: FontWeight.w400,
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    'Toko: ${receipt.toko} | Sopir: ${receipt.sopir}',
                                  ),
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 4,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Daftar Barang:',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                            ),
                                          ),
                                          ...receipt.items.map(
                                            (item) => Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 2,
                                                  ),
                                              child: Text(
                                                '- ${item.name} (${_formatRibuan(item.quantity)} pcs)',
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            children: [
                                              IconButton(
                                                icon: Icon(
                                                  receipt.isLocked
                                                      ? Icons.lock
                                                      : Icons.lock_open,
                                                  color: receipt.isLocked
                                                      ? Colors.amber[700]
                                                      : Colors.grey,
                                                ),
                                                tooltip: receipt.isLocked
                                                    ? "Buka Kunci Nota"
                                                    : "Kunci Nota Ini",
                                                onPressed: () {
                                                  setState(() {
                                                    receipt.isLocked =
                                                        !receipt.isLocked;
                                                  });
                                                  _saveHistoryToStorage(); // BARU: Simpan status kunci ke memori HP
                                                  setHistoryState(() {});
                                                },
                                              ),
                                              IconButton(
                                                icon: Icon(
                                                  Icons.delete_forever,
                                                  color: receipt.isLocked
                                                      ? Colors.grey[300]
                                                      : Colors.red,
                                                ),
                                                onPressed: receipt.isLocked
                                                    ? null
                                                    : () {
                                                        setState(() {
                                                          _globalSavedReceiptsHistory
                                                              .removeAt(index);
                                                          _reorderReceiptNumbers();
                                                        });
                                                        setHistoryState(() {});
                                                      },
                                              ),
                                              const SizedBox(width: 8),
                                              ElevatedButton.icon(
                                                onPressed: () =>
                                                    _printNotaDirectly(
                                                      notaNo: receipt.notaNo,
                                                      toko: receipt.toko,
                                                      sopir: receipt.sopir,
                                                      items: receipt.items,
                                                    ),
                                                icon: const Icon(
                                                  Icons.print,
                                                  size: 16,
                                                ),
                                                label: const Text('Cetak'),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).then((_) {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _notaNoController.dispose();
    _tokoController.dispose();
    _sopirManualController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    List<Product> displaySelectedItems = _selectedProducts.values.toList();
    // --- PERBAIKAN FITUR: MENGURUTKAN PRODUK DI UTAMA BERDASARKAN ABJAD & ANGKA ALAMI ---
    displaySelectedItems.sort(
      (a, b) => compareNatural(a.name.toLowerCase(), b.name.toLowerCase()),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nota Barang'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_edu, size: 28),
            tooltip: "Buka History Nota",
            onPressed: _openHistoryMenu,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(10.0),
                    child: Card(
                      elevation: 2,
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextField(
                              controller: _notaNoController,
                              readOnly: true,
                              style: TextStyle(
                                color: Colors.grey[700],
                                fontWeight: FontWeight.bold,
                              ),
                              decoration: InputDecoration(
                                labelText: 'Nota No.',
                                filled: true,
                                fillColor: Colors.grey[100],
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 12,
                                ),
                                prefixIcon: const Icon(
                                  Icons.lock,
                                  size: 18,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _tokoController,
                              decoration: const InputDecoration(
                                labelText: 'Toko',
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 12,
                                ),
                                prefixIcon: Icon(Icons.store, size: 18),
                              ),
                            ),
                            const SizedBox(height: 8),

                            DropdownButtonFormField<String>(
                              initialValue: _selectedSopirPreset,
                              decoration: const InputDecoration(
                                labelText: 'Sopir',
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 12,
                                ),
                                prefixIcon: Icon(
                                  Icons.local_shipping,
                                  size: 18,
                                ),
                              ),
                              hint: const Text("Pilih Nama Sopir"),
                              items: _daftarSopirPreset.map((String value) {
                                return DropdownMenuItem<String>(
                                  value: value,
                                  child: Text(value),
                                );
                              }).toList(),
                              onChanged: (newValue) {
                                setState(() {
                                  _selectedSopirPreset = newValue;
                                });
                              },
                            ),

                            if (_selectedSopirPreset ==
                                "Sopir Cadangan (Manual)") ...[
                              const SizedBox(height: 8),
                              TextField(
                                controller: _sopirManualController,
                                decoration: const InputDecoration(
                                  labelText: 'Nama Sopir Cadangan Sementara',
                                  hintText:
                                      'Masukkan nama pengemudi pengganti...',
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: 12,
                                    horizontal: 12,
                                  ),
                                  prefixIcon: Icon(
                                    Icons.person_add,
                                    size: 18,
                                    color: Colors.orange,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Barang di dalam Nota',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: Colors.black87,
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _showAddProductBottomSheet,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text(
                            'Pilih Barang',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  displaySelectedItems.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(40.0),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.playlist_add,
                                  size: 54,
                                  color: Colors.grey[400],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Belum ada barang di nota ini',
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Klik tombol "Pilih Barang" di atas untuk mencari.',
                                  style: TextStyle(
                                    color: Colors.grey[500],
                                    fontSize: 12,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: displaySelectedItems.length,
                          itemBuilder: (context, index) {
                            final product = displaySelectedItems[index];

                            final TextEditingController inlineQtyController =
                                TextEditingController(
                                  text: product.quantity == 0
                                      ? ''
                                      : '${product.quantity}',
                                );

                            inlineQtyController.selection =
                                TextSelection.fromPosition(
                                  TextPosition(
                                    offset: inlineQtyController.text.length,
                                  ),
                                );

                            return Card(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              elevation: 1,
                              color: Colors.green[50],
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                                side: const BorderSide(
                                  color: Colors.green,
                                  width: 0.5,
                                ),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 2,
                                ),
                                title: Text(
                                  product.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(_formatRupiah(product.price)),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: Colors.grey[300]!,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: Colors.red,
                                          size: 20,
                                        ),
                                        onPressed: () =>
                                            _removeProductFromNota(product.id),
                                      ),
                                      const SizedBox(width: 6),
                                      SizedBox(
                                        width: 70,
                                        height: 34,
                                        child: TextField(
                                          controller: inlineQtyController,
                                          keyboardType: TextInputType.number,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          inputFormatters: [
                                            FilteringTextInputFormatter
                                                .digitsOnly,
                                          ],
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.blue,
                                          ),
                                          decoration: const InputDecoration(
                                            contentPadding: EdgeInsets.only(
                                              bottom: 12,
                                            ),
                                            border: InputBorder.none,
                                            hintText: '0',
                                          ),
                                          onChanged: (val) {
                                            int parsedQty =
                                                int.tryParse(val) ?? 0;
                                            _updateQuantity(product, parsedQty);
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.grey.withValues(alpha: 0.2),
                    spreadRadius: 1,
                    blurRadius: 5,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: _saveNotaToHistory,
                  icon: const Icon(Icons.save_alt, size: 20),
                  label: const Text(
                    'Simpan ke History',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
