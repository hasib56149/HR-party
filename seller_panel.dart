import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../theme.dart';
import '../widgets.dart';

class SellerPanelPage extends StatefulWidget {
  const SellerPanelPage({super.key});
  @override
  State<SellerPanelPage> createState() => _SellerPanelPageState();
}

class _SellerPanelPageState extends State<SellerPanelPage> {
  final _id = TextEditingController(), _amt = TextEditingController();
  bool _busy = false;

  void _msg(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _send() async {
    var id = _id.text.trim().toLowerCase();
    final coins = int.tryParse(_amt.text.trim());
    if (id.isEmpty || coins == null || coins < 1) {
      _msg('Enter Gmail or mobile, and coins');
      return;
    }
    var field = 'email';
    if (!id.contains('@')) {
      field = 'phone';
      id = id.replaceAll(RegExp(r'[^0-9]'), '');
      if (id.startsWith('0')) id = '88$id';
    }
    setState(() => _busy = true);
    try {
      final q = await FirebaseFirestore.instance
          .collection('users').where(field, isEqualTo: id).limit(1).get();
      if (q.docs.isEmpty) {
        _msg('User not found');
      } else {
        final name = q.docs.first.data()['name'];
        if (!mounted) return;
        final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
          content: Text('Send $coins coins to $name?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send')),
          ]));
        if (ok == true) {
          await q.docs.first.reference.update({'coins': FieldValue.increment(coins)});
          _msg('Sent $coins coins to $name');
          _amt.clear();
        }
      }
    } catch (e) {
      _msg('Failed: not allowed or no internet');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Admin Panel'), backgroundColor: C.bg1),
    body: PartyBackground(
      child: ListView(padding: const EdgeInsets.all(18), children: [
        Field(label: 'Gmail or Mobile', c: _id, icon: Icons.person, type: TextInputType.emailAddress),
        Field(label: 'Coins', c: _amt, icon: Icons.monetization_on_outlined, type: TextInputType.number),
        GoldButton(text: 'Send Coins', onTap: _send, loading: _busy, icon: Icons.bolt),
      ]),
    ),
  );
}
