import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:welcometothedisco/InboxedSongs.dart';
import 'package:welcometothedisco/models/inbox_versus_entry.dart';
import 'package:welcometothedisco/services/firebase_service.dart';
import 'package:welcometothedisco/services/spotify_auth.dart';
import 'package:welcometothedisco/services/spotify_api.dart';
import 'package:welcometothedisco/services/token_storage_service.dart';
import 'package:welcometothedisco/theme/app_theme.dart';
import 'package:welcometothedisco/widgets/show_more_button.dart';
import 'package:welcometothedisco/services/moderation_service.dart';

class Inbox extends StatefulWidget {
  /// null = all (album + artist by timestamp), 'album' | 'artist' = filter.
  final String? typeFilter;

  const Inbox({super.key, this.typeFilter});

  @override
  State<Inbox> createState() => _InboxState();
}

class _InboxState extends State<Inbox> with RouteAware, SingleTickerProviderStateMixin {
  final SpotifyApi _spotifyApi = SpotifyApi();
  final SpotifyAuth _spotifyAuth = SpotifyAuth();

  /// First page; the FutureBuilder shows loading/error states off it.
  Future<List<InboxVersusEntry>>? _versusFuture;
  /// Every entry loaded so far (first page plus any "Show more" pages).
  List<InboxVersusEntry> _entries = const [];
  InboxPage? _lastPage;
  bool _loadingMore = false;
  /// Bumped on each refresh, so a "Show more" page that lands after a refresh
  /// isn't appended to the fresh list.
  int _generation = 0;
  bool _isRefreshing = false;
  late final AnimationController _spinController;

  @override
  void initState() {
    super.initState();
    ModerationService.current.addListener(_onModerationChanged);
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _refresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Subscribe to the route so we know when we come back to this page.
    final route = ModalRoute.of(context);
    if (route is PageRoute) {
      inboxRouteObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    inboxRouteObserver.unsubscribe(this);
    ModerationService.current.removeListener(_onModerationChanged);
    _spinController.dispose();
    super.dispose();
  }

  // Called by RouteAware when a pushed route is popped and this page re-appears.
  @override
  void didPopNext() {
    _refresh();
  }

  @override
  void didUpdateWidget(covariant Inbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.typeFilter != widget.typeFilter) _refresh();
  }

  void _onModerationChanged() => setState(() {});

  // ── Token check + data load ────────────────────────────────────────────────
  void _refresh() {
    if (_isRefreshing) return;
    _generation++;
    final future = _loadWithTokenRefresh();
    future.whenComplete(() {
      if (mounted) {
        _spinController.stop();
        _spinController.reset();
        setState(() => _isRefreshing = false);
      }
    });
    _spinController.repeat();
    setState(() {
      _isRefreshing = true;
      _versusFuture = future;
    });
  }

  Future<List<InboxVersusEntry>> _loadWithTokenRefresh() async {
    final hasToken = await TokenStorageService.hasSpotifyTokens();
    if (!hasToken) {
      try {
        debugPrint('[Inbox] No Spotify token — attempting silent re-auth');
        await _spotifyAuth.login();
      } catch (e) {
        debugPrint('[Inbox] Silent re-auth failed: $e');
      }
    }

    await TokenStorageService.getAccessToken();

    try {
      final page = await FirebaseService.getInboxVersusPage(typeFilter: widget.typeFilter);
      await _enrich(page.entries);
      _lastPage = page;
      _entries = page.entries;
      return page.entries;
    } catch (e) {
      debugPrint('[Inbox] Failed to load versus list: $e');
      rethrow;
    }
  }

