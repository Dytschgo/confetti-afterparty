"""Measure only the audio track of each audited local clip. No audio device or network."""
from pathlib import Path
import argparse, hashlib, json, re, subprocess

def scan(path):
    p = subprocess.run(["ffmpeg","-hide_banner","-nostdin","-nostats","-loglevel","info",
        "-i",str(path),"-map","0:a:0","-vn","-af","ebur128=peak=true:framelog=verbose","-f","null","-"],
        stdin=subprocess.DEVNULL,capture_output=True,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0),
        timeout=100,check=True)
    summary=p.stderr.decode(errors="replace").split("Summary:")[-1]
    parts=re.findall(r"^\s*(I|LRA|Peak):\s+([+-]?\d+(?:\.\d+)?)\s+",summary,flags=re.MULTILINE)
    stats=dict(parts)
    if len(parts)!=3 or set(stats)!={"I","LRA","Peak"}:
        raise ValueError(str(path)+" failed to meter: "+summary)
    return dict(integrated_lufs=float(stats["I"]),lra_lu=float(stats["LRA"]),true_peak_dbtp=float(stats["Peak"]))

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("audit",type=Path)
    ap.add_argument("output",type=Path)
    args=ap.parse_args()
    archive=json.loads(args.audit.read_text(encoding="utf8"))
    clips={}
    for rel,clip in archive["clips"].items():
        file=args.audit.parent / rel
        with file.open("rb") as stream:
            sha=hashlib.file_digest(stream,"sha256").hexdigest().upper()
        if sha!=clip["sha256"].upper():
            raise ValueError(str(file)+" does not match the reviewed video")
        level=scan(file)
        print(rel,level,flush=True)
        clips[rel]={**level,"sha256":sha}
    report=dict(build=archive["build"],sha256=archive["sha256"],scope="Encoded AAC clips. FFmpeg ebur128 peak=true. Includes editing and holds. No human listening or speech intelligibility rating.",clips=clips)
    with args.output.open("x",encoding="utf8") as f:
        json.dump(report,f,indent=2)
        f.write("\n")

if __name__=="__main__":
    main()
