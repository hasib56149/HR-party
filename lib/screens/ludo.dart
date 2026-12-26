import 'dart:async';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

typedef Ref = DocumentReference<Map<String, dynamic>>;
const _colors = [Color(0xFF1E88E5), Color(0xFFE53935), Color(0xFF2EAD4B), Color(0xFFF9B208)];
const _home = 57;
bool ludoSound = true;
final _sfx = {for (final n in ['dice', 'home', 'move']) n: AudioPlayer()};

Future<void> _playSfx(String n) async {
  try {
    await _sfx[n]?.stop();
    await _sfx[n]?.play(AssetSource('ludo/$n.mp3'),
        ctx: AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
  } catch (_) {}
}

Offset _rot(Offset o, int k, double size) {
  for (var i = 0; i < k; i++) { o = Offset(size - o.dy, o.dx); }
  return o;
}

final List<Offset> _track = [
  for (var k = 0; k < 4; k++)
    for (final c in const [Offset(6,13), Offset(6,12), Offset(6,11), Offset(6,10), Offset(6,9),
      Offset(5,8), Offset(4,8), Offset(3,8), Offset(2,8), Offset(1,8), Offset(0,8), Offset(0,7), Offset(0,6)])
      _rot(c, k, 14)
];
const _safe = [0, 8, 13, 21, 26, 34, 39, 47];
const _boost = [4, 17, 30, 43];
const _bonus = [10, 23, 36, 49];

Future<Map<String, dynamic>?> _pickMode(BuildContext context, bool quick, bool magic) => showDialog<Map<String, dynamic>>(
  context: context,
  builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
    Widget b(String t, bool on, VoidCallback f) => Expanded(child: Padding(
      padding: const EdgeInsets.all(5),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E9BF0), foregroundColor: Colors.white,
            side: BorderSide(color: on ? Colors.amber : Colors.transparent, width: 2.5)),
        onPressed: () => set(f), child: Text(on ? '✓ $t' : t))));
    return AlertDialog(
      backgroundColor: const Color(0xFF3A0C86),
      title: Row(children: [
        const Expanded(child: Text('🎲 LUDO\n2–4 players • Mode', style: TextStyle(color: Colors.white))),
        IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close, color: Colors.white)),
      ]),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [b('Classic', !quick, () => quick = false), b('Quick', quick, () => quick = true)]),
        Row(children: [b('Normal', !magic, () => magic = false), b('Magic', magic, () => magic = true)]),
        const SizedBox(height: 12),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, foregroundColor: Colors.red.shade900),
          onPressed: () => Navigator.pop(ctx, <String, dynamic>{'quick': quick, 'magic': magic}),
          child: const Text('Change')),
      ]));
  }));

/// মেনুর Ludo আইকন থেকে (শুধু মালিক/অ্যাডমিন)
Future<void> openLudo(BuildContext context, Ref room) async {
  final ref = room.collection('game').doc('ludo');
  final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
    content: const Text('Confirm to switch to Ludo room mode?', textAlign: TextAlign.center),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
    ]));
  if (ok != true || !context.mounted) return;
  if ((await ref.get()).data()?['on'] == true || !context.mounted) return;
  final m = await _pickMode(context, false, true);
  if (m == null) return;
  await ref.set({'on': true, 'phase': 'lobby', 'p': {}, 'seq': 0, ...m});
}

class LudoArea extends StatefulWidget {
  const LudoArea({super.key, required this.room, required this.data, required this.boss,
      required this.uid, required this.name, required this.pic});
  final Ref room;
  final Map<String, dynamic> data;
  final bool boss;
  final String uid, name, pic;
  @override
  State<LudoArea> createState() => _LudoState();
}

