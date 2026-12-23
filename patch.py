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
        p.write_text(add_import(p, t))
