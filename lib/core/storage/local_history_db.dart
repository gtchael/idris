import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;

import '../../domain/models/search_modality.dart';
import '../../domain/models/search_session.dart';
import '../utils/perceptual_hash.dart';

/// On-device SQLite storage (`sqflite` + `sqflite_common_ffi` on Desktop)
/// persisting search history, pinned evidence collections, and pHash cache.
class LocalHistoryDb {
  Database? _db;
  final List<SearchSession> _webFallbackSessions = [];
  final Map<String, SearchSession> _webFallbackPhash = {};
  final Set<String> _webFallbackCollections = {
    'Case Files',
    'Verified Sources',
    'Reading Queue',
  };

  Future<Database?> _getDb() async {
    if (kIsWeb) return null;
    if (_db != null) return _db;

    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dbFolder = await getDatabasesPath();
    final dbPath = p.join(dbFolder, 'idris_local_vault.db');

    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE search_history (
            id TEXT PRIMARY KEY,
            modality TEXT NOT NULL,
            query_label TEXT NOT NULL,
            session_json TEXT NOT NULL,
            pinned_collection TEXT,
            created_at INTEGER NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE phash_cache (
            phash TEXT PRIMARY KEY,
            modality TEXT NOT NULL,
            session_json TEXT NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE evidence_collections (
            name TEXT PRIMARY KEY,
            created_at INTEGER NOT NULL
          )
        ''');

        final now = DateTime.now().millisecondsSinceEpoch;
        for (final board in ['Case Files', 'Verified Sources', 'Reading Queue']) {
          await db.insert(
            'evidence_collections',
            {'name': board, 'created_at': now},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      },
    );
    return _db;
  }

  Future<void> saveSession(SearchSession session) async {
    final jsonStr = jsonEncode(session.toJson());
    final db = await _getDb();
    if (db == null) {
      _webFallbackSessions.removeWhere((s) => s.id == session.id);
      _webFallbackSessions.insert(0, session);
      final phash = session.request.artifact.perceptualHash;
      if (phash != null && phash.isNotEmpty && session.results.isNotEmpty) {
        _webFallbackPhash[phash] = session;
      }
      return;
    }

    await db.insert(
      'search_history',
      {
        'id': session.id,
        'modality': session.request.modality.name,
        'query_label': session.request.displaySummary,
        'session_json': jsonStr,
        'pinned_collection': session.pinnedCollection,
        'created_at': session.createdAt.millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    final phash = session.request.artifact.perceptualHash;
    if (phash != null && phash.isNotEmpty && session.results.isNotEmpty) {
      await db.insert(
        'phash_cache',
        {
          'phash': phash,
          'modality': session.request.modality.name,
          'session_json': jsonStr,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<List<SearchSession>> loadHistory({int limit = 100}) async {
    final db = await _getDb();
    if (db == null) {
      return List<SearchSession>.from(_webFallbackSessions.take(limit));
    }
    final rows = await db.query(
      'search_history',
      orderBy: 'created_at DESC',
      limit: limit,
    );
    final sessions = <SearchSession>[];
    for (final row in rows) {
      try {
        final map =
            jsonDecode(row['session_json'] as String) as Map<String, dynamic>;
        final session = SearchSession.fromJson(map);
        sessions.add(
          session.copyWith(
            pinnedCollection: row['pinned_collection'] as String?,
            clearPinnedCollection: row['pinned_collection'] == null,
          ),
        );
      } catch (_) {}
    }
    return sessions;
  }

  Future<void> pinSessionToCollection(
    String sessionId,
    String? collectionName,
  ) async {
    final db = await _getDb();
    if (db == null) {
      final idx = _webFallbackSessions.indexWhere((s) => s.id == sessionId);
      if (idx != -1) {
        _webFallbackSessions[idx] = _webFallbackSessions[idx].copyWith(
          pinnedCollection: collectionName,
          clearPinnedCollection: collectionName == null,
        );
      }
      if (collectionName != null && collectionName.trim().isNotEmpty) {
        _webFallbackCollections.add(collectionName.trim());
      }
      return;
    }

    if (collectionName != null && collectionName.trim().isNotEmpty) {
      await createCollection(collectionName.trim());
    }

    final rows = await db.query(
      'search_history',
      where: 'id = ?',
      whereArgs: [sessionId],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      final map =
          jsonDecode(rows.first['session_json'] as String) as Map<String, dynamic>;
      final updated = SearchSession.fromJson(map).copyWith(
        pinnedCollection: collectionName,
        clearPinnedCollection: collectionName == null,
      );
      await db.update(
        'search_history',
        {
          'pinned_collection': collectionName,
          'session_json': jsonEncode(updated.toJson()),
        },
        where: 'id = ?',
        whereArgs: [sessionId],
      );
    }
  }

  Future<void> deleteSession(String sessionId) async {
    final db = await _getDb();
    if (db == null) {
      _webFallbackSessions.removeWhere((s) => s.id == sessionId);
      return;
    }
    await db.delete('search_history', where: 'id = ?', whereArgs: [sessionId]);
  }

  Future<void> clearAllHistory({bool keepPinned = true}) async {
    final db = await _getDb();
    if (db == null) {
      if (keepPinned) {
        _webFallbackSessions.removeWhere((s) => s.pinnedCollection == null);
      } else {
        _webFallbackSessions.clear();
      }
      return;
    }
    if (keepPinned) {
      await db.delete('search_history', where: 'pinned_collection IS NULL');
    } else {
      await db.delete('search_history');
    }
  }

  Future<List<String>> getCollections() async {
    final db = await _getDb();
    if (db == null) {
      return _webFallbackCollections.toList()..sort();
    }
    final rows = await db.query(
      'evidence_collections',
      orderBy: 'created_at ASC',
    );
    return rows.map((r) => r['name'] as String).toList();
  }

  Future<void> createCollection(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final db = await _getDb();
    if (db == null) {
      _webFallbackCollections.add(clean);
      return;
    }
    await db.insert(
      'evidence_collections',
      {
        'name': clean,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// Looks up a cached session by exact or near-identical perceptual hash
  /// (Hamming distance <= 3) for instant repeat visual lookups.
  Future<SearchSession?> findCachedByPerceptualHash(
    String perceptualHash,
    SearchModality modality,
  ) async {
    if (perceptualHash.isEmpty) return null;
    final db = await _getDb();
    if (db == null) {
      for (final entry in _webFallbackPhash.entries) {
        if (entry.value.request.modality == modality &&
            PerceptualHash.hammingDistance(entry.key, perceptualHash) <= 3) {
          return entry.value.copyWith(fromCache: true);
        }
      }
      return null;
    }

    final exactRows = await db.query(
      'phash_cache',
      where: 'phash = ? AND modality = ?',
      whereArgs: [perceptualHash, modality.name],
      limit: 1,
    );
    if (exactRows.isNotEmpty) {
      try {
        final map = jsonDecode(exactRows.first['session_json'] as String)
            as Map<String, dynamic>;
        return SearchSession.fromJson(map).copyWith(fromCache: true);
      } catch (_) {}
    }

    final recentRows = await db.query(
      'phash_cache',
      where: 'modality = ?',
      whereArgs: [modality.name],
      orderBy: 'updated_at DESC',
      limit: 50,
    );
    for (final row in recentRows) {
      final candidateHash = row['phash'] as String? ?? '';
      if (PerceptualHash.hammingDistance(candidateHash, perceptualHash) <= 3) {
        try {
          final map =
              jsonDecode(row['session_json'] as String) as Map<String, dynamic>;
          return SearchSession.fromJson(map).copyWith(fromCache: true);
        } catch (_) {}
      }
    }
    return null;
  }
}
