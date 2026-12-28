"""Run Godot with the real renderer while sharing one GPU between checkouts.

    python scripts/gpu_run.py [--seconds 90] [--exclusive] [--audible] -- <godot args>
    python scripts/gpu_run.py -- --script res://verify/focused/room_gallery.gd -- \
        --save-dir=C:/tmp/save --out=C:/tmp/shots --room=7

Use --package EXE before the first -- for a staged Windows export. It runs
without the editor's --path and requires --save-dir=<absolute subdirectory
of the staged EXE folder> after Godot's own --.

The game window opens on a Windows desktop of its own that is never shown. It
cannot come to the front, take the keyboard or hold the mouse of whoever is at
the PC. There is no switch for a visible window, on purpose.

At most two windows run at once. --exclusive takes both slots, for frame timings
that must not include another run. Runs are silent (Dummy audio still mixes, so
bus captures work) unless --audible. The run is killed after --seconds, or
2 s after the first script error, since a failed script never quits by itself.
"""
import ctypes as c, ctypes.wintypes as w
import msvcrt, os, subprocess, sys, tempfile, threading, time, uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = os.environ.get("CONFETTI_GODOT") or os.path.join(
    os.environ["LOCALAPPDATA"], "ConfettiBuildTools", "Godot_v4.6.3-stable_win64_console.exe")


def take(name, wait=True):
    """The OS drops the lock when this process ends, however it ends."""
    handle = open(Path(tempfile.gettempdir()) / f"confetti-gpu-{name}.lock", "a+b")
    while True:
        try:
            handle.seek(0)
            msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
            return handle
        except OSError:
            if not wait:
                handle.close()
                return None
            time.sleep(0.25)


class Startup(c.Structure):
    _fields_ = [("cb", w.DWORD), ("reserved", w.LPWSTR), ("desktop", w.LPWSTR), ("title", w.LPWSTR)] \
        + [(n, w.DWORD) for n in "x y width height xcount ycount fill flags".split()] \
        + [("show", w.WORD), ("size", w.WORD), ("extra", w.LPVOID)] \
        + [(n, w.HANDLE) for n in ("stdin", "stdout", "stderr")]


class Made(c.Structure):
    _fields_ = [("process", w.HANDLE), ("thread", w.HANDLE), ("pid", w.DWORD), ("tid", w.DWORD)]


class Hidden:
    """A process whose windows live on a desktop nobody sees. Console output comes back in .stdout."""

    def __init__(self, command):
        user, self.kernel = c.WinDLL("user32", use_last_error=True), c.WinDLL("kernel32", use_last_error=True)
        user.CreateDesktopW.restype = w.HANDLE
        user.CreateDesktopW.argtypes = [w.LPCWSTR, w.LPCWSTR, w.LPVOID, w.DWORD, w.DWORD, w.LPVOID]
        self.kernel.CreateProcessW.argtypes = [w.LPCWSTR, w.LPWSTR, w.LPVOID, w.LPVOID, w.BOOL, w.DWORD,
            w.LPVOID, w.LPCWSTR, c.POINTER(Startup), c.POINTER(Made)]
        self.kernel.WaitForSingleObject.argtypes = [w.HANDLE, w.DWORD]
        self.kernel.GetExitCodeProcess.argtypes = [w.HANDLE, c.POINTER(w.DWORD)]
        # On a hidden desktop alone, a game that captures the mouse still limits the real
        # one. The game inherits this session without the right to do that (0x0010).
        user.OpenWindowStationW.restype = w.HANDLE
        user.OpenWindowStationW.argtypes = [w.LPCWSTR, w.BOOL, w.DWORD]
        user.SetProcessWindowStation.argtypes = [w.HANDLE]
        user.GetProcessWindowStation.restype = w.HANDLE
        full = user.GetProcessWindowStation()
        self.kernel.SetHandleInformation.argtypes = [w.HANDLE, w.DWORD, w.DWORD]
        self.kernel.SetHandleInformation(full, 1, 0)
        self.station = user.OpenWindowStationW("WinSta0", True, 0x037F & ~0x0010)
        if not self.station:
            raise c.WinError(c.get_last_error())
        name = "ConfettiGpu" + uuid.uuid4().hex
        # Windows removes the desktop when this process and the game have ended.
        self.desktop = user.CreateDesktopW(name, None, None, 0, 0x01FF, None)
        if not self.desktop:
            raise c.WinError(c.get_last_error())
        read, write = os.pipe()
        os.set_inheritable(write, True)
        out, nothing = msvcrt.get_osfhandle(write), open(os.devnull, "rb")
        os.set_inheritable(nothing.fileno(), True)
        start, made = Startup(), Made()
        start.cb, start.desktop, start.flags = c.sizeof(start), name, 0x100  # use the handles below
        start.stdin, start.stdout, start.stderr = msvcrt.get_osfhandle(nothing.fileno()), out, out
        if not user.SetProcessWindowStation(self.station):
            raise c.WinError(c.get_last_error())
        line = c.create_unicode_buffer(subprocess.list2cmdline(command))
        ok = self.kernel.CreateProcessW(None, line, None, None, True, 0x08000000, None, None, c.byref(start), c.byref(made))
        problem = c.get_last_error()
        os.close(write)
        nothing.close()
        if not ok:
            raise c.WinError(problem)
        self.process, self.pid = made.process, made.pid
        self.stdout = open(read, encoding="utf-8", errors="replace")

    def wait(self, seconds):
        if self.kernel.WaitForSingleObject(self.process, int(seconds * 1000)):
            raise subprocess.TimeoutExpired("godot", seconds)
        code = w.DWORD()
        self.kernel.GetExitCodeProcess(self.process, c.byref(code))
        return code.value


