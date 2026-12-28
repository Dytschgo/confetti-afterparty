"""Share one Windows CPU budget across a headless command and its descendants.

    python -B scripts/check_budget.py --cpu-percent 15 -- PROGRAM [ARG ...]
"""
import argparse
import subprocess
import sys


DEFAULT_CPU_PERCENT = 15
DEFAULT_JOBS = 1


def _percent(value):
    if not value.isascii() or not value.isdecimal() or not 1 <= int(value) <= 100:
        raise argparse.ArgumentTypeError("expected an integer from 1 to 100")
    return int(value)


def _jobs(value):
    if not value.isascii() or not value.isdecimal() or int(value) < 1:
        raise argparse.ArgumentTypeError("expected a positive number of workers")
    return int(value)


def add_arguments(parser, *, workers=True, full_jobs=DEFAULT_JOBS):
    parser.add_argument("--cpu-percent", type=_percent, default=DEFAULT_CPU_PERCENT, metavar="N",
                        help="Windows CPU hard cap shared by this command and all children (1-100, default %(default)s%%)")
    if workers:
        default = "%(default)s"
        if full_jobs != DEFAULT_JOBS:
            default = f"{full_jobs} for the full suite on Windows, {default} otherwise"
        parser.add_argument("--jobs", type=_jobs, default=DEFAULT_JOBS, metavar="N",
                            help=f"concurrent cases sharing the budget (default {default})")


def _windows_cap(percent):
    import ctypes as ct
    from ctypes.wintypes import BOOL, DWORD, HANDLE, LPCWSTR, LPDWORD, LPVOID

    class CpuRate(ct.Structure):
        _fields_ = [("ControlFlags", DWORD), ("CpuRate", DWORD)]

    class BasicLimits(ct.Structure):
        _fields_ = [("PerProcessUserTimeLimit", ct.c_int64), ("PerJobUserTimeLimit", ct.c_int64),
                    ("LimitFlags", DWORD), ("MinimumWorkingSetSize", ct.c_size_t),
                    ("MaximumWorkingSetSize", ct.c_size_t), ("ActiveProcessLimit", DWORD),
                    ("Affinity", ct.c_size_t), ("PriorityClass", DWORD), ("SchedulingClass", DWORD)]

    kernel = ct.WinDLL("kernel32", use_last_error=True)

    def checked(result, function, args):
        if not result:
            raise OSError(f"{function.__name__} failed: {ct.WinError(ct.get_last_error())}")
        return result

    def api(name, result, *arguments):
        function = getattr(kernel, name)
        function.restype, function.argtypes, function.errcheck = result, arguments, checked
        return function

    create = api("CreateJobObjectW", HANDLE, LPVOID, LPCWSTR)
    configure = api("SetInformationJobObject", BOOL, HANDLE, ct.c_int, LPVOID, DWORD)
    query = api("QueryInformationJobObject", BOOL, HANDLE, ct.c_int, LPVOID, DWORD, LPDWORD)
    assign = api("AssignProcessToJobObject", BOOL, HANDLE, HANDLE)
    is_member = api("IsProcessInJob", BOOL, HANDLE, HANDLE, ct.POINTER(BOOL))
    close = api("CloseHandle", BOOL, HANDLE)
    process = api("GetCurrentProcess", HANDLE)()
    cpu_info = 15  # JobObjectCpuRateControlInformation
    rate = CpuRate(0x1 | 0x4, percent * 100)  # ENABLE | HARD_CAP, in hundredths of a percent

    def has_budget():
        # A NULL handle queries this process's innermost job. Nesting another
        # 15% job inside a capped release would grant only 15% of that 15%.
        current = CpuRate()
        query(None, cpu_info, ct.byref(current), ct.sizeof(current), None)
        if current.ControlFlags != rate.ControlFlags or current.CpuRate != rate.CpuRate:
            return False
        limits = BasicLimits()
        query(None, 2, ct.byref(limits), ct.sizeof(limits), None)  # JobObjectBasicLimitInformation
        return not limits.LimitFlags & (0x800 | 0x1000)  # BREAKAWAY_OK | SILENT_BREAKAWAY_OK

    member = BOOL()
    is_member(process, None, ct.byref(member))
    if member and has_budget():
        return
    job = create(None, None)
    try:
        configure(job, cpu_info, ct.byref(rate), ct.sizeof(rate))
        assign(job, process)  # Before any launch, so even a console wrapper's child inherits the cap.
        if not has_budget():
            raise OSError("Windows did not confirm the requested inheritable hard cap")
    finally:
        # The unnamed job survives until its last process exits.
        close(job)


def apply(percent=DEFAULT_CPU_PERCENT):
    """Call only in a running CLI. Job membership lasts for the life of the process."""
    if type(percent) is not int or not 1 <= percent <= 100:
        raise ValueError("CPU percent must be an integer from 1 to 100")
    if sys.platform != "win32":
        print("CPU hard caps are only available on Windows. This command applies no CPU cap.", file=sys.stderr)
        return
    try:
        _windows_cap(percent)
    except (OSError, ImportError, AttributeError) as exc:
        sys.exit(f"Cannot apply the {percent}% Windows CPU hard cap. Stopping before launch. {exc}")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter,
                                     allow_abbrev=False)
    add_arguments(parser, workers=False)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args(argv)
    if len(args.command) < 2 or args.command[0] != "--":
        parser.error("expected -- PROGRAM [ARG ...]")
    apply(args.cpu_percent)
    try:
        return subprocess.run(args.command[1:]).returncode
    except OSError as exc:
        parser.exit(1, f"Could not start {args.command[1]}: {exc}\n")


if __name__ == "__main__":
    sys.exit(main())
