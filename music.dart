import 'dart:async';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart' as yt;
import '../theme.dart';
import 'rooms.dart' show Voice;

class RoomSong {
  String title;
  final String source; // file path or YouTube video id
  RoomSong(this.title, this.source);
}

class _Video {
  final String id, key;
  final double start;
  final bool paused;
  _Video(this.id, this.key, this.start, this.paused);
}

/// Room music. Only the owner / admins can open the panel, everyone in the room hears it.
/// Files are mixed into the voice channel; YouTube is played by each phone's own player.
class RoomMusic {
  static final changed = ValueNotifier<int>(0);
  static final files = <RoomSong>[];
  static final videos = <RoomSong>[];
  static String mode = ''; // what THIS phone is playing for the room: '', 'file', 'yt'
  static int index = 0;
  static bool paused = false;
  static double volume = 60;
  static String problem = '';
  static String? room;

  static bool get active => mode.isNotEmpty;
  static List<RoomSong> get _list => mode == 'yt' ? videos : files;
  static RoomSong? get current => active && index < _list.length ? _list[index] : null;

  static StreamSubscription? _sub;
  static OverlayEntry? _box;
  static final _video = ValueNotifier<_Video?>(null);
  static String _hidden = '';
  static bool _hadDoc = false;

  static String get _uid => FirebaseAuth.instance.currentUser!.uid;
  static DocumentReference<Map<String, dynamic>> _doc(String id) =>
      FirebaseFirestore.instance.collection('rooms').doc(id).collection('music').doc('now');

  // notifying later is safe even when called while widgets are building
  static void _notify() => Future.microtask(() => changed.value++);

  /// every user in a room listens here
  static void watch(BuildContext context, String id) {
    if (room == id) return;
    leave();
    room = id;
    final overlay = Overlay.of(context, rootOverlay: true);
    _sub = _doc(id).snapshots().listen((d) {
      final m = d.data();
      if (m == null) {
        if (_hadDoc) _stopLocal(); // stopped by an admin
        _hadDoc = false;
        _closeBox();
        return;
      }
      _hadDoc = true;
      if (m['at'] == null) return; // wait for the server time
      if (active && m['by'] != _uid) _stopLocal(); // another admin took over
      final at = (m['at'] as Timestamp?)?.toDate();
      var age = at == null ? 0 : DateTime.now().difference(at).inSeconds;
      final key = '${m['videoId']}_${at?.millisecondsSinceEpoch ?? 0}';
      if (m['type'] != 'yt' || age > 3 * 3600) {
        _closeBox();
        return;
      }
      if (age < 5) age = 0;
      if (_hidden == key) return;
      final old = _video.value;
      // the local write first arrives without a server time, do not restart for it
      final same = old != null && old.key == key;
      _video.value = _Video('${m['videoId']}', key, same ? old.start : age.toDouble(), m['paused'] == true);
      if (_box == null) {
        _box = OverlayEntry(builder: (_) => const _YtBox());
        overlay.insert(_box!);
      }
    }, onError: (_) {});
  }

  static void _closeBox() {
    _box?.remove();
    _box = null;
    _video.value = null;
  }

  /// leaving the room: stop everything
  static void leave() {
    if (room == null) return;
    stop();
    _sub?.cancel();
    _sub = null;
    _closeBox();
    _hadDoc = false;
    _hidden = '';
    room = null;
  }

  static void _stopLocal() {
    if (mode == 'file') {
      Voice.engineJob((e) => e.stopAudioMixing());
      Voice.setDj(false);
    }
    mode = '';
    paused = false;
    _notify();
  }

  static void stop() {
    if (!active) return;
    _stopLocal();
    final id = room;
    if (id != null) _doc(id).delete().catchError((_) {});
  }

  static Future<void> _share(Map<String, dynamic> data) async {
    final id = room;
    if (id == null) return;
    try {
      await _doc(id).set({...data, 'by': _uid, 'at': FieldValue.serverTimestamp()});
    } catch (_) {
      problem = 'Could not share music (check Firebase rules)';
      _notify();
    }
  }

  static Future<void> playFile(int i) async {
    if (i < 0 || i >= files.length) return;
    if (!(await Permission.microphone.request()).isGranted) {
      problem = 'Allow microphone permission to share music';
      return _notify();
    }
    mode = 'file';
    index = i;
    paused = false;
    problem = '';
    final song = files[i];
    Voice.setDj(true);
    Voice.engineJob((e) async {
      await e.stopAudioMixing();
      await e.startAudioMixing(filePath: song.source, loopback: false, cycle: 1);
      await e.adjustAudioMixingVolume(volume.round());
    });
    _notify();
    await _share({'type': 'file', 'title': song.title});
  }

