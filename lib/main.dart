import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'product_model.dart';
import 'receipt_view.dart';

// --- EXTENSION UNTUK PRODUCTSERVICE DENGAN LOCAL STORAGE ASLI ---
extension ProductServiceExtension on ProductService {
  Future<Set<String>> getLockedIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String>? lockedList = prefs.getStringList(
        'locked_product_ids',
      );
      if (lockedList != null) {
        return lockedList.toSet();
      }
    } catch (_) {}
    return <String>{};
  }

  Future<Map<String, String>> getCategoryImages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? jsonString = prefs.getString('custom_category_images');
      if (jsonString != null) {
        final Map<String, dynamic> decoded = jsonDecode(jsonString);
        return decoded.map((key, value) => MapEntry(key, value.toString()));
      }
    } catch (_) {}
    return <String, String>{};
  }

  Future<void> saveLockedIds(Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('locked_product_ids', ids.toList());
    } catch (_) {}
  }

  Future<void> saveCategoryImages(Map<String, String> images) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String jsonString = jsonEncode(images);
      await prefs.setString('custom_category_images', jsonString);
    } catch (_) {}
  }

  // Menyimpan koordinat posisi tombol tambahan secara lokal
  Future<void> saveFabPosition(double x, double y) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('fab_position_x', x);
      await prefs.setDouble('fab_position_y', y);
    } catch (_) {}
  }

  Future<Map<String, double>?> getFabPosition() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final double? x = prefs.getDouble('fab_position_x');
      final double? y = prefs.getDouble('fab_position_y');
      if (x != null && y != null) {
        return {'x': x, 'y': y};
      }
    } catch (_) {}
    return null;
  }
}

void main() {
  runApp(const ApplicationNotaApp());
}

class ApplicationNotaApp extends StatelessWidget {
  const ApplicationNotaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Nota Barang - Satu Hati Olif',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        scaffoldBackgroundColor: Colors.grey[200],
      ),
      home: const ProductManagerPage(),
    );
  }
}

class ProductManagerPage extends StatefulWidget {
  const ProductManagerPage({super.key});

  @override
  State<ProductManagerPage> createState() => _ProductManagerPageState();
}

class _ProductManagerPageState extends State<ProductManagerPage> {
  final ProductService _productService = ProductService();
  final ImagePicker _picker = ImagePicker();
  List<Product> _allProducts = [];

  Set<String> _lockedProductIds = {};
  Map<String, String> _customCategoryImages = {};

  final NumberFormat _currencyFormat = NumberFormat('#,##0', 'id_ID');

  double _fabX = -1;
  double _fabY = -1;
  bool _isFabPositionInitialized = false;

  @override
  void initState() {
    super.initState();
    _loadAllProducts();
  }

  Future<void> _loadAllProducts() async {
    List<Product> loaded = await _productService.loadProducts();
    try {
      final savedLocks = await _productService.getLockedIds();
      final savedCategoryImages = await _productService.getCategoryImages();
      final fabPos = await _productService.getFabPosition();
      setState(() {
        _allProducts = loaded;
        _lockedProductIds = savedLocks;
        _customCategoryImages = savedCategoryImages;
        if (fabPos != null) {
          _fabX = fabPos['x']!;
          _fabY = fabPos['y']!;
          _isFabPositionInitialized = true;
        }
      });
    } catch (_) {
      setState(() {
        _allProducts = loaded;
      });
    }
  }

  Future<void> _saveAllProducts() async {
    await _productService.saveProducts(_allProducts);
    try {
      await _productService.saveLockedIds(_lockedProductIds);
      await _productService.saveCategoryImages(_customCategoryImages);
    } catch (_) {}
  }

