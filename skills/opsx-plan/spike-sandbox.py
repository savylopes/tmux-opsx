#!/usr/bin/env python3
"""spike-sandbox.py: the confinement layers of `plan.sh spike exec` (/opsx-plan).

    spike-sandbox.py probe
        prints `landlock=<abi>` (0 when unavailable) and `seccomp=yes|no`,
        each tested by applying it in a child process.
    spike-sandbox.py run [--landlock] [--seccomp [--deny-truncate]] [--write DIR]... [--dev FILE]... [--top /ENTRY]... -- ARGV...
        applies the requested layers to itself, closes every inherited file
        descriptor above 2 and execs ARGV in a new session (no controlling
        terminal). As PID 1 of a PID namespace it forks ARGV, forwards TERM,
        INT, HUP and QUIT to it, and exits with its status, so the kernel kills
        whatever ARGV left behind. A requested layer that cannot be
        applied stops it with exit 125 before ARGV runs (fail closed).

Layers (Linux only, no privileges, no user namespace needed):
  --landlock  Landlock: the filesystem read-only (read, execute, list) except
              /dev, writable only beneath each --write directory. Of /dev only
              null, zero and full (read and write) and random and urandom
              (read) can be opened, so the user's terminals (/dev/pts/*,
              /dev/tty*), sound and video devices and /dev/shm cannot; each
              --dev FILE (e.g. the file the output is captured in) may be
              opened for reading and writing. /dev/stdout and /dev/fd/N resolve
              to the file behind the descriptor, which is what Landlock checks.
              Landlock also stops ptrace of processes outside the sandbox.
              --top /ENTRY names a top-level entry of / to read (plan.sh
              lists / on the host: inside a user namespace / may not be
              listable). Below Landlock ABI 3 truncation is not checked by
              Landlock (truncate(2) by path, open with O_TRUNC); with
              --seccomp, --deny-truncate denies truncate(2) as hardening (an
              O_TRUNC open still truncates, so that filesystem is partial).
  --seccomp   a seccomp filter: socket() succeeds only for AF_INET and
              AF_INET6, every other family (AF_UNIX, AF_VSOCK, AF_NETLINK,
              AF_PACKET, AF_BLUETOOTH, AF_ALG, ...) fails with EAFNOSUPPORT,
              and socketpair() only for AF_UNIX SOCK_STREAM (an unnamed pair,
              which asyncio and libuv need and which reaches nothing else); so
              host Unix sockets (tmux, ssh-agent, D-Bus, docker) and host vsock
              services (CID 1, the hypervisor) cannot be reached, whatever the
              network namespace. io_uring_setup fails with EPERM, and so does
              every syscall of a foreign ABI (x32, 32-bit compat). Setting or
              removing an extended
              attribute fails with EOPNOTSUPP (tools treat that as a file
              system without xattrs). With --deny-truncate, truncate(2) by
              path fails with EPERM (ftruncate on a descriptor opened for
              writing, which Landlock checks, still works).
Run it with `python3 -I` so nothing is imported from the current directory.
"""
import ctypes
import os
import platform
import struct
import sys

PR_SET_NO_NEW_PRIVS = 38
PR_SET_SECCOMP = 22
SECCOMP_MODE_FILTER = 2

SYS_LANDLOCK_CREATE_RULESET = 444
SYS_LANDLOCK_ADD_RULE = 445
SYS_LANDLOCK_RESTRICT_SELF = 446
LANDLOCK_CREATE_RULESET_VERSION = 1
LANDLOCK_RULE_PATH_BENEATH = 1

FS_EXECUTE = 1 << 0
FS_WRITE_FILE = 1 << 1
FS_READ_FILE = 1 << 2
FS_READ_DIR = 1 << 3
FS_TRUNCATE = 1 << 14
FILE_RIGHTS = FS_EXECUTE | FS_WRITE_FILE | FS_READ_FILE | FS_TRUNCATE
# The device nodes every exec may open (and the rights on each); the rest of
# /dev is not opened (terminals, sound, video, /dev/shm).
DEV_DEFAULT = (("/dev/null", FS_WRITE_FILE | FS_READ_FILE | FS_TRUNCATE),
               ("/dev/zero", FS_WRITE_FILE | FS_READ_FILE | FS_TRUNCATE),
               ("/dev/full", FS_WRITE_FILE | FS_READ_FILE | FS_TRUNCATE),
               ("/dev/random", FS_READ_FILE),
               ("/dev/urandom", FS_READ_FILE))

