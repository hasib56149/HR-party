import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import '../theme.dart';
import '../widgets.dart';

final _db = FirebaseFirestore.instance;
String get _uid => FirebaseAuth.instance.currentUser!.uid;
OverlayEntry? _bubble;
String? _keptRoom, _keptSeat;

void _say(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

ImageProvider _img(String? s) => (s == null || s.isEmpty)
    ? const AssetImage('assets/images/logo.png')
    : MemoryImage(base64Decode(s)) as ImageProvider;

Future<String?> _pickCover() async {
  final x = await ImagePicker().pickImage(
      source: ImageSource.gallery, maxWidth: 400, maxHeight: 400, imageQuality: 50);
  return x == null ? null : base64Encode(await x.readAsBytes());
}

Future<String?> _ask(BuildContext context, String title, String old) {
  final c = TextEditingController(text: old);
  return showDialog<String>(context: context, builder: (ctx) => AlertDialog(
    title: Text(title),
    content: TextField(controller: c, maxLength: 200),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
      TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
    ]));
}

Future<void> openMyRoom(BuildContext context) async {
  try {
    final d = await _db.collection('rooms').doc(_uid).get();
    if (!context.mounted) return;
    Navigator.push(context, MaterialPageRoute(
        builder: (_) => d.exists ? RoomPage(_uid) : const CreateRoomPage()));
  } catch (e) {
    if (context.mounted) _say(context, 'Could not open room');
  }
}

class CreateRoomPage extends StatefulWidget {
  const CreateRoomPage({super.key});
  @override
  State<CreateRoomPage> createState() => _CreateState();
}

class _CreateState extends State<CreateRoomPage> {
  final _name = TextEditingController(), _ann = TextEditingController();
  String _cover = '';
  bool _busy = false;

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) return _say(context, 'Enter room name');
    setState(() => _busy = true);
    try {
      await _db.collection('rooms').doc(_uid).set({
        'name': _name.text.trim(), 'ann': _ann.text.trim(), 'cover': _cover,
        'roomId': '${100000000 + Random().nextInt(900000000)}',
        'at': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => RoomPage(_uid)));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _say(context, 'Could not create room');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create Room'), backgroundColor: C.bg1),
    body: PartyBackground(child: ListView(padding: const EdgeInsets.all(20), children: [
      Center(child: GestureDetector(
        onTap: () async {
          final s = await _pickCover();
          if (s != null && mounted) setState(() => _cover = s);
        },
        child: CircleAvatar(radius: 60, backgroundImage: _img(_cover)))),
      const Center(child: Text('Add cover photo (optional)')),
      const SizedBox(height: 20),
      Field(label: 'Room name', c: _name, icon: Icons.home),
      Field(label: 'Announcement', c: _ann, icon: Icons.campaign),
      GoldButton(text: 'Create Room', onTap: _create, loading: _busy),
    ])),
  );
}

class RoomGrid extends StatelessWidget {
  const RoomGrid({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _db.collection('rooms').orderBy('at', descending: true).limit(30).snapshots(),
    builder: (context, s) {
      final docs = s.data?.docs ?? [];
      if (docs.isEmpty) return const Center(child: Text('No rooms yet. Tap + to create one'));
      return GridView.count(
        crossAxisCount: 2, shrinkWrap: true, mainAxisSpacing: 12, crossAxisSpacing: 12,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final d in docs)
            GestureDetector(
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => RoomPage(d.id))),
              child: Column(children: [
                Expanded(child: Container(decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: C.gold, width: 3),
                  image: DecorationImage(image: _img(d.data()['cover']), fit: BoxFit.cover)))),
                Text('${d.data()['name']}', overflow: TextOverflow.ellipsis),
              ])),
        ]);
    });
}

class RoomPage extends StatefulWidget {
  final String id;
  const RoomPage(this.id, {super.key});
  @override
  State<RoomPage> createState() => _RoomState();
}

class _RoomState extends State<RoomPage> {
  final _text = TextEditingController();
  late final _room = _db.collection('rooms').doc(widget.id);
  String _name = 'User';
  String? _mine;
  bool _keep = false, _open = false;
  bool get _owner => widget.id == _uid;

