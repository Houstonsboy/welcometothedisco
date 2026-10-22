import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:welcometothedisco/models/artist_versus_model.dart';
import 'package:welcometothedisco/models/users_model.dart';
import 'package:welcometothedisco/services/firebase_service.dart';
import 'package:welcometothedisco/services/spotify_service.dart';
import 'package:welcometothedisco/theme/app_theme.dart';
import 'package:welcometothedisco/versus/playable_album_cover.dart';
import 'package:welcometothedisco/widgets/spotify_playback_feedback.dart';
import 'package:welcometothedisco/widgets/once_builders.dart';
import 'package:welcometothedisco/widgets/net_image.dart';
import 'package:welcometothedisco/utils/user_message.dart';

const _kPurple       = AppTheme.gradientStart;
const _kPink         = AppTheme.gradientEnd;
const _kSuccessGreen = AppTheme.successGreen;
const _kSpotifyGreen = AppTheme.spotifyGreen;

// ─────────────────────────────────────────────────────────────────────────────
// Entry gate — resolves current user + loads the versus doc from Firestore
// ─────────────────────────────────────────────────────────────────────────────

/// Navigate here from the notification tap, passing only the [versusID].
///
/// ```dart
/// Navigator.of(context).push(MaterialPageRoute(
///   builder: (_) => CollaboratorBackroom(versusID: notification.versusID),
/// ));
/// ```
class CollaboratorAcceptGate extends StatelessWidget {
  final String versusID;
  const CollaboratorAcceptGate({super.key, required this.versusID});

  @override
  Widget build(BuildContext context) {
    return OnceFutureBuilder<_GateResult>(
      key: ValueKey(versusID),
      create: _load,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return _gradientScaffold(
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          );
        }
        final result = snap.data;
        if (result == null) {
          return _gradientScaffold(
            Center(
              child: Text(
                'Failed to load versus.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 14),
              ),
            ),
          );
        }
        if (result.errorMessage != null) {
          return _gradientScaffold(
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(
                  result.errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14),
                ),
              ),
            ),
          );
        }
        if (result.currentUser == null) {
          return _gradientScaffold(
            Center(
              child: Text(
                'Sign in to collaborate.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 14),
              ),
            ),
          );
        }
        if (result.versus == null) {
          return _gradientScaffold(
            Center(
              child: Text(
                'Versus not found.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 14),
              ),
            ),
          );
        }
        return CollaboratorAcceptScreen(
          versus:      result.versus!,
          currentUser: result.currentUser!,
        );
      },
    );
  }

  Future<_GateResult> _load() async {
    final results = await Future.wait([
      FirebaseService.getArtistVersusById(versusID),
      FirebaseService.getCurrentUser(),
    ]);
    final versus = results[0] as ArtistVersusModel?;
    final currentUser = results[1] as UserModel?;

    if (versus == null) {
      return _GateResult(versus: null, currentUser: currentUser, errorMessage: null);
    }
    if (currentUser == null) {
      return _GateResult(versus: null, currentUser: null, errorMessage: null);
    }

    final uid = currentUser.id;
    final invited = versus.collaboratorID?.trim() ?? '';
    final isAuthor = versus.authorID == uid;
    final isInvitedCollaborator = invited.isNotEmpty && invited == uid;

    // Allow opening from the playground edit button for either side owner.
    if (!isAuthor && !isInvitedCollaborator) {
      return _GateResult(
        versus: null,
        currentUser: currentUser,
        errorMessage: 'You do not have access to edit this versus.',
      );
    }

    return _GateResult(versus: versus, currentUser: currentUser, errorMessage: null);
  }

  Widget _gradientScaffold(Widget body) => Container(
    decoration: AppTheme.backgroundDecoration,
    child: Scaffold(backgroundColor: Colors.transparent, body: body),
  );
}

class _GateResult {
  final ArtistVersusModel? versus;
  final UserModel?         currentUser;
  final String?            errorMessage;
  _GateResult({this.versus, this.currentUser, this.errorMessage});
}

/// Public entry matching the file name — loads [versusID] from Firestore and
/// shows [CollaboratorAcceptScreen] for the invited collaborator.
class CollaboratorBackroom extends StatelessWidget {
  final String versusID;
  const CollaboratorBackroom({super.key, required this.versusID});

  @override
  Widget build(BuildContext context) =>
      CollaboratorAcceptGate(versusID: versusID);
}

// ─────────────────────────────────────────────────────────────────────────────
// Main screen
// ─────────────────────────────────────────────────────────────────────────────

class CollaboratorAcceptScreen extends StatefulWidget {
  final ArtistVersusModel versus;
  final UserModel         currentUser;

  const CollaboratorAcceptScreen({
    super.key,
    required this.versus,
    required this.currentUser,
  });

  @override
  State<CollaboratorAcceptScreen> createState() =>
      _CollaboratorAcceptScreenState();
}

