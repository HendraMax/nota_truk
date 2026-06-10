import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class Product {
  final String id;
  final String name;
  final String? imagePath;
  double price;
  int quantity;

  Product({
    required this.id,
    required this.name,
    this.imagePath,
    required this.price,
    this.quantity = 0,
  });

  // Konversi Product ke Map (untuk penyimpanan)
  Map<String, dynamic> toMap() {
    return {'id': id, 'name': name, 'imagePath': imagePath, 'price': price};
  }

  // Membuat Product dari Map
  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'],
      name: map['name'],
      imagePath: map['imagePath'],
      price: map['price'],
    );
  }

  // Hitung jumlah (Harga * Banyaknya)
  double get total => price * quantity;
}

// Layanan sederhana untuk mengelola data produk
class ProductService {
  static const String _storageKey = 'saved_products';

  Future<void> saveProducts(List<Product> products) async {
    final prefs = await SharedPreferences.getInstance();
    List<String> productStrings = products
        .map((p) => jsonEncode(p.toMap()))
        .toList();
    await prefs.setStringList(_storageKey, productStrings);
  }

  Future<List<Product>> loadProducts() async {
    final prefs = await SharedPreferences.getInstance();
    List<String>? productStrings = prefs.getStringList(_storageKey);
    if (productStrings == null) return [];
    return productStrings.map((s) => Product.fromMap(jsonDecode(s))).toList();
  }
}
