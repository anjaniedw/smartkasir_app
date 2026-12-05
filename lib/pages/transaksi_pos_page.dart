// Layar Transaksi Kasir POS & Keranjang Belanja Dinamis SmartKasir
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/database_helper.dart';
import '../helpers/thermal_receipt_helper.dart'; // [BARU MINGGU 15]
import '../models/produk.dart';
import '../models/pelanggan.dart';
import '../models/cart_item.dart';
import '../models/transaksi.dart';

class TransaksiPosPage extends StatefulWidget {
  const TransaksiPosPage({super.key});

  @override
  State<TransaksiPosPage> createState() => _TransaksiPosPageState();
}

class _TransaksiPosPageState extends State<TransaksiPosPage> {
  final _currency = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  // Warna utama mengikuti tema aplikasi
  Color get _primary => Theme.of(context).colorScheme.primary;

  // Sesi kasir & pelanggan
  int _activeCashierId = 1;
  String _activeCashierName = 'Ahmad Kasir';
  List<Pelanggan> _daftarPelanggan = [];
  int? _pelangganId;

  Pelanggan? get _pelangganTerpilih {
    if (_pelangganId == null) return null;
    for (final p in _daftarPelanggan) {
      if (p.id == _pelangganId) return p;
    }
    return null;
  }

  // Filter kategori & pencarian
  int _kategoriTerpilih = 0;
  final List<String> _kategoriList = [
    'Semua',
    'Makanan',
    'Minuman',
    'Snack',
    'Dessert',
  ];
  final _searchController = TextEditingController();
  String _keywordPencarian = '';

  late Future<List<Produk>> _produkFuture;

  // Keranjang belanja (in-memory)
  final Map<int, CartItem> _cart = {};

  int get _totalItemCart =>
      _cart.values.fold(0, (sum, item) => sum + item.kuantiti);
  double get _totalBelanjaCart =>
      _cart.values.fold(0.0, (sum, item) => sum + item.subtotal);