ARCHES = {
    # machine: (AUDIT_ARCH, (socket nr, socketpair nr), io_uring_setup nr,
    #           x32 bit check, truncate nr, setxattr/removexattr family nrs)
    "x86_64": (0xC000003E, (41, 53), 425, True, 76, (188, 189, 190, 197, 198, 199, 463, 466)),
    "aarch64": (0xC00000B7, (198, 199), 425, False, 45, (5, 6, 7, 14, 15, 16, 463, 466)),
}

libc = ctypes.CDLL(None, use_errno=True)
libc.syscall.restype = ctypes.c_long
libc.prctl.restype = ctypes.c_int


def die(msg):
    sys.stderr.write("spike-sandbox: %s\n" % msg)
    sys.exit(125)


def err():
    return os.strerror(ctypes.get_errno())


def no_new_privs():
    if libc.prctl(PR_SET_NO_NEW_PRIVS, ctypes.c_ulong(1), ctypes.c_ulong(0),
                  ctypes.c_ulong(0), ctypes.c_ulong(0)) != 0:
        raise OSError("prctl(NO_NEW_PRIVS): " + err())


def landlock_abi():
    if platform.system() != "Linux":
        return 0
    v = libc.syscall(ctypes.c_long(SYS_LANDLOCK_CREATE_RULESET), ctypes.c_void_p(None),
                     ctypes.c_size_t(0), ctypes.c_uint32(LANDLOCK_CREATE_RULESET_VERSION))
    return v if v > 0 else 0


def handled_fs(abi):
    h = (1 << 13) - 1           # ABI 1: EXECUTE .. MAKE_SYM
    if abi >= 2:
        h |= 1 << 13            # REFER
    if abi >= 3:
        h |= FS_TRUNCATE        # TRUNCATE (IOCTL_DEV, ABI 5, is left unhandled)
    return h


def top_entries(tops):
    """The top-level entries of / (but /dev): those listed with --top (plan.sh
    lists / on the host, since a user namespace may not be allowed to read
    it) and, when / can be read here, its listing."""
    names = set()
    for t in tops:
        n = t.strip("/")
        if n and "/" not in n:
            names.add(n)
    try:
        names.update(os.listdir("/"))
    except OSError:
        pass
    names.discard("dev")
    return sorted(names)


def apply_landlock(writes, devs, tops=()):
    abi = landlock_abi()
    if abi < 1:
        raise OSError("Landlock is not available")
    handled = handled_fs(abi)
    attr = ctypes.create_string_buffer(struct.pack("=Q", handled))
    rfd = libc.syscall(ctypes.c_long(SYS_LANDLOCK_CREATE_RULESET), attr,
                       ctypes.c_size_t(8), ctypes.c_uint32(0))
    if rfd < 0:
        raise OSError("landlock_create_ruleset: " + err())

    def rule(path, rights):
        fd = os.open(path, os.O_PATH | os.O_CLOEXEC)
        try:
            pb = ctypes.create_string_buffer(struct.pack("=Qi", rights & handled, fd))
            if libc.syscall(ctypes.c_long(SYS_LANDLOCK_ADD_RULE), ctypes.c_int(rfd),
                            ctypes.c_int(LANDLOCK_RULE_PATH_BENEATH), pb, ctypes.c_uint32(0)) != 0:
                raise OSError("landlock_add_rule %s: %s" % (path, err()))
        finally:
            os.close(fd)

    # Landlock has no deny rule, so instead of reading "/" as a whole: list
    # every directory, and read and execute beneath each top-level entry but
    # /dev, whose nodes come one by one below.
    rule("/", FS_READ_DIR)
    for name in top_entries(tops):
        path = "/" + name
        try:
            isdir = os.path.isdir(path)
            rule(path, FS_EXECUTE | FS_READ_FILE | (FS_READ_DIR if isdir else 0))
        except OSError:
            continue  # a dangling link, or an entry that cannot be opened
    for f, rights in DEV_DEFAULT:
        if os.path.exists(f) and not os.path.isdir(f):
            rule(f, rights)
    for d in writes:
        if not os.path.isdir(d):
            raise OSError("not a directory: %s" % d)
        rule(d, handled)
    for f in devs:
        if not os.path.exists(f) or os.path.isdir(f):
            raise OSError("not a file: %s" % f)
        rule(f, FILE_RIGHTS)
    no_new_privs()
    if libc.syscall(ctypes.c_long(SYS_LANDLOCK_RESTRICT_SELF), ctypes.c_int(rfd), ctypes.c_uint32(0)) != 0:
        raise OSError("landlock_restrict_self: " + err())
    os.close(rfd)