class _CollaboratorAcceptScreenState extends State<CollaboratorAcceptScreen>
    with TickerProviderStateMixin {
  final SpotifyApi _api = SpotifyService.api;

  bool get _isAuthorEditor => widget.currentUser.id == widget.versus.authorID;
  bool get _isCollaboratorEditor =>
      widget.currentUser.id == (widget.versus.collaboratorID?.trim() ?? '');
  bool get _isKnownEditor => _isAuthorEditor || _isCollaboratorEditor;
  bool get _editableOnLeft => _isAuthorEditor;

  String get _readOnlyArtistId =>
      _isAuthorEditor ? widget.versus.artist2ID.trim() : widget.versus.artist1ID.trim();
  String get _readOnlyArtistName =>
      _isAuthorEditor ? widget.versus.artist2Name.trim() : widget.versus.artist1Name.trim();
  List<String> get _readOnlyTrackIds =>
      _isAuthorEditor ? widget.versus.artist2TrackIDs : widget.versus.artist1TrackIDs;

  String get _editableArtistId =>
      _isAuthorEditor ? widget.versus.artist1ID.trim() : widget.versus.artist2ID.trim();
  String get _editableArtistName =>
      _isAuthorEditor ? widget.versus.artist1Name.trim() : widget.versus.artist2Name.trim();
  List<String> get _editableTrackIds =>
      _isAuthorEditor ? widget.versus.artist1TrackIDs : widget.versus.artist2TrackIDs;

  /// Sole author (no invitee): both artists are theirs to edit.
  bool get _authorEditsBothSides =>
      _isAuthorEditor &&
      (widget.versus.collaboratorID?.trim() ?? '').isEmpty;

  /// Open = live for discovery/votes — keep artist IDs stable for rankings/polls.
  bool get _artistsLocked => widget.versus.isOpen;

  /// Playback / bomb: first column track list, then second (matches [PageView] when author).
  List<SpotifyTrack> get _pairFirstTracks =>
      _authorEditsBothSides ? _mySelectedTracks : _user1Tracks;
  List<SpotifyTrack> get _pairSecondTracks =>
      _authorEditsBothSides ? _soloSide2SelectedTracks : _mySelectedTracks;

  // ── User1 (author) — read-only ─────────────────────────────────────────────
  List<SpotifyTrack> _user1Tracks = [];
  String?            _user1ImageUrl;
  bool               _isLoadingUser1 = true;

  // ── User2 (current user / collaborator) ───────────────────────────────────
  // Artist selection
  SpotifyArtistDetails? _myArtist;
  String?               _myArtistImageUrl;

  // Artist search
  final TextEditingController _artistSearchCtrl = TextEditingController();
  final FocusNode             _artistSearchFocus = FocusNode();
  Timer?                      _artistDebounce;
  List<SpotifyArtistDetails>  _artistResults   = [];
  bool                        _isSearchingArtist = false;
  String                      _lastArtistQuery  = '';

  // Track selection
  List<SpotifyTrack>  _myTopTracks            = [];
  List<SpotifyTrack>  _myDiscographyTracks    = [];
  List<SpotifyTrack>  _mySelectedTracks       = [];
  bool                _isLoadingMyTracks      = false;
  bool                _isLoadingMyDiscography = false;

  // Track search
  final TextEditingController _trackSearchCtrl  = TextEditingController();
  final FocusNode             _trackSearchFocus  = FocusNode();
  Timer?                      _trackDebounce;
  List<SpotifyTrack>?         _trackSearchResults;
  bool                        _isSearchingTracks = false;
  String                      _trackFilterQuery  = '';

  // Solo author — second side (artist2 in Firestore)
  SpotifyArtistDetails? _soloSide2Artist;
  String?               _soloSide2ImageUrl;
  List<SpotifyTrack>    _soloSide2TopTracks           = [];
  List<SpotifyTrack>    _soloSide2DiscographyTracks   = [];
  List<SpotifyTrack>    _soloSide2SelectedTracks      = [];
  bool                  _isLoadingSide2Tracks         = false;
  bool                  _isLoadingSide2Discography    = false;

  final TextEditingController _trackSearchCtrlSide2 = TextEditingController();
  final FocusNode             _trackSearchFocusSide2 = FocusNode();
  Timer?                      _trackDebounceSide2;
  List<SpotifyTrack>?         _trackSearchResultsSide2;
  bool                        _isSearchingTracksSide2 = false;
  String                      _trackFilterQuerySide2  = '';

  // Comment
  final TextEditingController _commentCtrl = TextEditingController();
  static const int _maxCommentWords = 30;

  int get _commentWordCount {
    final t = _commentCtrl.text.trim();
    if (t.isEmpty) return 0;
    return t.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
  }

  // ── Submission ─────────────────────────────────────────────────────────────
  bool _isSubmitting = false;

  // ── Playback ───────────────────────────────────────────────────────────────
  int     _activeRound      = 0;
  int?    _playingRound;
  bool    _isPlayLoading    = false;
  bool    _isBombLoading    = false;
  StreamSubscription<NowPlaying?>? _nowPlayingSub;
  String? _advanceOnTrackId;
  String? _roundTrack2Id;
  bool    _roundTrack2Started = false;

  /// Single-track preview (tap cover on selected / read-only lists).
  String? _previewPlayingTrackId;
  String? _previewLoadingTrackId;
  StreamSubscription<NowPlaying?>? _previewNowPlayingSub;

  // ── Page / animation ───────────────────────────────────────────────────────
  late final PageController      _pageCtrl;
  late final AnimationController _shimmerCtrl;
  late final AnimationController _slideCtrl;
  late final Animation<double>   _slideAnim;
  int _currentPage = 0; // 0 = user1 (author), 1 = me (collaborator)

  @override
  void initState() {
    super.initState();

    _pageCtrl = PageController();

    _shimmerCtrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400),
    )..repeat();

    _slideCtrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380),
    );
    _slideAnim = CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic);

    _trackSearchCtrl.addListener(_onTrackFilterChanged);
    _trackSearchCtrlSide2.addListener(_onTrackFilterChangedSide2);
    _commentCtrl.addListener(() {
      if (mounted) {
        setState(() {});
        _saveDraft();
      }
    });

    if (_authorEditsBothSides) {
      unawaited(_loadSoloAuthorBothSides());
    } else {
      _loadUser1Tracks();
      unawaited(_restoreDraftOrPrefill());
    }
  }

  @override
  void dispose() {
    _nowPlayingSub?.cancel();
    _previewNowPlayingSub?.cancel();
    _artistDebounce?.cancel();
    _trackDebounce?.cancel();
    _trackDebounceSide2?.cancel();
    _artistSearchCtrl.dispose();
    _artistSearchFocus.dispose();
    _trackSearchCtrl.dispose();
    _trackSearchFocus.dispose();
    _trackSearchCtrlSide2.dispose();
    _trackSearchFocusSide2.dispose();
    _commentCtrl.dispose();
    _pageCtrl.dispose();
    _shimmerCtrl.dispose();
    _slideCtrl.dispose();
    super.dispose();
  }

  // ── Init helpers ────────────────────────────────────────────────────────────

  Future<void> _loadUser1Tracks() async {
    setState(() => _isLoadingUser1 = true);
    try {
      final roArtistId = _readOnlyArtistId;
      final results = await Future.wait([
        _api.getTracksByIds(_readOnlyTrackIds),
        if (roArtistId.isNotEmpty)
          _api.getArtistDetails(roArtistId)
        else
          Future.value(null),
      ]);
      if (!mounted) return;
      setState(() {
        _user1Tracks    = results[0] as List<SpotifyTrack>;
        _user1ImageUrl  = (results[1] as SpotifyArtistDetails?)?.imageUrl;
        _isLoadingUser1 = false;
      });
      _slideCtrl.forward(from: 0);
    } catch (e) {
      if (mounted) setState(() => _isLoadingUser1 = false);
    }
  }

  /// If the invite doc already has artist2 set (author pre-picked it),
  /// fetch Spotify details and auto-populate the collaborator slot.
  Future<void> _checkPrefilledArtist2() async {
    final id   = _editableArtistId;
    final name = _editableArtistName;
    final savedTrackIds = _editableTrackIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final existingComment = _isAuthorEditor
        ? (widget.versus.authorComment ?? '')
        : (widget.versus.collaboratorComment ?? '');
    _commentCtrl.text = existingComment.trim();
    if (id.isEmpty) return;
    try {
      final results = await Future.wait([
        _api.getArtistDetails(id),
        if (savedTrackIds.isNotEmpty)
          _api.getTracksByIds(savedTrackIds)
        else
          Future.value(<SpotifyTrack>[]),
      ]);
      final details = results[0] as SpotifyArtistDetails?;
      final preselectedTracks = results[1] as List<SpotifyTrack>;
      if (!mounted) return;
      setState(() {
        _myArtist       = SpotifyArtistDetails(
          id:       id,
          name:     name.isNotEmpty ? name : (details?.name ?? id),
          imageUrl: details?.imageUrl,
        );
        _myArtistImageUrl = details?.imageUrl;
        _mySelectedTracks = preselectedTracks;
      });
      _fetchMyTopTracks(id);
    } catch (_) {}
  }

  // ── Draft persistence ──────────────────────────────────────────────────────

  String get _draftKey =>
      'collab_draft_${widget.versus.id}_${widget.currentUser.id}';

  void _saveDraft() {
    // Only persist the collaborator's own side; author-both-sides is a
    // different (more complex) flow not covered here.
    if (_authorEditsBothSides || _isAuthorEditor) return;
    final artist = _myArtist;
    final payload = jsonEncode({
      'artistId':       artist?.id ?? '',
      'artistName':     artist?.name ?? '',
      'artistImageUrl': artist?.imageUrl,
      'trackIds':       _mySelectedTracks.map((t) => t.id).toList(),
      'comment':        _commentCtrl.text.trim(),
    });
    SharedPreferences.getInstance()
        .then((p) => p.setString(_draftKey, payload));
  }

  void _clearDraft() {
    SharedPreferences.getInstance().then((p) => p.remove(_draftKey));
  }

  /// Tries to restore a local draft first; falls back to Firestore-prefilled
  /// data (artist2 already saved on the versus doc).
  Future<void> _restoreDraftOrPrefill() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_draftKey);
      if (raw != null) {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        final artistId = json['artistId'] as String? ?? '';
        if (artistId.isNotEmpty) {
          final artistName     = json['artistName'] as String? ?? '';
          final artistImageUrl = json['artistImageUrl'] as String?;
          final trackIds       = (json['trackIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .where((e) => e.isNotEmpty)
              .toList() ?? [];
          final comment = json['comment'] as String? ?? '';

          final tracks = trackIds.isNotEmpty
              ? await _api.getTracksByIds(trackIds)
              : <SpotifyTrack>[];
          if (!mounted) return;
          setState(() {
            _myArtist         = SpotifyArtistDetails(
              id: artistId, name: artistName, imageUrl: artistImageUrl,
            );
            _myArtistImageUrl = artistImageUrl;
            _mySelectedTracks = tracks;
          });
          if (comment.isNotEmpty) _commentCtrl.text = comment;
          unawaited(_fetchMyTopTracks(artistId));
          return;
        }
      }
    } catch (e) {
      debugPrint('[CollaboratorBackroom] draft restore failed: $e');
    }
    // No draft (or empty/corrupt) — fall back to Firestore-prefilled data.
    await _checkPrefilledArtist2();
  }

  Future<void> _loadSoloAuthorBothSides() async {
    setState(() {
      _isLoadingUser1 = false;
      _user1Tracks = [];
      _user1ImageUrl = null;
    });
    final id1 = widget.versus.artist1ID.trim();
    final name1 = widget.versus.artist1Name.trim();
    final ids1 = widget.versus.artist1TrackIDs
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final id2 = widget.versus.artist2ID.trim();
    final name2 = widget.versus.artist2Name.trim();
    final ids2 = widget.versus.artist2TrackIDs
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    _commentCtrl.text = (widget.versus.authorComment ?? '').trim();

    try {
      final r = await Future.wait([
        id1.isNotEmpty ? _api.getArtistDetails(id1) : Future<SpotifyArtistDetails?>.value(null),
        id2.isNotEmpty ? _api.getArtistDetails(id2) : Future<SpotifyArtistDetails?>.value(null),
        ids1.isNotEmpty
            ? _api.getTracksByIds(ids1)
            : Future<List<SpotifyTrack>>.value([]),
        ids2.isNotEmpty
            ? _api.getTracksByIds(ids2)
            : Future<List<SpotifyTrack>>.value([]),
      ]);
      if (!mounted) return;
      final d1 = r[0] as SpotifyArtistDetails?;
      final d2 = r[1] as SpotifyArtistDetails?;
      final tracks1 = r[2] as List<SpotifyTrack>;
      final tracks2 = r[3] as List<SpotifyTrack>;
      setState(() {
        if (id1.isNotEmpty) {
          _myArtist = SpotifyArtistDetails(
            id: id1,
            name: name1.isNotEmpty ? name1 : (d1?.name ?? id1),
            imageUrl: d1?.imageUrl,
          );
          _myArtistImageUrl = d1?.imageUrl;
          _mySelectedTracks = tracks1;
        }
        if (id2.isNotEmpty) {
          _soloSide2Artist = SpotifyArtistDetails(
            id: id2,
            name: name2.isNotEmpty ? name2 : (d2?.name ?? id2),
            imageUrl: d2?.imageUrl,
          );
          _soloSide2ImageUrl = d2?.imageUrl;
          _soloSide2SelectedTracks = tracks2;
        }
      });
      if (id1.isNotEmpty) unawaited(_fetchMyTopTracks(id1));
      if (id2.isNotEmpty) unawaited(_fetchSide2TopTracks(id2));
      _slideCtrl.forward(from: 0);
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  Future<void> _fetchSide2TopTracks(String artistId) async {
    if (_isLoadingSide2Tracks) return;
    setState(() => _isLoadingSide2Tracks = true);
    try {
      final tracks = await _api.getArtistTopTracks(artistId);
      if (!mounted) return;
      setState(() => _soloSide2TopTracks = tracks);
      _slideCtrl.forward(from: 0);
      unawaited(_loadSide2Discography(artistId));
    } finally {
      if (mounted) setState(() => _isLoadingSide2Tracks = false);
    }
  }

  Future<void> _loadSide2Discography(String artistId) async {
    if (!mounted) return;
    setState(() => _isLoadingSide2Discography = true);
    try {
      final tracks = await _api.getArtistDiscographyTracks(artistId);
      if (!mounted) return;
      if (_soloSide2Artist?.id != artistId) return;
      setState(() => _soloSide2DiscographyTracks = tracks);
      _slideCtrl.forward(from: 0);
    } catch (e) {
      debugPrint('[CollaboratorBackroom] side2 discography load failed: $e');
    } finally {
      if (mounted) setState(() => _isLoadingSide2Discography = false);
    }
  }

  void _onTrackFilterChangedSide2() {
    final q = _trackSearchCtrlSide2.text.trim();
    if (q == _trackFilterQuerySide2) return;
    setState(() => _trackFilterQuerySide2 = q);
    _trackDebounceSide2?.cancel();
    if (q.isEmpty) {
      setState(() {
        _trackSearchResultsSide2 = null;
        _isSearchingTracksSide2 = false;
      });
      return;
    }
    setState(() => _isSearchingTracksSide2 = true);
    _trackDebounceSide2 = Timer(const Duration(milliseconds: 420), () async {
      final artist = _soloSide2Artist;
      if (artist == null || !mounted) return;
      final results = await _api.searchTracksByArtists(
        q,
        artist1Id: artist.id,
        artist1Name: artist.name,
        artist2Id: '',
        artist2Name: '',
        limitPerArtist: 20,
      );
      if (!mounted) return;
      setState(() {
        _trackSearchResultsSide2 = results[artist.id] ?? [];
        _isSearchingTracksSide2 = false;
      });
      _slideCtrl.forward(from: 0);
    });
  }

  void _toggleSide2Track(SpotifyTrack track) {
    setState(() {
      final idx = _soloSide2SelectedTracks.indexWhere((t) => t.id == track.id);
      if (idx >= 0) {
        _soloSide2SelectedTracks.removeAt(idx);
      } else {
        _soloSide2SelectedTracks.add(track);
      }
    });
  }

  void _removeSide2Track(String trackId) {
    setState(() =>
        _soloSide2SelectedTracks.removeWhere((t) => t.id == trackId));
  }

  void _reorderSide2SelectedTracks(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= _soloSide2SelectedTracks.length ||
        newIndex > _soloSide2SelectedTracks.length) {
      return;
    }
    setState(() {
      final item = _soloSide2SelectedTracks.removeAt(oldIndex);
      _soloSide2SelectedTracks.insert(newIndex, item);
    });
  }

  List<SpotifyTrack> get _side2VisibleTracks {
    if (_trackFilterQuerySide2.isNotEmpty &&
        _trackSearchResultsSide2 != null) {
      return _trackSearchResultsSide2!;
    }
    if (_soloSide2DiscographyTracks.isNotEmpty) return _soloSide2DiscographyTracks;
    return _soloSide2TopTracks;
  }

  // ── Artist search (user2) ──────────────────────────────────────────────────

  void _onArtistSearchChanged(String query) {
    if (_artistsLocked) {
      _artistDebounce?.cancel();
      if (query.trim().isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _artistSearchCtrl.clear();
          setState(() {
            _artistResults = [];
            _isSearchingArtist = false;
            _lastArtistQuery = '';
          });
        });
      }
      return;
    }
    _artistDebounce?.cancel();
    final q = query.trim();
    if (q == _lastArtistQuery) return;
    if (q.isEmpty) {
      setState(() { _artistResults = []; _isSearchingArtist = false; _lastArtistQuery = ''; });
      return;
    }
    setState(() => _isSearchingArtist = true);
    _artistDebounce = Timer(const Duration(milliseconds: 380), () async {
      _lastArtistQuery = q;
      final results = await _api.searchArtists(q, limit: 12);
      if (!mounted) return;
      setState(() { _artistResults = results; _isSearchingArtist = false; });
    });
  }

  void _selectMyArtist(SpotifyArtistDetails artist) {
    if (_artistsLocked) return;
    setState(() {
      _myArtist              = artist;
      _myArtistImageUrl      = artist.imageUrl;
      _myTopTracks           = [];
      _myDiscographyTracks   = [];
      _mySelectedTracks      = [];
      _trackSearchResults = null;
      _trackSearchCtrl.clear();
      _trackFilterQuery = '';
      _artistSearchCtrl.clear();
      _artistResults    = [];
      _isSearchingArtist = false;
      _lastArtistQuery  = '';
    });
    _fetchMyTopTracks(artist.id);
    _saveDraft();
  }

  void _clearMyArtist() {
    if (_artistsLocked) return;
    setState(() {
      _myArtist          = null;
      _myArtistImageUrl  = null;
      _myTopTracks       = [];
      _myDiscographyTracks = [];
      _mySelectedTracks  = [];
      _trackSearchResults = null;
      _trackFilterQuery  = '';
      _trackSearchCtrl.clear();
    });
    _saveDraft();
  }

  void _selectArtistFromSearch(SpotifyArtistDetails artist) {
    if (_artistsLocked) return;
    if (_authorEditsBothSides && _currentPage == 1) {
      setState(() {
        _soloSide2Artist              = artist;
        _soloSide2ImageUrl            = artist.imageUrl;
        _soloSide2TopTracks           = [];
        _soloSide2DiscographyTracks   = [];
        _soloSide2SelectedTracks      = [];
        _trackSearchResultsSide2 = null;
        _trackSearchCtrlSide2.clear();
        _trackFilterQuerySide2 = '';
        _artistSearchCtrl.clear();
        _artistResults = [];
        _isSearchingArtist = false;
        _lastArtistQuery = '';
      });
      _fetchSide2TopTracks(artist.id);
    } else {
      _selectMyArtist(artist);
    }
  }

  Future<void> _fetchMyTopTracks(String artistId) async {
    if (_isLoadingMyTracks) return;
    setState(() => _isLoadingMyTracks = true);
    try {
      final tracks = await _api.getArtistTopTracks(artistId);
      if (!mounted) return;
      setState(() { _myTopTracks = tracks; });
      _slideCtrl.forward(from: 0);
      unawaited(_loadMyDiscography(artistId));
    } finally {
      if (mounted) setState(() => _isLoadingMyTracks = false);
    }
  }

  Future<void> _loadMyDiscography(String artistId) async {
    if (!mounted) return;
    setState(() => _isLoadingMyDiscography = true);
    try {
      final tracks = await _api.getArtistDiscographyTracks(artistId);
      if (!mounted) return;
      if (_myArtist?.id != artistId) return;
      setState(() => _myDiscographyTracks = tracks);
      _slideCtrl.forward(from: 0);
    } catch (e) {
      debugPrint('[CollaboratorBackroom] my discography load failed: $e');
    } finally {
      if (mounted) setState(() => _isLoadingMyDiscography = false);
    }
  }

  // ── Track search (user2) ───────────────────────────────────────────────────

  void _onTrackFilterChanged() {
    final q = _trackSearchCtrl.text.trim();
    if (q == _trackFilterQuery) return;
    setState(() => _trackFilterQuery = q);
    _trackDebounce?.cancel();
    if (q.isEmpty) {
      setState(() { _trackSearchResults = null; _isSearchingTracks = false; });
      return;
    }
    setState(() => _isSearchingTracks = true);
    _trackDebounce = Timer(const Duration(milliseconds: 420), () async {
      final artist = _myArtist;
      if (artist == null || !mounted) return;
      final results = await _api.searchTracksByArtists(
        q,
        artist1Id: artist.id, artist1Name: artist.name,
        artist2Id: '', artist2Name: '',
        limitPerArtist: 20,
      );
      if (!mounted) return;
      setState(() {
        _trackSearchResults = results[artist.id] ?? [];
        _isSearchingTracks  = false;
      });
      _slideCtrl.forward(from: 0);
    });
  }

  void _toggleMyTrack(SpotifyTrack track) {
    setState(() {
      final idx = _mySelectedTracks.indexWhere((t) => t.id == track.id);
      if (idx >= 0) {
        _mySelectedTracks.removeAt(idx);
      } else {
        _mySelectedTracks.add(track);
      }
    });
    _saveDraft();
  }

  void _removeMyTrack(String trackId) {
    setState(() => _mySelectedTracks.removeWhere((t) => t.id == trackId));
    _saveDraft();
  }

  void _reorderMySelectedTracks(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= _mySelectedTracks.length ||
        newIndex > _mySelectedTracks.length) {
      return;
    }

    setState(() {
      final item = _mySelectedTracks.removeAt(oldIndex);
      _mySelectedTracks.insert(newIndex, item);
    });
    _saveDraft();
  }

  List<SpotifyTrack> get _myVisibleTracks {
    if (_trackFilterQuery.isNotEmpty && _trackSearchResults != null) {
      return _trackSearchResults!;
    }
    if (_myDiscographyTracks.isNotEmpty) return _myDiscographyTracks;
    return _myTopTracks;
  }

  // ── Playback ───────────────────────────────────────────────────────────────

  /// Play algorithm: at each round index, pick user1[i] and user2[i].
  /// If user2 has no track at index i, fall back to user1[i] again
  /// (so it still plays something for that round).
  String _spotifyUriFor(SpotifyTrack track) {
    final uri = track.uri.trim();
    if (uri.isNotEmpty) return uri;
    final id = track.id.trim();
    if (id.isNotEmpty) return 'spotify:track:$id';
    return '';
  }

  void _stopPreviewPlayback({bool clearUi = true}) {
    _previewNowPlayingSub?.cancel();
    _previewNowPlayingSub = null;
    if (clearUi && mounted) {
      setState(() {
        _previewPlayingTrackId = null;
        _previewLoadingTrackId = null;
      });
    }
  }

  void _startPreviewNowPlayingTracking() {
    _previewNowPlayingSub?.cancel();
    _previewNowPlayingSub = _api
        .pollNowPlaying(interval: const Duration(seconds: 2))
        .listen((np) {
      if (!mounted) return;
      final previewId = _previewPlayingTrackId;
      if (previewId == null) return;
      if (np == null ||
          !np.isPlaying ||
          (np.trackId != null && np.trackId != previewId)) {
        _stopPreviewPlayback();
      }
    });
  }

  void _showSpotifyPlaybackSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.black.withValues(alpha: 0.88),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  /// Tap album cover on a track row — play on Spotify, tap again to pause.
  Future<void> _toggleTrackPreview(SpotifyTrack track) async {
    final uri = _spotifyUriFor(track);
    if (track.id.isEmpty || uri.isEmpty) return;

    if (_previewPlayingTrackId == track.id) {
      setState(() => _previewLoadingTrackId = track.id);
      try {
        final paused = await _api.pause();
        if (!mounted) return;
        if (paused) {
          _stopPreviewPlayback();
        } else {
          _showSpotifyPlaybackSnack(
            'Could not pause — open Spotify on a device and try again.',
          );
        }
      } finally {
        if (mounted) setState(() => _previewLoadingTrackId = null);
      }
      return;
    }

    setState(() => _previewLoadingTrackId = track.id);
    try {
      final played = await _api.play(uri);
      if (!mounted) return;
      if (!played) {
        await showSpotifyPlaybackFailure(
          context,
          'Open Spotify on a phone, speaker, or desktop, then try again.',
        );
        return;
      }
      _nowPlayingSub?.cancel();
      _nowPlayingSub = null;
      _advanceOnTrackId = null;
      _roundTrack2Id = null;
      _roundTrack2Started = false;
      setState(() {
        _previewPlayingTrackId = track.id;
        _playingRound = null;
      });
      _startPreviewNowPlayingTracking();
    } catch (e) {
      debugPrint('[CollaboratorAcceptScreen] preview play error: $e');
      if (mounted) {
        _showSpotifyPlaybackSnack('Playback failed. Check Spotify is active.');
      }
    } finally {
      if (mounted) setState(() => _previewLoadingTrackId = null);
    }
  }

  Future<void> _handlePlay() async {
    if (_pairFirstTracks.isEmpty) return;
    final t1 = _pairFirstTracks.elementAtOrNull(_activeRound);
    if (t1 == null || t1.id.isEmpty) return;

    _stopPreviewPlayback();

    final t2 = _pairSecondTracks.elementAtOrNull(_activeRound);
    // If user2 has no track at this round, play t1 twice (back-to-back).
    final uri2 = (t2 != null && t2.id.isNotEmpty) ? t2.uri : t1.uri;
    final id2  = (t2 != null && t2.id.isNotEmpty) ? t2.id  : t1.id;

    setState(() => _isPlayLoading = true);
    try {
      final played = await _api.playRoundTracks(t1.uri, uri2);
      if (!played) return;
      _roundTrack2Id     = id2;
      _roundTrack2Started = false;
      _advanceOnTrackId  = id2;
      _startNowPlayingTracking();
      if (mounted) setState(() => _playingRound = _activeRound);
    } catch (e) {
      debugPrint('[CollaboratorAcceptScreen] _handlePlay error: $e');
    } finally {
      if (mounted) setState(() => _isPlayLoading = false);
    }
  }

  void _startNowPlayingTracking() {
    _nowPlayingSub?.cancel();
    _nowPlayingSub = _api
        .pollNowPlaying(interval: const Duration(seconds: 2))
        .listen((np) {
      final trackId = np?.trackId;
      if (!mounted || trackId == null || trackId.isEmpty) return;
      final rt2 = _roundTrack2Id;
      if (rt2 == null || _advanceOnTrackId == null) return;

      if (trackId == rt2) { _roundTrack2Started = true; return; }

      if (_roundTrack2Started && trackId != rt2) {
        final total = math.max(
            _pairFirstTracks.length, _pairSecondTracks.length);
        if (_activeRound < total - 1) {
          setState(() { _activeRound++; _playingRound = null; });
        } else {
          setState(() => _playingRound = null);
        }
        _advanceOnTrackId = null;
        _roundTrack2Id    = null;
        _roundTrack2Started = false;
      }
    });
  }

  Future<void> _handleBomb() async {
    if (_isBombLoading || _pairFirstTracks.isEmpty) return;
    final total =
        math.max(_pairFirstTracks.length, _pairSecondTracks.length);
    if (_activeRound >= total - 1) return;

    setState(() => _isBombLoading = true);
    try {
      for (int i = _activeRound + 1; i < total; i++) {
        final t1   = _pairFirstTracks.elementAtOrNull(i);
        final t2   = _pairSecondTracks.elementAtOrNull(i);
        if (t1 == null) break;
        final uri2 = (t2 != null && t2.id.isNotEmpty) ? t2.uri : t1.uri;
        final ok   = await _api.queueRoundTracks(t1.uri, uri2);
        if (!ok) { debugPrint('[CollaboratorAcceptScreen] bomb stopped at $i'); break; }
      }
    } catch (e) {
      debugPrint('[CollaboratorAcceptScreen] _handleBomb error: $e');
    } finally {
      if (mounted) setState(() => _isBombLoading = false);
    }
  }

  void _onTrackTapped(int roundIndex) {
    _nowPlayingSub?.cancel();
    _nowPlayingSub      = null;
    _advanceOnTrackId   = null;
    _roundTrack2Id      = null;
    _roundTrack2Started = false;
    setState(() { _activeRound = roundIndex; _playingRound = null; });
  }

  // ── Submission ─────────────────────────────────────────────────────────────

  /// Author side (artist1) track count — collaborator must match this.
  int get _authorSideTrackCount => _readOnlyTrackIds.length;

  bool get _canSubmit {
    if (!_isKnownEditor) return false;
    if (_authorEditsBothSides) {
      if (_myArtist == null || _soloSide2Artist == null) return false;
      if (_mySelectedTracks.isEmpty || _soloSide2SelectedTracks.isEmpty) {
        return false;
      }
      return _mySelectedTracks.length == _soloSide2SelectedTracks.length;
    }
    if (_myArtist == null) return false;
    if (_mySelectedTracks.isEmpty) return false;
    return _mySelectedTracks.length >= _authorSideTrackCount;
  }

  String? get _submitHint {
    if (!_isKnownEditor) return 'You do not have permission to edit this versus';
    if (_authorEditsBothSides) {
      if (_myArtist == null || _soloSide2Artist == null) {
        return 'Pick both artists';
      }
      final n1 = _mySelectedTracks.length;
      final n2 = _soloSide2SelectedTracks.length;
      if (n1 == 0 || n2 == 0) {
        return 'Select tracks on both sides';
      }
      if (n1 != n2) {
        final d = (n1 - n2).abs();
        return 'Both sides need the same number of tracks ($d off)';
      }
      return null;
    }
    if (_myArtist == null) return null;
    final need = _authorSideTrackCount;
    final have = _mySelectedTracks.length;
    if (need == 0) {
      return 'Other side has no tracks yet — you can continue with your side';
    }
    if (have == 0) {
      return 'Select $need track${need == 1 ? '' : 's'} to match their side';
    }
    if (have < need) {
      final n = need - have;
      return 'Select $n more track${n == 1 ? '' : 's'} to match their side';
    }
    if (have > need) {
      final n = have - need;
      return 'You have $n extra track${n == 1 ? '' : 's'} — submit to notify the other side';
    }
    return null;
  }

  String get _submitLabel {
    if (!_isKnownEditor) return 'NO EDIT PERMISSION';
    if (_authorEditsBothSides) {
      if (_myArtist == null || _soloSide2Artist == null) {
        return 'PICK BOTH ARTISTS';
      }
      if (_mySelectedTracks.isEmpty || _soloSide2SelectedTracks.isEmpty) {
        return 'SELECT TRACKS ON BOTH SIDES';
      }
      if (_mySelectedTracks.length != _soloSide2SelectedTracks.length) {
        return 'MATCH TRACK COUNTS';
      }
      return 'CONFIRM & GO LIVE';
    }
    if (_myArtist == null) return 'PICK YOUR ARTIST FIRST';
    if (_mySelectedTracks.isEmpty) return 'SELECT YOUR TRACKS FIRST';
    if (_mySelectedTracks.length < _authorSideTrackCount) {
      return 'ADD MORE TRACKS';
    }
    if (_mySelectedTracks.length > _authorSideTrackCount) {
      return 'CONFIRM & NOTIFY';
    }
    return 'CONFIRM & GO LIVE';
  }

  String get _otherUsernameForNotice {
    if (_isAuthorEditor) {
      final collab = (widget.versus.collaborator?.username ??
              widget.versus.collaboratorUsername ??
              widget.versus.collaboratorID ??
              'collaborator')
          .trim();
      return collab.isEmpty ? 'collaborator' : collab;
    }
    final author =
        (widget.versus.author?.username ?? widget.versus.authorID).trim();
    return author.isEmpty ? 'author' : author;
  }

  Future<void> _showLongerTracksNoticeDialog() async {
    final target = _otherUsernameForNotice;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1B1430),
          title: const Text(
            'Track Count Notice',
            style: TextStyle(color: Colors.white),
          ),
          content: Text.rich(
            TextSpan(
              style: TextStyle(color: Colors.white.withValues(alpha: 0.9)),
              children: [
                const TextSpan(text: 'your tracks are longer than '),
                TextSpan(
                  text: target,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const TextSpan(text: ', we will notify '),
                TextSpan(
                  text: target,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const TextSpan(text: ' to add more tracks'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleSubmit() async {
    if (!_canSubmit || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final hasLongerTracks = _authorEditsBothSides
          ? false
          : _mySelectedTracks.length > _authorSideTrackCount;
      // When this succeeds with both artists and live status, [FirebaseService]
      // creates ranking stubs for both entities (see _ensureRankingStubsForVersusDocIfLive).
      await FirebaseService.acceptCollaborationInvite(
        versusID:       widget.versus.id,
        editedArtistID:      _myArtist!.id,
        editedArtistName:    _myArtist!.name,
        editedTrackIDs: _mySelectedTracks.map((t) => t.id).toList(),
        editedTracklist: _mySelectedTracks.map((t) => {
          'spotifyID':   t.id,
          'trackname':   t.name,
          'trackartist': t.artistName,
          'trackcover':  t.albumArtUrl ?? '',
        }).toList(),
        editedComment: _commentCtrl.text.trim().isEmpty
            ? null
            : _commentCtrl.text.trim(),
        editorUsername: widget.currentUser.username.trim(),
        editorAvatarPath: widget.currentUser.avatarPath.trim(),
        editedArtist2ID: _authorEditsBothSides ? _soloSide2Artist!.id : null,
        editedArtist2Name: _authorEditsBothSides ? _soloSide2Artist!.name : null,
        editedArtist2TrackIDs: _authorEditsBothSides
            ? _soloSide2SelectedTracks.map((t) => t.id).toList()
            : null,
        editedTracklist2: _authorEditsBothSides
            ? _soloSide2SelectedTracks.map((t) => {
                'spotifyID':   t.id,
                'trackname':   t.name,
                'trackartist': t.artistName,
                'trackcover':  t.albumArtUrl ?? '',
              }).toList()
            : null,
      );
      if (hasLongerTracks) {
        unawaited(FirebaseService.sendTracksNeededNotification(
          authorUID:    widget.versus.authorID,
          versusID:     widget.versus.id,
          artist1ID:    widget.versus.artist1ID,
          artist1Name:  widget.versus.artist1Name,
          artist2ID:    _myArtist!.id,
          artist2Name:  _myArtist!.name,
        ));
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(hasLongerTracks
              ? 'Saved. Your partner has been notified to add tracks.'
              : 'Versus is now live!'),
          backgroundColor: _kSuccessGreen.withValues(alpha: 0.92),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ));
        if (hasLongerTracks) {
          await _showLongerTracksNoticeDialog();
          if (!mounted) return;
        }
        _clearDraft();
        // Return versusId so the caller can refetch/refresh.
        Navigator.of(context).pop(widget.versus.id);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(userMessage(e, fallback: "Couldn't save the versus. Please try again.")),
          backgroundColor: Colors.red.withValues(alpha: 0.85),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // ── Page navigation ────────────────────────────────────────────────────────

  void _goToPage(int index) {
    if (_currentPage == index) return;
    setState(() => _currentPage = index);
    _pageCtrl.animateToPage(index,
        duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    _slideCtrl.forward(from: 0);
  }

  void _onPageChanged(int index) {
    if (_currentPage == index) return;
    setState(() => _currentPage = index);
    _slideCtrl.forward(from: 0);
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final showArtistOverlay = _artistSearchCtrl.text.trim().isNotEmpty ||
        _isSearchingArtist;
    final editablePageIndex = _editableOnLeft ? 0 : 1;
    final artistSearchOverlayVisible = _authorEditsBothSides
        ? (_currentPage == 0 || _currentPage == 1)
        : _currentPage == editablePageIndex;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [AppTheme.gradientStart, AppTheme.gradientEnd],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(children: [
          _buildHeader(context),
          _buildArtistSlots(),
          _buildPlaybackBar(),
          _buildSliderDots(),
          Expanded(
            child: Stack(children: [
              PageView(
                controller: _pageCtrl,
                onPageChanged: _onPageChanged,
                children: _authorEditsBothSides
                    ? [
                        _buildMyTrackList(),
                        _buildSoloSide2TrackList(),
                      ]
                    : _editableOnLeft
                        ? [
                            _buildMyTrackList(),
                            _buildUser1TrackList(),
                          ]
                        : [
                            _buildUser1TrackList(),
                            _buildMyTrackList(),
                          ],
              ),
              // Artist search overlay on top of editable page(s)
              if (showArtistOverlay &&
                  artistSearchOverlayVisible &&
                  !_artistsLocked)
                Positioned.fill(
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [AppTheme.gradientStart, AppTheme.gradientEnd],
                      ),
                    ),
                    child: _buildArtistSearchResults(),
                  ),
                ),
            ]),
          ),
          if (_authorEditsBothSides
              ? (_myArtist != null && _soloSide2Artist != null)
              : _myArtist != null)
            _buildSubmitBar(),
        ]),
      ),
    );
  }

  // ── Header ─────────────────────────────────────────────────────────────────

  Widget _buildHeader(BuildContext context) {
    final authorName = widget.versus.author?.username.trim() ?? widget.versus.authorID;

    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 14,
        left: 20, right: 20, bottom: 10,
      ),
      child: Row(children: [
        GestureDetector(
          onTap: () => Navigator.of(context).pop(),
          child: Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.15),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2), width: 0.8),
            ),
            child: const Icon(Icons.arrow_back_ios_new_rounded,
                color: Colors.white, size: 16),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('COLLAB INVITE', style: TextStyle(
                color: Colors.white, fontSize: 13,
                fontWeight: FontWeight.w900, letterSpacing: 3.5,
              )),
              Text(
                '@$authorName invited you to battle',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.55), fontSize: 11,
                  fontWeight: FontWeight.w500, letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
        if (_myArtist != null &&
            (_authorEditsBothSides
                ? (_soloSide2Artist != null &&
                    (_mySelectedTracks.isNotEmpty ||
                        _soloSide2SelectedTracks.isNotEmpty))
                : (_authorSideTrackCount > 0 ||
                    _mySelectedTracks.isNotEmpty))) ...[
          const SizedBox(width: 8),
          _buildTrackCountBadge(),
        ],
        const SizedBox(width: 8),
        _buildMyChip(),
      ]),
    );
  }

  /// Host track count vs yours — mirrors artist lockeroom balance chip.
  Widget _buildTrackCountBadge() {
    final c1 = _authorEditsBothSides
        ? _mySelectedTracks.length
        : _authorSideTrackCount;
    final c2 = _authorEditsBothSides
        ? _soloSide2SelectedTracks.length
        : _mySelectedTracks.length;
    final balanced = c1 == c2 && c1 > 0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        color: balanced
            ? Colors.white.withValues(alpha: 0.15)
            : Colors.orange.withValues(alpha: 0.2),
        border: Border.all(
          color: balanced
              ? Colors.white.withValues(alpha: 0.3)
              : Colors.orange.withValues(alpha: 0.5),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$c1',
            style: TextStyle(
              color: balanced ? Colors.white : _kPurple,
              fontSize: 12, fontWeight: FontWeight.w800,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('vs',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.5),
                fontSize: 10, fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '$c2',
            style: TextStyle(
              color: balanced ? Colors.white : _kPink,
              fontSize: 12, fontWeight: FontWeight.w800,
            ),
          ),
          if (balanced) ...[
            const SizedBox(width: 5),
            Icon(Icons.check_circle_rounded,
                color: Colors.white.withValues(alpha: 0.7), size: 13),
          ],
        ],
      ),
    );
  }

  Widget _buildMyChip() {
    final username = widget.currentUser.username.trim().isNotEmpty
        ? widget.currentUser.username.trim()
        : 'you';
    const size = 32.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [_kPurple.withValues(alpha: 0.40), _kPink.withValues(alpha: 0.40)],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 0.8),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: size, height: size,
              child: _resolveAvatar(widget.currentUser.avatarPath, size),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 100),
              child: Text(username,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // ── Artist slots (top strip) ───────────────────────────────────────────────

  Widget _buildArtistSlots() {
    final leftIsEditable = _editableOnLeft;
    final leftPageIndex = 0;
    final rightPageIndex = 1;

    if (_authorEditsBothSides) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Row(children: [
          Expanded(
            child: _SlotChip(
              artist: _myArtist != null
                  ? _SlotArtistData(
                      name: _myArtist!.name,
                      imageUrl: _myArtistImageUrl,
                    )
                  : null,
              label: 'ARTIST 1',
              accentColor: _kPink,
              isActive: _currentPage == leftPageIndex,
              trackCount: _mySelectedTracks.length,
              isReadOnly: _artistsLocked,
              onTap: () => _goToPage(leftPageIndex),
              onRemove: (_myArtist == null || _artistsLocked)
                  ? null
                  : _clearMyArtist,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text('VS', style: TextStyle(
              color: Colors.white.withValues(alpha: 0.6), fontSize: 13,
              fontWeight: FontWeight.w900, letterSpacing: 2,
            )),
          ),
          Expanded(
            child: _SlotChip(
              artist: _soloSide2Artist != null
                  ? _SlotArtistData(
                      name: _soloSide2Artist!.name,
                      imageUrl: _soloSide2ImageUrl,
                    )
                  : null,
              label: 'ARTIST 2',
              accentColor: _kPurple,
              isActive: _currentPage == rightPageIndex,
              trackCount: _soloSide2SelectedTracks.length,
              isReadOnly: _artistsLocked,
              onTap: () => _goToPage(rightPageIndex),
              onRemove: (_soloSide2Artist == null || _artistsLocked)
                  ? null
                  : () => setState(() {
                        _soloSide2Artist              = null;
                        _soloSide2ImageUrl            = null;
                        _soloSide2TopTracks           = [];
                        _soloSide2DiscographyTracks   = [];
                        _soloSide2SelectedTracks      = [];
                        _trackSearchResultsSide2 = null;
                        _trackFilterQuerySide2 = '';
                        _trackSearchCtrlSide2.clear();
                      }),
            ),
          ),
        ]),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(children: [
        // Left slot
        Expanded(
          child: leftIsEditable
              ? _SlotChip(
                  artist: _myArtist != null
                      ? _SlotArtistData(
                          name: _myArtist!.name,
                          imageUrl: _myArtistImageUrl,
                        )
                      : null,
                  label: 'YOUR ARTIST',
                  accentColor: _kPink,
                  isActive: _currentPage == leftPageIndex,
                  trackCount: _mySelectedTracks.length,
                  isReadOnly: _artistsLocked,
                  onTap: () => _goToPage(leftPageIndex),
                  onRemove: (_myArtist == null || _artistsLocked)
                      ? null
                      : () => setState(() {
                            _myArtist = null;
                            _myArtistImageUrl = null;
                            _myTopTracks = [];
                            _mySelectedTracks = [];
                            _trackSearchResults = null;
                            _trackFilterQuery = '';
                            _trackSearchCtrl.clear();
                          }),
                )
              : _SlotChip(
                  artist: _SlotArtistData(
                    name: _readOnlyArtistName.isNotEmpty
                        ? _readOnlyArtistName
                        : (_isAuthorEditor ? 'Other side' : widget.versus.artist1Name),
                    imageUrl: _user1ImageUrl,
                  ),
                  label: 'THEIR ARTIST',
                  accentColor: _kPurple,
                  isActive: _currentPage == leftPageIndex,
                  trackCount: _readOnlyTrackIds.length,
                  isReadOnly: true,
                  onTap: () => _goToPage(leftPageIndex),
                ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text('VS', style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6), fontSize: 13,
            fontWeight: FontWeight.w900, letterSpacing: 2,
          )),
        ),
        // Right slot
        Expanded(
          child: leftIsEditable
              ? _SlotChip(
                  artist: _SlotArtistData(
                    name: _readOnlyArtistName.isNotEmpty
                        ? _readOnlyArtistName
                        : (_isAuthorEditor ? 'Other side' : widget.versus.artist1Name),
                    imageUrl: _user1ImageUrl,
                  ),
                  label: 'THEIR ARTIST',
                  accentColor: _kPurple,
                  isActive: _currentPage == rightPageIndex,
                  trackCount: _readOnlyTrackIds.length,
                  isReadOnly: true,
                  onTap: () => _goToPage(rightPageIndex),
                )
              : _myArtist != null
                  ? _SlotChip(
                      artist: _SlotArtistData(
                        name: _myArtist!.name,
                        imageUrl: _myArtistImageUrl,
                      ),
                      label: 'YOUR ARTIST',
                      accentColor: _kPink,
                      isActive: _currentPage == rightPageIndex,
                      trackCount: _mySelectedTracks.length,
                      isReadOnly: _artistsLocked,
                      onTap: () => _goToPage(rightPageIndex),
                      onRemove: _artistsLocked
                          ? null
                          : () => setState(() {
                        _myArtist = null;
                        _myArtistImageUrl = null;
                        _myTopTracks = [];
                        _mySelectedTracks = [];
                        _trackSearchResults = null;
                        _trackFilterQuery = '';
                        _trackSearchCtrl.clear();
                      }),
                    )
                  : _SlotChip(
                      artist: null,
                      label: 'YOUR ARTIST',
                      accentColor: _kPink,
                      isActive: _currentPage == rightPageIndex,
                      trackCount: 0,
                      isReadOnly: _artistsLocked,
                      onTap: () => _goToPage(rightPageIndex),
                    ),
        ),
      ]),
    );
  }

  // ── Playback bar ───────────────────────────────────────────────────────────

  Widget _buildPlaybackBar() {
    final canPlay = _pairFirstTracks.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(children: [
        // Play
        GestureDetector(
          onTap: (!canPlay || _isPlayLoading) ? null : _handlePlay,
          child: Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _kSpotifyGreen.withValues(alpha: canPlay ? 0.25 : 0.10),
              border: Border.all(
                color: _kSpotifyGreen.withValues(alpha: canPlay ? 0.6 : 0.25),
                width: 1.2,
              ),
            ),
            child: _isPlayLoading
                ? const Padding(padding: EdgeInsets.all(10),
                    child: CircularProgressIndicator(color: _kSpotifyGreen, strokeWidth: 2))
                : Icon(Icons.play_arrow_rounded,
                    color: _kSpotifyGreen.withValues(alpha: canPlay ? 1 : 0.35), size: 24),
          ),
        ),
        const SizedBox(width: 10),
        // Round pill
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              color: _kSpotifyGreen.withValues(alpha: 0.2),
              border: Border.all(color: _kSpotifyGreen.withValues(alpha: 0.5), width: 0.8),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                width: 8, height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle, color: _kSpotifyGreen),
              ),
              const SizedBox(width: 8),
              Text('ROUND ${_activeRound + 1}', style: const TextStyle(
                color: Colors.white, fontSize: 12,
                fontWeight: FontWeight.w800, letterSpacing: 2,
              )),
              if (_playingRound != null) ...[
                const SizedBox(width: 10),
                Text('PLAY ${_playingRound! + 1}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.1,
                  ),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(width: 10),
        // Bomb
        GestureDetector(
          onTap: (!canPlay || _isBombLoading) ? null : _handleBomb,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              color: _kSpotifyGreen.withValues(alpha: canPlay ? 0.25 : 0.10),
              border: Border.all(
                color: _kSpotifyGreen.withValues(alpha: canPlay ? 0.6 : 0.25),
                width: 1.2,
              ),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_isBombLoading)
                const SizedBox(width: 12, height: 12,
                    child: CircularProgressIndicator(strokeWidth: 1.8, color: _kSpotifyGreen))
              else
                Text('BOMB', style: TextStyle(
                  color: _kSpotifyGreen.withValues(alpha: canPlay ? 1 : 0.35),
                  fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2,
                )),
              const SizedBox(width: 4),
              Icon(Icons.arrow_forward_rounded,
                  color: _kSpotifyGreen.withValues(alpha: canPlay ? 1 : 0.35), size: 16),
            ]),
          ),
        ),
      ]),
    );
  }

  // ── Slider dots ────────────────────────────────────────────────────────────

  Widget _buildSliderDots() {
    final leftPageIndex = 0;
    final rightPageIndex = 1;
    final leftDotColor =
        _authorEditsBothSides || _editableOnLeft ? _kPink : _kPurple;
    final rightDotColor =
        _authorEditsBothSides || _editableOnLeft ? _kPurple : _kPink;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        GestureDetector(
          onTap: () => _goToPage(leftPageIndex),
          child: _SwipeDot(
            isActive: _currentPage == leftPageIndex,
            color: leftDotColor,
          ),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: () => _goToPage(rightPageIndex),
          child: _SwipeDot(
            isActive: _currentPage == rightPageIndex,
            color: rightDotColor,
          ),
        ),
      ]),
    );
  }

  // ── Page 0: User1 track list (read-only) ───────────────────────────────────

  Widget _buildUser1TrackList() {
    if (_isLoadingUser1) {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        itemCount: 8,
        itemBuilder: (_, i) => _ShimmerTrackRow(
            shimmerController: _shimmerCtrl, accentColor: _kPurple),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      physics: const BouncingScrollPhysics(),
      children: [
        _buildTrackListHeader(
          name:     _readOnlyArtistName.isNotEmpty
              ? _readOnlyArtistName
              : (_isAuthorEditor ? 'Other side' : widget.versus.artist1Name),
          imageUrl: _user1ImageUrl,
          roleLabel: 'THEIR TRACKS',
          accentColor: _kPurple,
          alignRight: false,
        ),
        // Author comment strip (read-only)
        if ((_isAuthorEditor
                    ? widget.versus.collaboratorComment
                    : widget.versus.authorComment) !=
                null &&
            (_isAuthorEditor
                    ? widget.versus.collaboratorComment!
                    : widget.versus.authorComment!)
                .isNotEmpty)
          _buildReadOnlyCommentStrip(
            username: _isAuthorEditor
                ? ((widget.versus.collaborator?.username ??
                            widget.versus.collaboratorUsername ??
                            widget.versus.collaboratorID ??
                            'collaborator')
                        .trim())
                : (widget.versus.author?.username ?? widget.versus.authorID),
            avatarPath: _isAuthorEditor
                ? (widget.versus.collaborator?.avatarPath ??
                    widget.versus.collaboratorAvatar)
                : widget.versus.author?.avatarPath,
            comment: _isAuthorEditor
                ? widget.versus.collaboratorComment!
                : widget.versus.authorComment!,
            accentColor: _kPurple,
            roleLabel:  _isAuthorEditor ? 'collab' : 'author',
          ),
        const SizedBox(height: 10),
        if (_user1Tracks.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Center(child: Text('No tracks yet.',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.35), fontSize: 13))),
          )
        else
          ..._user1Tracks.asMap().entries.map((e) {
            final i     = e.key;
            final track = e.value;
            final isActive = i == _activeRound;
            final isPast   = i < _activeRound;
            final isLast   = i == _user1Tracks.length - 1;
            return AnimatedBuilder(
              animation: _slideAnim,
              builder: (_, child) => Transform.translate(
                offset: Offset(0,
                    20 * (1 - _slideAnim.value) * math.max(0, 1 - i * 0.06)),
                child: Opacity(opacity: _slideAnim.value.clamp(0.0, 1.0), child: child),
              ),
              child: _ReadOnlyTrackRow(
                track:      track,
                index:      i,
                accentColor: _kPurple,
                isActive:   isActive,
                isPast:     isPast,
                isLast:     isLast,
                onTap:      () => _onTrackTapped(i),
                onCoverTap: () => _toggleTrackPreview(track),
                isPreviewPlaying: _previewPlayingTrackId == track.id,
                isPreviewLoading: _previewLoadingTrackId == track.id,
              ),
            );
          }),
      ],
    );
  }

  // ── Page 1: My track list (interactive) ───────────────────────────────────

  Widget _buildMyTrackList() {
    // No artist yet — show search prompt
    if (_myArtist == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (!_artistsLocked) _buildMyArtistSearchBar(),
          const SizedBox(height: 24),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _artistsLocked
                      ? Icons.lock_outline_rounded
                      : Icons.person_search_rounded,
                  color: Colors.white.withValues(alpha: 0.25),
                  size: 44,
                ),
                const SizedBox(height: 10),
                Text(
                  _artistsLocked
                      ? 'This versus is live. Artists are locked — you can only change track lists.'
                      : 'Search for your artist above',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.4),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (_isLoadingMyTracks) {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        itemCount: 8,
        itemBuilder: (_, i) => _ShimmerTrackRow(
            shimmerController: _shimmerCtrl, accentColor: _kPink),
      );
    }

    final tracks       = _myVisibleTracks;
    final picked       = _mySelectedTracks;
    final isSearchMode = _trackFilterQuery.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      physics: const BouncingScrollPhysics(),
      children: [
        // Artist header + optional search-change chip
        _buildTrackListHeader(
          name:        _myArtist!.name,
          imageUrl:    _myArtistImageUrl,
          roleLabel:   _authorEditsBothSides ? 'SIDE 1' : 'YOUR TRACKS',
          accentColor: _kPink,
          alignRight:  !_editableOnLeft,
          trailing: _artistsLocked
              ? null
              : GestureDetector(
            onTap: _clearMyArtist,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                color: _kPink.withValues(alpha: 0.18),
                border: Border.all(color: _kPink.withValues(alpha: 0.40), width: 0.8),
              ),
              child: Text('change', style: TextStyle(
                color: _kPink.withValues(alpha: 0.9),
                fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 0.8,
              )),
            ),
          ),
        ),
        // Artist search bar (visible when no artist pre-filled — edge case)
        _buildMyArtistSearchBar(),
        const SizedBox(height: 4),
        // Track search bar
        _buildMyTrackSearchBar(),
        const SizedBox(height: 8),
        // My comment strip (editable)
        _buildEditableCommentStrip(),
        const SizedBox(height: 10),

        // Selected tracks section
        if (picked.isNotEmpty) ...[
          _buildSectionLabel(
            icon: Icons.playlist_add_check_rounded,
            label: 'SELECTED', count: picked.length, accentColor: _kPink,
          ),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: picked.length,
            onReorderItem: _reorderMySelectedTracks,
            itemBuilder: (context, i) {
              final track = picked[i];
              return _SelectedTrackTile(
                key: ValueKey('selected-${track.id}'),
                track: track,
                accentColor: _kPink,
                onCoverTap: () => _toggleTrackPreview(track),
                isPreviewPlaying: _previewPlayingTrackId == track.id,
                isPreviewLoading: _previewLoadingTrackId == track.id,
                onSelectRound: _authorEditsBothSides
                    ? () => _onTrackTapped(i)
                    : null,
                reorderHandle: ReorderableDragStartListener(
                  index: i,
                  child: Container(
                    width: 24,
                    height: 30,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(7),
                      color: _kPink.withValues(alpha: 0.16),
                      border: Border.all(
                        color: _kPink.withValues(alpha: 0.34),
                        width: 0.8,
                      ),
                    ),
                    child: const Icon(
                      Icons.drag_indicator_rounded,
                      color: Colors.white,
                      size: 15,
                    ),
                  ),
                ),
                onRemove: () => _removeMyTrack(track.id),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Container(
              height: 0.8,
              decoration: BoxDecoration(gradient: LinearGradient(colors: [
                _kPink.withValues(alpha: 0.0),
                _kPink.withValues(alpha: 0.4),
                _kPink.withValues(alpha: 0.0),
              ])),
            )),
          ]),
          const SizedBox(height: 10),
        ],

        // Discography / top tracks / search results
        if (tracks.isNotEmpty)
          _buildSectionLabel(
            icon: isSearchMode
                ? Icons.manage_search_rounded
                : (_myDiscographyTracks.isNotEmpty
                    ? Icons.library_music_rounded
                    : Icons.star_rounded),
            label: isSearchMode
                ? 'RESULTS'
                : (_myDiscographyTracks.isNotEmpty ? 'DISCOGRAPHY' : 'TOP TRACKS'),
            count: tracks.length, accentColor: _kPink,
            dimmed: picked.isNotEmpty,
          ),

        if (tracks.isEmpty && isSearchMode)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Center(child: Text('No tracks found for "${_myArtist!.name}"',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 13))),
          )
        else if (tracks.isEmpty && !isSearchMode && !_isLoadingMyTracks)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Center(child: Text('No top tracks available',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.35), fontSize: 13))),
          )
        else
          ...tracks.asMap().entries.map((entry) {
            final i     = entry.key;
            final track = entry.value;
            final alreadyPicked = picked.any((t) => t.id == track.id);
            return AnimatedBuilder(
              animation: _slideAnim,
              builder: (_, child) => Transform.translate(
                offset: Offset(0,
                    20 * (1 - _slideAnim.value) * math.max(0, 1 - i * 0.06)),
                child: Opacity(opacity: _slideAnim.value.clamp(0.0, 1.0), child: child),
              ),
              child: _SelectableTrackRow(
                track:        track,
                accentColor:  _kPink,
                isLast:       i == tracks.length - 1,
                dimmed:       alreadyPicked || picked.isNotEmpty,
                isSelected:   alreadyPicked,
                onAdd:        alreadyPicked
                    ? null
                    : () => _toggleMyTrack(track),
              ),
            );
          }),

        if (_isLoadingMyDiscography && !isSearchMode && _myDiscographyTracks.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Center(child: SizedBox(
              width: 18, height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: _kPink),
            )),
          ),
      ],
    );
  }

  Widget _buildSoloSide2TrackList() {
    if (_soloSide2Artist == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (!_artistsLocked) _buildSoloSide2ArtistSearchBar(),
          const SizedBox(height: 24),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _artistsLocked
                      ? Icons.lock_outline_rounded
                      : Icons.person_search_rounded,
                  color: Colors.white.withValues(alpha: 0.25),
                  size: 44,
                ),
                const SizedBox(height: 10),
                Text(
                  _artistsLocked
                      ? 'This versus is live. Artists are locked — you can only change track lists.'
                      : 'Search for the second artist above',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.4),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (_isLoadingSide2Tracks) {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        itemCount: 8,
        itemBuilder: (_, i) => _ShimmerTrackRow(
            shimmerController: _shimmerCtrl, accentColor: _kPurple),
      );
    }

    final tracks       = _side2VisibleTracks;
    final picked       = _soloSide2SelectedTracks;
    final isSearchMode = _trackFilterQuerySide2.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      physics: const BouncingScrollPhysics(),
      children: [
        _buildTrackListHeader(
          name: _soloSide2Artist!.name,
          imageUrl: _soloSide2ImageUrl,
          roleLabel: 'SIDE 2',
          accentColor: _kPurple,
          alignRight: true,
          trailing: _artistsLocked
              ? null
              : GestureDetector(
            onTap: () {
              setState(() {
                _soloSide2Artist              = null;
                _soloSide2ImageUrl            = null;
                _soloSide2TopTracks           = [];
                _soloSide2DiscographyTracks   = [];
                _soloSide2SelectedTracks      = [];
                _trackSearchResultsSide2      = null;
                _trackFilterQuerySide2        = '';
                _trackSearchCtrlSide2.clear();
              });
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                color: _kPurple.withValues(alpha: 0.18),
                border: Border.all(
                    color: _kPurple.withValues(alpha: 0.40), width: 0.8),
              ),
              child: Text(
                'change',
                style: TextStyle(
                  color: _kPurple.withValues(alpha: 0.9),
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
        ),
        _buildSoloSide2ArtistSearchBar(),
        const SizedBox(height: 4),
        _buildSide2TrackSearchBar(),
        const SizedBox(height: 10),

        if (picked.isNotEmpty) ...[
          _buildSectionLabel(
            icon: Icons.playlist_add_check_rounded,
            label: 'SELECTED',
            count: picked.length,
            accentColor: _kPurple,
          ),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: picked.length,
            onReorderItem: _reorderSide2SelectedTracks,
            itemBuilder: (context, i) {
              final track = picked[i];
              return _SelectedTrackTile(
                key: ValueKey('side2-selected-${track.id}'),
                track: track,
                accentColor: _kPurple,
                onCoverTap: () => _toggleTrackPreview(track),
                isPreviewPlaying: _previewPlayingTrackId == track.id,
                isPreviewLoading: _previewLoadingTrackId == track.id,
                onSelectRound: () => _onTrackTapped(i),
                reorderHandle: ReorderableDragStartListener(
                  index: i,
                  child: Container(
                    width: 24,
                    height: 30,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(7),
                      color: _kPurple.withValues(alpha: 0.16),
                      border: Border.all(
                        color: _kPurple.withValues(alpha: 0.34),
                        width: 0.8,
                      ),
                    ),
                    child: const Icon(
                      Icons.drag_indicator_rounded,
                      color: Colors.white,
                      size: 15,
                    ),
                  ),
                ),
                onRemove: () => _removeSide2Track(track.id),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Container(
                height: 0.8,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    _kPurple.withValues(alpha: 0.0),
                    _kPurple.withValues(alpha: 0.4),
                    _kPurple.withValues(alpha: 0.0),
                  ]),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 10),
        ],

        if (tracks.isNotEmpty)
          _buildSectionLabel(
            icon: isSearchMode
                ? Icons.manage_search_rounded
                : (_soloSide2DiscographyTracks.isNotEmpty
                    ? Icons.library_music_rounded
                    : Icons.star_rounded),
            label: isSearchMode
                ? 'RESULTS'
                : (_soloSide2DiscographyTracks.isNotEmpty ? 'DISCOGRAPHY' : 'TOP TRACKS'),
            count: tracks.length,
            accentColor: _kPurple,
            dimmed: picked.isNotEmpty,
          ),

        if (tracks.isEmpty && isSearchMode)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Center(
              child: Text(
                'No tracks found for "${_soloSide2Artist!.name}"',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.4), fontSize: 13),
              ),
            ),
          )
        else if (tracks.isEmpty && !isSearchMode && !_isLoadingSide2Tracks)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Center(
              child: Text(
                'No top tracks available',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35), fontSize: 13),
              ),
            ),
          )
        else
          ...tracks.asMap().entries.map((entry) {
            final i = entry.key;
            final track = entry.value;
            final alreadyPicked = picked.any((t) => t.id == track.id);
            return AnimatedBuilder(
              animation: _slideAnim,
              builder: (_, child) => Transform.translate(
                offset: Offset(0,
                    20 * (1 - _slideAnim.value) * math.max(0, 1 - i * 0.06)),
                child: Opacity(
                    opacity: _slideAnim.value.clamp(0.0, 1.0), child: child),
              ),
              child: _SelectableTrackRow(
                track: track,
                accentColor: _kPurple,
                isLast: i == tracks.length - 1,
                dimmed: alreadyPicked || picked.isNotEmpty,
                isSelected: alreadyPicked,
                onAdd: alreadyPicked
                    ? null
                    : () => _toggleSide2Track(track),
              ),
            );
          }),

        if (_isLoadingSide2Discography && !isSearchMode && _soloSide2DiscographyTracks.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Center(child: SizedBox(
              width: 18, height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: _kPurple),
            )),
          ),
      ],
    );
  }

  // ── Artist search results overlay ──────────────────────────────────────────

  Widget _buildArtistSearchResults() {
    if (_isSearchingArtist) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3, mainAxisSpacing: 16,
          crossAxisSpacing: 12, childAspectRatio: 0.78,
        ),
        itemCount: 6,
        itemBuilder: (_, __) => _ShimmerArtistCard(shimmerController: _shimmerCtrl),
      );
    }
    if (_artistResults.isEmpty && _lastArtistQuery.isNotEmpty) {
      return Center(child: Text('No artists found',
        style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 14)));
    }
    if (_artistResults.isEmpty) {
      return Center(child: Text('Start typing to search',
        style: TextStyle(color: Colors.white.withValues(alpha: 0.3), fontSize: 14)));
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3, mainAxisSpacing: 16,
        crossAxisSpacing: 12, childAspectRatio: 0.78,
      ),
      itemCount: _artistResults.length,
      itemBuilder: (context, i) {
        final artist = _artistResults[i];
        final side2Pick = _authorEditsBothSides && _currentPage == 1;
        final isSelected = side2Pick
            ? _soloSide2Artist?.id == artist.id
            : _myArtist?.id == artist.id;
        return _ArtistGridCard(
          artist: artist,
          isSelected: isSelected,
          accentColor: side2Pick ? _kPurple : _kPink,
          onTap: () => _selectArtistFromSearch(artist),
        );
      },
    );
  }

  // ── Sub-widgets ────────────────────────────────────────────────────────────

  Widget _buildMyArtistSearchBar() {
    // Hide once an artist is selected
    if (_myArtist != null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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
              controller: _artistSearchCtrl,
              focusNode: _artistSearchFocus,
              onChanged: _onArtistSearchChanged,
              autofocus: _myArtist == null,
              style: const TextStyle(
                  color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500),
              cursorColor: _kPink,
              decoration: InputDecoration(
                hintText: 'Search your artist...',
                hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35), fontSize: 15),
                prefixIcon: Icon(Icons.search_rounded,
                    color: Colors.white.withValues(alpha: 0.5), size: 20),
                suffixIcon: _artistSearchCtrl.text.isNotEmpty
                    ? GestureDetector(
                        onTap: () { _artistSearchCtrl.clear(); _onArtistSearchChanged(''); },
                        child: Icon(Icons.close_rounded,
                            color: Colors.white.withValues(alpha: 0.4), size: 18),
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSoloSide2ArtistSearchBar() {
    if (_artistsLocked) return const SizedBox.shrink();
    if (_soloSide2Artist != null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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
              controller: _artistSearchCtrl,
              focusNode: _artistSearchFocus,
              onChanged: _onArtistSearchChanged,
              autofocus: _soloSide2Artist == null && _myArtist != null,
              style: const TextStyle(
                  color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500),
              cursorColor: _kPurple,
              decoration: InputDecoration(
                hintText: 'Search second artist...',
                hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35), fontSize: 15),
                prefixIcon: Icon(Icons.search_rounded,
                    color: Colors.white.withValues(alpha: 0.5), size: 20),
                suffixIcon: _artistSearchCtrl.text.isNotEmpty
                    ? GestureDetector(
                        onTap: () {
                          _artistSearchCtrl.clear();
                          _onArtistSearchChanged('');
                        },
                        child: Icon(Icons.close_rounded,
                            color: Colors.white.withValues(alpha: 0.4), size: 18),
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMyTrackSearchBar() {
    final inSearchMode = _trackFilterQuery.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              color: inSearchMode
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.09),
              border: Border.all(
                color: inSearchMode
                    ? Colors.white.withValues(alpha: 0.28)
                    : Colors.white.withValues(alpha: 0.14),
                width: 0.8,
              ),
            ),
            child: TextField(
              controller: _trackSearchCtrl,
              focusNode: _trackSearchFocus,
              style: const TextStyle(
                  color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
              cursorColor: _kPink,
              decoration: InputDecoration(
                hintText: inSearchMode
                    ? 'Searching Spotify...'
                    : 'Search your artist\'s tracks...',
                hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.3), fontSize: 13),
                prefixIcon: _isSearchingTracks
                    ? Padding(
                        padding: const EdgeInsets.all(11),
                        child: SizedBox(width: 16, height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 1.8, color: Colors.white.withValues(alpha: 0.5))),
                      )
                    : Icon(
                        inSearchMode
                            ? Icons.manage_search_rounded
                            : Icons.queue_music_rounded,
                        color: Colors.white.withValues(alpha: 0.4), size: 18),
                suffixIcon: _trackFilterQuery.isNotEmpty
                    ? GestureDetector(
                        onTap: () { _trackSearchCtrl.clear(); _trackSearchFocus.unfocus(); },
                        child: Icon(Icons.close_rounded,
                            color: Colors.white.withValues(alpha: 0.35), size: 16),
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
                isDense: true,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSide2TrackSearchBar() {
    final inSearchMode = _trackFilterQuerySide2.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              color: inSearchMode
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.09),
              border: Border.all(
                color: inSearchMode
                    ? Colors.white.withValues(alpha: 0.28)
                    : Colors.white.withValues(alpha: 0.14),
                width: 0.8,
              ),
            ),
            child: TextField(
              controller: _trackSearchCtrlSide2,
              focusNode: _trackSearchFocusSide2,
              style: const TextStyle(
                  color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
              cursorColor: _kPurple,
              decoration: InputDecoration(
                hintText: inSearchMode
                    ? 'Searching Spotify...'
                    : 'Search this artist\'s tracks...',
                hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.3), fontSize: 13),
                prefixIcon: _isSearchingTracksSide2
                    ? Padding(
                        padding: const EdgeInsets.all(11),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: Colors.white.withValues(alpha: 0.5),
                          ),
                        ),
                      )
                    : Icon(
                        inSearchMode
                            ? Icons.manage_search_rounded
                            : Icons.queue_music_rounded,
                        color: Colors.white.withValues(alpha: 0.4),
                        size: 18,
                      ),
                suffixIcon: _trackFilterQuerySide2.isNotEmpty
                    ? GestureDetector(
                        onTap: () {
                          _trackSearchCtrlSide2.clear();
                          _trackSearchFocusSide2.unfocus();
                        },
                        child: Icon(Icons.close_rounded,
                            color: Colors.white.withValues(alpha: 0.35), size: 16),
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
                isDense: true,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditableCommentStrip() {
    final username = widget.currentUser.username.trim().isNotEmpty
        ? widget.currentUser.username.trim()
        : 'you';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: Colors.white.withValues(alpha: 0.06),
        border: Border.all(color: _kPink.withValues(alpha: 0.22), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _MiniAvatar(
              avatarPath: widget.currentUser.avatarPath,
              accentColor: _kPink, size: 24,
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: _kPink.withValues(alpha: 0.18),
              ),
              child: Text(_isAuthorEditor ? 'author' : 'collab', style: const TextStyle(
                color: _kPink, fontSize: 9, fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              )),
            ),
            const SizedBox(width: 6),
            Text(username, style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 11, fontWeight: FontWeight.w700,
            )),
            const SizedBox(width: 5),
            Expanded(
              child: TextField(
                controller: _commentCtrl,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 11, fontWeight: FontWeight.w400,
                ),
                minLines: 1, maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                cursorColor: _kPink,
                inputFormatters: [_MaxWordsInputFormatter(_maxCommentWords)],
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Your take on this side (max $_maxCommentWords words)…',
                  hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.38),
                    fontSize: 11, fontWeight: FontWeight.w400,
                  ),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(left: 32, top: 4),
            child: Text('$_commentWordCount / $_maxCommentWords words',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.32),
                fontSize: 10, fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReadOnlyCommentStrip({
    required String username,
    required String? avatarPath,
    required String comment,
    required Color accentColor,
    required String roleLabel,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: Colors.white.withValues(alpha: 0.06),
        border: Border.all(color: accentColor.withValues(alpha: 0.22), width: 0.8),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        _MiniAvatar(avatarPath: avatarPath, accentColor: accentColor, size: 22),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            color: accentColor.withValues(alpha: 0.18),
          ),
          child: Text(roleLabel, style: TextStyle(
            color: accentColor, fontSize: 9,
            fontWeight: FontWeight.w700, letterSpacing: 0.8,
          )),
        ),
        const SizedBox(width: 6),
        Text('@$username',
          style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 11, fontWeight: FontWeight.w700)),
        const SizedBox(width: 5),
        Expanded(child: Text(comment,
          maxLines: 2, overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: Colors.white.withValues(alpha: 0.5),
              fontSize: 11, fontWeight: FontWeight.w400))),
      ]),
    );
  }

  Widget _buildTrackListHeader({
    required String  name,
    required String? imageUrl,
    required String  roleLabel,
    required Color   accentColor,
    required bool    alignRight,
    Widget?          trailing,
  }) {
    final profile = Container(
      width: 32, height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: accentColor.withValues(alpha: 0.7), width: 1.5),
        boxShadow: [BoxShadow(color: accentColor.withValues(alpha: 0.3), blurRadius: 8)],
      ),
      child: ClipOval(
        child: imageUrl != null && imageUrl.isNotEmpty
            ? NetImage(imageUrl, fit: BoxFit.cover)
            : Container(color: accentColor.withValues(alpha: 0.3),
                child: const Icon(Icons.person_rounded, color: Colors.white, size: 16)),
      ),
    );

    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        color: accentColor.withValues(alpha: 0.2),
        border: Border.all(color: accentColor.withValues(alpha: 0.4), width: 0.8),
      ),
      child: Text(roleLabel, style: TextStyle(
        color: accentColor.withValues(alpha: 0.9),
        fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1.5,
      )),
    );

    final nameWidget = Flexible(
      child: Text(name,
        maxLines: 1, overflow: TextOverflow.ellipsis,
        textAlign: alignRight ? TextAlign.right : TextAlign.left,
        style: const TextStyle(color: Colors.white, fontSize: 13,
            fontWeight: FontWeight.w700, letterSpacing: 0.2)),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 14, top: 4),
      child: Row(
        mainAxisAlignment:
            alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: alignRight
            ? [
                badge,
                const SizedBox(width: 8),
                nameWidget,
                const SizedBox(width: 10),
                profile,
                if (trailing != null) ...[const SizedBox(width: 8), trailing],
              ]
            : [
                profile,
                const SizedBox(width: 10),
                nameWidget,
                const SizedBox(width: 8),
                badge,
                if (trailing != null) ...[const SizedBox(width: 8), trailing],
              ],
      ),
    );
  }

  Widget _buildSectionLabel({
    required IconData icon,
    required String label,
    required int count,
    required Color accentColor,
    bool dimmed = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 2),
      child: Row(children: [
        Icon(icon, size: 13, color: accentColor.withValues(alpha: dimmed ? 0.35 : 0.7)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(
          color: Colors.white.withValues(alpha: dimmed ? 0.3 : 0.5),
          fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 2,
        )),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            color: accentColor.withValues(alpha: dimmed ? 0.1 : 0.2),
          ),
          child: Text('$count', style: TextStyle(
            color: accentColor.withValues(alpha: dimmed ? 0.4 : 0.9),
            fontSize: 9, fontWeight: FontWeight.w800,
          )),
        ),
      ]),
    );
  }

  // ── Submit bar ─────────────────────────────────────────────────────────────

  Widget _buildSubmitBar() {
    final hint = _submitHint;
    final need = _authorEditsBothSides
        ? _soloSide2SelectedTracks.length
        : _authorSideTrackCount;
    final have = _mySelectedTracks.length;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: hint != null
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          need > 0 && have > 0 && have != need
                              ? Icons.balance_rounded
                              : Icons.info_outline_rounded,
                          color: Colors.white.withValues(alpha: 0.45),
                          size: 13,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            hint,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          GestureDetector(
            onTap: _canSubmit && !_isSubmitting ? _handleSubmit : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: _canSubmit
                    ? const LinearGradient(colors: [_kPurple, _kPink])
                    : null,
                color: _canSubmit ? null : Colors.white.withValues(alpha: 0.08),
                border: Border.all(
                  color: _canSubmit
                      ? Colors.transparent
                      : Colors.white.withValues(alpha: 0.12),
                  width: 0.8,
                ),
                boxShadow: _canSubmit
                    ? [BoxShadow(
                        color: _kPink.withValues(alpha: 0.35),
                        blurRadius: 18, offset: const Offset(0, 5))]
                    : [],
              ),
              child: Center(
                child: _isSubmitting
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(
                          _canSubmit
                              ? Icons.rocket_launch_rounded
                              : Icons.lock_outline_rounded,
                          color: _canSubmit
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.3),
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Text(_submitLabel, style: TextStyle(
                          color: _canSubmit
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.3),
                          fontSize: 13, fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                        )),
                      ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  Widget _resolveAvatar(String avatarPath, double size) {
    final p = avatarPath.trim();
    if (p.isEmpty) return _avatarFallback(size);
    if (p.startsWith('http://') || p.startsWith('https://')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size / 2),
        child: NetImage(p, width: size, height: size, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _avatarFallback(size)),
      );
    }
    final asset = p.startsWith('assets/') ? p : 'assets/images/$p';
    return ClipRRect(
      borderRadius: BorderRadius.circular(size / 2),
      child: Image.asset(asset, width: size, height: size, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _avatarFallback(size)),
    );
  }

  Widget _avatarFallback(double size) => ClipRRect(
    borderRadius: BorderRadius.circular(size / 2),
    child: Container(
      width: size, height: size, color: Colors.white.withValues(alpha: 0.2),
      child: Icon(Icons.person_rounded,
          color: Colors.white.withValues(alpha: 0.8), size: size * 0.55),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-widgets
// ─────────────────────────────────────────────────────────────────────────────

class _SlotArtistData {
  final String  name;
  final String? imageUrl;
  const _SlotArtistData({required this.name, this.imageUrl});
}

class _SlotChip extends StatelessWidget {
  final _SlotArtistData? artist;
  final String       label;
  final Color        accentColor;
  final bool         isActive;
  final int          trackCount;
  final bool         isReadOnly;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  const _SlotChip({
    required this.artist,
    required this.label,
    required this.accentColor,
    required this.isActive,
    required this.trackCount,
    required this.isReadOnly,
    required this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: artist != null
                  ? accentColor.withValues(alpha: isActive ? 0.30 : 0.18)
                  : Colors.white.withValues(alpha: 0.07),
              border: Border.all(
                color: artist != null
                    ? accentColor.withValues(alpha: isActive ? 0.8 : 0.45)
                    : Colors.white.withValues(alpha: 0.10),
                width: isActive ? 1.5 : 1.0,
              ),
            ),
            child: artist == null
                ? Row(children: [
                    Container(
                      width: 28, height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.15), width: 1)),
                      child: Icon(Icons.add_rounded,
                          color: Colors.white.withValues(alpha: 0.25), size: 14),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(label, style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.3), fontSize: 11,
                      fontWeight: FontWeight.w700, letterSpacing: 1.2,
                    ))),
                  ])
                : Row(children: [
                    Container(
                      width: 28, height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: accentColor, width: 1.5)),
                      child: ClipOval(
                        child: artist!.imageUrl != null &&
                                artist!.imageUrl!.isNotEmpty
                            ? NetImage(artist!.imageUrl!, fit: BoxFit.cover)
                            : Container(color: accentColor.withValues(alpha: 0.3),
                                child: const Icon(Icons.person_rounded,
                                    color: Colors.white, size: 14)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(artist!.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white,
                          fontSize: 12, fontWeight: FontWeight.w700))),
                    if (trackCount > 0) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          color: accentColor.withValues(alpha: 0.35),
                        ),
                        child: Text('$trackCount',
                          style: const TextStyle(color: Colors.white,
                              fontSize: 9, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 4),
                    ],
                    if (!isReadOnly && onRemove != null)
                      GestureDetector(
                        onTap: onRemove,
                        child: Icon(Icons.close_rounded,
                            color: Colors.white.withValues(alpha: 0.45), size: 14),
                      )
                    else if (isReadOnly)
                      Icon(Icons.lock_rounded,
                          color: accentColor.withValues(alpha: 0.55), size: 13),
                  ]),
          ),
        ),
      ),
    );
  }
}

