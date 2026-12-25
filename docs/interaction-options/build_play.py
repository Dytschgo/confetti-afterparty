"""Pack Opus's original 70 mockups into one private, network-free T3 sandbox."""
import base64
import json
import mimetypes
import os
from pathlib import Path
import re

from build import OPTIONS, STATES, ICON_SPRITE, SUPPLIES, ABILITIES


def pack():
    os.chdir(Path(__file__).resolve().parent)
    css = Path("shared/core.css").read_text(encoding="utf8")
    css = css[css.index(":root"):css.index("* { box-sizing")] + css[css.index("/* ---------- frame + scenes"):]
    css = css.replace(':root {','.stage {').replace('--art: url("../../../ui/art/");','')
    css += "\n".join(o.css for o in OPTIONS)
    art = {}
    def resource(m):
        name = m.group(1)
        path = Path("../../ui/art") / name
        if name not in art:
            art[name] = "data:" + mimetypes.guess_type(name)[0] + ";base64," + base64.b64encode(path.read_bytes()).decode("ascii")
        return "@asset/" + name
    def images(text):
        return re.sub(r"(?:\.\./){2,3}ui/art/([a-zA-Z0-9_.-]+)", resource, text)

    frames = [[images(o.render_state(idx,slug)) for idx,slug,_,_ in STATES] for o in OPTIONS]
    css = images(css)
    choices = [[i["nm"], i["price"], i["desc"], i["lv"], i["dt"]] for i in SUPPLIES + ABILITIES]
    def dump(value):
        return json.dumps(value,ensure_ascii=False,separators=(",",":")).replace("</","<\\/")
    content = Path("play_template.html").read_text(encoding="utf8")
    for token,value in {"$SPRITES":ICON_SPRITE, "$PANELS":dump(frames), "$DESIGN_CSS":dump(css),
                        "$MEDIA":dump(art), "$SHOP":dump(choices)}.items():
        content = content.replace(token,value)
    output = Path("frames")
    output.mkdir(exist_ok=True)
    (output/".gdignore").touch()
    (output/"play.html").write_text(content,encoding="utf8")
    print(f"{len(OPTIONS)} designs, {len(STATES)} screens, {len(art)} assets, {len(content):,} chars")


if __name__ == "__main__":
    pack()
