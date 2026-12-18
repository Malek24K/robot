"""Conservative standard-library YAML edits for an existing Flutter pubspec.

Unrecognized/custom structures fail before any project files are modified.
Unrelated keys, dependency constraints, assets, fonts, name and version survive.
"""
from __future__ import annotations
import re


class UpdateError(Exception):
    pass


REQUIRED = {
    'flutter_bloc': '^9.1.1', 'equatable': '^2.0.7',
    'molten_navigationbar_flutter': '^1.0.1',
    'on_process_button_widget': '^2.1.0', 'easy_stepper': '^1.2.0',
    'url_launcher': '6.3.2', 'share_plus': '10.1.4',
}
BASELINE = {
    'cryptography': '^2.9.0', 'pointycastle': '^4.0.0', 'nsd': '^4.1.0',
    'http': '^1.6.0', 'file_picker': '^10.3.10', 'shared_preferences': '^2.5.3',
    'flutter_secure_storage': '^9.2.4', 'flutter_reactive_ble': '^5.4.0',
}
DEV_REQUIRED = {'bloc_test': '^10.0.0', 'mocktail': '^1.0.4', 'shared_preferences_platform_interface': '^2.4.2'}
ASSETS = ['assets/branding/', 'assets/fonts/OFL.txt', 'assets/shop/']
FONTS = {
    'VimoArabic': [('assets/fonts/NotoSansArabic-Regular.ttf', 400), ('assets/fonts/NotoSansArabic-Bold.ttf', 700)],
    'VimoLatin': [('assets/fonts/NotoSans-Regular.ttf', 400), ('assets/fonts/NotoSans-Bold.ttf', 700)],
}


def mapping_section(lines, name, indent=0):
    expression = r'^' + ' ' * indent + re.escape(name) + r'\s*:'
    matches = [i for i, line in enumerate(lines) if re.match(expression, line)]
    if len(matches) > 1:
        raise UpdateError('Duplicate YAML section: ' + name)
    if not matches:
        return None
    start = matches[0]
    rest = lines[start].split(':', 1)[1].strip()
    if rest and not rest.startswith('#'):
        raise UpdateError('Unsupported inline YAML for ' + name + '; merge manually before applying.')
    end = start + 1
    while end < len(lines):
        line = lines[end]
        match = re.match(r'^( *)([A-Za-z_][\w-]*)\s*:', line)
        if match and len(match.group(1)) <= indent:
            break
        end += 1
    return start, end


def direct_keys(body):
    found = []
    for i, line in enumerate(body):
        if re.match(r'^ +[\'\"]', line):
            raise UpdateError('Quoted YAML mapping keys need a manual merge.')
        match = re.match(r'^( +)([A-Za-z_][\w-]*)\s*:(.*)$', line.rstrip('\r\n'))
        if match:
            found.append((i, match))
    if not found:
        return [], 2
    indent = min(len(match.group(1)) for _, match in found)
    keys = [(i, match) for i, match in found if len(match.group(1)) == indent]
    names = [match.group(2) for _, match in keys]
    if len(names) != len(set(names)):
        raise UpdateError('Duplicate package/key in YAML mapping.')
    return keys, indent


def _ensure_newline(lines, newline):
    if lines and not lines[-1].endswith(('\n', '\r')):
        lines[-1] += newline