/// Read-only track row for user1's side — shows active/past/locked state
/// and is tappable to set the active round. Album cover plays on Spotify.
class _ReadOnlyTrackRow extends StatelessWidget {
  final SpotifyTrack track;
  final int          index;
  final Color        accentColor;
  final bool         isActive, isPast, isLast;
  final VoidCallback onTap;
  final VoidCallback onCoverTap;
  final bool         isPreviewPlaying;
  final bool         isPreviewLoading;

  const _ReadOnlyTrackRow({
    required this.track,
    required this.index,
    required this.accentColor,
    required this.onTap,
    required this.onCoverTap,
    this.isActive = false,
    this.isPast   = false,
    this.isLast   = false,
    this.isPreviewPlaying = false,
    this.isPreviewLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final isLocked    = !isActive && !isPast;
    final textOpacity = isActive ? 1.0 : isPast ? 0.6 : 0.52;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(children: [
        Container(
          decoration: isActive
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: accentColor.withValues(alpha: 0.42),
                  border: Border.all(
                      color: accentColor.withValues(alpha: 0.65), width: 1.2))
              : null,
          padding: isActive
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 2)
              : EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(children: [
              SizedBox(
                width: 32,
                child: isPast
                    ? Icon(Icons.check_rounded,
                        size: 15, color: accentColor.withValues(alpha: 0.5))
                    : isLocked
                        ? Icon(Icons.lock_rounded,
                            size: 14, color: Colors.white.withValues(alpha: 0.45))
                        : Text('${index + 1}'.padLeft(2, '0'),
                            style: TextStyle(
                              color: isActive
                                  ? accentColor
                                  : Colors.white.withValues(alpha: 0.42),
                              fontSize: 12, fontWeight: FontWeight.w700,
                            )),
              ),
              const SizedBox(width: 8),
              if (track.albumArtUrl != null && track.albumArtUrl!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: PlayableAlbumCover(
                    imageUrl: track.albumArtUrl!,
                    size: 40,
                    borderRadius: 6,
                    accentColor: accentColor,
                    isPlaying: isPreviewPlaying,
                    isLoading: isPreviewLoading,
                    onTap: onCoverTap,
                  ),
                ),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(track.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: textOpacity),
                      fontSize: 14,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    )),
                  if (track.artistName.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(track.artistName,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: textOpacity * 0.6),
                          fontSize: 12, fontWeight: FontWeight.w400)),
                  ],
                ],
              )),
              if (isActive)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: accentColor.withValues(alpha: 0.55),
                  ),
                  child: const Text('NOW', style: TextStyle(
                    color: Colors.white, fontSize: 9,
                    fontWeight: FontWeight.w800, letterSpacing: 1.5,
                  )),
                ),
            ]),
          ),
        ),
        if (!isLast)
          Divider(height: 0, indent: 44, color: Colors.white.withValues(alpha: 0.06)),
      ]),
    );
  }
}

