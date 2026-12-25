import pathlib, re
root = pathlib.Path('hr_party/lib')

def add_import(path, text):
    rel = '../screens/rooms.dart' if path.parent.name != 'lib' else 'screens/rooms.dart'
    if path.parent.name == 'screens':
        rel = 'rooms.dart'
    line = f"import '{rel}';\n"
    return text if line in text else line + text

for p in root.rglob('*.dart'):
    if p.name == 'rooms.dart':
        continue
    t = p.read_text()
    old = t
    t = t.replace('Image.network(', 'netImg(')
    if p.name == 'me_tab.dart':
        t = t.replace("'Seller Panel'", "'Admin Panel'")
    if p.name == 'seller_panel.dart':
        a = "var field = 'email';\n    if (!id.contains('@')) {"
        b = "var field = 'email';\n    if (RegExp(r'^[0-9]{6}$').hasMatch(id)) {\n      field = 'numericId';\n    } else if (!id.contains('@')) {"
        assert a in t, 'panel patch failed'
        t = t.replace(a, b).replace("'Gmail or Mobile'", "'ID, Gmail or Mobile'")
    if p.name == 'edit_profile.dart':
        t = t.replace('pickImage(source: ImageSource.gallery)',
                      'pickImage(source: ImageSource.gallery, maxWidth: 256, maxHeight: 256, imageQuality: 60)')
        t, n = re.subn(r"var ext = _pic!.*?data\['avatarUrl'\] = [^\n]*", "data['avatarUrl'] = await dataUri(_pic!);", t, flags=re.S)
        assert n == 1, 'avatar patch failed'
    if p.name == 'profile_page.dart':
        t = t.replace('pickImage(source: ImageSource.gallery)',
                      'pickImage(source: ImageSource.gallery, maxWidth: 720, maxHeight: 720, imageQuality: 50)')
        t, n = re.subn(r"var ext = x\.path.*?final url = [^\n]*", "final url = await dataUri(x);", t, flags=re.S)
        assert n == 1, 'cover patch failed'
    if t != old:
        if 'netImg(' in t or 'dataUri(' in t:
            t = add_import(p, t)
        p.write_text(t)

# daily bonus without Cloud Functions
p = root / 'screens' / 'daily_bonus.dart'
t = p.read_text()
a = t.index('final r = await FirebaseFunctions')
b = t.index('if (!mounted) return;', a)
new = """const amounts = [100000, 100000, 0, 200000, 200000, 200000, 300000];
      final coins = amounts[_day - 1];
      final exp = _day == 7 ? 5000 : 0;
      await FirebaseFirestore.instance.collection('users')
          .doc(FirebaseAuth.instance.currentUser!.uid).update({
        'coins': FieldValue.increment(coins),
        'exp': FieldValue.increment(exp),
        'dailyDay': _day,
        'lastClaimDate': dhakaToday(),
        'lastBonusAt': FieldValue.serverTimestamp(),
      });
      final parts = <String>[
        if (coins > 0) '${_fmtN.format(coins)} coins',
        if (exp > 0) '${_fmtN.format(exp)} EXP',
        if (coins == 0 && exp == 0) 'today\\'s sign in',
      ];
      """
t = t[:a] + new + t[b:]
t = t.replace("import 'package:cloud_functions/cloud_functions.dart';",
              "import 'package:cloud_firestore/cloud_firestore.dart';\nimport 'package:firebase_auth/firebase_auth.dart';")
p.write_text(t)

# wallet: remove big coin picture, exchange diamonds without Cloud Functions (40%)
p = root / 'screens' / 'wallet_page.dart'
t = p.read_text()
def rep(a, b):
    global t
    assert a in t, a
    t = t.replace(a, b, 1)
rep(": Image.asset('assets/daily/coin.png', width: 170, height: 170, fit: BoxFit.contain)),",
    ": const SizedBox.shrink()),")
rep("await FirebaseFunctions.instance.httpsCallable('exchangeDiamonds').call({'diamonds': diamonds});",
    """await FirebaseFirestore.instance.collection('users').doc(FirebaseAuth.instance.currentUser!.uid)
          .update({'gems': FieldValue.increment(-diamonds), 'coins': FieldValue.increment(coins)});""")
rep("diamonds * 33 ~/ 100", "diamonds * 40 ~/ 100")
rep("100 Diamonds for 33 Coins", "100 Diamonds for 40 Coins")
rep("100000000, 1000000000]) _exRow", "100000000, 200000000]) _exRow")
p.write_text(t)

# new frames: My Items and the admin's Give Frame button
for name in ('me_tab.dart', 'store_page.dart'):
    p = root / 'screens' / name
    t = p.read_text()
    assert 'const MyItemsPage()' in t, name
    p.write_text(add_import(p, t.replace('const MyItemsPage()', 'const FramesPage()')))
p = root / 'screens' / 'seller_panel.dart'
t = p.read_text()
mark = "GoldButton(text: 'Send Coins', onTap: _send, loading: _busy, icon: Icons.bolt),"
if mark in t:
    t = t.replace(mark, mark + "\n        TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GiveFramePage())), child: const Text('Give Frame')),")
    p.write_text(add_import(p, t))

# voice chat packages
p = pathlib.Path('hr_party/pubspec.yaml')
t = p.read_text()
if 'agora_rtc_engine' not in t:
    t, n = re.subn(r"\n(  url_launcher:[^\n]*)", "\n\\1\n  agora_rtc_engine: ^6.6.4\n  permission_handler: ^12.0.1", t, count=1)
    assert n == 1, 'pubspec patch failed'
    p.write_text(t)