  static Future<void> playVideo(int i) async {
    if (i < 0 || i >= videos.length) return;
    if (mode == 'file') _stopLocal();
    mode = 'yt';
    index = i;
    paused = false;
    problem = '';
    _hidden = '';
    _notify();
    await _share({'type': 'yt', 'videoId': videos[i].source, 'title': videos[i].title, 'paused': false});
  }

  static void step(int by) {
    if (!active || _list.isEmpty) return;
    final i = (index + by) % _list.length;
    if (mode == 'file') {
      playFile(i);
    } else {
      playVideo(i);
    }
  }

  static void togglePause() {
    if (!active) return;
    paused = !paused;
    if (mode == 'file') {
      final p = paused;
      Voice.engineJob((e) => p ? e.pauseAudioMixing() : e.resumeAudioMixing());
    } else if (room != null) {
      _doc(room!).update({'paused': paused}).catchError((_) {});
    }
    _notify();
  }

  static void setVolume(double v) {
    volume = v;
    Voice.engineJob((e) => e.adjustAudioMixingVolume(v.round()));
    _notify();
  }

  /// called by the voice engine: go to the next file when one ends
  static void mixing(AudioMixingStateType state, AudioMixingReasonType reason) {
    if (mode != 'file') return;
    if (state == AudioMixingStateType.audioMixingStateStopped &&
        reason == AudioMixingReasonType.audioMixingReasonAllLoopsCompleted) {
      step(1);
    } else if (state == AudioMixingStateType.audioMixingStateFailed) {
      problem = 'This file cannot be played';
      _notify();
    }
  }

  static Future<void> addFiles() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: true);
      for (final f in r?.files ?? <PlatformFile>[]) {
        final path = f.path;
        if (path != null && !files.any((s) => s.source == path)) files.add(RoomSong(f.name, path));
      }
    } catch (_) {
      problem = 'Could not open your files';
    }
    _notify();
  }

  static void remove(List<RoomSong> list, int i) {
    final playing = (list == files && mode == 'file') || (list == videos && mode == 'yt');
    if (playing && i == index) stop();
    list.removeAt(i);
    if (playing && i < index) index--;
    _notify();
  }
}

/// small floating YouTube player, stays on top while the user uses other pages
class _YtBox extends StatefulWidget {
  const _YtBox();
  @override
  State<_YtBox> createState() => _YtBoxState();
}

class _YtBoxState extends State<_YtBox> {
  yt.YoutubePlayerController? _c;
  StreamSubscription? _sub;
  _Video? _now;
  String _ended = '';
  Offset _pos = const Offset(8, 90);

  @override
  void initState() {
    super.initState();
    RoomMusic._video.addListener(_apply);
    _apply();
  }

  void _apply() {
    final v = RoomMusic._video.value;
    if (v == null) return;
    final c = _c;
    if (c == null) {
      final n = yt.YoutubePlayerController.fromVideoId(
          videoId: v.id, autoPlay: true, startSeconds: v.start,
          params: const yt.YoutubePlayerParams(showFullscreenButton: false));
      _c = n;
      _sub = n.listen((value) {
        final title = value.metaData.title;
        final song = RoomMusic.mode == 'yt' ? RoomMusic.current : null;
        if (song != null && title.isNotEmpty && song.source == value.metaData.videoId && song.title != title) {
          song.title = title;
          RoomMusic._notify();
        }
        final key = _now?.key ?? '';
        if (value.playerState == yt.PlayerState.ended && _ended != key) {
          _ended = key;
          if (RoomMusic.mode == 'yt') RoomMusic.step(1);
        }
      });
      if (v.paused) n.pauseVideo();
    } else if (_now!.key != v.key) {
      c.loadVideoById(videoId: v.id, startSeconds: v.start);
    } else if (_now!.paused != v.paused) {
      v.paused ? c.pauseVideo() : c.playVideo();
    }
    _now = v;
  }

  @override
  void dispose() {
    RoomMusic._video.removeListener(_apply);
    _sub?.cancel();
    _c?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(left: _pos.dx, top: _pos.dy,
    child: Material(color: Colors.black, borderRadius: BorderRadius.circular(10), clipBehavior: Clip.antiAlias,
      child: SizedBox(width: 240, child: Column(mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => setState(() => _pos += d.delta),
          child: Row(children: [
            const SizedBox(width: 8),
            const Icon(Icons.open_with, size: 16, color: Colors.white54),
            const SizedBox(width: 6),
            const Expanded(child: Text('Room music', style: TextStyle(fontSize: 12, color: Colors.white))),
            IconButton(
              padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
              icon: const Icon(Icons.close, size: 18, color: Colors.white),
              onPressed: () {
                if (RoomMusic.mode == 'yt') {
                  RoomMusic.stop(); // the DJ stops it for everyone
                } else {
                  RoomMusic._hidden = _now?.key ?? ''; // a listener only hides it
                  RoomMusic._closeBox();
                }
              }),
          ])),
        if (_c != null) yt.YoutubePlayer(controller: _c!, aspectRatio: 16 / 9),
      ]))));
}