class _SelectedTrackTile extends StatelessWidget {
  final SpotifyTrack track;
  final Color        accentColor;
  final Widget       reorderHandle;
  final VoidCallback onRemove;
  final VoidCallback onCoverTap;
  final bool         isPreviewPlaying;
  final bool         isPreviewLoading;
  final VoidCallback? onSelectRound;

  const _SelectedTrackTile({
    super.key,
    required this.track,
    required this.accentColor,
    required this.reorderHandle,
    required this.onRemove,
    required this.onCoverTap,
    this.isPreviewPlaying = false,
    this.isPreviewLoading = false,
    this.onSelectRound,
  });

  @override
  Widget build(BuildContext context) {
    Widget title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(track.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1)),
        if (track.artistName.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(track.artistName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: accentColor.withValues(alpha: 0.8),
                  fontSize: 11,
                  fontWeight: FontWeight.w500)),
        ],
      ],
    );
    if (onSelectRound != null) {
      title = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onSelectRound,
        child: title,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: accentColor.withValues(alpha: 0.18),
              border: Border.all(color: accentColor.withValues(alpha: 0.45), width: 1.0),
              boxShadow: [BoxShadow(
                  color: accentColor.withValues(alpha: 0.15),
                  blurRadius: 10, offset: const Offset(0, 3))],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(children: [
                if (track.albumArtUrl != null && track.albumArtUrl!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: PlayableAlbumCover(
                      imageUrl: track.albumArtUrl!,
                      size: 38,
                      borderRadius: 6,
                      accentColor: accentColor,
                      isPlaying: isPreviewPlaying,
                      isLoading: isPreviewLoading,
                      onTap: onCoverTap,
                    ),
                  ),
                Expanded(child: title),
                const SizedBox(width: 6),
                reorderHandle,
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: onRemove,
                  child: Container(
                    width: 28, height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accentColor.withValues(alpha: 0.2),
                      border: Border.all(
                          color: accentColor.withValues(alpha: 0.35), width: 0.8),
                    ),
                    child: Icon(Icons.remove_rounded,
                        color: Colors.white.withValues(alpha: 0.8), size: 14),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectableTrackRow extends StatelessWidget {
  final SpotifyTrack  track;
  final Color         accentColor;
  final bool          isLast, dimmed, isSelected;
  final VoidCallback? onAdd;

  const _SelectableTrackRow({
    required this.track,
    required this.accentColor,
    this.isLast    = false,
    this.dimmed    = false,
    this.isSelected = false,
    this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: isSelected ? 0.35 : (dimmed ? 0.5 : 1.0),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            if (track.albumArtUrl != null && track.albumArtUrl!.isNotEmpty)
              Container(
                width: 46, height: 46,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  boxShadow: [BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2), blurRadius: 6)],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: NetImage(track.albumArtUrl!, fit: BoxFit.cover),
                ),
              ),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(track.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white, fontSize: 14,
                    fontWeight: FontWeight.w600, letterSpacing: -0.1,
                    decoration: isSelected ? TextDecoration.lineThrough : null,
                    decorationColor: Colors.white.withValues(alpha: 0.4),
                  )),
                if (track.artistName.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(track.artistName,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.45),
                        fontSize: 12, fontWeight: FontWeight.w400)),
                ],
              ],
            )),
            const SizedBox(width: 8),
            if (!isSelected)
              GestureDetector(
                onTap: onAdd,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 30, height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accentColor.withValues(alpha: 0.22),
                    border: Border.all(
                        color: accentColor.withValues(alpha: 0.55), width: 1.0),
                    boxShadow: [BoxShadow(
                        color: accentColor.withValues(alpha: 0.2), blurRadius: 8)],
                  ),
                  child: Icon(Icons.add_rounded,
                      color: Colors.white.withValues(alpha: 0.9), size: 16),
                ),
              )
            else
              Container(
                width: 30, height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentColor.withValues(alpha: 0.15),
                  border: Border.all(
                      color: accentColor.withValues(alpha: 0.3), width: 0.8),
                ),
                child: Icon(Icons.check_rounded,
                    color: accentColor.withValues(alpha: 0.5), size: 14),
              ),
          ]),
        ),
        if (!isLast)
          Divider(height: 0, color: Colors.white.withValues(alpha: 0.06)),
      ]),
    );
  }
}