def merge_package_section(lines, section_name, required, baseline, sdk_names, newline):
    section = mapping_section(lines, section_name)
    if section is None:
        _ensure_newline(lines, newline)
        lines.extend([newline, section_name + ':' + newline])
        section = (len(lines) - 1, len(lines))
    start, end = section
    body = lines[start + 1:end]
    keys, indent = direct_keys(body)
    declared = {match.group(2): (i, match) for i, match in keys}
    for name, version in required.items():
        if name not in declared:
            continue
        i, match = declared[name]
        raw = match.group(3).strip()
        value, _, comment = raw.partition('#')
        value = value.strip().strip('\'"')
        if not value or not re.fullmatch(r'(?:any|[0-9v\s^~<>=.*,|+\-]+)', value):
            raise UpdateError(name + ' uses a custom source/constraint; reconcile it manually.')
        next_line = next((line for line in body[i + 1:] if line.strip() and not line.lstrip().startswith('#')), '')
        if next_line and len(next_line) - len(next_line.lstrip()) > indent:
            raise UpdateError(name + ' has nested dependency configuration; reconcile it manually.')
        body[i] = ' ' * indent + name + ': ' + version + ('  #' + comment if comment else '') + newline
    additions = []
    for name, version in {**baseline, **required}.items():
        if name not in declared:
            additions.append(' ' * indent + name + ': ' + version + newline)
    for name in sdk_names:
        if name not in declared:
            additions.extend([' ' * indent + name + ':' + newline, ' ' * (indent + 2) + 'sdk: flutter' + newline])
    _ensure_newline(body, newline)
    if not lines[start].endswith(('\n', '\r')):
        lines[start] += newline
    lines[start + 1:end] = body + additions


def _child_range(lines, start, end, key, indent):
    matches = [i for i in range(start + 1, end)
               if re.match(r'^' + ' ' * indent + re.escape(key) + r'\s*:', lines[i])]
    if len(matches) > 1:
        raise UpdateError('Duplicate flutter.' + key)
    if not matches:
        return None
    first = matches[0]
    last = first + 1
    while last < end:
        line = lines[last]
        match = re.match(r'^( *)([A-Za-z_][\w-]*)\s*:', line)
        if match and len(match.group(1)) <= indent:
            break
        last += 1
    return first, last


def merge_flutter_assets(lines, newline):
    section = mapping_section(lines, 'flutter')
    if section is None:
        _ensure_newline(lines, newline)
        lines.extend([newline, 'flutter:' + newline])
        section = (len(lines) - 1, len(lines))
    start, end = section
    if not lines[start].endswith(('\n', '\r')):
        lines[start] += newline
    body = lines[start + 1:end]
    keys, indent = direct_keys(body)
    indent = indent if keys else 2
    # Material icon font is required by the requested UI and packages.
    material = _child_range(lines, start, end, 'uses-material-design', indent)
    if material is None:
        lines.insert(start + 1, ' ' * indent + 'uses-material-design: true' + newline)
    else:
        first, _ = material
        value = lines[first].split(':', 1)[1].split('#', 1)[0].strip()
        if value not in ('true', 'false'):
            raise UpdateError('Unsupported flutter.uses-material-design declaration.')
        comment = lines[first].partition('#')[2].rstrip('\r\n')
        lines[first] = ' ' * indent + 'uses-material-design: true' + (' #' + comment if comment else '') + newline
    start, end = mapping_section(lines, 'flutter')
    assets = _child_range(lines, start, end, 'assets', indent)
    if assets is None:
        _ensure_newline(lines, newline)
        lines[end:end] = [' ' * indent + 'assets:' + newline] + [' ' * (indent + 2) + '- ' + path + newline for path in ASSETS]
    else:
        first, last = assets
        value = lines[first].split(':', 1)[1].split('#', 1)[0].strip()
        if value not in ('', '[]'):
            raise UpdateError('Unsupported inline flutter.assets; merge manually.')
        body = lines[first + 1:last]
        asset_paths = set()
        for line in body:
            match = re.match(r'^\s*-\s*(?:path:\s*)?[\'"]?([^\'"#\s]+)', line)
            if match:
                asset_paths.add(match.group(1))
        additions = [' ' * (indent + 2) + '- ' + path + newline for path in ASSETS if path not in asset_paths]
        lines[first] = ' ' * indent + 'assets:' + newline
        _ensure_newline(body, newline)
        lines[first + 1:last] = body + additions
    start, end = mapping_section(lines, 'flutter')
    fonts = _child_range(lines, start, end, 'fonts', indent)
    wanted = {}
    for family, items in FONTS.items():
        wanted[family] = [' ' * (indent + 2) + '- family: ' + family + newline,
                          ' ' * (indent + 4) + 'fonts:' + newline]
        for path, weight in items:
            wanted[family].extend([' ' * (indent + 6) + '- asset: ' + path + newline,
                                   ' ' * (indent + 8) + 'weight: ' + str(weight) + newline])
    if fonts is None:
        lines[end:end] = [' ' * indent + 'fonts:' + newline] + [line for group in wanted.values() for line in group]
        return
    first, last = fonts
    value = lines[first].split(':', 1)[1].split('#', 1)[0].strip()
    if value not in ('', '[]'):
        raise UpdateError('Unsupported inline flutter.fonts; merge manually.')
    body = lines[first + 1:last]
    starts = []
    for i, line in enumerate(body):
        match = re.match(r'^' + ' ' * (indent + 2) + r'-\s+family:\s*[\'"]?([A-Za-z0-9 _-]+?)[\'"]?\s*(?:#.*)?$', line.rstrip('\r\n'))
        if match:
            starts.append((i, match.group(1).strip()))
        elif line.strip() and not line.lstrip().startswith('#') and not starts:
            raise UpdateError('Unsupported flutter.fonts structure; merge manually.')
        elif re.match(r'^' + ' ' * (indent + 2) + r'-', line):
            raise UpdateError('Each font entry must start with family:.')
    names = [name for _, name in starts]
    if len(names) != len(set(names)):
        raise UpdateError('Duplicate font family in pubspec.')
    merged = body[:starts[0][0]] if starts else body
    for position, (begin, name) in enumerate(starts):
        finish = starts[position + 1][0] if position + 1 < len(starts) else len(body)
        merged += wanted.pop(name) if name in wanted else body[begin:finish]
    _ensure_newline(merged, newline)
    merged += [line for group in wanted.values() for line in group]
    lines[first] = ' ' * indent + 'fonts:' + newline
    lines[first + 1:last] = merged


