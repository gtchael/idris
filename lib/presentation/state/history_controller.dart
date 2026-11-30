import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/search_session.dart';
import 'vault_controller.dart';

class HistoryState {
  final List<SearchSession> sessions;
  final List<String> collections;
  final String? selectedCollection;

  const HistoryState({
    this.sessions = const [],
    this.collections = const [],
    this.selectedCollection,
  });

  List<SearchSession> get filteredSessions {
    if (selectedCollection == null || selectedCollection!.isEmpty) {
      return sessions;
    }
    return sessions
        .where((s) => s.pinnedCollection == selectedCollection)
        .toList();
  }

  HistoryState copyWith({
    List<SearchSession>? sessions,
    List<String>? collections,
    String? selectedCollection,
    bool clearSelectedCollection = false,
  }) {
    return HistoryState(
      sessions: sessions ?? this.sessions,
      collections: collections ?? this.collections,
      selectedCollection: clearSelectedCollection
          ? null
          : (selectedCollection ?? this.selectedCollection),
    );
  }
}

class HistoryController extends AsyncNotifier<HistoryState> {
  @override
  Future<HistoryState> build() async {
    final db = ref.watch(localHistoryDbProvider);
    final sessions = await db.loadHistory();
    final collections = await db.getCollections();
    return HistoryState(sessions: sessions, collections: collections);
  }

  Future<void> refresh() async {
    final db = ref.read(localHistoryDbProvider);
    final currentFilter = state.value?.selectedCollection;
    final sessions = await db.loadHistory();
    final collections = await db.getCollections();
    state = AsyncData(
      HistoryState(
        sessions: sessions,
        collections: collections,
        selectedCollection: currentFilter,
      ),
    );
  }

  void setCollectionFilter(String? collection) {
    final current = state.value ?? const HistoryState();
    state = AsyncData(
      current.copyWith(
        selectedCollection: collection,
        clearSelectedCollection: collection == null,
      ),
    );
  }

  Future<void> pinSession(String sessionId, String? collectionName) async {
    final db = ref.read(localHistoryDbProvider);
    await db.pinSessionToCollection(sessionId, collectionName);
    await refresh();
  }

  Future<void> createCollection(String name) async {
    final db = ref.read(localHistoryDbProvider);
    await db.createCollection(name);
    await refresh();
  }

  Future<void> deleteSession(String sessionId) async {
    final db = ref.read(localHistoryDbProvider);
    await db.deleteSession(sessionId);
    await refresh();
  }

  Future<void> clearHistory({bool keepPinned = true}) async {
    final db = ref.read(localHistoryDbProvider);
    await db.clearAllHistory(keepPinned: keepPinned);
    await refresh();
  }
}

final historyControllerProvider =
    AsyncNotifierProvider<HistoryController, HistoryState>(
  HistoryController.new,
);