class _ArtistGridCard extends StatelessWidget {
  final SpotifyArtistDetails artist;
  final bool       isSelected;
  final Color      accentColor;
  final VoidCallback onTap;

  const _ArtistGridCard({
    required this.artist,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: LayoutBuilder(builder: (_, constraints) {
            final side = math.min(constraints.maxWidth, constraints.maxHeight);
            return Stack(alignment: Alignment.topRight, children: [
              SizedBox(width: side, height: side,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? accentColor.withValues(alpha: 0.8)
                          : Colors.white.withValues(alpha: 0.12),
                      width: isSelected ? 2.5 : 1,
                    ),
                    boxShadow: isSelected ? [BoxShadow(
                        color: accentColor.withValues(alpha: 0.45),
                        blurRadius: 18, spreadRadius: 2)] : [],
                  ),
                  child: ClipOval(
                    child: artist.imageUrl != null && artist.imageUrl!.isNotEmpty
                        ? NetImage(artist.imageUrl!, fit: BoxFit.cover)
                        : Container(
                            color: Colors.white.withValues(alpha: 0.08),
                            child: Icon(Icons.person_rounded,
                                size: side * 0.45,
                                color: Colors.white.withValues(alpha: 0.3))),
                  ),
                ),
              ),
              if (isSelected)
                Positioned(top: 0, right: 0,
                  child: Container(
                    width: 20, height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accentColor,
                      boxShadow: [BoxShadow(
                          color: accentColor.withValues(alpha: 0.6), blurRadius: 8)],
                    ),
                    child: const Center(child: Icon(Icons.check_rounded,
                        color: Colors.white, size: 11)),
                  ),
                ),
            ]);
          })),
          const SizedBox(height: 8),
          Text(artist.name,
            maxLines: 2, overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isSelected ? Colors.white : Colors.white.withValues(alpha: 0.8),
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              height: 1.3,
            )),
        ],
      ),
    );
  }
}