class _LudoState extends State<LudoArea> {
  Timer? _timer;
  int _left = 30, _seq = -1;
  bool _busy = false;
  Ref get _ref => widget.room.collection('game').doc('ludo');
  Map<String, dynamic> get g => widget.data;
  Map get _p => (g['p'] ?? {}) as Map;
  String? get _me {
    for (final e in _p.entries) { if (e.value['uid'] == widget.uid) return '${e.key}'; }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _sync();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (g['phase'] != 'play') return;
      setState(() => _left = max(0, _left - 1));
      // ৩০ সেকেন্ড শেষ: অন্য খেলোয়াড়ের কাছে দান যাবে
      if (_left == 0 && (_me != null || widget.boss)) {
        final seq = g['seq'];
        _tx((d) => d['seq'] == seq ? _pass(d) : null);
      }
    });
  }

  @override
  void didUpdateWidget(LudoArea old) { super.didUpdateWidget(old); _sync(); }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  void _sync() {
    if (g['seq'] == _seq) return;
    if (_seq >= 0 && ludoSound) _playSfx('${g['ev']}');
    _seq = (g['seq'] ?? 0) as int;
    _left = 30;
  }

  Future<void> _tx(Map<String, dynamic>? Function(Map<String, dynamic>) f) async {
    try {
      await FirebaseFirestore.instance.runTransaction((t) async {
        final d = (await t.get(_ref)).data();
        if (d == null || d['on'] != true) return;
        final u = f(d);
        if (u != null) t.update(_ref, {...u, 'seq': (d['seq'] ?? 0) + 1});
      });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ludo: সংযোগ/permission সমস্যা')));
    }
  }

  Map<String, dynamic> _pass(Map d) {
    var next = d['turn'] as int;
    for (var k = 1; k <= 4; k++) {
      final c = ((d['turn'] as int) + k) % 4;
      if ((d['p'] as Map).containsKey('$c') && !((d['rank'] ?? []) as List).contains(c)) {
        next = c;
        break;
      }
    }
    return {'turn': next, 'rolled': false, 'six': 0, 'ev': ''};
  }

  List<int> _movable(Map d, int c, int dice) {
    final t = List<int>.from(d['t']);
    return [for (var i = c * 4; i < c * 4 + 4; i++)
      if (t[i] < 0 ? (dice == 6 || d['quick'] == true) : t[i] + dice <= _home) i];
  }

  Future<void> _roll() async {
    if (_busy) return;
    _busy = true;
    HapticFeedback.mediumImpact();
    final n = Random().nextInt(6) + 1;
    await _tx((d) {
      final c = d['turn'] as int;
      if ('$c' != _me || d['rolled'] == true) return null;
      final six = n == 6 ? (d['six'] ?? 0) + 1 : 0;
      if (six >= 3 || _movable(d, c, n).isEmpty) return {..._pass(d), 'dice': n, 'ev': 'dice'};
      return {'dice': n, 'rolled': true, 'six': six, 'ev': 'dice'};
    });
    _busy = false;
  }

  Future<void> _move(int i) => _tx((d) {
    final c = d['turn'] as int, n = d['dice'] as int;
    if ('$c' != _me || d['rolled'] != true || !_movable(d, c, n).contains(i)) return null;
    final t = List<int>.from(d['t']);
    var to = t[i] < 0 ? 0 : t[i] + n;
    var again = n == 6;
    if (d['magic'] == true && to <= 51) {
      final a = (c * 13 + to) % 52;
      if (_boost.contains(a)) to = min(to + 4, _home);
      if (_bonus.contains(a)) again = true;
    }
    t[i] = to;
    if (to <= 51) {
      final a = (c * 13 + to) % 52;
      if (!_safe.contains(a)) {
        for (var j = 0; j < 16; j++) {
          if (j ~/ 4 != c && t[j] >= 0 && t[j] <= 51 && (j ~/ 4 * 13 + t[j]) % 52 == a) {
            t[j] = -1;
            again = true;
          }
        }
      }
    }
    if (to == _home) again = true;
    final done = t.sublist(c * 4, c * 4 + 4).where((v) => v == _home).length;
    final ev = to == _home ? 'home' : 'move';
    if (done >= (d['quick'] == true ? 2 : 4)) {
      final rank = List<int>.from(d['rank'] ?? [])..add(c);
      final rest = [0, 1, 2, 3].where((i) => (d['p'] as Map).containsKey('$i') && !rank.contains(i)).toList();
      if (rest.length <= 1) return {'t': t, 'rank': [...rank, ...rest], 'phase': 'over', 'ev': ev};
      return {'t': t, 'rank': rank, ..._pass({...d, 'rank': rank}), 'ev': ev};
    }
    return {'t': t, ...(again ? {'rolled': false} : _pass(d)), 'ev': ev};
  });

  void _join(int c) => _tx((d) {
    final p = Map<String, dynamic>.from(d['p']);
    if (d['phase'] != 'lobby' || p.containsKey('$c') || p.values.any((v) => v['uid'] == widget.uid)) return null;
    p['$c'] = {'uid': widget.uid, 'name': widget.name, 'pic': widget.pic};
    return {'p': p};
  });

  void _leave() => _tx((d) {
    final p = Map<String, dynamic>.from(d['p'])..remove(_me);
    return d['phase'] == 'lobby' ? {'p': p} : null;
  });

  void _start() => _tx((d) {
    final p = d['p'] as Map;
    if (d['phase'] != 'lobby' || p.length < 2) return null;
    final first = [0, 1, 2, 3].firstWhere((i) => p.containsKey('$i'));
    return {'phase': 'play', 'turn': first, 'rolled': false, 'dice': 1, 'six': 0, 'rank': [], 'ev': '',
      't': [for (var i = 0; i < 16; i++) d['quick'] == true && i % 4 == 0 ? 0 : -1]};
  });

  void _settings() => showModalBottomSheet(context: context, builder: (ctx) => StatefulBuilder(
    builder: (ctx, set) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      SwitchListTile(title: const Text('Game sound'), value: ludoSound,
          onChanged: (v) => set(() => ludoSound = v)),
      if (widget.boss && g['phase'] == 'lobby') ListTile(title: const Text('Change mode'), onTap: () async {
        Navigator.pop(ctx);
        final m = await _pickMode(context, g['quick'] == true, g['magic'] == true);
        if (m != null) await _ref.update(Map<String, Object?>.from(m));
      }),
    ]))));

  Widget _face(int c, double s) {
    final u = _p['$c'];
    final pic = '${u?['pic'] ?? ''}';
    return CircleAvatar(radius: s / 2, backgroundColor: _colors[c],
        backgroundImage: pic.isEmpty ? null : NetworkImage(pic),
        child: pic.isEmpty ? Icon(u == null ? Icons.person_add : Icons.person, color: Colors.white, size: s * .6) : null);
  }

  void _again() => _tx((d) => d['phase'] == 'over' ? {'phase': 'lobby', 'p': {}, 'rank': [], 'ev': ''} : null);

  Widget _result(double size) {
    final rank = List<int>.from(g['rank'] ?? []);
    Widget row(int i) {
      final c = rank[i], lost = i == rank.length - 1;
      return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
        Text(lost ? '❌' : const ['🥇', '🥈', '🥉'][i], style: const TextStyle(fontSize: 24)),
        const SizedBox(width: 10),
        _face(c, i == 0 ? 60 : 40),
        const SizedBox(width: 10),
        Expanded(child: Text('${_p['$c']?['name']}', overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: i == 0 ? 20 : 15, fontWeight: FontWeight.bold, color: Colors.white))),
        Text(lost ? 'হেরেছে' : 'Winner', style: TextStyle(color: lost ? Colors.redAccent : Colors.amber)),
      ]));
    }
    return Container(
      width: size, margin: const EdgeInsets.only(bottom: 6), padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xEE3A0C86), borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.amber, width: 2)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('🎉 Congratulations! 🎉',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.amber)),
        for (var i = 0; i < rank.length; i++) row(i),
      ]));
  }

  Widget _lobby() => Column(mainAxisSize: MainAxisSize.min, children: [
    const Text('🎲 LUDO', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: Colors.amber)),
    Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      for (final c in const [0, 2, 1, 3]) GestureDetector(onTap: () => _join(c), child: Column(children: [
        _face(c, 56),
        Text(_p['$c'] == null ? 'Join' : '${_p['$c']['name']} ✓', style: const TextStyle(fontSize: 12)),
      ])),
    ]),
    const SizedBox(height: 8),
    ListTile(dense: true, tileColor: const Color(0x995B1FB8),
      title: Text('Mode: ${g['quick'] == true ? 'Quick' : 'Classic'} • ${g['magic'] == true ? 'Magic' : 'Normal'}'),
      trailing: IconButton(onPressed: _settings, icon: const Icon(Icons.edit))),
    const SizedBox(height: 8),
    Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      FilledButton(onPressed: _me == null ? null : _leave, child: const Text('Leave')),
      if (widget.boss) FilledButton(onPressed: _p.length < 2 ? null : _start, child: const Text('Start')),
    ]),
  ]);

  Widget _board(double size) {
    final s = size / 15, t = List<int>.from(g['t']);
    final turn = g['turn'] as int;
    final mine = g['phase'] == 'play' && '$turn' == _me && g['rolled'] == true
        ? _movable(g, turn, g['dice']) : <int>[];
    final used = <Offset, int>{};
    Offset at(int i) {
      final c = i ~/ 4, v = t[i];
      if (v < 0) return _rot(Offset(i % 2 == 0 ? 2 : 4, i % 4 < 2 ? 11 : 13), c, 15);
      if (v == _home) return _rot(const Offset(7.5, 8.2), c, 15);
      final cell = v <= 51 ? _track[(c * 13 + v) % 52] : _rot(Offset(7, 13.0 - (v - 52)), c, 14);
      return cell + const Offset(.5, .5);
    }
    // চালা যায় এমন গুটি সবার উপরে থাকবে
    final order = List.generate(16, (i) => i)..sort((a, b) => (mine.contains(a) ? 1 : 0) - (mine.contains(b) ? 1 : 0));
    return SizedBox(width: size, height: size, child: Stack(children: [
      Positioned.fill(child: CustomPaint(painter: _Board(g['magic'] == true))),
      for (var c = 0; c < 4; c++) if (_p['$c'] != null)
        Positioned(left: _rot(const Offset(3, 9.7), c, 15).dx * s - s * .7,
            top: _rot(const Offset(3, 9.7), c, 15).dy * s - s * .7, child: _face(c, s * 1.4)),
      for (final i in order) if (_p.containsKey('${i ~/ 4}')) () {
        final o = at(i);
        final k = used.update(o, (v) => v + 1, ifAbsent: () => 0);
        return AnimatedPositioned(key: ValueKey(i), duration: const Duration(milliseconds: 300),
          left: o.dx * s - s * .45 + k * s * .14, top: o.dy * s - s * .45 - k * s * .14,
          child: GestureDetector(onTap: () => _move(i), child: Container(width: s * .9, height: s * .9,
            decoration: BoxDecoration(shape: BoxShape.circle, color: _colors[i ~/ 4],
              border: Border.all(color: mine.contains(i) ? Colors.black : Colors.white, width: mine.contains(i) ? 3 : 1.5)))));
      }(),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final size = min(MediaQuery.of(context).size.width - 16, MediaQuery.of(context).size.height * .42);
    final phase = g['phase'];
    final turn = (g['turn'] ?? 0) as int;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        IconButton(onPressed: _settings, icon: const Icon(Icons.music_note)),
        Expanded(child: Text(
          phase == 'play' ? '${_p['$turn']?['name']} এর দান • $_left s'
              : phase == 'over' ? 'ফলাফল' : '',
          textAlign: TextAlign.center, maxLines: 1, style: TextStyle(color: _colors[turn], fontWeight: FontWeight.bold))),
        if (phase == 'over') IconButton(onPressed: _again, icon: const Icon(Icons.close))
        else if (widget.boss) IconButton(onPressed: () => _ref.update({'on': false}), icon: const Icon(Icons.close)),
      ]),
      if (phase == 'lobby') _lobby() else if (phase == 'over') _result(size) else ...[
        _board(size),
        if (phase == 'play') FilledButton(
          onPressed: '$turn' == _me && g['rolled'] != true ? _roll : null,
          style: FilledButton.styleFrom(backgroundColor: _colors[turn], disabledBackgroundColor: const Color(0x66000000)),
          child: Text('${'⚀⚁⚂⚃⚄⚅'[(g['dice'] ?? 1) - 1]}  ${g['rolled'] == true ? 'গুটি চালুন' : 'Roll'}',
              style: const TextStyle(fontSize: 22, color: Colors.white))),
      ],
    ]);
  }
}

