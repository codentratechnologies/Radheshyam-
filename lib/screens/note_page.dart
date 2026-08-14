import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

class NotePage extends StatefulWidget {
  const NotePage({super.key});

  @override
  State<NotePage> createState() => _NotePageState();
}

class _NotePageState extends State<NotePage> {
  List<Map<String, dynamic>> _notes = [];
  List<Map<String, dynamic>> _filteredNotes = [];
  final _searchController = TextEditingController();
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadNotes();
    _searchController.addListener(_onSearch);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearch);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearch() {
    final query = _searchController.text.toLowerCase().trim();
    setState(() {
      if (query.isEmpty) {
        _filteredNotes = List.from(_notes);
      } else {
        _filteredNotes = _notes.where((n) {
          final u = (n['username'] ?? '').toLowerCase();
          final c = (n['contactNumber'] ?? '').toLowerCase();
          final s = (n['subject'] ?? '').toLowerCase();
          return u.contains(query) || c.contains(query) || s.contains(query);
        }).toList();
      }
    });
  }

  Future<void> _loadNotes() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUid = prefs.getString('user_uid');
      final user = FirebaseAuth.instance.currentUser;
      final uid = savedUid ?? user?.uid;
      if (uid != null) {
        final ref = FirebaseDatabase.instance.ref('notes/$uid');
        final snapshot = await ref.get();
        if (snapshot.exists && snapshot.value != null) {
          final data = snapshot.value as Map;
          final List<Map<String, dynamic>> loadedNotes = [];
          
          for (var entry in data.entries) {
            final val = entry.value as Map;
            loadedNotes.add({
              'id': entry.key.toString(),
              'username': val['username']?.toString() ?? '',
              'subject': val['subject']?.toString() ?? '',
              'address': val['address']?.toString() ?? '',
              'contactNumber': val['contactNumber']?.toString() ?? '',
              'content': val['content']?.toString() ?? '',
              'date': val['date']?.toString() ?? '',
            });
          }
          
          loadedNotes.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
          
          if (mounted) {
            setState(() {
              _notes = loadedNotes;
              _filteredNotes = List.from(loadedNotes);
              _isLoading = false;
            });
          }
          return;
        }
      }
    } catch (e) {
      debugPrint('Firebase load error for notes: $e');
    }

    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('saved_notes');
    if (list != null) {
      final parsed = list.map((s) {
        try {
          return Map<String, dynamic>.from(jsonDecode(s));
        } catch (_) {
          return <String, dynamic>{};
        }
      }).where((m) => m.isNotEmpty).toList();
      if (mounted) {
        setState(() {
          _notes = parsed;
          _filteredNotes = List.from(parsed);
          _isLoading = false;
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _notes = [];
          _filteredNotes = [];
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _saveNote({
    required String id,
    required String username,
    required String subject,
    required String address,
    required String contactNumber,
    required String content,
    required bool isEditing,
  }) async {
    final note = {
      'username': username,
      'subject': subject,
      'address': address,
      'contactNumber': contactNumber,
      'content': content,
      'date': DateTime.now().toIso8601String(),
    };

    String noteId = id;
    if (!isEditing && _notes.length >= 10) {
      final sortedNotes = List<Map<String, dynamic>>.from(_notes);
      sortedNotes.sort((a, b) {
        final dateA = a['date']?.toString() ?? '';
        final dateB = b['date']?.toString() ?? '';
        return dateA.compareTo(dateB);
      });
      final oldestNote = sortedNotes.first;
      final oldestId = oldestNote['id'];

      try {
        final prefs = await SharedPreferences.getInstance();
        final savedUid = prefs.getString('user_uid');
        final user = FirebaseAuth.instance.currentUser;
        final uid = savedUid ?? user?.uid;
        if (uid != null && oldestId != null) {
          await FirebaseDatabase.instance.ref('notes/$uid/$oldestId').remove();
        }
      } catch (e) {
        debugPrint('Firebase delete oldest note error: $e');
      }

      _notes.removeWhere((n) => n['id'] == oldestId);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUid = prefs.getString('user_uid');
      final user = FirebaseAuth.instance.currentUser;
      final uid = savedUid ?? user?.uid;
      if (uid != null) {
        final ref = FirebaseDatabase.instance.ref('notes/$uid');
        if (isEditing) {
          await ref.child(id).update(note);
        } else {
          final newRef = ref.push();
          noteId = newRef.key!;
          await newRef.set(note);
        }
      }
    } catch (e) {
      debugPrint('Firebase save error: $e');
    }

    final fullNote = {
      'id': noteId,
      ...note,
    };

    setState(() {
      if (isEditing) {
        final idx = _notes.indexWhere((n) => n['id'] == id);
        if (idx != -1) {
          _notes[idx] = fullNote;
        }
      } else {
        _notes.insert(0, fullNote);
      }
      _onSearch();
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('saved_notes', _notes.map((n) => jsonEncode(n)).toList());
    
    if (mounted) {
      _showSnack(
        isEditing ? 'Note updated successfully.' : 'Note created successfully.',
        Colors.green.shade600,
        Icons.check_circle_rounded,
      );
    }
  }

  void _deleteNote(int index) {
    final note = _filteredNotes[index];
    final realIndex = _notes.indexWhere((n) => n['id'] == note['id']);
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.delete_outline_rounded,
                  color: Colors.red.shade600, size: 22),
            ),
            const SizedBox(width: 12),
            const Text('Delete Note',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ],
        ),
        content: Text(
          'Are you sure you want to delete this note? This action cannot be undone.',
          style: TextStyle(
              fontSize: 14,
              color: Colors.blueGrey.shade700,
              height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: TextButton.styleFrom(
                foregroundColor: Colors.blueGrey.shade600),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (realIndex != -1) {
                final navigator = Navigator.of(ctx);
                final noteId = _notes[realIndex]['id'];
                
                setState(() {
                  _notes.removeAt(realIndex);
                  _onSearch();
                });
                
                try {
                  final prefs = await SharedPreferences.getInstance();
                  final savedUid = prefs.getString('user_uid');
                  final user = FirebaseAuth.instance.currentUser;
                  final uid = savedUid ?? user?.uid;
                  if (uid != null && noteId != null) {
                    await FirebaseDatabase.instance.ref('notes/$uid/$noteId').remove();
                  }
                } catch (e) {
                  debugPrint('Firebase delete error: $e');
                }
                
                final prefs = await SharedPreferences.getInstance();
                await prefs.setStringList('saved_notes', _notes.map((n) => jsonEncode(n)).toList());
                navigator.pop();
                if (mounted) {
                  _showSnack('Note deleted.', Colors.red.shade500, Icons.delete_rounded);
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade500,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Delete',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _showSnack(String msg, Color color, IconData icon) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Text(msg),
            ),
          ],
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  String _formatDate(String isoString) {
    try {
      final dt = DateTime.parse(isoString);
      final now = DateTime.now();
      final diff = now.difference(dt);
      
      if (diff.inMinutes < 60) {
        return diff.inMinutes <= 1 ? 'Just now' : '${diff.inMinutes}m ago';
      } else if (diff.inHours < 24) {
        return '${diff.inHours}h ago';
      } else if (diff.inDays < 7) {
        return '${diff.inDays}d ago';
      } else {
        return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
      }
    } catch (_) {
      return '';
    }
  }


  void _openNoteModal({Map<String, dynamic>? noteToEdit}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return _NoteFormSheet(
          noteToEdit: noteToEdit,
          onSave: (id, username, subject, address, contact, content, isEditing) {
            _saveNote(
              id: id,
              username: username,
              subject: subject,
              address: address,
              contactNumber: contact,
              content: content,
              isEditing: isEditing,
            );
          },
        );
      },
    );
  }

  void _showNoteDetails(Map<String, dynamic> note) {
    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          backgroundColor: Colors.transparent,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              note['subject'] == null || (note['subject'] as String).isEmpty ? 'No Subject' : note['subject'],
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _formatDate(note['date'] ?? ''),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.blueGrey.shade500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                        color: Colors.blueGrey.shade500,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          padding: const EdgeInsets.all(8),
                        ),
                      ),
                    ],
                  ),
                ),
                
                // Body
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Customer info section
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF9FAFC),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.blueGrey.shade100.withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.person_rounded, size: 18, color: Colors.blueGrey.shade600),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      note['username'] == null || (note['username'] as String).isEmpty ? 'Unknown User' : note['username'],
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.blueGrey.shade800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if ((note['contactNumber'] ?? '').isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Icon(Icons.phone_rounded, size: 18, color: Colors.blueGrey.shade600),
                                    const SizedBox(width: 8),
                                    Text(
                                      note['contactNumber'] ?? '',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.blueGrey.shade700,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if ((note['address'] ?? '').isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Icon(Icons.location_on_rounded, size: 18, color: Colors.blueGrey.shade600),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        note['address'] ?? '',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: Colors.blueGrey.shade700,
                                          height: 1.3,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        
                        const SizedBox(height: 24),
                        
                        // Content section
                        Text(
                          'Note Description',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Colors.blueGrey.shade500,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          note['content'] == null || (note['content'] as String).isEmpty ? 'No description provided.' : note['content'],
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: Colors.blueGrey.shade900,
                            height: 1.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: Colors.blueGrey.shade800),
        title: Text(
          'Business Notes',
          style: TextStyle(
            color: Colors.blueGrey.shade900,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(70),
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.only(left: 24, right: 24, bottom: 16),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => FocusScope.of(context).unfocus(),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.blueGrey.shade800,
              ),
              decoration: InputDecoration(
                hintText: 'Search by subject, username, or contact...',
                hintStyle: TextStyle(color: Colors.blueGrey.shade400, fontSize: 14),
                prefixIcon: Icon(Icons.search_rounded, color: Colors.blueGrey.shade400, size: 22),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear_rounded, color: Colors.blueGrey.shade500),
                        onPressed: () {
                          _searchController.clear();
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                filled: true,
                fillColor: const Color(0xFFF5F7FA),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: Colors.blueGrey.shade100.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: primaryColor.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          // Blurry blobs in background
          Positioned(
            top: -20,
            right: -60,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.deepOrange.withValues(alpha: 0.1),
              ),
            ),
          ),
          Positioned(
            bottom: 60,
            left: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.amber.withValues(alpha: 0.1),
              ),
            ),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 50, sigmaY: 50),
              child: Container(color: Colors.transparent),
            ),
          ),

          // Note list
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 400),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: _isLoading
                ? const Center(key: ValueKey('loading'), child: CircularProgressIndicator())
                : _filteredNotes.isEmpty
                    ? Center(
                        key: const ValueKey('empty'),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: Colors.blueGrey.shade50,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.note_alt_outlined,
                              size: 64,
                              color: Colors.blueGrey.shade300,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            _searchController.text.isNotEmpty ? 'No Notes Match Search' : 'No Contacts/Notes Yet',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.blueGrey.shade800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 40),
                            child: Text(
                              _searchController.text.isNotEmpty
                                  ? 'Try modifying your search keywords to find the note.'
                                  : 'Tap the button below to write down your first contact note!',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.blueGrey.shade500,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      key: const ValueKey('list'),
                      onRefresh: _loadNotes,
                      color: Theme.of(context).colorScheme.primary,
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 100),
                      itemCount: _filteredNotes.length,
                      itemBuilder: (context, index) {
                        final note = _filteredNotes[index];
                        return TweenAnimationBuilder<double>(
                          key: ValueKey(note['id']),
                          tween: Tween(begin: 0.0, end: 1.0),
                          duration: Duration(milliseconds: 400 + (index * 50).clamp(0, 400)),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, child) {
                            return Transform.translate(
                              offset: Offset(0, 40 * (1 - value)),
                              child: Opacity(
                                opacity: value,
                                child: child,
                              ),
                            );
                          },
                          child: GestureDetector(
                            onTap: () => _showNoteDetails(note),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 16),
                              decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryColor.withValues(alpha: 0.03),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: Stack(
                                children: [
                                  // Glass container backdrop
                                  Positioned.fill(
                                    child: BackdropFilter(
                                      filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color: Colors.white.withValues(alpha: 0.5),
                                            width: 1.5,
                                          ),
                                          gradient: LinearGradient(
                                            colors: [
                                              Colors.white.withValues(alpha: 0.82),
                                              Colors.white.withValues(alpha: 0.92),
                                            ],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Left accent border stripe
                                  Positioned(
                                    left: 0,
                                    top: 0,
                                    bottom: 0,
                                    child: Container(
                                      width: 5,
                                      decoration: BoxDecoration(
                                        color: primaryColor.withValues(alpha: 0.8),
                                        borderRadius: const BorderRadius.only(
                                          topLeft: Radius.circular(20),
                                          bottomLeft: Radius.circular(20),
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Note card content
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            // Subject
                                            Expanded(
                                              child: Text(
                                                note['subject'] == null || (note['subject'] as String).isEmpty ? 'No Subject' : note['subject'],
                                                style: TextStyle(
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.blueGrey.shade900,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            // Note date
                                            Text(
                                              _formatDate(note['date'] ?? ''),
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.blueGrey.shade400,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        
                                        // Customer Name
                                        Row(
                                          children: [
                                            Icon(Icons.person_outline_rounded, size: 14, color: Colors.blueGrey.shade500),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                note['username'] == null || (note['username'] as String).isEmpty ? 'Unknown User' : note['username'],
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.blueGrey.shade800,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),

                                        // Contact Info
                                        if ((note['contactNumber'] ?? '').isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(bottom: 6),
                                            child: Row(
                                              children: [
                                                Icon(Icons.phone_outlined, size: 14, color: Colors.blueGrey.shade500),
                                                const SizedBox(width: 6),
                                                Text(
                                                  note['contactNumber'] ?? '',
                                                  style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade700, fontWeight: FontWeight.w600),
                                                ),
                                              ],
                                            ),
                                          ),
                                          
                                        // Address Info
                                        if ((note['address'] ?? '').isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(bottom: 6),
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Padding(
                                                  padding: const EdgeInsets.only(top: 2),
                                                  child: Icon(Icons.location_on_outlined, size: 14, color: Colors.blueGrey.shade500),
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    note['address'] ?? '',
                                                    style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade700),
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          
                                        if ((note['contactNumber'] ?? '').isEmpty && (note['address'] ?? '').isEmpty)
                                          const SizedBox(height: 6),
                                        
                                        Divider(color: Colors.blueGrey.shade100.withValues(alpha: 0.3), height: 1),
                                        const SizedBox(height: 8),
                                        // Card action buttons
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.end,
                                          children: [
                                            IconButton(
                                              icon: const Icon(Icons.edit_outlined),
                                              iconSize: 18,
                                              color: Colors.blueGrey.shade600,
                                              visualDensity: VisualDensity.compact,
                                              onPressed: () => _openNoteModal(noteToEdit: note),
                                            ),
                                            const SizedBox(width: 8),
                                            IconButton(
                                              icon: const Icon(Icons.delete_outline_rounded),
                                              iconSize: 18,
                                              color: Colors.red.shade400,
                                              visualDensity: VisualDensity.compact,
                                              onPressed: () => _deleteNote(index),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
          ),
        ],
      ),
      floatingActionButton: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: primaryColor.withValues(alpha: 0.3),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Material(
            color: Colors.transparent,
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [primaryColor, secondaryColor],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: InkWell(
                onTap: () => _openNoteModal(),
                child: const Padding(
                  padding: EdgeInsets.all(16),
                  child: Icon(
                    Icons.add_rounded,
                    size: 28,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NoteFormSheet extends StatefulWidget {
  final Map<String, dynamic>? noteToEdit;
  final Function(
    String id,
    String username,
    String subject,
    String address,
    String contact,
    String content,
    bool isEditing,
  ) onSave;

  const _NoteFormSheet({
    super.key,
    this.noteToEdit,
    required this.onSave,
  });

  @override
  State<_NoteFormSheet> createState() => _NoteFormSheetState();
}

class _NoteFormSheetState extends State<_NoteFormSheet> {
  late final bool _isEditing;
  late final TextEditingController _usernameController;
  late final TextEditingController _subjectController;
  late final TextEditingController _contactController;
  late final TextEditingController _addressController;
  late final TextEditingController _contentController;
  final _formKey = GlobalKey<FormState>();

  final _usernameFocusNode = FocusNode();
  final _subjectFocusNode = FocusNode();
  final _contactFocusNode = FocusNode();
  final _addressFocusNode = FocusNode();
  final _contentFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _isEditing = widget.noteToEdit != null;
    _usernameController = TextEditingController(text: _isEditing ? widget.noteToEdit!['username'] : '');
    _subjectController = TextEditingController(text: _isEditing ? widget.noteToEdit!['subject'] : '');
    _contactController = TextEditingController(text: _isEditing ? widget.noteToEdit!['contactNumber'] : '');
    _addressController = TextEditingController(text: _isEditing ? widget.noteToEdit!['address'] : '');
    _contentController = TextEditingController(text: _isEditing ? widget.noteToEdit!['content'] : '');
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _subjectController.dispose();
    _contactController.dispose();
    _addressController.dispose();
    _contentController.dispose();
    
    // Safety check: unfocus before dispose
    _usernameFocusNode.unfocus();
    _usernameFocusNode.dispose();
    _subjectFocusNode.unfocus();
    _subjectFocusNode.dispose();
    _contactFocusNode.unfocus();
    _contactFocusNode.dispose();
    _addressFocusNode.unfocus();
    _addressFocusNode.dispose();
    _contentFocusNode.unfocus();
    _contentFocusNode.dispose();
    
    super.dispose();
  }

  InputDecoration _buildInputDecoration({
    required String hintText,
    required IconData icon,
    required Color primaryColor,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: Colors.blueGrey.shade300, fontSize: 14),
      prefixIcon: Icon(icon, color: Colors.blueGrey.shade400, size: 20),
      prefixIconConstraints: const BoxConstraints(minWidth: 40),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      filled: true,
      fillColor: Colors.white,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: Colors.blueGrey.shade100.withValues(alpha: 0.5),
          width: 1.5,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: primaryColor,
          width: 1.8,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: Colors.red.shade400,
          width: 1.5,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: Colors.red.shade600,
          width: 1.8,
        ),
      ),
      errorStyle: TextStyle(
        color: Colors.red.shade600,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFC),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(28),
            topRight: Radius.circular(28),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.blueGrey.shade200,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _isEditing ? 'Edit Note' : 'Create New Note',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.blueGrey.shade900,
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        FocusScope.of(context).unfocus();
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.close_rounded),
                      color: Colors.blueGrey.shade500,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                
                // USERNAME
                Text('Customer Name', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.blueGrey.shade700)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _usernameController,
                  focusNode: _usernameFocusNode,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _subjectFocusNode.requestFocus(),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.blueGrey.shade900),
                  decoration: _buildInputDecoration(hintText: 'Enter customer name...', icon: Icons.person_rounded, primaryColor: primaryColor),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Please enter a customer name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                
                // SUBJECT
                Text('Subject', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.blueGrey.shade700)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _subjectController,
                  focusNode: _subjectFocusNode,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _contactFocusNode.requestFocus(),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.blueGrey.shade900),
                  decoration: _buildInputDecoration(hintText: 'Enter subject...', icon: Icons.title_rounded, primaryColor: primaryColor),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Please enter a subject';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                
                // CONTACT NUMBER
                Text('Contact Number', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.blueGrey.shade700)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _contactController,
                  focusNode: _contactFocusNode,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _addressFocusNode.requestFocus(),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.blueGrey.shade900),
                  decoration: _buildInputDecoration(hintText: 'Enter contact number...', icon: Icons.phone_rounded, primaryColor: primaryColor),
                  validator: (val) {
                    if (val != null && val.isNotEmpty) {
                      if (!RegExp(r'^\+?[0-9\-\s]{7,15}$').hasMatch(val)) {
                        return 'Please enter a valid contact number (7-15 digits)';
                      }
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                
                // ADDRESS
                Text('Address', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.blueGrey.shade700)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _addressController,
                  focusNode: _addressFocusNode,
                  maxLines: 2,
                  minLines: 1,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _contentFocusNode.requestFocus(),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.blueGrey.shade900),
                  decoration: _buildInputDecoration(hintText: 'Enter address...', icon: Icons.location_on_rounded, primaryColor: primaryColor),
                ),
                const SizedBox(height: 16),

                // NOTE CONTENT
                Text('Note Content', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.blueGrey.shade700)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _contentController,
                  focusNode: _contentFocusNode,
                  maxLines: 5,
                  minLines: 3,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => FocusScope.of(context).unfocus(),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Colors.blueGrey.shade800, height: 1.4),
                  decoration: _buildInputDecoration(hintText: 'Write note details here...', icon: Icons.notes_rounded, primaryColor: primaryColor),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Please enter note content';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 28),
                
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () {
                      if (_formKey.currentState!.validate()) {
                        final username = _usernameController.text.trim();
                        final subject = _subjectController.text.trim();
                        final address = _addressController.text.trim();
                        final contact = _contactController.text.trim();
                        final content = _contentController.text.trim();
                        
                        widget.onSave(
                          _isEditing ? widget.noteToEdit!['id'] : DateTime.now().millisecondsSinceEpoch.toString(),
                          username,
                          subject,
                          address,
                          contact,
                          content,
                          _isEditing,
                        );
                        FocusScope.of(context).unfocus();
                        Navigator.of(context).pop();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 2,
                      shadowColor: primaryColor.withValues(alpha: 0.3),
                    ),
                    child: Text(
                      _isEditing ? 'Save Changes' : 'Create Note',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 0.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}