  Future<void> _loadMore() async {
    final last = _lastPage;
    if (_loadingMore || last == null || !last.hasMore) return;
    final generation = _generation;
    setState(() => _loadingMore = true);
    try {
      final page = await FirebaseService.getInboxVersusPage(
        typeFilter: widget.typeFilter,
        after: last,
      );
      await _enrich(page.entries);
      if (!mounted || generation != _generation) return;
      setState(() {
        _lastPage = page;
        _entries = [..._entries, ...page.entries];
      });
    } catch (e) {
      debugPrint('[Inbox] Failed to load more versus: $e');
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  /// Fills in Spotify titles/images that the versus docs don't already carry,
  /// and writes them back so later loads skip the API call.
  Future<void> _enrich(List<InboxVersusEntry> entries) async {
    // Enrich album entries with Spotify (titles, images).
    // Docs that already have both image URLs skip the API call entirely.
    final albumVersus =
        entries.where((e) => e.albumVersus != null).map((e) => e.albumVersus!).toList();
    if (albumVersus.isNotEmpty) {
      // Record which docs are missing images before enrichment so we can
      // write the fetched values back to Firestore (lazy one-time backfill).
      final needsBackfill = albumVersus
          .where((v) =>
              (v.album1ImageUrl?.isEmpty ?? true) ||
              (v.album2ImageUrl?.isEmpty ?? true))
          .toList();
      try {
        await _spotifyApi.enrichVersusList(albumVersus);
        // Persist newly-fetched images so future inbox loads are API-free.
        for (final v in needsBackfill) {
          if ((v.album1ImageUrl?.isNotEmpty ?? false) ||
              (v.album2ImageUrl?.isNotEmpty ?? false)) {
            unawaited(FirebaseService.backfillAlbumVersusImages(
              v.id,
              album1ImageUrl: v.album1ImageUrl,
              album1ArtistName: v.album1ArtistName,
              album2ImageUrl: v.album2ImageUrl,
              album2ArtistName: v.album2ArtistName,
            ));
          }
        }
      } catch (e) {
        debugPrint('[Inbox] Spotify album enrichment failed: $e');
      }
    }

    // Enrich artist entries with Spotify (artist profile images).
    final artistVersus =
        entries.where((e) => e.artistVersus != null).map((e) => e.artistVersus!).toList();
    if (artistVersus.isNotEmpty) {
      final needsBackfill = artistVersus
          .where((v) =>
              (v.artist1ImageUrl?.isEmpty ?? true) ||
              (v.artist2ImageUrl?.isEmpty ?? true))
          .toList();
      try {
        await _spotifyApi.enrichArtistVersusList(artistVersus);
        for (final v in needsBackfill) {
          if ((v.artist1ImageUrl?.isNotEmpty ?? false) ||
              (v.artist2ImageUrl?.isNotEmpty ?? false)) {
            unawaited(FirebaseService.backfillArtistVersusImages(
              v.id,
              artist1ImageUrl: v.artist1ImageUrl,
              artist2ImageUrl: v.artist2ImageUrl,
            ));
          }
        }
      } catch (e) {
        debugPrint('[Inbox] Spotify artist enrichment failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20.0),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20.0),
              gradient: AppTheme.glassPanelGradient(),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
                width: 0.8,
              ),
            ),
            child: Stack(
              children: [
                FutureBuilder<List<InboxVersusEntry>>(
              future: _versusFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 26),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Could not load versus right now.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: _refresh,
                          child: Text(
                            'Tap to retry',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 12,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final moderation = ModerationService.current.value;
                final entries = _entries
                    .where((e) => e.isEligibleForInboxDisplay)
                    .where((e) => !moderation.hidesVersus(e.versusId, e.participantUids))
                    .toList();
                final showMore = (_lastPage?.hasMore ?? false)
                    ? ShowMoreButton(onPressed: _loadingMore ? null : _loadMore)
                    : null;
                if (entries.isEmpty) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Text(
                          // A filtered page can be empty while older ones match.
                          showMore == null
                              ? 'No versus entries yet.'
                              : 'No versus entries in the latest batch.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (showMore != null) showMore,
                    ],
                  );
                }

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: entries.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 0,
                        indent: 16,
                        endIndent: 16,
                        color: Colors.white.withValues(alpha: 0.1),
                      ),
                      itemBuilder: (context, index) {
                        return InboxedSongs(entry: entries[index]);
                      },
                    ),
                    if (showMore != null) showMore,
                  ],
                );
              },
            ),
            // ── Manual refresh button ──────────────────────────────────────
            Positioned(
              top: 6,
              right: 8,
              child: _InboxRefreshButton(
                isRefreshing: _isRefreshing,
                spinController: _spinController,
                onTap: _refresh,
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

/// Small sleek refresh icon that spins while a reload is in progress.
class _InboxRefreshButton extends StatelessWidget {
  final bool isRefreshing;
  final AnimationController spinController;
  final VoidCallback onTap;

  const _InboxRefreshButton({
    required this.isRefreshing,
    required this.spinController,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isRefreshing ? null : onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: isRefreshing ? 0.06 : 0.10),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.18),
            width: 0.7,
          ),
        ),
        child: Center(
          child: RotationTransition(
            turns: spinController,
            child: Icon(
              Icons.refresh_rounded,
              size: 15,
              color: Colors.white.withValues(alpha: isRefreshing ? 0.45 : 0.70),
            ),
          ),
        ),
      ),
    );
  }
}

/// Global RouteObserver that Inbox subscribes to so it refreshes when
/// the user navigates back to the home screen from any pushed route.
final RouteObserver<PageRoute> inboxRouteObserver = RouteObserver<PageRoute>();