def bpf_program(deny_truncate=False):
    m = platform.machine()
    if platform.system() != "Linux" or m not in ARCHES:
        raise OSError("seccomp filter not built for %s %s" % (platform.system(), m))
    arch, (nr_socket, nr_pair), nr_uring, x32, nr_truncate, nr_xattr = ARCHES[m]
    LD, JEQ, JGE, RET, AND = 0x20, 0x15, 0x35, 0x06, 0x54
    ALLOW, EPERM, ENOTSUP = 0x7FFF0000, 0x00050000 | 1, 0x00050000 | 95
    EAFNOSUPPORT = 0x00050000 | 97
    AF_UNIX, AF_INET, AF_INET6, SOCK_STREAM, SOCK_TYPE_MASK = 1, 2, 10, 1, 0xF
    # (code, jt-label, jf-label, k); labels resolve to the next instruction (None)
    # or to "allow" / "deny" / "arg".
    prog = [("ld", None, None, 4),                       # seccomp_data.arch
            ("jeq", None, "deny", arch),
            ("ld", None, None, 0)]                       # seccomp_data.nr
    if x32:
        prog.append(("jge", "deny", None, 0x40000000))  # x32 ABI
    prog.append(("jeq", "deny", None, nr_uring))
    if deny_truncate:
        prog.append(("jeq", "deny", None, nr_truncate))
    for nr in nr_xattr:
        prog.append(("jeq", "notsup", None, nr))
    # Sockets by allowlist: a family the network namespace does not confine
    # (AF_UNIX, AF_VSOCK, ...) must not be reachable, and a denylist misses
    # the next one.
    prog += [("jeq", "sock", None, nr_socket),
             ("jeq", "pair", "allow", nr_pair),
             ("label:sock",),
             ("ld", None, None, 16),                     # args[0] (domain), low 32 bits
             ("jeq", "allow", None, AF_INET),
             ("jeq", "allow", "nofam", AF_INET6),
             ("label:pair",),
             ("ld", None, None, 16),
             ("jeq", None, "nofam", AF_UNIX),
             ("ld", None, None, 24),                     # args[1] (type), low 32 bits
             ("and", None, None, SOCK_TYPE_MASK),        # without SOCK_CLOEXEC/NONBLOCK
             ("jeq", "allow", "nofam", SOCK_STREAM),
             ("label:allow",), ("ret", None, None, ALLOW),
             ("label:deny",), ("ret", None, None, EPERM),
             ("label:nofam",), ("ret", None, None, EAFNOSUPPORT),
             ("label:notsup",), ("ret", None, None, ENOTSUP)]
    labels, ins = {}, []
    for p in prog:
        if p[0].startswith("label:"):
            labels[p[0][6:]] = len(ins)
        else:
            ins.append(p)
    codes = {"ld": LD, "jeq": JEQ, "jge": JGE, "ret": RET, "and": AND}
    out = b""
    for i, (op, jt, jf, k) in enumerate(ins):
        def off(lbl):
            return 0 if lbl is None else labels[lbl] - i - 1
        out += struct.pack("=HBBI", codes[op], off(jt), off(jf), k)
    return out, len(ins)