class _MiniAvatar extends StatelessWidget {
  final String? avatarPath;
  final Color   accentColor;
  final double  size;

  const _MiniAvatar({required this.accentColor, this.avatarPath, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: accentColor.withValues(alpha: 0.5), width: 1),
      ),
      child: ClipOval(child: _resolveChild()),
    );
  }

  Widget _resolveChild() {
    final p = avatarPath?.trim() ?? '';
    if (p.isEmpty) return _fallback();
    if (p.startsWith('http://') || p.startsWith('https://')) {
      return NetImage(p, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallback());
    }
    final asset = p.startsWith('assets/') ? p : 'assets/images/$p';
    return Image.asset(asset, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallback());
  }

  Widget _fallback() => Container(
    color: accentColor.withValues(alpha: 0.25),
    child: Icon(Icons.person_rounded,
        color: Colors.white.withValues(alpha: 0.7), size: size * 0.55),
  );
}

class _ShimmerTrackRow extends StatelessWidget {
  final AnimationController shimmerController;
  final Color               accentColor;

  const _ShimmerTrackRow({required this.shimmerController, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: shimmerController,
      builder: (_, __) {
        final s = shimmerController.value;
        LinearGradient shimmerGrad(double opacity) => LinearGradient(
          begin: Alignment(-1 + s * 2, 0), end: Alignment(s * 2, 0),
          colors: [
            Colors.white.withValues(alpha: opacity * 0.5),
            Colors.white.withValues(alpha: opacity),
            Colors.white.withValues(alpha: opacity * 0.5),
          ],
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Container(width: 46, height: 46, decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7), gradient: shimmerGrad(0.12))),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(height: 12, decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4), gradient: shimmerGrad(0.14))),
              const SizedBox(height: 5),
              Container(height: 9, width: 80, decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4), gradient: shimmerGrad(0.08))),
            ])),
            const SizedBox(width: 8),
            Container(width: 30, height: 30, decoration: BoxDecoration(
                shape: BoxShape.circle, gradient: shimmerGrad(0.10))),
          ]),
        );
      },
    );
  }
}