  String _toTitleCase(String text) {
    if (text.isEmpty) return text;
    return text
        .trim()
        .split(' ')
        .map((word) {
          if (word.isEmpty) return '';
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');
  }

  void _addNewProduct() {
    final nameController = TextEditingController();
    final priceController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, dialogSetState) {
            return AlertDialog(
              title: const Text('Tambah Produk Baru'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'Nama Barang (Misal: Besi 6mm, Besi 8mm)',
                        labelStyle: TextStyle(fontSize: 13),
                      ),
                    ),
                    TextField(
                      controller: priceController,
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'Harga',
                        labelStyle: TextStyle(fontSize: 13),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (nameController.text.isEmpty ||
                        priceController.text.isEmpty) {
                      return;
                    }

                    setState(() {
                      _allProducts.add(
                        Product(
                          id: const Uuid().v4(),
                          name: _toTitleCase(nameController.text),
                          price: double.parse(priceController.text),
                          imagePath: null, // Tanpa pilih gambar di awal
                        ),
                      );
                    });
                    _saveAllProducts();
                    Navigator.pop(context);
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _editProduct(Product product) {
    if (_lockedProductIds.contains(product.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Produk ini sedang dikunci! Buka kunci terlebih dahulu.',
          ),
        ),
      );
      return;
    }

    int realIndex = _allProducts.indexWhere((p) => p.id == product.id);
    if (realIndex == -1) return;

    final nameController = TextEditingController(
      text: _allProducts[realIndex].name,
    );
    final priceController = TextEditingController(
      text: _allProducts[realIndex].price.toStringAsFixed(0),
    );

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, dialogSetState) {
            return AlertDialog(
              title: Text('Ubah Detail ${_allProducts[realIndex].name}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'Nama Barang',
                        labelStyle: TextStyle(fontSize: 13),
                      ),
                    ),
                    TextField(
                      controller: priceController,
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'Harga Baru',
                        labelStyle: TextStyle(fontSize: 13),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 5),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (nameController.text.isEmpty ||
                        priceController.text.isEmpty) {
                      return;
                    }
                    setState(() {
                      _allProducts[realIndex] = Product(
                        id: product.id,
                        name: _toTitleCase(nameController.text),
                        price: double.parse(priceController.text),
                        imagePath: _allProducts[realIndex].imagePath,
                      );
                    });
                    _saveAllProducts();
                    Navigator.pop(context);
                  },
                  child: const Text('Ubah'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _changeCategoryDP(String category) async {
    final pickedImage = await _picker.pickImage(source: ImageSource.gallery);
    if (pickedImage != null) {
      setState(() {
        _customCategoryImages[category] = pickedImage.path;
      });
      _saveAllProducts();
    }
  }

  void _deleteCategoryDP(String category) {
    setState(() {
      _customCategoryImages.remove(category);
    });
    _saveAllProducts();
  }

  // KHUSUS ITEM TUNGGAL: Mengubah gambar langsung pada object Product
  void _changeSingleProductImage(Product product) async {
    final pickedImage = await _picker.pickImage(source: ImageSource.gallery);
    if (pickedImage != null) {
      int idx = _allProducts.indexWhere((p) => p.id == product.id);
      if (idx != -1) {
        setState(() {
          _allProducts[idx] = Product(
            id: product.id,
            name: product.name,
            price: product.price,
            imagePath: pickedImage.path,
          );
        });
        _saveAllProducts();
      }
    }
  }

  // KHUSUS ITEM TUNGGAL: Menghapus gambar langsung pada object Product
  void _deleteSingleProductImage(Product product) {
    int idx = _allProducts.indexWhere((p) => p.id == product.id);
    if (idx != -1) {
      setState(() {
        _allProducts[idx] = Product(
          id: product.id,
          name: product.name,
          price: product.price,
          imagePath: null,
        );
      });
      _saveAllProducts();
    }
  }

  void _deleteProduct(Product product) {
    if (_lockedProductIds.contains(product.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Produk ini sedang dikunci! Buka kunci terlebih dahulu.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _allProducts.removeWhere((p) => p.id == product.id);
    });
    _saveAllProducts();
  }

  void _showProductImage(Product product) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                product.name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            product.imagePath != null
                ? Image.file(File(product.imagePath!), fit: BoxFit.contain)
                : const Icon(Icons.image, size: 200, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  // DIALOG UTAMANYA: Tekan Foto Item Tunggal untuk Ubah / Hapus Gambar
  void _showSingleProductPhotoOptions(Product product) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(product.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: product.imagePath != null
                  ? Image.file(
                      File(product.imagePath!),
                      fit: BoxFit.contain,
                      height: 200,
                    )
                  : Container(
                      height: 120,
                      width: 120,
                      color: Colors.grey[100],
                      child: const Icon(
                        Icons.image,
                        size: 60,
                        color: Colors.grey,
                      ),
                    ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Kelola Gambar Utama Produk:',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _changeSingleProductImage(product);
            },
            child: const Text('Ubah Gambar'),
          ),
          if (product.imagePath != null)
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _deleteSingleProductImage(product);
              },
              child: const Text(
                'Hapus Gambar',
                style: TextStyle(color: Colors.red),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup', style: TextStyle(color: Colors.grey)),
          ),
        ],
      ),
    );
  }

  void _showCategoryImageByPath(String category, String path) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                'Foto Utama $category',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Image.file(File(path), fit: BoxFit.contain),
          ],
        ),
      ),
    );
  }

  String _getCategoryName(String fullName) {
    List<String> words = fullName.trim().split(' ');
    if (words.isEmpty) return fullName;
    return words[0];
  }

  // FUNGSI POPUP: Menampilkan detail nama lengkap barang yang panjang beserta harganya
  void _showFullProductDetails(Product product) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Detail Lengkap Barang',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nama Barang:',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            Text(
              product.name,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Harga:',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            Text(
              'Rp ${_currencyFormat.format(product.price)}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.green,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  // FUNGSI UTAMA UNTUK NATURAL SORTING (PENGURUTAN ALAMI ALFABET DAN ANGKA NOMERIK)
  int _compareNatural(String a, String b) {
    final RegExp alphaDigitRegex = RegExp(r'(\d+)|(\D+)');
    final Iterable<Match> matchesA = alphaDigitRegex.allMatches(
      a.toLowerCase(),
    );
    final Iterable<Match> matchesB = alphaDigitRegex.allMatches(
      b.toLowerCase(),
    );

    final List<String> chunksA = matchesA.map((m) => m.group(0)!).toList();
    final List<String> chunksB = matchesB.map((m) => m.group(0)!).toList();

    int i = 0;
    while (i < chunksA.length && i < chunksB.length) {
      final String chunkA = chunksA[i];
      final String chunkB = chunksB[i];

      if (chunkA != chunkB) {
        final int? numA = int.tryParse(chunkA);
        final int? numB = int.tryParse(chunkB);

        // Jika keduanya berupa angka, bandingkan nilai numeriknya asli
        if (numA != null && numB != null) {
          return numA.compareTo(numB);
        }
        // Jika salah satu teks umum, bandingkan secara string biasa
        return chunkA.compareTo(chunkB);
      }
      i++;
    }
    return chunksA.length.compareTo(chunksB.length);
  }

  @override
  Widget build(BuildContext context) {
    Map<String, List<Product>> groupedProducts = {};
    for (var product in _allProducts) {
      // PERBAIKAN: Memastikan ejaan teks nama barang diformat ke Title Case
      String formattedName = _toTitleCase(product.name);
      String category = _getCategoryName(formattedName);

      // Update object product sementara agar tampilan nama di UI konsisten rapi kapital di awal kata
      Product formattedProduct = Product(
        id: product.id,
        name: formattedName,
        price: product.price,
        imagePath: product.imagePath,
      );

      if (!groupedProducts.containsKey(category)) {
        groupedProducts[category] = [];
      }
      groupedProducts[category]!.add(formattedProduct);
    }

    // MENGURUTKAN KATEGORI UTAMA (A-Z)
    List<String> categories = groupedProducts.keys.toList();
    categories.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    // PERBAIKAN DI SINI: Pastikan ukuran lebar/tinggi media query valid (> 0) sebelum mengunci posisi default FAB
    if (!_isFabPositionInitialized && MediaQuery.of(context).size.width > 0) {
      _fabX = MediaQuery.of(context).size.width - 76;
      _fabY =
          MediaQuery.of(context).size.height -
          156; // Disesuaikan batas bawah agar pas di atas navigasi HP
      _isFabPositionInitialized = true;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Barang'),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long),
            tooltip: 'Cetak Stiker Nota',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      ReceiptSelectionPage(products: _allProducts),
                ),
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          ListView.builder(
            itemCount: categories.length,
            padding: const EdgeInsets.only(bottom: 100),
            itemBuilder: (context, index) {
              String category = categories[index];
              List<Product> items = groupedProducts[category]!;

              // PERBAIKAN: Mengurutkan produk menggunakan fungsi Natural Sorting agar Besi 1, Besi 2, Besi 10 berurutan logis
              items.sort((a, b) => _compareNatural(a.name, b.name));

              if (items.length > 1) {
                final customPath = _customCategoryImages[category];
                final firstProductWithImage = items.firstWhere(
                  (p) => p.imagePath != null,
                  orElse: () => items.first,
                );

                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: ExpansionTile(
                    leading: GestureDetector(
                      onTap: () {
                        if (customPath != null) {
                          _showCategoryImageByPath(category, customPath);
                        } else {
                          _showProductImage(firstProductWithImage);
                        }
                      },
                      child: Hero(
                        tag: 'group_$category',
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: customPath != null
                              ? Image.file(
                                  File(customPath),
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                )
                              : (firstProductWithImage.imagePath != null
                                    ? Image.file(
                                        File(firstProductWithImage.imagePath!),
                                        width: 48,
                                        height: 48,
                                        fit: BoxFit.cover,
                                      )
                                    : Container(
                                        width: 48,
                                        height: 48,
                                        color: Colors.blue[50],
                                        child: const Icon(
                                          Icons.layers,
                                          size: 26,
                                          color: Colors.blue,
                                        ),
                                      )),
                        ),
                      ),
                    ),
                    title: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            category,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.photo_camera,
                                size: 20,
                                color: Colors.blue,
                              ),
                              onPressed: () => _changeCategoryDP(category),
                              tooltip: 'Ubah DP Grup',
                            ),
                            if (customPath != null)
                              IconButton(
                                icon: const Icon(
                                  Icons.no_photography,
                                  size: 20,
                                  color: Colors.orange,
                                ),
                                onPressed: () => _deleteCategoryDP(category),
                                tooltip: 'Hapus DP Grup',
                              ),
                          ],
                        ),
                      ],
                    ),
                    subtitle: Text(
                      '${items.length} Jenis Produk',
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    children: items.map((product) {
                      final isLocked = _lockedProductIds.contains(product.id);
                      return Container(
                        decoration: BoxDecoration(
                          color: Colors.grey[50],
                          border: Border(
                            top: BorderSide(
                              color: Colors.grey[200]!,
                              width: 0.5,
                            ),
                          ),
                        ),
                        // GESTURE DETECTOR: Supaya ketika diklik memunculkan nama kalimat lengkap barang anak grup
                        child: GestureDetector(
                          onTap: () => _showFullProductDetails(product),
                          child: ListTile(
                            contentPadding: const EdgeInsets.only(
                              left: 20,
                              right: 10,
                              top: 4,
                              bottom: 4,
                            ),
                            leading: null,
                            title: Text(
                              product.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              // WARNA & PENEMPATAN HARGA ANAK GRUP DIUBAH MENJADI HIJAU EMERALD & BOLD
                              child: Text(
                                'Rp ${_currencyFormat.format(product.price)}',
                                style: TextStyle(
                                  color: Colors.green[700],
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: Icon(
                                    isLocked ? Icons.lock : Icons.lock_open,
                                    color: isLocked ? Colors.red : Colors.grey,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      if (isLocked) {
                                        _lockedProductIds.remove(product.id);
                                      } else {
                                        _lockedProductIds.add(product.id);
                                      }
                                    });
                                    _saveAllProducts();
                                  },
                                ),
                                IconButton(
                                  icon: Icon(
                                    Icons.edit,
                                    color: isLocked
                                        ? Colors.grey
                                        : Colors.orange,
                                    size: 18,
                                  ),
                                  onPressed: isLocked
                                      ? null
                                      : () => _editProduct(product),
                                ),
                                IconButton(
                                  icon: Icon(
                                    Icons.delete,
                                    color: isLocked ? Colors.grey : Colors.red,
                                    size: 18,
                                  ),
                                  onPressed: isLocked
                                      ? null
                                      : () => _deleteProduct(product),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                );
              } else {
                final product = items.first;
                final isLocked = _lockedProductIds.contains(product.id);

                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  // GESTURE DETECTOR: Supaya ketika diklik memunculkan nama kalimat lengkap barang tunggal
                  child: GestureDetector(
                    onTap: () => _showFullProductDetails(product),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: GestureDetector(
                        onTap: () => _showSingleProductPhotoOptions(product),
                        child: Hero(
                          tag: product.id,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: product.imagePath != null
                                ? Image.file(
                                    File(product.imagePath!),
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                  )
                                : Container(
                                    width: 48,
                                    height: 48,
                                    color: Colors.blue[50],
                                    child: const Icon(
                                      Icons.add_a_photo,
                                      size: 22,
                                      color: Colors.blue,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      title: Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.black87,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        // WARNA & PENEMPATAN HARGA ITEM TUNGGAL DIUBAH MENJADI HIJAU EMERALD & BOLD
                        child: Text(
                          'Rp ${_currencyFormat.format(product.price)}',
                          style: TextStyle(
                            color: Colors.green[700],
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(
                              isLocked ? Icons.lock : Icons.lock_open,
                              color: isLocked ? Colors.red : Colors.grey,
                              size: 20,
                            ),
                            onPressed: () {
                              setState(() {
                                if (isLocked) {
                                  _lockedProductIds.remove(product.id);
                                } else {
                                  _lockedProductIds.add(product.id);
                                }
                              });
                              _saveAllProducts();
                            },
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.edit,
                              color: isLocked ? Colors.grey : Colors.orange,
                              size: 20,
                            ),
                            onPressed: isLocked
                                ? null
                                : () => _editProduct(product),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.delete,
                              color: isLocked ? Colors.grey : Colors.red,
                              size: 20,
                            ),
                            onPressed: isLocked
                                ? null
                                : () => _deleteProduct(product),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
            },
          ),
          // Menggunakan posisi dinamis yang aman jika koordinat telah terinisialisasi dengan benar
          if (_isFabPositionInitialized)
            Positioned(
              left: _fabX,
              top: _fabY,
              child: GestureDetector(
                onPanUpdate: (details) {
                  setState(() {
                    _fabX += details.delta.dx;
                    _fabY += details.delta.dy;

                    if (_fabX < 16) _fabX = 16;
                    if (_fabX > MediaQuery.of(context).size.width - 76) {
                      _fabX = MediaQuery.of(context).size.width - 76;
                    }
                    if (_fabY < 16) _fabY = 16;
                    if (_fabY > MediaQuery.of(context).size.height - 156) {
                      _fabY = MediaQuery.of(context).size.height - 156;
                    }
                  });
                },
                onPanEnd: (_) async {
                  await _productService.saveFabPosition(_fabX, _fabY);
                },
                child: FloatingActionButton(
                  onPressed: _addNewProduct,
                  child: const Icon(Icons.add),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
