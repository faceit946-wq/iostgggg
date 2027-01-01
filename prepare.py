"""Assemble the iOS overlay after the Graphite patches have been applied."""
import json
import shutil
import sys
from pathlib import Path

here = Path(__file__).resolve().parent


def generate(out):
    out.mkdir(parents=True, exist_ok=True)
    library = (here / 'Plugins/library.json').read_text(encoding='utf-8')
    plugins = json.loads(library)
    assert len({p['id'] for p in plugins}) == len(plugins) and '"""#' not in library
    for src in (here / 'Sources').glob('*.swift'):
        shutil.copyfile(src, out / src.name)
    (out / 'ExtraBuiltins.swift').write_text('''import Foundation

extension ExtraPlugin {
    static let builtins: [ExtraPlugin] = {
        let json = #"""
''' + library + '''"""#
        return (try? JSONDecoder().decode([ExtraPlugin].self, from: Data(json.utf8))) ?? []
    }()
}
''', encoding='utf-8')


if __name__ == '__main__':
    root = Path(sys.argv[1])
    if '--standalone' in sys.argv:
        generate(root)
    else:
        generate(root / 'submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen/Sources/Extragram')
        ios = root / 'Telegram/Telegram-iOS/Telegram.icon'
        shutil.copyfile(here / 'Icon/Plane.svg', ios / 'Assets/Plane.svg')
        shutil.copyfile(here / 'Icon/icon.json', ios / 'icon.json')
        (ios / 'Assets/Oval.svg').unlink(missing_ok=True)
        build = root / 'Telegram/BUILD'
        old = build.read_text(encoding='utf-8')
        for field, value in [('CFBundleDisplayName', 'Graphite Chat'), ('CFBundleName', 'Telegram')]:
            before = f'<key>{field}</key>\n    <string>{value}</string>'
            assert old.count(before) == 1, (field, old.count(before))
            old = old.replace(before, before.replace(f'>{value}<', '>extragram<'))
        build.write_text(old, encoding='utf-8')
