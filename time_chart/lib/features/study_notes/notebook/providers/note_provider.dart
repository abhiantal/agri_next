// ============================================================
// FILE: lib/features/notes/providers/note_provider.dart
// PURPOSE: Local and offline-first state provider for Cyber Notes
//          Powered by PowerSync SQLite & Supabase Cloud
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/note_model.dart';
import '../repositories/note_repository.dart';

class NoteProvider extends ChangeNotifier {
  static NoteProvider? _instance;
  static bool _disposed = false;

  factory NoteProvider() {
    if (_disposed || _instance == null || _instance!._isDisposed) {
      _disposed = false;
      _instance = NoteProvider._internal();
    }
    return _instance!;
  }

  NoteProvider._internal() {
    _loadNotes();
  }

  /// Isolated constructor for unit/integration tests with injectable repository.
  NoteProvider.withRepository({
    NoteRepository? repository,
    bool autoLoad = true,
  }) : _injectedRepository = repository {
    if (autoLoad) {
      _loadNotes();
    }
  }

  static const String _storageKey = 'cyber_notes_cache_v1';
  NoteRepository? _injectedRepository;
  NoteRepository get _repository => _injectedRepository ?? NoteRepository();
  StreamSubscription<List<NoteModel>>? _notesSubscription;
  bool _isDisposed = false;
  bool get isDisposed => _isDisposed;

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  List<NoteModel> _notes = [];
  String _searchQuery = '';
  String _selectedTag = 'All';
  bool _isGridView = true;

  // Getters
  List<NoteModel> get notes => _notes;
  List<NoteModel> get allNotes => _notes;
  String get searchQuery => _searchQuery;
  String get selectedTag => _selectedTag;
  bool get isGridView => _isGridView;

  /// Raw Everyday notes (excluding academic curriculum study notes)
  List<NoteModel> get everydayNotes =>
      _notes.where((n) => !n.isStudyNote).toList();

  /// Raw StudyBook notes (curriculum linked, academic canvas, or subject notes)
  List<NoteModel> get studyNotes => _notes.where((n) => n.isStudyNote).toList();

  List<String> get allTags {
    final set = <String>{'All'};
    for (final n in _notes) {
      if (!n.isStudyNote) {
        set.addAll(n.tags);
      }
    }
    return set.toList();
  }

  List<NoteModel> get filteredNotes {
    return _notes.where((note) {
      // Exclude academic/study notes from Everyday Notebook view
      if (note.isStudyNote) return false;

      final matchesQuery =
          _searchQuery.isEmpty ||
          note.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          note.content.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          note.tags.any(
            (t) => t.toLowerCase().contains(_searchQuery.toLowerCase()),
          );

      final matchesTag =
          _selectedTag == 'All' || note.tags.contains(_selectedTag);

      return matchesQuery && matchesTag;
    }).toList()..sort((a, b) {
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      return b.updatedAt.compareTo(a.updatedAt);
    });
  }

  List<NoteModel> get pinnedNotes =>
      filteredNotes.where((n) => n.isPinned).toList();

  List<NoteModel> get otherNotes =>
      filteredNotes.where((n) => !n.isPinned).toList();

  Future<void> _loadNotes() async {
    final userId = _repository.currentUserId;

    // 1. Load from PowerSync if authenticated
    if (userId.isNotEmpty) {
      try {
        final dbNotes = await _repository.getNotes(userId);
        if (dbNotes.isNotEmpty) {
          _notes = dbNotes;
          notifyListeners();
        }

        // Migrate any previous SharedPreferences cache to PowerSync
        await _migrateLegacyCache(userId);

        // Real-time PowerSync SQLite watch
        _notesSubscription?.cancel();
        _notesSubscription = _repository
            .watchNotes(userId)
            .listen(
              (updatedList) {
                if (_isDisposed) return;
                _notes = updatedList;
                notifyListeners();
                _saveToLocalStorage();
              },
              onError: (Object error) {
                logW('PowerSync study_notes stream error: $error');
              },
            );
        return;
      } catch (e) {
        logW('PowerSync study_notes load warning: $e');
      }
    }

    // Fallback: local SharedPreferences cache
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_storageKey) ?? '';
    if (jsonStr.isNotEmpty) {
      _notes = NoteModel.decodeList(jsonStr);
    } else {
      _notes = [];
    }
    notifyListeners();
  }

  Future<void> _migrateLegacyCache(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_storageKey) ?? '';
      if (jsonStr.isNotEmpty) {
        final cached = NoteModel.decodeList(jsonStr);
        for (final c in cached) {
          final exists = _notes.any((n) => n.id == c.id);
          if (!exists) {
            await _repository.createNote(c.copyWith(userId: userId));
          }
        }
        // Migration complete
        await prefs.remove(_storageKey);
      }
    } catch (e) {
      logW('Legacy notes migration warning: $e');
    }
  }

  Future<void> _saveToLocalStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = NoteModel.encodeList(_notes);
      await prefs.setString(_storageKey, jsonStr);
    } catch (_) {}
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setSelectedTag(String tag) {
    HapticFeedback.selectionClick();
    _selectedTag = tag;
    notifyListeners();
  }

  void toggleViewMode() {
    HapticFeedback.selectionClick();
    _isGridView = !_isGridView;
    notifyListeners();
  }

  Future<void> addNote(NoteModel note) async {
    HapticFeedback.mediumImpact();
    final effectiveUserId = note.userId.isNotEmpty
        ? note.userId
        : _repository.currentUserId;
    final model = note.copyWith(userId: effectiveUserId);

    _notes.insert(0, model);
    notifyListeners();
    await _saveToLocalStorage();

    await _repository.createNote(model);
  }

  Future<void> updateNote(NoteModel updatedNote) async {
    final index = _notes.indexWhere((n) => n.id == updatedNote.id);
    final now = DateTime.now();
    final model = updatedNote.copyWith(updatedAt: now);

    if (index != -1) {
      _notes[index] = model;
      notifyListeners();
      await _saveToLocalStorage();
    }

    await _repository.updateNote(model);
  }

  Future<void> deleteNote(String id) async {
    HapticFeedback.mediumImpact();
    _notes.removeWhere((n) => n.id == id);
    notifyListeners();
    await _saveToLocalStorage();

    await _repository.deleteNote(id);
  }

  Future<void> togglePin(String id) async {
    HapticFeedback.selectionClick();
    final index = _notes.indexWhere((n) => n.id == id);
    if (index != -1) {
      final current = _notes[index];
      final newPinned = !current.isPinned;
      _notes[index] = current.copyWith(
        isPinned: newPinned,
        updatedAt: DateTime.now(),
      );
      notifyListeners();
      await _saveToLocalStorage();

      await _repository.togglePin(id, newPinned);
    }
  }

  Future<void> toggleChecklistItem(String noteId, String itemId) async {
    HapticFeedback.selectionClick();
    final noteIndex = _notes.indexWhere((n) => n.id == noteId);
    if (noteIndex != -1) {
      final note = _notes[noteIndex];
      final newChecklist = note.checklist.map((item) {
        if (item.id == itemId) {
          return item.copyWith(isCompleted: !item.isCompleted);
        }
        return item;
      }).toList();

      _notes[noteIndex] = note.copyWith(
        checklist: newChecklist,
        updatedAt: DateTime.now(),
      );
      notifyListeners();
      await _saveToLocalStorage();

      await _repository.toggleChecklistItem(noteId, itemId);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    if (identical(this, _instance)) {
      _disposed = true;
    }
    _notesSubscription?.cancel();
    super.dispose();
  }
}