  @override
  void initState() {
    super.initState();
    _bubble?.remove();
    _bubble = null;
    if (_keptRoom != null && _keptRoom != widget.id && _keptSeat != null) {
      _db.collection('rooms').doc(_keptRoom).collection('seats').doc(_keptSeat).delete();
    }
    _open = _keptRoom == widget.id;
    _keptRoom = null;
    _db.collection('users').doc(_uid).get()
        .then((d) => _name = '${d.data()?['name'] ?? 'User'}');
  }

  @override
  void dispose() {
    if (!_keep && _mine != null) _room.collection('seats').doc(_mine).delete();
    _text.dispose();
    super.dispose();
  }

  void _minimize(String cover) {
    final nav = Navigator.of(context, rootNavigator: true);
    final overlay = Overlay.of(context, rootOverlay: true);
    final id = widget.id;
    _keep = true;
    _keptRoom = id;
    _keptSeat = _mine;
    _bubble = OverlayEntry(builder: (_) => Positioned(
      right: 14, bottom: 120,
      child: GestureDetector(
        onTap: () => nav.push(MaterialPageRoute(builder: (_) => RoomPage(id))),
        child: CircleAvatar(radius: 34, backgroundColor: C.gold,
          child: CircleAvatar(radius: 31, backgroundImage: _img(cover))))));
    overlay.insert(_bubble!);
    nav.pop();
  }