class _Board extends CustomPainter {
  _Board(this.magic);
  final bool magic;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 15;
    final line = Paint()..style = PaintingStyle.stroke..color = Colors.black26;
    void cell(Offset c, Color color) {
      final r = Rect.fromLTWH(c.dx * s, c.dy * s, s, s);
      canvas.drawRect(r, Paint()..color = color);
      canvas.drawRect(r, line);
    }
    void mark(Offset c, String m) {
      final p = TextPainter(text: TextSpan(text: m, style: TextStyle(fontSize: s * .65, color: Colors.black54)),
          textDirection: TextDirection.ltr)..layout();
      p.paint(canvas, c * s + Offset((s - p.width) / 2, (s - p.height) / 2));
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    for (var i = 0; i < 52; i++) {
      cell(_track[i], i % 13 == 0 ? _colors[i ~/ 13] : Colors.white);
      if (_safe.contains(i)) mark(_track[i], '★');
      if (magic && _boost.contains(i)) mark(_track[i], '⚡');
      if (magic && _bonus.contains(i)) mark(_track[i], '🎲');
    }
    for (var c = 0; c < 4; c++) {
      for (var j = 0; j < 5; j++) { cell(_rot(Offset(7, 13.0 - j), c, 14), _colors[c]); }
      final a = _rot(const Offset(0, 9), c, 15), b = _rot(const Offset(6, 15), c, 15);
      canvas.drawRect(Rect.fromPoints(a * s, b * s), Paint()..color = _colors[c]);
      final x = _rot(const Offset(6, 9), c, 15) * s, y = _rot(const Offset(9, 9), c, 15) * s;
      canvas.drawPath(Path()..moveTo(x.dx, x.dy)..lineTo(y.dx, y.dy)..lineTo(7.5 * s, 7.5 * s)..close(),
          Paint()..color = _colors[c]);
    }
  }
  @override
  bool shouldRepaint(_Board old) => old.magic != magic;
}