/// YouTube's own search page; tapping a video returns its id
class _YtSearch extends StatefulWidget {
  final String query;
  const _YtSearch(this.query);
  @override
  State<_YtSearch> createState() => _YtSearchState();
}

class _YtSearchState extends State<_YtSearch> {
  late final WebViewController _web;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(onUrlChange: (c) => _check(c.url ?? '')))
      ..loadRequest(Uri.https('m.youtube.com', '/results', {'search_query': widget.query}));
  }

  void _check(String url) {
    final m = RegExp(r'(?:[?&]v=|/shorts/|youtu\.be/)([A-Za-z0-9_-]{11})').firstMatch(url);
    if (m == null || _done || !mounted) return;
    _done = true;
    _web.loadRequest(Uri.parse('about:blank'));
    Navigator.pop(context, m.group(1));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tap a song to add it'), backgroundColor: C.bg1),
    body: WebViewWidget(controller: _web));
}

void openMusic(BuildContext context) => showModalBottomSheet(context: context, isScrollControlled: true,
    backgroundColor: const Color(0xF21B0648), builder: (_) => const _Panel());

class _Panel extends StatefulWidget {
  const _Panel();
  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _q.text.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    final id = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => _YtSearch(q)));
    if (id == null) return;
    var i = RoomMusic.videos.indexWhere((s) => s.source == id);
    if (i < 0) {
      RoomMusic.videos.add(RoomSong('$q (${RoomMusic.videos.length + 1})', id));
      i = RoomMusic.videos.length - 1;
    }
    if (RoomMusic.mode != 'yt') {
      await RoomMusic.playVideo(i);
    } else {
      RoomMusic._notify();
    }
  }

  Widget _songs(List<RoomSong> list, String mode, void Function(int) play, String empty) => list.isEmpty
      ? Center(child: Text(empty, textAlign: TextAlign.center))
      : ListView.builder(itemCount: list.length, itemBuilder: (_, i) {
          final on = RoomMusic.mode == mode && RoomMusic.index == i;
          return ListTile(dense: true,
            leading: on ? const Icon(Icons.equalizer, color: C.gold) : Text('${i + 1}'),
            title: Text(list[i].title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: on ? C.gold : Colors.white)),
            trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => RoomMusic.remove(list, i)),
            onTap: () => play(i));
        });

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
    child: SafeArea(child: SizedBox(height: MediaQuery.of(context).size.height * .65,
      child: DefaultTabController(length: 2, child: ValueListenableBuilder<int>(
        valueListenable: RoomMusic.changed,
        builder: (_, __, ___) => Column(children: [
          const TabBar(labelColor: C.gold, indicatorColor: C.gold, tabs: [Tab(text: 'My Files'), Tab(text: 'YouTube')]),
          if (RoomMusic.problem.isNotEmpty) Text(RoomMusic.problem, style: const TextStyle(color: Colors.redAccent)),
          Expanded(child: TabBarView(children: [
            Column(children: [
              TextButton.icon(onPressed: RoomMusic.addFiles, icon: const Icon(Icons.library_music),
                  label: const Text('Add songs from phone')),
              Expanded(child: _songs(RoomMusic.files, 'file', RoomMusic.playFile, 'No songs yet')),
            ]),
            Column(children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: TextField(
                controller: _q, textInputAction: TextInputAction.search, onSubmitted: (_) => _search(),
                decoration: InputDecoration(hintText: 'Search YouTube',
                    suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: _search)))),
              Expanded(child: _songs(RoomMusic.videos, 'yt', RoomMusic.playVideo, 'Search and tap a song to add it')),
            ]),
          ])),
          if (RoomMusic.active) ...[
            Text(RoomMusic.current?.title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: C.gold)),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(onPressed: () => RoomMusic.step(-1), icon: const Icon(Icons.skip_previous)),
              IconButton(onPressed: RoomMusic.togglePause, iconSize: 36,
                  icon: Icon(RoomMusic.paused ? Icons.play_circle : Icons.pause_circle)),
              IconButton(onPressed: () => RoomMusic.step(1), icon: const Icon(Icons.skip_next)),
              IconButton(onPressed: RoomMusic.stop, icon: const Icon(Icons.stop_circle, color: Colors.redAccent)),
            ]),
            if (RoomMusic.mode == 'file')
              Slider(min: 0, max: 100, value: RoomMusic.volume, activeColor: C.gold, onChanged: RoomMusic.setVolume),
          ],
        ]))))));
}