  void _power(String cover) => showModalBottomSheet(context: context, backgroundColor: C.bg2,
    builder: (ctx) => Padding(padding: const EdgeInsets.all(26), child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        for (final e in ['Keep', 'Leave'])
          Column(mainAxisSize: MainAxisSize.min, children: [
            IconButton(iconSize: 48, color: C.gold,
              icon: Icon(e == 'Keep' ? Icons.close_fullscreen : Icons.power_settings_new),
              onPressed: () {
                Navigator.pop(ctx);
                e == 'Keep' ? _minimize(cover) : Navigator.pop(context);
              }),
            Text(e),
          ]),
      ])));

  void _settings() => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(
    appBar: AppBar(title: const Text('Room setting'), backgroundColor: C.bg1),
    body: PartyBackground(child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _room.snapshots(),
      builder: (context, s) {
        final r = s.data?.data() ?? {};
        Widget row(String t, String v, VoidCallback f) => Card(color: C.card, child: ListTile(
            title: Text(t),
            trailing: SizedBox(width: 130, child: Text('$v  >',
                textAlign: TextAlign.right, overflow: TextOverflow.ellipsis)),
            onTap: f));
        Widget edit(String t, String k) => row(t, '${r[k] ?? ''}', () async {
              final v = await _ask(context, t, '${r[k] ?? ''}');
              if (v != null && (k != 'name' || v.isNotEmpty)) await _room.update({k: v});
            });
        return ListView(padding: const EdgeInsets.all(14), children: [
          row('Room Cover', 'Modify', () async {
            final c = await _pickCover();
            if (c != null) await _room.update({'cover': c});
          }),
          edit('Room name', 'name'),
          edit('Announcement', 'ann'),
          edit('Welcome Message', 'welcome'),
          edit('Room Password', 'pass'),
          row('Number of Mic Seats', '${r['seats'] ?? 8}', () async {
            final v = int.tryParse(
                await _ask(context, 'Seats (8 - 30)', '${r['seats'] ?? 8}') ?? '');
            if (v != null) await _room.update({'seats': v.clamp(8, 30)});
          }),
        ]);
      })))));

  Future<void> _tapSeat(String n, dynamic who) async {
    final seats = _room.collection('seats');
    try {
      if (who == null) {
        if (n == '0' && !_owner) return _say(context, 'Owner seat');
        final b = _db.batch();
        if (_mine != null) b.delete(seats.doc(_mine));
        b.set(seats.doc(n), {'uid': _uid, 'name': _name});
        await b.commit();
      } else if (who['uid'] == _uid || _owner) {
        await seats.doc(n).delete();
      }
    } catch (e) {
      if (mounted) _say(context, 'Seat not available');
    }
  }

  Widget _seat(String n, dynamic who, String label) => GestureDetector(
    onTap: () => _tapSeat(n, who),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 60, height: 60,
        decoration: BoxDecoration(shape: BoxShape.circle,
          gradient: const RadialGradient(colors: [C.purple, C.bg2]),
          border: Border.all(color: C.gold, width: 2),
          boxShadow: [BoxShadow(color: C.gold.withOpacity(.4), blurRadius: 10)]),
        child: Icon(who != null ? Icons.person : n == '0' ? Icons.home : Icons.mic, size: 32)),
      Text('${who?['name'] ?? label}', maxLines: 1, overflow: TextOverflow.ellipsis),
    ]));

  void _send() {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    _room.collection('messages').add(
        {'uid': _uid, 'name': _name, 'text': t, 'at': FieldValue.serverTimestamp()});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PartyBackground(child: SafeArea(
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _room.snapshots(),
        builder: (context, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final r = s.data!.data() ?? {};
          final pass = '${r['pass'] ?? ''}';
          if (pass.isNotEmpty && !_owner && !_open) {
            return Center(child: GoldButton(text: 'Enter password', onTap: () async {
              final v = await _ask(context, 'Room Password', '');
              if (!mounted || v == null) return;
              if (v == pass) {
                setState(() => _open = true);
              } else {
                _say(context, 'Wrong password');
              }
            }));
          }
          return _body(r);
        }))),
  );

  Widget _body(Map<String, dynamic> r) {
    final count = (r['seats'] ?? 8) as int;
    final cover = '${r['cover'] ?? ''}';
    return Column(children: [
      ListTile(
        leading: CircleAvatar(backgroundImage: _img(cover)),
        title: Text('${r['name'] ?? ''}', overflow: TextOverflow.ellipsis),
        subtitle: Text('ID: ${r['roomId'] ?? ''}'),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (_owner) IconButton(icon: const Icon(Icons.settings), onPressed: _settings),
          IconButton(icon: const Icon(Icons.reply), onPressed: () => Share.share(
              'HR PARTY room: ${r['name']} (ID: ${r['roomId']})\n'
              'https://hasib56149.github.io/hr-party-link/?room=${r['roomId']}')),
          IconButton(icon: const Icon(Icons.power_settings_new), onPressed: () => _power(cover)),
        ])),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _room.collection('seats').snapshots(),
        builder: (context, s) {
          final m = {for (final d in s.data?.docs ?? []) d.id: d.data()};
          final my = m.entries.where((e) => e.value['uid'] == _uid);
          if (s.hasData) _mine = my.isEmpty ? null : my.first.key;
          return Column(children: [
            _seat('0', m['0'], 'Owner'),
            const SizedBox(height: 8),
            SizedBox(height: 190, child: GridView.count(
              crossAxisCount: 4, childAspectRatio: .95,
              children: [for (var i = 1; i <= count; i++) _seat('$i', m['$i'], '$i')])),
          ]);
        }),
      Container(width: double.infinity, margin: const EdgeInsets.all(8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: C.purple)),
        child: Text('Announcement: ${r['ann'] ?? ''}', maxLines: 2)),
      if ('${r['welcome'] ?? ''}'.isNotEmpty)
        Text('${r['welcome']}', style: const TextStyle(color: C.gold)),
      Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _room.collection('messages').orderBy('at', descending: true).limit(50).snapshots(),
        builder: (context, s) => ListView(
          reverse: true, padding: const EdgeInsets.all(12),
          children: [
            for (final d in s.data?.docs ?? [])
              Padding(padding: const EdgeInsets.only(bottom: 6),
                child: Text('${d.data()['name']}: ${d.data()['text']}')),
          ]))),
      Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        Expanded(child: TextField(controller: _text, maxLength: 500,
          decoration: const InputDecoration(hintText: 'Enter message', counterText: ''))),
        IconButton(onPressed: _send, icon: const Icon(Icons.send, color: C.gold)),
      ])),
    ]);
  }
}