class _ShimmerArtistCard extends StatelessWidget {
  final AnimationController shimmerController;
  const _ShimmerArtistCard({required this.shimmerController});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: shimmerController,
      builder: (_, __) {
        final s = shimmerController.value;
        LinearGradient shimmerGrad() => LinearGradient(
          begin: Alignment(-1 + s * 2, 0), end: Alignment(s * 2, 0),
          colors: [Colors.white.withValues(alpha: 0.06),
            Colors.white.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0.06)],
        );
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Expanded(child: Center(child: AspectRatio(aspectRatio: 1,
            child: Container(decoration: BoxDecoration(
              shape: BoxShape.circle, gradient: shimmerGrad()))))),
          const SizedBox(height: 6),
          Container(height: 8, decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6), gradient: shimmerGrad())),
          const SizedBox(height: 4),
          Container(height: 8, width: 40, decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6), gradient: shimmerGrad())),
        ]);
      },
    );
  }
}

class _SwipeDot extends StatelessWidget {
  final bool  isActive;
  final Color color;
  const _SwipeDot({required this.isActive, required this.color});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      width: isActive ? 20 : 6, height: 6,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        color: isActive ? color : Colors.white.withValues(alpha: 0.3),
      ),
    );
  }
}

class _MaxWordsInputFormatter extends TextInputFormatter {
  final int maxWords;
  const _MaxWordsInputFormatter(this.maxWords);

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text  = newValue.text;
    if (text.isEmpty) return newValue;
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length <= maxWords) return newValue;
    final clamped = words.take(maxWords).join(' ');
    return TextEditingValue(
      text: clamped,
      selection: TextSelection.collapsed(offset: clamped.length),
    );
  }
}