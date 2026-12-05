// Pengelola Basis Data Lokal SQLite SmartKasir v4 (Singleton)
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import '../models/produk.dart';
import '../models/karyawan.dart';
import '../models/pelanggan.dart';
import '../models/transaksi.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('smartkasir.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
      return await databaseFactory.openDatabase(
        filePath,
        options: OpenDatabaseOptions(
          version: 4,
          onConfigure: _onConfigure,
          onCreate: _createDB,
          onUpgrade: _onUpgradeDB,
        ),
      );
    } else {
      final dbPath = await getDatabasesPath();
      final path = join(dbPath, filePath);
      return await openDatabase(
        path,
        version: 4,
        onConfigure: _onConfigure,
        onCreate: _createDB,
        onUpgrade: _onUpgradeDB,
      );
    }
  }

  // Mengaktifkan foreign key agar ON DELETE CASCADE berfungsi
  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _seedProdukAwal(Database db) async {
    try {
      final count =
          Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM produk'),
          ) ??
          0;
      if (count == 0) {
        for (final produk in produkAwalSQLite) {
          await db.insert('produk', produk.toMap());
        }
      }
    } catch (_) {}
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE produk (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kode_produk TEXT UNIQUE,
        nama_produk TEXT NOT NULL,
        kategori TEXT NOT NULL,
        harga_beli REAL NOT NULL,
        harga_jual REAL NOT NULL,
        stok INTEGER NOT NULL,
        gambar_path TEXT,
        diskon_persen INTEGER DEFAULT 0,
        created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE karyawan (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nama_karyawan TEXT NOT NULL,
        pin TEXT NOT NULL,
        peran TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE pelanggan (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kode_pelanggan TEXT UNIQUE NOT NULL,
        nama_pelanggan TEXT NOT NULL,
        nomor_wa TEXT NOT NULL,
        alamat TEXT NOT NULL,
        latitude REAL,
        longitude REAL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE transaksi (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nomor_faktur TEXT UNIQUE NOT NULL,
        tanggal_transaksi TEXT NOT NULL,
        id_karyawan INTEGER NOT NULL,
        id_pelanggan INTEGER,
        total_item INTEGER NOT NULL,
        total_belanja REAL NOT NULL,
        nominal_bayar REAL NOT NULL,
        nominal_kembali REAL NOT NULL,
        metode_pembayaran TEXT NOT NULL,
        status_transaksi TEXT DEFAULT 'SELESAI'
      )
    ''');

    await db.execute('''
      CREATE TABLE detail_transaksi (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        id_transaksi INTEGER NOT NULL,
        id_produk INTEGER NOT NULL,
        nama_produk TEXT NOT NULL,
        harga_satuan REAL NOT NULL,
        jumlah_qty INTEGER NOT NULL,
        subtotal REAL NOT NULL,
        FOREIGN KEY (id_transaksi) REFERENCES transaksi (id) ON DELETE CASCADE
      )
    ''');

    await _seedProdukAwal(db);
    await _seedKaryawan(db);
    await _seedPelanggan(db);
    await _seedTransaksiAwal(db);
  }

  Future<void> _seedKaryawan(Database db) async {
    final count =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM karyawan'),
        ) ??
        0;
    if (count == 0) {
      await db.rawInsert('''
        INSERT INTO karyawan (nama_karyawan, pin, peran)
        VALUES ('Ahmad Kasir', '1234', 'Kasir')
      ''');
      await db.rawInsert('''
        INSERT INTO karyawan (nama_karyawan, pin, peran)
        VALUES ('Siti Supervisor', '8888', 'Manajer')
      ''');
    }
  }

  Future<void> _seedPelanggan(Database db) async {
    final count =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM pelanggan'),
        ) ??
        0;
    if (count == 0) {
      await db.rawInsert('''
        INSERT INTO pelanggan (kode_pelanggan, nama_pelanggan, nomor_wa, alamat, latitude, longitude, created_at)
        VALUES ('CUST-001', 'Warung Bu Siti', '081234567890', 'Jl. Hasan Basri No. 12, Banjarmasin', -3.298280, 114.588820, '2026-11-01 09:00:00')
      ''');
      await db.rawInsert('''
        INSERT INTO pelanggan (kode_pelanggan, nama_pelanggan, nomor_wa, alamat, latitude, longitude, created_at)
        VALUES ('CUST-002', 'Budi Santoso', '085712345678', 'Jl. Kayu Tangi II No. 45, Banjarmasin', -3.295410, 114.582150, '2026-11-02 10:30:00')
      ''');
    }
  }

  // Seeding 2 transaksi contoh (disesuaikan dengan produk PRD-001 s/d PRD-006)
  Future<void> _seedTransaksiAwal(Database db) async {
    try {
      final now = DateTime.now();
      final tglStr = now.toIso8601String();
      final dateCode =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';

      final idT1 = await db.rawInsert('''
        INSERT INTO transaksi (nomor_faktur, tanggal_transaksi, id_karyawan, id_pelanggan, total_item, total_belanja, nominal_bayar, nominal_kembali, metode_pembayaran, status_transaksi)
        VALUES ('INV-$dateCode-001', '$tglStr', 1, 1, 2, 33000, 50000, 17000, 'TUNAI', 'SELESAI')
      ''');
      await db.rawInsert('''
        INSERT INTO detail_transaksi (id_transaksi, id_produk, nama_produk, harga_satuan, jumlah_qty, subtotal)
        VALUES ($idT1, 1, 'Kopi Susu Gula Aren 250ml', 18000, 1, 18000)
      ''');
      await db.rawInsert('''
        INSERT INTO detail_transaksi (id_transaksi, id_produk, nama_produk, harga_satuan, jumlah_qty, subtotal)
        VALUES ($idT1, 2, 'Roti Bakar Cokelat Keju', 15000, 1, 15000)
      ''');

      final idT2 = await db.rawInsert('''
        INSERT INTO transaksi (nomor_faktur, tanggal_transaksi, id_karyawan, id_pelanggan, total_item, total_belanja, nominal_bayar, nominal_kembali, metode_pembayaran, status_transaksi)
        VALUES ('INV-$dateCode-002', '$tglStr', 1, 2, 2, 26000, 30000, 4000, 'TUNAI', 'SELESAI')
      ''');
      await db.rawInsert('''
        INSERT INTO detail_transaksi (id_transaksi, id_produk, nama_produk, harga_satuan, jumlah_qty, subtotal)
        VALUES ($idT2, 5, 'Keripik Singkong Pedas Manis', 12000, 1, 12000)
      ''');
      await db.rawInsert('''
        INSERT INTO detail_transaksi (id_transaksi, id_produk, nama_produk, harga_satuan, jumlah_qty, subtotal)
        VALUES ($idT2, 6, 'Pisang Goreng Pasir Crispy', 14000, 1, 14000)
      ''');
    } catch (_) {}
  }

  // MIGRASI SKEMA v1 -> v4
  Future<void> _onUpgradeDB(Database db, int oldVersion, int newVersion) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS produk (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kode_produk TEXT UNIQUE,
        nama_produk TEXT NOT NULL,
        kategori TEXT NOT NULL,
        harga_beli REAL NOT NULL,
        harga_jual REAL NOT NULL,
        stok INTEGER NOT NULL,
        gambar_path TEXT,
        diskon_persen INTEGER DEFAULT 0,
        created_at TEXT
      )
    ''');
    await _seedProdukAwal(db);

    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS karyawan (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          nama_karyawan TEXT NOT NULL,
          pin TEXT NOT NULL,
          peran TEXT NOT NULL
        )
      ''');
      await _seedKaryawan(db);
    }

    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS pelanggan (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          kode_pelanggan TEXT UNIQUE NOT NULL,
          nama_pelanggan TEXT NOT NULL,
          nomor_wa TEXT NOT NULL,
          alamat TEXT NOT NULL,
          latitude REAL,
          longitude REAL,
          created_at TEXT NOT NULL
        )
      ''');
      await _seedPelanggan(db);
    }

    if (oldVersion < 4) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS transaksi (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          nomor_faktur TEXT UNIQUE NOT NULL,
          tanggal_transaksi TEXT NOT NULL,
          id_karyawan INTEGER NOT NULL,
          id_pelanggan INTEGER,
          total_item INTEGER NOT NULL,
          total_belanja REAL NOT NULL,
          nominal_bayar REAL NOT NULL,
          nominal_kembali REAL NOT NULL,
          metode_pembayaran TEXT NOT NULL,
          status_transaksi TEXT DEFAULT 'SELESAI'
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS detail_transaksi (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          id_transaksi INTEGER NOT NULL,
          id_produk INTEGER NOT NULL,
          nama_produk TEXT NOT NULL,
          harga_satuan REAL NOT NULL,
          jumlah_qty INTEGER NOT NULL,
          subtotal REAL NOT NULL,
          FOREIGN KEY (id_transaksi) REFERENCES transaksi (id) ON DELETE CASCADE
        )
      ''');
      final countTrx =
          Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM transaksi'),
          ) ??
          0;
      if (countTrx == 0) {
        await _seedTransaksiAwal(db);
      }
    }
  }

  // ==========================================
  // METODE TRANSAKSI POS (MODUL M14)
  // ==========================================

  // Transaksi ACID: simpan induk, simpan rincian, potong stok
  Future<int> simpanTransaksi(
    Transaksi transaksi,
    List<DetailTransaksi> details,
  ) async {
    final db = await instance.database;
    return await db.transaction<int>((txn) async {
      final idTransaksi = await txn.insert('transaksi', transaksi.toMap());

      for (final item in details) {
        // Cek stok terkini di dalam transaksi
        final rows = await txn.rawQuery(
          'SELECT stok FROM produk WHERE id = ?',
          [item.idProduk],
        );
        final stokSaatIni = rows.isNotEmpty ? rows.first['stok'] as int : 0;
        if (stokSaatIni < item.jumlahQty) {
          throw Exception('Stok ${item.namaProduk} tidak mencukupi');
        }

        final detailWithId = DetailTransaksi(
          idTransaksi: idTransaksi,
          idProduk: item.idProduk,
          namaProduk: item.namaProduk,
          hargaSatuan: item.hargaSatuan,
          jumlahQty: item.jumlahQty,
          subtotal: item.subtotal,
        );
        await txn.insert('detail_transaksi', detailWithId.toMap());

        await txn.rawUpdate('UPDATE produk SET stok = stok - ? WHERE id = ?', [
          item.jumlahQty,
          item.idProduk,
        ]);
      }
      return idTransaksi;
    });
  }

  Future<List<Transaksi>> getAllTransaksi() async {
    final db = await instance.database;
    final result = await db.rawQuery('''
      SELECT t.*, k.nama_karyawan AS nama_karyawan, p.nama_pelanggan AS nama_pelanggan
      FROM transaksi t
      LEFT JOIN karyawan k ON t.id_karyawan = k.id
      LEFT JOIN pelanggan p ON t.id_pelanggan = p.id
      ORDER BY t.id DESC
    ''');
    return result.map((json) => Transaksi.fromMap(json)).toList();
  }

  Future<List<DetailTransaksi>> getDetailTransaksi(int idTransaksi) async {
    final db = await instance.database;
    final result = await db.query(
      'detail_transaksi',
      where: 'id_transaksi = ?',
      whereArgs: [idTransaksi],
      orderBy: 'id ASC',
    );
    return result.map((json) => DetailTransaksi.fromMap(json)).toList();
  }

  Future<Map<String, dynamic>> getRingkasanOmzetHariIni() async {
    final db = await instance.database;
    final now = DateTime.now();
    final todayPrefix =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final result = await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(total_belanja), 0) AS total_omzet,
        COUNT(*) AS total_transaksi,
        COALESCE(SUM(total_item), 0) AS total_item_terjual
      FROM transaksi
      WHERE tanggal_transaksi LIKE ?
    ''',
      ['$todayPrefix%'],
    );

    if (result.isNotEmpty) {
      return {
        'total_omzet': (result[0]['total_omzet'] as num).toDouble(),
        'total_transaksi': result[0]['total_transaksi'] as int,
        'total_item_terjual': (result[0]['total_item_terjual'] as num).toInt(),
      };
    }
    return {'total_omzet': 0.0, 'total_transaksi': 0, 'total_item_terjual': 0};
  }

  // Nomor faktur unik: INV-YYYYMMDD-001
  Future<String> generateNomorFaktur() async {
    final db = await instance.database;
    final now = DateTime.now();
    final dateCode =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';

    final result = await db.rawQuery(
      '''
      SELECT COUNT(*) AS count_today FROM transaksi WHERE nomor_faktur LIKE ?
    ''',
      ['INV-$dateCode-%'],
    );

    final count = (result[0]['count_today'] as int? ?? 0) + 1;
    return 'INV-$dateCode-${count.toString().padLeft(3, '0')}';
  }

  // [BARU MINGGU 15]: Kueri agregasi analitik Top Produk Terlaris dari tabel detail_transaksi
  Future<List<Map<String, dynamic>>> getTopProdukTerlaris({
    int limit = 5,
  }) async {
    final db = await instance.database;
    final result = await db.rawQuery(
      '''
      SELECT
        id_produk,
        nama_produk,
        COALESCE(SUM(jumlah_qty), 0) AS total_qty,
        COALESCE(SUM(subtotal), 0) AS total_omzet
      FROM detail_transaksi
      GROUP BY id_produk, nama_produk
      ORDER BY total_qty DESC, total_omzet DESC
      LIMIT ?
    ''',
      [limit],
    );
    return result;
  }

  // ==========================================
  // CRUD PRODUK (MINGGU 11)
  // ==========================================
  Future<int> insertProduk(Produk produk) async {
    final db = await instance.database;
    return await db.insert('produk', produk.toMap());
  }

  Future<List<Produk>> getAllProduk() async {
    final db = await instance.database;
    final result = await db.query('produk', orderBy: 'id DESC');
    return result.map((json) => Produk.fromMap(json)).toList();
  }

  Future<List<Produk>> getProdukByKategori(String kategori) async {
    final db = await instance.database;
    if (kategori == 'Semua') return await getAllProduk();
    final result = await db.query(
      'produk',
      where: 'kategori = ?',
      whereArgs: [kategori],
      orderBy: 'id DESC',
    );
    return result.map((json) => Produk.fromMap(json)).toList();
  }

  Future<List<Produk>> searchProduk(String keyword) async {
    final db = await instance.database;
    final result = await db.query(
      'produk',
      where: 'nama_produk LIKE ? OR kode_produk LIKE ?',
      whereArgs: ['%$keyword%', '%$keyword%'],
      orderBy: 'id DESC',
    );
    return result.map((json) => Produk.fromMap(json)).toList();
  }

  Future<int> updateProduk(Produk produk) async {
    final db = await instance.database;
    return await db.update(
      'produk',
      produk.toMap(),
      where: 'id = ?',
      whereArgs: [produk.id],
    );
  }

  Future<int> deleteProduk(int id) async {
    final db = await instance.database;
    return await db.delete('produk', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> countProduk() async {
    final db = await instance.database;
    final result = await db.rawQuery('SELECT COUNT(*) as total FROM produk');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  // ==========================================
  // CRUD KARYAWAN (MINGGU 12)
  // ==========================================
  Future<int> insertKaryawan(Karyawan karyawan) async {
    final db = await instance.database;
    return await db.insert('karyawan', karyawan.toMap());
  }

  Future<List<Karyawan>> getAllKaryawan() async {
    final db = await instance.database;
    final result = await db.query('karyawan', orderBy: 'id ASC');
    return result.map((json) => Karyawan.fromMap(json)).toList();
  }

  Future<int> updateKaryawan(Karyawan karyawan) async {
    final db = await instance.database;
    return await db.update(
      'karyawan',
      karyawan.toMap(),
      where: 'id = ?',
      whereArgs: [karyawan.id],
    );
  }

  Future<int> deleteKaryawan(int id) async {
    final db = await instance.database;
    return await db.delete('karyawan', where: 'id = ?', whereArgs: [id]);
  }

  // ==========================================
  // CRUD PELANGGAN (MINGGU 13)
  // ==========================================
  Future<int> insertPelanggan(Pelanggan pelanggan) async {
    final db = await instance.database;
    return await db.insert('pelanggan', pelanggan.toMap());
  }

  Future<List<Pelanggan>> getAllPelanggan() async {
    final db = await instance.database;
    final result = await db.query('pelanggan', orderBy: 'id DESC');
    return result.map((json) => Pelanggan.fromMap(json)).toList();
  }

  Future<List<Pelanggan>> searchPelanggan(String keyword) async {
    final db = await instance.database;
    final result = await db.query(
      'pelanggan',
      where:
          'nama_pelanggan LIKE ? OR nomor_wa LIKE ? OR kode_pelanggan LIKE ?',
      whereArgs: ['%$keyword%', '%$keyword%', '%$keyword%'],
      orderBy: 'id DESC',
    );
    return result.map((json) => Pelanggan.fromMap(json)).toList();
  }

  Future<int> updatePelanggan(Pelanggan pelanggan) async {
    final db = await instance.database;
    return await db.update(
      'pelanggan',
      pelanggan.toMap(),
      where: 'id = ?',
      whereArgs: [pelanggan.id],
    );
  }

  Future<int> deletePelanggan(int id) async {
    final db = await instance.database;
    return await db.delete('pelanggan', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> getJumlahPelanggan() async {
    final db = await instance.database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM pelanggan'),
        ) ??
        0;
  }

  // Dipertahankan dari minggu 13 agar dashboard lama tetap berfungsi
  Future<int> countPelanggan() async {
    final db = await instance.database;
    final result = await db.rawQuery('SELECT COUNT(*) as total FROM pelanggan');
    return Sqflite.firstIntValue(result) ?? 0;
  }
}