def apply_seccomp(deny_truncate=False):
    code, n = bpf_program(deny_truncate)
    buf = ctypes.create_string_buffer(code)
    fprog = struct.pack("=HxxxxxxQ", n, ctypes.addressof(buf))
    fbuf = ctypes.create_string_buffer(fprog)
    no_new_privs()
    if libc.prctl(PR_SET_SECCOMP, ctypes.c_ulong(SECCOMP_MODE_FILTER), fbuf,
                  ctypes.c_ulong(0), ctypes.c_ulong(0)) != 0:
        raise OSError("prctl(SECCOMP): " + err())


def try_in_child(fn):
    pid = os.fork()
    if pid == 0:
        try:
            fn()
            os._exit(0)
        except BaseException:
            os._exit(1)
    _, st = os.waitpid(pid, 0)
    return os.WIFEXITED(st) and os.WEXITSTATUS(st) == 0


def probe():
    abi = landlock_abi()
    if abi and not try_in_child(lambda: apply_landlock([], [])):
        abi = 0

    def sc():
        apply_seccomp(True)
        import socket
        # AF_UNIX and AF_NETLINK (always built in) refused, AF_INET allowed.
        for fam in (socket.AF_UNIX, socket.AF_NETLINK):
            try:
                socket.socket(fam, socket.SOCK_DGRAM).close()
            except OSError:
                continue
            raise OSError("socket family %d still allowed" % fam)
        socket.socket(socket.AF_INET, socket.SOCK_STREAM).close()
    seccomp = try_in_child(sc)
    print("landlock=%d" % abi)
    print("seccomp=%s" % ("yes" if seccomp else "no"))


def run(args):
    ll = sc = dt = False
    writes, devs, tops = [], [], []
    while args and args[0] != "--":
        a = args.pop(0)
        if a == "--landlock":
            ll = True
        elif a == "--seccomp":
            sc = True
        elif a == "--deny-truncate":
            dt = True
        elif a in ("--write", "--dev", "--top") and args:
            {"--write": writes, "--dev": devs, "--top": tops}[a].append(args.pop(0))
        else:
            die("unknown option %s" % a)
    if dt and not sc:
        die("--deny-truncate needs --seccomp")
    if not args or len(args) < 2:
        die("usage: spike-sandbox.py run [options] -- ARGV...")
    argv = args[1:]
    try:
        if ll:
            apply_landlock(writes, devs, tops)
        if sc:
            apply_seccomp(dt)
    except Exception as e:  # any failure: fail closed
        die("cannot apply the sandbox (%s); the command was not run" % e)
    os.closerange(3, 65536)
    if os.getpid() == 1:
        init(argv)
    exec_argv(argv)


def exec_argv(argv):
    # A new session: no controlling terminal, so the command cannot write to
    # or type into the caller's terminal through /dev/tty.
    try:
        os.setsid()
    except OSError:
        pass
    try:
        os.execvp(argv[0], argv)
    except OSError as e:
        sys.stderr.write("spike-sandbox: %s: %s\n" % (argv[0], e.strerror))
        os._exit(127 if isinstance(e, FileNotFoundError) else 126)


def init(argv):
    """PID 1 of the exec's PID namespace (unshare --pid --fork): the command
    runs as its child, so the TERM that timeout sends reaches it (the kernel
    drops signals to a namespace's init without a handler). When the command
    ends, init exits and the kernel kills every process left in the namespace."""
    import signal
    child = os.fork()
    if child == 0:
        exec_argv(argv)

    def forward(sig, _frame):
        try:
            os.kill(child, sig)
        except OSError:
            pass
    for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP, signal.SIGQUIT):
        signal.signal(s, forward)
    while True:
        try:
            pid, st = os.wait()
        except InterruptedError:
            continue
        except ChildProcessError:
            os._exit(1)
        if pid == child:
            if os.WIFSIGNALED(st):
                os._exit(128 + os.WTERMSIG(st))
            os._exit(os.WEXITSTATUS(st))


def main():
    a = sys.argv[1:]
    if a[:1] == ["probe"]:
        probe()
    elif a[:1] == ["run"]:
        run(a[1:])
    else:
        die("usage: spike-sandbox.py probe | run [--landlock] [--seccomp [--deny-truncate]] [--write DIR]... [--dev FILE]... [--top /ENTRY]... -- ARGV...")


if __name__ == "__main__":
    main()