def main():
    args = sys.argv[1:]
    split = args.index("--") if "--" in args else len(args)
    own, godot = args[:split], args[split + 1:]
    command = [GODOT, "--path", str(ROOT)]
    if "--package" in own:
        index = own.index("--package") + 1
        if own.count("--package") != 1 or index >= len(own):
            sys.exit("Nothing started: give --package EXE once before the first --.")
        package = Path(own[index]).resolve()
        if package.suffix.lower() != ".exe" or not package.is_file():
            sys.exit("Nothing started: --package requires a staged Windows EXE.")
        # Release templates ignore --script. Only user arguments reach the game's save selection.
        user = godot[godot.index("--") + 1:] if "--" in godot else []
        saves = [Path(a.removeprefix("--save-dir=")) for a in user if a.startswith("--save-dir=")]
        if len(saves) != 1 or not saves[0].is_absolute() or package.parent not in saves[0].resolve().parents:
            sys.exit("Nothing started: use -- --save-dir=<absolute directory under the staged EXE folder>.")
        command = [str(package)]
    elif not any(a.startswith("--script") for a in godot) and not any("save-dir=" in a for a in godot):
        # The game alone would open the player's real save.
        sys.exit(__doc__ + "\nNothing started: give a --script or a --save-dir after the first --.")
    seconds = float(own[own.index("--seconds") + 1]) if "--seconds" in own else 90
    turn = take("turn")  # one waiter at a time, so exclusive runs can't deadlock
    if "--exclusive" in own:
        held = [take("0"), take("1")]
    else:
        held = []
        while not held:
            held = [h for h in [take("0", False) or take("1", False)] if h]
            if not held:
                time.sleep(0.25)
    turn.close()
    audio = [] if "--audible" in own else ["--audio-driver", "Dummy"]
    run = Hidden([*command, *audio, *godot])
    failed = threading.Event()

    def relay():
        for line in run.stdout:
            print(line, end="", flush=True)
            if line.lstrip().startswith("SCRIPT ERROR"):
                failed.set()

    reader = threading.Thread(target=relay, daemon=True)
    reader.start()
    stop, code = time.monotonic() + seconds, None
    while code is None:
        try:
            code = run.wait(0.25)
        except subprocess.TimeoutExpired:
            if failed.is_set():
                stop = min(stop, time.monotonic() + 2)
                failed.clear()
            if time.monotonic() > stop:
                subprocess.run(["taskkill", "/T", "/F", "/PID", str(run.pid)], capture_output=True)
                print("GPU_RUN STOPPED: script error or time limit")
                code = 124
    reader.join(2)
    print(f"GPU_RUN EXIT={code}", flush=True)
    for handle in held:
        handle.close()
    return code


sys.exit(main())
