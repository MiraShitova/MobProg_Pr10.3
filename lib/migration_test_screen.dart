
import 'package:flutter/material.dart';
import 'package:pr10_3/database_migration_helper.dart';

class MigrationTestScreen extends StatefulWidget {
  @override
  _MigrationTestScreenState createState() => _MigrationTestScreenState();
}

class _MigrationTestScreenState extends State<MigrationTestScreen> {
  final _dbHelper = DatabaseMigrationHelper.instance;
  int? _currentVersion;
  String _schema = '';
  List<Map<String, dynamic>> _usersTableInfo = [];
  List<Map<String, dynamic>> _indexes = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadDatabaseInfo();
  }

  Future<void> _loadDatabaseInfo() async {
    setState(() => _isLoading = true);
    try {
      final version = await _dbHelper.getDatabaseVersion();
      final schema = await _dbHelper.exportSchema();
      final tableInfo = await _dbHelper.getTableInfo('users');
      final indexes = await _dbHelper.getIndexList('users');
      setState(() {
        _currentVersion = version;
        _schema = schema;
        _usersTableInfo = tableInfo;
        _indexes = indexes;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  Future<void> _runMigrationTest() async {
    try {
      await _dbHelper.testMigration();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('✅ Migration test passed!')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ Migration test failed: $e')),
      );
    }
  }

  Future<void> _runRollbackTest() async {
    try {
      await _dbHelper.testRollback();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('✅ Rollback test passed!')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ Rollback test failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Database Migration Test')),
      body: _isLoading
          ? Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: Icon(Icons.info, color: Colors.blue),
                    title: Text('Database Version'),
                    subtitle: Text('Current: $_currentVersion'),
                  ),
                ),
                SizedBox(height: 16),
                Text('Users Table Structure:',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                ..._usersTableInfo.map((col) => Card(
                      child: ListTile(
                        title: Text(col['name'] ?? ''),
                        subtitle: Text('${col['type']} ${col['notnull'] == 1 ? 'NOT NULL' : ''}'),
                      ),
                    )),
                SizedBox(height: 16),
                Text('Indexes:',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                ..._indexes.map((idx) => Card(
                      child: ListTile(
                        leading: Icon(Icons.speed),
                        title: Text(idx['name'] ?? ''),
                        subtitle: Text('Unique: ${idx['unique'] == 1}'),
                      ),
                    )),
                SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _runMigrationTest,
                  icon: Icon(Icons.play_arrow),
                  label: Text('Run Migration Test'),
                  style: ElevatedButton.styleFrom(
                    padding: EdgeInsets.all(16),
                  ),
                ),
                SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _runRollbackTest,
                  icon: Icon(Icons.undo),
                  label: Text('Run Rollback Test'),
                  style: ElevatedButton.styleFrom(
                    padding: EdgeInsets.all(16),
                    backgroundColor: Colors.orange,
                  ),
                ),
                SizedBox(height: 16),
                Text('Database Schema:',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.all(12),
                  color: Colors.grey[200],
                  child: SelectableText(
                    _schema,
                    style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _loadDatabaseInfo,
        child: Icon(Icons.refresh),
      ),
    );
  }
}
