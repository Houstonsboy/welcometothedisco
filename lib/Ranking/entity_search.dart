import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:welcometothedisco/Ranking/entity_profile.dart';
import 'package:welcometothedisco/models/ranking_model.dart';
import 'package:welcometothedisco/services/firebase_service.dart';
import 'package:welcometothedisco/services/spotify_api.dart';
import 'package:welcometothedisco/theme/app_theme.dart';
import 'package:welcometothedisco/widgets/net_image.dart';

const _kBlue = AppTheme.gradientStart;
const _kPink = AppTheme.gradientEnd;

class EntitySelectionResult {
  final String id;
  final String title;
  final String? imageUrl;
  final bool isArtist;

  const EntitySelectionResult({
    required this.id,
    required this.title,
    required this.imageUrl,
    required this.isArtist,
  });
}

/// In-memory selection store for follow-up flows in this session.
class EntityHistorySelectionStore {
  static String? selectedArtistId;
  static String? selectedArtistName;
  static String? selectedAlbumId;
  static String? selectedAlbumTitle;
}

class EntityHistoryScreen extends StatefulWidget {
  /// When this screen is shown inside the main shell tab stack (not pushed),
  /// use this instead of [Navigator.pop] so back jumps to the home tab.
  final VoidCallback? onBackToHome;

  const EntityHistoryScreen({super.key, this.onBackToHome});

  @override
  State<EntityHistoryScreen> createState() => _EntityHistoryScreenState();
}

