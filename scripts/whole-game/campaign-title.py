"""Private title-only smoke with the retained Windows watchdog, no video or user profile."""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--package', type=Path, required=True)
    p.add_argument('--sha256', required=True)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--preset', choices=['normal','low','both'], default='both')
    p.add_argument('--case', choices=['hotel','tour','both'], default='both')
    p.add_argument('--tour', type=Path, help='Prior or current earned Tour slots under local evidence')
    a = p.parse_args()
    out = a.out.resolve()
    if out.exists() or ROOT/'evidence' not in out.parents:
        p.error('Use a new folder under evidence')
    helpers = runpy.run_path(str(ROOT/'scripts/whole-game/run-extra.py'))
    sha = helpers['win'].sha
    exe = a.package.resolve(strict=True)
    digest = sha(exe)
    if digest != a.sha256.upper():
        p.error('Unexpected build')
    cases = ('hotel','tour') if a.case=='both' else (a.case,)
    sources = {}
    if 'tour' in cases:
        if not a.tour:
            p.error('Provide a disposable Tour slot directory with --tour or select --case hotel')
        source = a.tour.resolve(strict=True)
        if ROOT/'evidence' not in source.parents:
            p.error('Tour-only source must be disposable evidence')
        for slot in (0,1):
            f = source/f'tour-{slot}.save'
            if f.is_file() and not f.is_symlink():
                sources[f] = sha(f)
        if not sources:
            p.error('Missing copied Tour checkpoint')
    out.mkdir(parents=True)
    summary = {'package':str(exe), 'sha256':digest, 'cases':[], 'pass':False}
    try:
        for preset in (['normal','low'] if a.preset=='both' else [a.preset]):
            resolution = helpers['PRESETS'][preset]
            for case in cases:
                target = out/preset/case
                target.mkdir(parents=True)
                profile = target/'shift'
                profile.mkdir()
                copies = {}
                if case=='tour':
                    sub = profile/'grand-tour-v1'
                    sub.mkdir()
                    for src, expected in sources.items():
                        shutil.copyfile(src,sub/src.name)
                        if sha(sub/src.name)!=expected:
                            raise RuntimeError('Changed Tour input')
                        copies[src.name]=expected
                with tempfile.TemporaryDirectory(prefix='TitleProof-') as d:
                    home=Path(d)
                    copy=home/'Test.exe'
                    shutil.copyfile(exe,copy)
                    if sha(copy)!=digest:
                        raise RuntimeError('Changed package')
                    driver=home/'title.gd'
                    shutil.copyfile(HERE/'campaign-title.gd.txt',driver)
                    (home/'override.cfg').write_text(
                        f'[autoload]\nTitleProof="{driver.as_posix()}"\n'
                        '[display]\nwindow/size/no_focus=true\nwindow/size/mode=0\n',encoding='utf8')
                    args=[str(copy),'--audio-driver','Dummy','--resolution',resolution,
                          '--log-file',str(target/'godot.log'),'--',target.as_posix(),
                          '--save-dir='+profile.as_posix()]
                    print('Check',target,flush=True)
                    polls=helpers['launch_isolated'](home,target,args,75)
                    if sha(copy)!=digest:
                        raise RuntimeError('Changed executable')
                    observer_sha=sha(driver)
                log=(target/'godot.log').read_text(encoding='utf8',errors='replace')
                if 'ERROR:' in log or 'TITLE PASS' not in log or 'TITLE FAILED' in log:
                    raise RuntimeError('Inspect '+str(target/'godot.log'))
                record=json.loads((target/'title.json').read_text(encoding='utf8'))
                rows=record['steps']
                if record['tour']!=(case=='tour') or len(rows)!=(11 if case=='hotel' else 2):
                    raise RuntimeError('Incomplete coverage')
                for row in rows:
                    with (target/(row['id']+'.png')).open('rb') as image:
                        head=image.read(24)
                    if head[:8]!=b'\x89PNG\r\n\x1a\n' or [int.from_bytes(head[i:i+4],'big') for i in (16,20)]!=list(map(int,resolution.split('x'))):
                        raise RuntimeError('Wrong screenshot dimensions')
                if case=='hotel':
                    original=json.loads((target/'original.json').read_text(encoding='utf8'))
                    if not original or not all(sha(profile/k)==v.upper() for k,v in original.items()):
                        raise RuntimeError('Original changed')
                    if not list((profile/'campaigns/00000001').glob('journey-*.save')):
                        raise RuntimeError('New game not durable')
                else:
                    if any(sha(sub/k)!=v for k,v in copies.items()):
                        raise RuntimeError('Resume changed staged Tour')
                summary['cases'].append(dict(case=case,resolution=resolution,tour_slots=copies,
                    foreground_samples=polls,private_desktop=True,clip_same=True,driver='Dummy',
                    observer_sha256=observer_sha,shots=len(rows)))
                print('PASS',case,resolution,flush=True)
        summary['pass']=True
    finally:
        ok=sha(exe)==digest and all(sha(k)==v for k,v in sources.items())
        summary['source_unchanged']=ok
        summary['pass'] &= ok
        (out/'summary.json').write_text(json.dumps(summary,indent=2),encoding='utf8')
        if not ok:
            raise RuntimeError('Source changed')

if __name__=='__main__':
    main()