  @override
  void initState() {
    super.initState();
    _produkFuture = DatabaseHelper.instance.getAllProduk();
    _muatSesiKasirDanPelanggan();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _muatSesiKasirDanPelanggan() async {
    final prefs = await SharedPreferences.getInstance();
    final pelangganList = await DatabaseHelper.instance.getAllPelanggan();
    if (!mounted) return;
    setState(() {
      _activeCashierId = prefs.getInt('id_kasir_aktif') ?? 1;
      _activeCashierName = prefs.getString('nama_kasir_aktif') ?? 'Ahmad Kasir';
      _daftarPelanggan = pelangganList;
    });
  }

  void _muatKatalogProduk() {
    setState(() {
      if (_keywordPencarian.isNotEmpty) {
        _produkFuture = DatabaseHelper.instance.searchProduk(_keywordPencarian);
      } else {
        _produkFuture = DatabaseHelper.instance.getProdukByKategori(
          _kategoriList[_kategoriTerpilih],
        );
      }
    });
  }

  void _snack(String pesan, Color warna) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: warna,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _tambahKeCart(Produk produk) {
    if (produk.stok <= 0) {
      _snack('Stok ${produk.nama} habis!', Colors.red.shade700);
      return;
    }
    final id = produk.id!;
    setState(() {
      if (_cart.containsKey(id)) {
        final item = _cart[id]!;
        if (!item.tambahKuantiti()) {
          _snack(
            'Stok tidak mencukupi! Sisa stok ${produk.nama}: ${produk.stok}',
            Colors.orange.shade800,
          );
        }
      } else {
        _cart[id] = CartItem(produk: produk, kuantiti: 1);
      }
    });
  }

  void _kurangiDariCart(int idProduk) {
    setState(() {
      final item = _cart[idProduk];
      if (item == null) return;
      if (item.kuantiti > 1) {
        item.kurangiKuantiti();
      } else {
        _cart.remove(idProduk);
      }
    });
  }

  void _hapusItemCart(int idProduk) {
    setState(() => _cart.remove(idProduk));
  }

  void _resetCart() {
    setState(() {
      _cart.clear();
      _pelangganId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('Transaksi Kasir POS'),
        centerTitle: true,
        actions: [
          if (_cart.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Kosongkan Keranjang',
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Kosongkan Keranjang?'),
                    content: const Text(
                      'Seluruh barang belanjaan di keranjang akan dihapus.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Batal'),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _resetCart();
                        },
                        child: const Text(
                          'Kosongkan',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
      body: Column(
        children: [
          _buildBilahSesi(),
          _buildPencarian(),
          _buildFilterKategori(),
          const SizedBox(height: 8),
          Expanded(child: _buildGridProduk()),
          if (_cart.isNotEmpty) _buildBilahKeranjang(),
        ],
      ),
    );
  }

  // 1. Info kasir & pilihan pelanggan
  Widget _buildBilahSesi() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: Colors.white,
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: _primary.withValues(alpha: 0.1),
                  child: Icon(Icons.badge_outlined, size: 18, color: _primary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Kasir Bertugas:',
                        style: TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                      Text(
                        _activeCashierName,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _primary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int?>(
                  value: _pelangganId,
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text(
                        'Pelanggan Umum',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    ..._daftarPelanggan.map(
                      (p) => DropdownMenuItem<int?>(
                        value: p.id,
                        child: Text(
                          '${p.namaPelanggan} (${p.kodePelanggan})',
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (val) => setState(() => _pelangganId = val),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 2. Pencarian
  Widget _buildPencarian() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'Cari barang atau scan SKU...',
          prefixIcon: Icon(Icons.search, size: 20, color: _primary),
          suffixIcon: _keywordPencarian.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    _keywordPencarian = '';
                    _muatKatalogProduk();
                  },
                )
              : null,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
        ),
        onChanged: (val) {
          _keywordPencarian = val;
          _muatKatalogProduk();
        },
      ),
    );
  }

  // 3. Filter kategori
  Widget _buildFilterKategori() {
    return SizedBox(
      height: 38,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _kategoriList.length,
        itemBuilder: (context, index) {
          final isSelected = _kategoriTerpilih == index;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(_kategoriList[index]),
              selected: isSelected,
              selectedColor: _primary,
              backgroundColor: Colors.white,
              showCheckmark: false,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : Colors.black87,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              onSelected: (selected) {
                if (selected) {
                  _kategoriTerpilih = index;
                  _searchController.clear();
                  _keywordPencarian = '';
                  _muatKatalogProduk();
                }
              },
            ),
          );
        },
      ),
    );
  }

  // 4. Grid katalog produk
  Widget _buildGridProduk() {
    return FutureBuilder<List<Produk>>(
      future: _produkFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Terjadi kesalahan: ${snapshot.error}'));
        }
        final produkList = snapshot.data ?? [];
        if (produkList.isEmpty) {
          return const Center(child: Text('Katalog barang kosong'));
        }
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 220,
            mainAxisExtent: 160,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: produkList.length,
          itemBuilder: (context, index) {
            final p = produkList[index];
            final inCartQty = _cart[p.id]?.kuantiti ?? 0;
            final isOutOfStock = p.stok <= 0;

            return Card(
              elevation: 1,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: inCartQty > 0 ? _primary : Colors.transparent,
                  width: inCartQty > 0 ? 1.5 : 0,
                ),
              ),
              child: InkWell(
                onTap: isOutOfStock ? null : () => _tambahKeCart(p),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              p.kategori,
                              style: TextStyle(
                                fontSize: 10,
                                color: _primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (inCartQty > 0)
                            CircleAvatar(
                              radius: 11,
                              backgroundColor: _primary,
                              child: Text(
                                '$inCartQty',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        p.nama,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const Spacer(),
                      Text(
                        _currency.format(p.hargaJual),
                        style: TextStyle(
                          color: _primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            isOutOfStock
                                ? Icons.cancel_outlined
                                : Icons.inventory_2_outlined,
                            size: 12,
                            color: isOutOfStock
                                ? Colors.red
                                : (p.stok <= 5 ? Colors.orange : Colors.green),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isOutOfStock ? 'Stok Habis' : 'Stok: ${p.stok}',
                            style: TextStyle(
                              fontSize: 10,
                              color: isOutOfStock
                                  ? Colors.red
                                  : Colors.grey.shade700,
                              fontWeight: isOutOfStock
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // 5. Bilah keranjang bawah
  Widget _buildBilahKeranjang() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$_totalItemCart item dipilih',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                Text(
                  _currency.format(_totalBelanjaCart),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _primary,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.shopping_cart_checkout, size: 20),
            label: const Text(
              'Bayar',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            onPressed: _tampilkanLembarKeranjang,
          ),
        ],
      ),
    );
  }

  // Bottom sheet rincian keranjang
  void _tampilkanLembarKeranjang() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                top: 16,
                left: 16,
                right: 16,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.shopping_cart_outlined, color: _primary),
                            const SizedBox(width: 8),
                            Text(
                              'Keranjang Belanja ($_totalItemCart Item)',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                    const Divider(),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _cart.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final item = _cart.values.elementAt(index);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.produk.nama,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        '${_currency.format(item.produk.hargaJual)} x ${item.kuantiti}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey,
                                        ),
                                      ),
                                      Text(
                                        _currency.format(item.subtotal),
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: _primary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.remove_circle_outline,
                                        color: Colors.red,
                                      ),
                                      onPressed: () {
                                        _kurangiDariCart(item.produk.id!);
                                        setModalState(() {});
                                        if (_cart.isEmpty) {
                                          Navigator.pop(sheetContext);
                                        }
                                      },
                                    ),
                                    Text(
                                      '${item.kuantiti}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        Icons.add_circle_outline,
                                        color: _primary,
                                      ),
                                      onPressed: () {
                                        _tambahKeCart(item.produk);
                                        setModalState(() {});
                                      },
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: Colors.grey,
                                        size: 20,
                                      ),
                                      tooltip: 'Hapus Item',
                                      onPressed: () {
                                        _hapusItemCart(item.produk.id!);
                                        setModalState(() {});
                                        if (_cart.isEmpty) {
                                          Navigator.pop(sheetContext);
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    const Divider(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total Tagihan Belanja:',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _currency.format(_totalBelanjaCart),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: _primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _tampilkanDialogPembayaran();
                        },
                        child: const Text(
                          'Lanjutkan Pembayaran',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Dialog pembayaran
  void _tampilkanDialogPembayaran() {
    final bayarController = TextEditingController();
    double nominalBayar = 0.0;
    String metodePembayaran = 'TUNAI';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final total = _totalBelanjaCart;
            final kembali = nominalBayar - total;
            final isLunas = nominalBayar >= total;

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Text(
                'Pembayaran Transaksi',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: 380,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Total Pembayaran:',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                            ),
                            Text(
                              _currency.format(total),
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: _primary,
                              ),
                            ),
                            Text(
                              'Pelanggan: ${_pelangganTerpilih?.namaPelanggan ?? "Pelanggan Umum"}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: ['TUNAI', 'QRIS', 'TRANSFER'].map((metode) {
                          final isSel = metodePembayaran == metode;
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              child: ChoiceChip(
                                label: Text(
                                  metode,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: isSel
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                                selected: isSel,
                                showCheckmark: false,
                                selectedColor: _primary,
                                onSelected: (val) {
                                  if (val) {
                                    setDialogState(() {
                                      metodePembayaran = metode;
                                      if (metode != 'TUNAI') {
                                        nominalBayar = total;
                                        bayarController.text = total
                                            .toInt()
                                            .toString();
                                      }
                                    });
                                  }
                                },
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: bayarController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Nominal Uang Diterima',
                          prefixText: 'Rp ',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onChanged: (val) {
                          final parsed = double.tryParse(val) ?? 0.0;
                          setDialogState(() => nominalBayar = parsed);
                        },
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        children: [
                          ActionChip(
                            label: const Text(
                              'Uang Pas',
                              style: TextStyle(fontSize: 11),
                            ),
                            onPressed: () {
                              setDialogState(() {
                                nominalBayar = total;
                                bayarController.text = total.toInt().toString();
                              });
                            },
                          ),
                          ...[
                            20000,
                            50000,
                            100000,
                          ].where((n) => n >= total).map((nom) {
                            return ActionChip(
                              label: Text(
                                _currency.format(nom),
                                style: const TextStyle(fontSize: 11),
                              ),
                              onPressed: () {
                                setDialogState(() {
                                  nominalBayar = nom.toDouble();
                                  bayarController.text = nom.toString();
                                });
                              },
                            );
                          }),
                        ],
                      ),
                      const Divider(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Uang Kembalian:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            isLunas
                                ? _currency.format(kembali)
                                : 'Kurang ${_currency.format(kembali.abs())}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isLunas
                                  ? Colors.green.shade700
                                  : Colors.red,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    bayarController.dispose();
                    Navigator.pop(ctx);
                  },
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isLunas ? _primary : Colors.grey,
                  ),
                  onPressed: !isLunas
                      ? null
                      : () async {
                          bayarController.dispose();
                          Navigator.pop(ctx);
                          await _eksekusiSimpanTransaksi(
                            nominalBayar,
                            kembali,
                            metodePembayaran,
                          );
                        },
                  child: const Text(
                    'Selesaikan Transaksi',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Simpan transaksi ke SQLite (ACID) dan potong stok otomatis
  Future<void> _eksekusiSimpanTransaksi(
    double nominalBayar,
    double kembali,
    String metode,
  ) async {
    // Simpan salinan data sebelum keranjang dikosongkan
    final totalBelanja = _totalBelanjaCart;
    final totalItem = _totalItemCart;
    final namaPelanggan = _pelangganTerpilih?.namaPelanggan ?? 'Pelanggan Umum';
    final idPelanggan = _pelangganTerpilih?.id;
    final items = _cart.values.toList();

    try {
      final nomorFaktur = await DatabaseHelper.instance.generateNomorFaktur();
      final waktu = DateTime.now();

      final trx = Transaksi(
        nomorFaktur: nomorFaktur,
        tanggalTransaksi: waktu.toIso8601String(),
        idKaryawan: _activeCashierId,
        idPelanggan: idPelanggan,
        totalItem: totalItem,
        totalBelanja: totalBelanja,
        nominalBayar: nominalBayar,
        nominalKembali: kembali,
        metodePembayaran: metode,
        statusTransaksi: 'SELESAI',
        namaKaryawan: _activeCashierName, // [BARU MINGGU 15]
        namaPelanggan: namaPelanggan, // [BARU MINGGU 15]
      );

      final details = items.map((item) {
        return DetailTransaksi(
          idTransaksi: 0, // diisi otomatis oleh simpanTransaksi
          idProduk: item.produk.id!,
          namaProduk: item.produk.nama,
          hargaSatuan: item.produk.hargaJual,
          jumlahQty: item.kuantiti,
          subtotal: item.subtotal,
        );
      }).toList();

      await DatabaseHelper.instance.simpanTransaksi(trx, details);

      if (!mounted) return;
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green, size: 28),
              SizedBox(width: 8),
              Expanded(child: Text('Transaksi Berhasil!')),
            ],
          ),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No Faktur: $nomorFaktur',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Waktu: ${DateFormat('dd/MM/yyyy HH:mm').format(waktu)}',
                  ),
                  Text('Kasir: $_activeCashierName'),
                  Text('Pelanggan: $namaPelanggan'),
                  Text('Metode: $metode'),
                  const Divider(),
                  ...items.map(
                    (item) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${item.produk.nama} (${item.kuantiti}x)',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          Text(
                            _currency.format(item.subtotal),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total Belanja:'),
                      Text(
                        _currency.format(totalBelanja),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Uang Bayar:'),
                      Text(_currency.format(nominalBayar)),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Uang Kembali:'),
                      Text(
                        _currency.format(kembali),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            // [BARU MINGGU 15]: Tombol Preview & Cetak Struk Thermal 58mm (ESC/POS)
            OutlinedButton.icon(
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('Struk Thermal 58mm'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _primary,
                side: BorderSide(color: _primary),
              ),
              onPressed: () {
                ThermalReceiptHelper.showThermalPreviewDialog(
                  context,
                  transaksi: trx,
                  details: details,
                );
              },
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _primary),
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Transaksi Baru',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );

      if (!mounted) return;
      _resetCart();
      _muatKatalogProduk(); // refresh stok katalog
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan transaksi: $e'),
            backgroundColor: Colors.red,
          ),
        );
        _muatKatalogProduk();
      }
    }
  }
}
