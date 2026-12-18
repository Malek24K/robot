"""Compile the real MainActivity against host stubs; NOT an Android SDK build."""
from pathlib import Path
import shutil, subprocess, tempfile, sys
root = Path(__file__).resolve().parents[2]
for tool in ('kotlinc', 'java'):
    if not shutil.which(tool):
        raise SystemExit(f'Missing {tool}; install Kotlin/JDK to run the mock test.')
with tempfile.TemporaryDirectory(prefix='nuno_native_mock_') as directory:
    out = Path(directory)
    shutil.copy(Path(__file__).with_name('make_stubs.py'), out / 'make_stubs.py')
    subprocess.run([sys.executable, str(out / 'make_stubs.py')], check=True)
    subprocess.run(['kotlinc', *map(str, out.glob('*.kt')),
                    str(root / 'tool/native/MainActivity.kt'),
                    '-include-runtime', '-d', str(out / 'check.jar')], check=True)
    subprocess.run(['java', '-jar', str(out / 'check.jar')], check=True)
print('Scope: Kotlin source and mocked routing logic only. No Android SDK or device was used.')
