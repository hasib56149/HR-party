import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../theme.dart';
import '../widgets.dart';

final _db = FirebaseFirestore.instance;
String get _uid => FirebaseAuth.instance.currentUser!.uid;

void _say(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

ImageProvider _img(String? s) => (s == null || s.isEmpty)
    ? const AssetImage('assets/images/logo.png')
    : MemoryImage(base64Decode(s)) as ImageProvider;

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

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(
        source: ImageSource.gallery, maxWidth: 400, maxHeight: 400, imageQuality: 50);
    if (x == null) return;
    final b = await x.readAsBytes();
    if (mounted) setState(() => _cover = base64Encode(b));
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) return _say(context, 'Enter room name');
    setState(() => _busy = true);
    try {
      await _db.collection('rooms').doc(_uid).set({
        'name': _name.text.trim(),
        'ann': _ann.text.trim(),
        'cover': _cover,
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
        onTap: _pick,
        child: CircleAvatar(radius: 60, backgroundImage: _img(_cover)))),
      const SizedBox(height: 6),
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

  @override
  void initState() {
    super.initState();
    _db.collection('users').doc(_uid).get()
        .then((d) => _name = '${d.data()?['name'] ?? 'User'}');
  }

  @override
  void dispose() {
    if (_mine != null) _room.collection('seats').doc(_mine).delete();
    _text.dispose();
    super.dispose();
  }

  Future<void> _tapSeat(String n, Map<String, dynamic>? who) async {
    final seats = _room.collection('seats');
    try {
      if (who == null) {
        final b = _db.batch();
        if (_mine != null) b.delete(seats.doc(_mine));
        b.set(seats.doc(n), {'uid': _uid, 'name': _name});
        await b.commit();
      } else if (who['uid'] == _uid || widget.id == _uid) {
        await seats.doc(n).delete();
      }
    } catch (e) {
      if (mounted) _say(context, 'Seat not available');
    }
  }

  void _send() {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    _room.collection('messages').add(
        {'uid': _uid, 'name': _name, 'text': t, 'at': FieldValue.serverTimestamp()});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PartyBackground(child: SafeArea(child: Column(children: [
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _room.snapshots(),
        builder: (context, s) {
          final r = s.data?.data() ?? {};
          return Column(children: [
            ListTile(
              leading: CircleAvatar(backgroundImage: _img(r['cover'])),
              title: Text('${r['name'] ?? ''}'),
              subtitle: Text('ID: ${r['roomId'] ?? ''}'),
              trailing: IconButton(
                  icon: const Icon(Icons.power_settings_new),
                  onPressed: () => Navigator.pop(context))),
            const CircleAvatar(radius: 40, backgroundImage: AssetImage('assets/images/logo.png')),
            Padding(padding: const EdgeInsets.all(6),
              child: Text('Announcement: ${r['ann'] ?? ''}', maxLines: 2)),
          ]);
        }),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _room.collection('seats').snapshots(),
        builder: (context, s) {
          final m = {for (final d in s.data?.docs ?? []) d.id: d.data()};
          final my = m.entries.where((e) => e.value['uid'] == _uid);
          _mine = my.isEmpty ? null : my.first.key;
          return GridView.count(
            crossAxisCount: 4, shrinkWrap: true, childAspectRatio: .85,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 1; i <= 8; i++)
                GestureDetector(
                  onTap: () => _tapSeat('$i', m['$i']),
                  child: Column(children: [
                    Container(width: 62, height: 62,
                      decoration: BoxDecoration(shape: BoxShape.circle,
                        color: C.bg2, border: Border.all(color: C.gold, width: 2)),
                      child: Icon(m['$i'] == null ? Icons.mic : Icons.person, size: 32)),
                    Text('${m['$i']?['name'] ?? i}', overflow: TextOverflow.ellipsis),
                  ])),
            ]);
        }),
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
    ]))),
  );
}