class _EntityHistoryScreenState extends State<EntityHistoryScreen> {
  final SpotifyApi _api = SpotifyApi();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  Timer? _debounce;
  bool _isSearching = false;
  String _lastQuery = '';
  List<_EntitySearchItem> _results = [];
  Map<String, RankingModel> _ratings = {};
  _SearchMode _searchMode = _SearchMode.artist;
  int _searchSeq = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    final q = query.trim();
    if (q.isEmpty) {
      setState(() {
        _results = [];
        _ratings = {};
        _lastQuery = '';
        _isSearching = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _lastQuery = q;
    });

    _debounce = Timer(const Duration(milliseconds: 420), () async {
      final seq = ++_searchSeq;

      List<_EntitySearchItem> items;
      if (_searchMode == _SearchMode.artist) {
        final artists = await _api.searchArtists(q, limit: 12);
        if (!mounted || _lastQuery != q) return;
        items = artists.map(_EntitySearchItem.fromArtist).toList();
      } else {
        final albums = await _api.searchAlbums(q, limit: 12);
        if (!mounted || _lastQuery != q) return;
        items = albums.map(_EntitySearchItem.fromAlbum).toList();
      }

      setState(() {
        _results = items;
        _isSearching = false;
      });

      // Enrich with Firestore ratings; failure is non-fatal.
      final ids = items.map((e) => e.id).toList();
      Map<String, RankingModel> ratings = {};
      try {
        ratings = await FirebaseService.getRankingsByIds(ids);
      } catch (_) {}
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _ratings = ratings;
      });
    });
  }

  void _toggleSearchMode() {
    setState(() {
      _searchMode = _searchMode == _SearchMode.artist
          ? _SearchMode.album
          : _SearchMode.artist;
      _results = [];
      _ratings = {};
      _isSearching = false;
    });
    final current = _searchController.text.trim();
    if (current.isNotEmpty) {
      _onSearchChanged(current);
    }
  }

  void _onItemTap(_EntitySearchItem item) {
    final isArtist = item.type == _EntityType.artist;

    if (isArtist) {
      EntityHistorySelectionStore.selectedArtistId = item.id;
      EntityHistorySelectionStore.selectedArtistName = item.title;
    } else {
      EntityHistorySelectionStore.selectedAlbumId = item.id;
      EntityHistorySelectionStore.selectedAlbumTitle = item.title;
    }

    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EntityProfileScreen(
          entityId: item.id,
          initialTitle: item.title,
          initialImageUrl: item.imageUrl,
          isArtist: isArtist,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_kBlue, _kPink],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            _buildHeader(context),
            _buildSearchBar(),
            Expanded(child: _buildResults()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 14,
        left: 20,
        right: 20,
        bottom: 10,
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              final goHome = widget.onBackToHome;
              if (goHome != null) {
                goHome();
                return;
              }
              if (Navigator.of(context).canPop()) {
                Navigator.of(context).pop();
              }
            },
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.15),
                border:
                    Border.all(color: Colors.white.withValues(alpha: 0.2), width: 0.8),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 16,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'ARTIST LEADERSHIP BOARD',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.8,
                ),
              ),
              Text(
                'search artists or albums to see their rank',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.55),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: Colors.white.withValues(alpha: 0.12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 0.8),
            ),
            child: TextField(
              controller: _searchController,
              focusNode: _focusNode,
              autofocus: true,
              onChanged: _onSearchChanged,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
              cursorColor: _kPink,
              decoration: InputDecoration(
                hintText: _searchMode == _SearchMode.artist
                    ? 'Search Spotify artists...'
                    : 'Search Spotify albums...',
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.35),
                  fontSize: 15,
                ),
                prefixIcon: _isSearching
                    ? Padding(
                        padding: const EdgeInsets.all(12),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white.withValues(alpha: 0.6),
                          ),
                        ),
                      )
                    : Icon(
                        Icons.search_rounded,
                        color: Colors.white.withValues(alpha: 0.5),
                        size: 20,
                      ),
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          color: Colors.white.withValues(alpha: 0.12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.24),
                            width: 0.8,
                          ),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(99),
                            onTap: _toggleSearchMode,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _searchMode == _SearchMode.artist
                                        ? Icons.person_rounded
                                        : Icons.album_rounded,
                                    color: Colors.white.withValues(alpha: 0.85),
                                    size: 13,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _searchMode == _SearchMode.artist
                                        ? 'Artist'
                                        : 'Album',
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.9),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_searchController.text.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                          child: Icon(
                            Icons.close_rounded,
                            color: Colors.white.withValues(alpha: 0.4),
                            size: 18,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResults() {
    if (_results.isEmpty && _lastQuery.isEmpty) {
      return Center(
        child: Text(
          'Start typing to search',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.35),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    if (_results.isEmpty && !_isSearching) {
      return Center(
        child: Text(
          'No results found',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.4),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      physics: const BouncingScrollPhysics(),
      itemCount: _results.length,
      itemBuilder: (context, i) {
        final item = _results[i];
        final ranking = _ratings[item.id];
        return _SearchResultRow(
          item: item,
          ranking: ranking,
          isLast: i == _results.length - 1,
          onTap: () => _onItemTap(item),
        );
      },
    );
  }
}

enum _EntityType { artist, album }

enum _SearchMode { artist, album }

class _EntitySearchItem {
  final String id;
  final String title;
  final String subtitle;
  final String? imageUrl;
  final _EntityType type;

  const _EntitySearchItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.type,
  });

  factory _EntitySearchItem.fromArtist(SpotifyArtistDetails artist) {
    return _EntitySearchItem(
      id: artist.id,
      title: artist.name,
      subtitle: 'Artist',
      imageUrl: artist.imageUrl,
      type: _EntityType.artist,
    );
  }

  factory _EntitySearchItem.fromAlbum(SpotifyAlbumDetails album) {
    return _EntitySearchItem(
      id: album.id,
      title: album.title,
      subtitle: album.artistName.isEmpty ? 'Album' : album.artistName,
      imageUrl: album.imageUrl,
      type: _EntityType.album,
    );
  }
}

// ── Search result row ─────────────────────────────────────────────────────────

class _SearchResultRow extends StatelessWidget {
  final _EntitySearchItem item;
  final RankingModel? ranking;
  final bool isLast;
  final VoidCallback onTap;

  const _SearchResultRow({
    required this.item,
    required this.ranking,
    required this.isLast,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isArtist = item.type == _EntityType.artist;
    final imageUrl = item.imageUrl ?? '';
    final borderRadius = isArtist
        ? BorderRadius.circular(999)
        : BorderRadius.circular(8);
    final pointsLabel =
        ranking != null ? ranking!.points.round().toString() : '—';
    final rankLabel =
        ranking?.rank != null ? '#${ranking!.rank}' : '—';

    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: borderRadius,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                        width: 0.9,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: borderRadius,
                      child: imageUrl.isNotEmpty
                          ? NetImage(
                              imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  _placeholder(isArtist),
                            )
                          : _placeholder(isArtist),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        pointsLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        rankLabel,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!isLast)
          Divider(
            height: 1,
            thickness: 0.5,
            color: Colors.white.withValues(alpha: 0.1),
          ),
      ],
    );
  }

  Widget _placeholder(bool isArtist) {
    return Container(
      color: Colors.white.withValues(alpha: 0.10),
      child: Icon(
        isArtist ? Icons.person_rounded : Icons.album_rounded,
        color: Colors.white.withValues(alpha: 0.5),
        size: 22,
      ),
    );
  }
}
