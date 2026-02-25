import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseMigrationHelper {
  static final DatabaseMigrationHelper instance =
      DatabaseMigrationHelper._init();
  static Database? _database;
  static const int _currentVersion = 4;
  DatabaseMigrationHelper._init();
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await
        _initDB('app_v\$_currentVersion.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return await openDatabase(
      path,
      version: _currentVersion,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
      onDowngrade: onDatabaseDowngradeDelete,
    );
  }

  Future<void> _createDB(Database db, int version)
  async {

    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        email TEXT NOT NULL
      )
    ''');
    await db.execute('ALTER TABLE users ADD COLUMN phone TEXT');
    await db.execute('''
      CREATE TABLE preferences (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        theme TEXT NOT NULL,
        language TEXT NOT NULL,
        FOREIGN KEY (userId) REFERENCES users (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX idx_users_email ON users(email)');
    await db.execute('CREATE INDEX idx_pref_user ON preferences (userId)');
  }

  Future<void> _upgradeDB(Database db, int oldVersion,
      int newVersion) async {
    print('Migrating from version \$oldVersion to \$newVersion');

    Batch batch = db.batch();
    if (oldVersion < 2) {
      print('Applying migration 1 -> 2: Add phone column');
      batch.execute('ALTER TABLE users ADD COLUMN phone TEXT');
    }
    if (oldVersion < 3) {
      print('Applying migration 2 -> 3: Create preferences table');
      batch.execute('''
        CREATE TABLE preferences (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          userId INTEGER NOT NULL,
          theme TEXT NOT NULL DEFAULT 'light',
          language TEXT NOT NULL DEFAULT 'uk',
          FOREIGN KEY (userId) REFERENCES users (id) ON DELETE CASCADE
        )
      ''');
      batch.rawInsert('''
        INSERT INTO preferences (userId, theme, language)
        SELECT id, 'light', 'uk' FROM users
      ''');
    }
    if (oldVersion < 4) {
      print('Applying migration 3 -> 4: Add indexes');
      batch.execute('CREATE INDEX IF NOT EXISTS idx_users_email ON users (email)');
      batch.execute('CREATE INDEX IF NOT EXISTS idx_pref_user ON preferences (userId)');
    }
    await batch.commit();
    await _verifyIntegrity(db);
  }

  Future<void> _upgradeDBWithFailure(Database db, int oldVersion,
      int newVersion) async {
    print('!!! Running migration test with intentional failure !!!');
    print('Migrating from version \$oldVersion to \$newVersion');

    Batch batch = db.batch();
    if (oldVersion < 2) {
      print('Applying migration 1 -> 2: Add phone column');
      batch.execute('ALTER TABLE users ADD COLUMN phone TEXT');
    }
    if (oldVersion < 3) {
      print('Applying migration 2 -> 3: Create preferences table');
      batch.execute('''
        CREATE TABLE preferences (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          userId INTEGER NOT NULL,
          theme TEXT NOT NULL DEFAULT 'light',
          language TEXT NOT NULL DEFAULT 'uk',
          FOREIGN KEY (userId) REFERENCES users (id) ON DELETE CASCADE
        )
      ''');
    }
    if (oldVersion < 4) {
      print('Applying migration 3 -> 4 with intentional failure');
      batch.execute('CREATE INDEX IF NOT EXISTS idx_users_email ON users (email)');
      batch.execute('INVALID SQL COMMAND TO CAUSE ROLLBACK');
      batch.execute('CREATE INDEX IF NOT EXISTS idx_pref_user ON preferences (userId)');
    }

    await batch.commit();
  }



  Future<void> _verifyIntegrity(Database db) async {
    final result = await db.rawQuery('PRAGMA integrity_check');
    if (result.first['integrity_check'] != 'ok') {
      throw Exception('Database integrity check failed: \${result.first}');
    }
    print('Database integrity check: OK');
  }

  Future<int> getDatabaseVersion() async {
    final db = await database;
    return await db.getVersion();
  }

  Future<List<Map<String, dynamic>>>
  getTableInfo(String tableName) async {
    final db = await database;
    return await db.rawQuery("PRAGMA table_info('$tableName')");
  }

  Future<List<Map<String, dynamic>>>
  getIndexList(String tableName) async {
    final db = await database;
    return await db.rawQuery("PRAGMA index_list('$tableName')");
  }

  Future<String> exportSchema() async {
    final db = await database;
    final tables = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
    );
    final indexes = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type='index' AND name NOT LIKE 'sqlite_%'"
    );
    final schema = StringBuffer();
    schema.writeln('-- Database Version: \$_currentVersion');
    schema.writeln('-- Generated: \${DateTime.now().toIso8601String()}');
    schema.writeln();
    schema.writeln('-- Tables');
    for (var table in tables) {
      final sql = table['sql'];
      if (sql is String) {
        schema.writeln('\$sql;');
        schema.writeln();
      }
    }
    schema.writeln('-- Indexes');
    for (var index in indexes) {
      final sql = index['sql'];
      if (sql is String) {
        schema.writeln('\$sql;');
        schema.writeln();
      }
    }
    return schema.toString();
  }

  Future<void> testMigration() async {
    print('=== Migration Test ===');
    final testDbPath = await getDatabasesPath();
    final testPath = join(testDbPath, 'test_migration.db');
    await deleteDatabase(testPath);
    var testDb = await openDatabase(
      testPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            email TEXT NOT NULL
          )
        ''');
        await db.insert('users', {'name': 'Test User', 'email': 'test@example.com'});
      },
    );
    print('Created test database v1');


    await testDb.close();
    testDb = await openDatabase(
      testPath,
      version: _currentVersion,
      onUpgrade: _upgradeDB,
    );
    print('Migrated to version \$_currentVersion');
    final users = await testDb.query('users');
    assert(users.isNotEmpty, 'Users data should be preserved');
    assert(users.first['name'] == 'Test User', 'User name should be preserved');
    final tableInfo = await testDb.rawQuery("PRAGMA table_info('users')");
    final columns = tableInfo.map((col) => col['name']).toList();
    assert(columns.contains('phone'), 'Phone column should exist');
    final preferences = await testDb.query('preferences');
    assert(preferences.isNotEmpty, 'Preferences should be created for existing users');
    final indexes = await testDb.rawQuery("PRAGMA index_list('users')");
    assert(indexes.any((idx) => idx['name'] == 'idx_users_email'), 'Email index should exist');

    await testDb.close();
    await deleteDatabase(testPath);
    print('✅ Migration test passed!');
  }

  Future<void> testRollback() async {
    print('=== Rollback Test ===');
    final dbPath = await getDatabasesPath();
    final testPath = join(dbPath, 'test_rollback.db');
    await deleteDatabase(testPath);

    var testDb = await openDatabase(testPath, version: 3, onCreate: (db, version) async {
      await db.execute("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT, email TEXT, phone TEXT)");
      await db.execute("CREATE TABLE preferences (userId INTEGER, theme TEXT, language TEXT)");
      await db.insert('users', {'name': 'Test User', 'email': 'test@example.com'});
      print('Created test database v3');
    });
    await testDb.close();

    try {
      testDb = await openDatabase(
        testPath,
        version: 4,
        onUpgrade: _upgradeDBWithFailure,
      );
      await testDb.close();
    } catch (e) {
      print('Caught expected error during migration: \$e');
    }

    final db = await openDatabase(testPath);
    final version = await db.getVersion();
    print('Database version after failed migration: \$version');
    assert(version == 3, 'Database should have rolled back to version 3');

    final indexes = await db.rawQuery("PRAGMA index_list('users')");
    final emailIndexExists = indexes.any((idx) => idx['name'] == 'idx_users_email');
    print("Index 'idx_users_email' exists: \$emailIndexExists");
    assert(!emailIndexExists, 'Index from failed migration should not exist');

    await db.close();
    await deleteDatabase(testPath);
    print('✅ Rollback test passed!');
  }
}
