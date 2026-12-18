import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class TransactionModel {
  final int? id;
  final String title;
  final double amount;
  final String type; // 'masuk' atau 'keluar'
  final String category;
  final String date;

  TransactionModel({
    this.id,
    required this.title,
    required this.amount,
    required this.type,
    required this.category,
    required this.date,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'amount': amount,
        'type': type,
        'category': category,
        'date': date,
      };

  factory TransactionModel.fromMap(Map<String, dynamic> map) =>
      TransactionModel(
        id: map['id'],
        title: map['title'],
        amount: (map['amount'] as num).toDouble(),
        type: map['type'],
        category: map['category'],
        date: map['date'],
      );
}

class CategoryModel {
  final int? id;
  final String name;
  final String type; // 'masuk' atau 'keluar'

  CategoryModel({this.id, required this.name, required this.type});

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'type': type,
      };

  factory CategoryModel.fromMap(Map<String, dynamic> map) => CategoryModel(
        id: map['id'],
        name: map['name'],
        type: map['type'],
      );
}

class DbHelper {
  static final DbHelper instance = DbHelper._init();
  static Database? _database;

  DbHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'sakumhs.db');
    _database = await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE transactions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            amount REAL NOT NULL,
            type TEXT NOT NULL,
            category TEXT NOT NULL,
            date TEXT NOT NULL
          )
        ''');
        await _createAndSeedCategories(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createAndSeedCategories(db);
        }
      },
    );
    return _database!;
  }

  Future<void> _createAndSeedCategories(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL
      )
    ''');

    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM categories'),
    );
    if (count == 0) {
      final defaults = [
        // Kategori Pengeluaran
        {'name': 'Makan', 'type': 'keluar'},
        {'name': 'Kos/Listrik', 'type': 'keluar'},
        {'name': 'Transport', 'type': 'keluar'},
        {'name': 'Kuliah', 'type': 'keluar'},
        {'name': 'Hiburan', 'type': 'keluar'},
        // Kategori Pemasukan
        {'name': 'Uang Saku/Gaji', 'type': 'masuk'},
        {'name': 'Beasiswa', 'type': 'masuk'},
        {'name': 'Freelance', 'type': 'masuk'},
      ];
      for (final item in defaults) {
        await db.insert('categories', item);
      }
    }
  }

  // ==================== CRUD TRANSAKSI ====================
  Future<int> insertTransaction(TransactionModel tx) async {
    final db = await database;
    return await db.insert('transactions', tx.toMap());
  }

  Future<List<TransactionModel>> getAllTransactions() async {
    final db = await database;
    final res = await db.query('transactions', orderBy: 'id DESC');
    return res.map((e) => TransactionModel.fromMap(e)).toList();
  }

  Future<int> updateTransaction(TransactionModel tx) async {
    final db = await database;
    return await db.update(
      'transactions',
      tx.toMap(),
      where: 'id = ?',
      whereArgs: [tx.id],
    );
  }

  Future<int> deleteTransaction(int id) async {
    final db = await database;
    return await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== CRUD KATEGORI KUSTOM ====================
  Future<List<CategoryModel>> getAllCategories() async {
    final db = await database;
    final res = await db.query('categories', orderBy: 'id ASC');
    return res.map((e) => CategoryModel.fromMap(e)).toList();
  }

  Future<int> insertCategory(String name, String type) async {
    final db = await database;
    return await db.insert('categories', {'name': name, 'type': type});
  }
}