def merge_pubspec(raw):
    try:
        text = raw.decode('utf-8-sig')
    except UnicodeDecodeError as error:
        raise UpdateError('pubspec.yaml must be UTF-8.') from error
    newline = '\r\n' if '\r\n' in text else '\n'
    lines = text.splitlines(keepends=True)
    if any('\t' in line[:len(line) - len(line.lstrip())] for line in lines):
        raise UpdateError('YAML indentation contains tabs.')
    names = re.findall(r'^name:\s*[\'"]?([a-z][a-z0-9_]*)[\'"]?\s*(?:#.*)?$', text, re.MULTILINE)
    if len(names) != 1:
        raise UpdateError('A single valid package name is required in pubspec.yaml.')
    if not re.search(r'^\s+sdk:\s*flutter\s*(?:#.*)?$', text, re.MULTILINE):
        raise UpdateError('Select an existing Flutter project with its Flutter SDK dependency.')
    protected = {**REQUIRED, **DEV_REQUIRED}
    overrides = mapping_section(lines, 'dependency_overrides')
    if overrides:
        body = lines[overrides[0] + 1:overrides[1]]
        for name in protected:
            if any(re.match(r'^\s+' + re.escape(name) + r'\s*:', line) for line in body):
                raise UpdateError(name + ' is overridden; reconcile it manually.')
    for section_name, conflicting in [('dev_dependencies', REQUIRED), ('dependencies', DEV_REQUIRED)]:
        section = mapping_section(lines, section_name)
        if section:
            body = lines[section[0] + 1:section[1]]
            for name in conflicting:
                if any(re.match(r'^\s+' + re.escape(name) + r'\s*:', line) for line in body):
                    raise UpdateError(name + ' is in ' + section_name + '; move it to the appropriate section first.')
    merge_package_section(lines, 'dependencies', REQUIRED, BASELINE, ['flutter_localizations'], newline)
    merge_package_section(lines, 'dev_dependencies', DEV_REQUIRED, {}, ['flutter_test'], newline)
    merge_flutter_assets(lines, newline)
    prefix = b'\xef\xbb\xbf' if raw.startswith(b'\xef\xbb\xbf') else b''
    return prefix + ''.join(lines).encode('utf-8'), names[0]
