from pathlib import Path
import sys,json,subprocess as sp,hashlib
for name in sys.argv[1:]:
    p=Path(name).resolve()
    d=json.loads(sp.check_output(["ffprobe","-v","error","-show_chapters","-show_streams","-show_format","-of","json",str(p)],timeout=45))
    ss={s["codec_type"]:s for s in d["streams"]}
    s=ss["video"]
    if "audio" not in ss or not d.get("chapters"):
        raise ValueError(f"Missing audio or chapters at {p}")
    length=float(s["duration"])
    audio=float(ss["audio"]["duration"])
    print(p.name, len(d["chapters"]),length,audio)
    base_dir=p.parent/(p.stem+"-stills")
    base_dir.mkdir(exist_ok=True)
    with p.open("rb") as source:
        digest=hashlib.file_digest(source,"sha256").hexdigest()
    receipt=base_dir/"index.md"
    if receipt.exists() and digest not in receipt.read_text(encoding="utf8").splitlines():
        raise ValueError(f"New video at {p}. Use a fresh recording directory to preserve the old chapter stills.")
    if not receipt.exists() and any(base_dir.glob("*.jpg")):
        raise ValueError(f"No video signature for existing stills at {base_dir}. Re-index in a fresh directory.")
    index=[f"# {p.name} · {s['width']}x{s['height']} · {length:.2f} s · game audio {audio:.2f} s",digest]
    for i,c in enumerate(d["chapters"]):
        a,b=map(float,(c["start_time"],c["end_time"]))
        t=min(length-.08,a+min(.8,(b-a)/2))
        stamp=f"{int(t//60):02d}-{t%60:05.2f}"
        pic=base_dir/f"{i:02d}_{stamp}.jpg"
        if not pic.exists():
            sp.run(["ffmpeg","-loglevel","error","-ss",str(t),"-i",str(p),"-frames:v","1","-q:v","2",str(pic)],check=True,timeout=20)
        if not pic.is_file() or not pic.stat().st_size:
            raise ValueError(f"Missing still {pic}")
        title=c["tags"]["title"]
        index.append(f"- {a:.2f} to {b:.2f} s [{title}]({pic.name})")
    (base_dir/"index.md").write_text(chr(10).join(index),encoding="utf-8")
