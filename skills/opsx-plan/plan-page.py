#!/usr/bin/env python3
"""plan-page.py: render the /opsx-plan page from a plan's files.

Run by plan.sh (`plan.sh page`) with `python3 -I`; not meant to be run by hand.

  plan-page.py render --plan-dir <.opsx/plans/<name>> --data <dir> --out <dir> --name <plan> --template <file>
  plan-page.py index  --root <pages dir> --template <file> --project <name>

The design is /explain's, read from one source of truth: the
`<!-- explain-page-template -->` block of skills/explain/SKILL.md (installed
into this skill's folder as page-template.md by install.sh). Its fonts
<link>, its <style> (tokens, hero, key cards, tables and pills, callouts,
terms, footer, margin labels) and its trailing <script> (click-to-copy of a
label, reload when the served file's ETag changes) are taken as they are; the
template's language switch is not used (the page has one article).

render writes <out>/index.html (the plan page), <out>/spikes/<id>.html (an
escaped copy of each spike's result.md), the .sha256 ETag sidecars and
<out>/.meta (name, goal, ready, updated: the index reads it). <data> holds what
plan.sh computed: conformance.tsv, budget, ready and, per linked run,
<run>.status, <run>.questions.tsv and <run>.mode, the runs it could not read
(unreadable) and the checkout (checkout, kept in .meta only).

index rebuilds <root>/index.html from every <root>/<plan>/.meta.

Everything read from the plan is untrusted: every value is HTML-escaped (text
and attributes), no link or attribute is built from plan text, the only
scripts are the template's own, and notes are rendered as a small Markdown
subset after escaping. Every file of the plan is opened relative to a
directory descriptor with O_NOFOLLOW, each folder (the plan dir, notes/,
answers/, spikes/<id>/) with O_DIRECTORY|O_NOFOLLOW, so no component is
followed through a symlink; names are checked against their id pattern before
they are opened, and no path is ever joined from plan text. Reads are capped.
Exit 3 when the template cannot be read.
"""

import hashlib
import html
import os
import re
import stat
import sys
import time

READ_MAX = 1048576
# The policy of the page (meta tag) and of the proxy (plan.sh passes the same
# string to expose.sh): explain's EXPLAIN_CSP without the Mermaid file, which a
# plan page never loads.
FONT_CSS_HOST = "https://fonts.googleapis.com"
FONT_HOST = "https://fonts.gstatic.com"
CSP = ("default-src 'none'; script-src 'unsafe-inline'; style-src 'self' 'unsafe-inline' %s; "
       "img-src 'self' data:; font-src 'self' data: %s; connect-src 'self'; media-src 'none'; "
       "object-src 'none'; frame-src 'none'; worker-src 'none'; manifest-src 'none'; base-uri 'none'; "
       "form-action 'none'; frame-ancestors 'none'" % (FONT_CSS_HOST, FONT_HOST))
# Every pattern is used with fullmatch (match with '$' would accept a trailing newline).
RUN_RE = re.compile(r'[0-9]{8}-[0-9]{6}-[a-z0-9]{4}')
ID_RE = re.compile(r'[A-Za-z0-9-]{1,30}')
ITEM_RE = re.compile(r'[A-Za-z0-9-]{1,20}')
CRIT_RE = re.compile(r'G1|C[1-9][0-9]{0,3}')
QID_RE = re.compile(r'Q[1-9][0-9]{0,3}')
QKEY_RE = re.compile(r'[0-9]{8}-[0-9]{6}-[a-z0-9]{4}:Q[1-9][0-9]{0,3}')
# plan.sh's NOTE_RE: the only note keys a note file may be read for.
NOTE_RE = re.compile(r'summary|scope-in|scope-out|risks|G1|C[1-9][0-9]{0,3}'
                     r'|[0-9]{8}-[0-9]{6}-[a-z0-9]{4}:Q[1-9][0-9]{0,3}|spike:[A-Za-z0-9-]{1,20}')
ANSWER_RE = re.compile(r'(?:[A-Za-z0-9-]{1,20}|(?:G1|C[1-9][0-9]{0,3})\.accept)\.md')
# C0 (but tab and newline), DEL, C1, and the invisible format characters that
# could spoof ids or verdicts: zero-width, bidi marks, embeddings, overrides
# and isolates, line and paragraph separators, the BOM.
CTRL_RE = re.compile('[\x00-\x08\x0b-\x1f\x7f\x80-\x9f\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff]')

SECTIONS = ["Goal and scope", "Acceptance criteria", "Open questions", "Decisions", "Spikes",
            "Found out of scope", "Asked of the user", "Not covered", "Budget"]


class TemplateError(Exception):
    pass


NOFOLLOW = getattr(os, "O_NOFOLLOW", 0)
NONBLOCK = getattr(os, "O_NONBLOCK", 0)
DIRFLAGS = os.O_RDONLY | getattr(os, "O_DIRECTORY", 0) | NOFOLLOW


def _read_fd(fd):
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            return None
        return os.read(fd, READ_MAX).decode("utf-8", "replace")
    finally:
        os.close(fd)


def _open_regular(path):
    """Text of a regular file at a trusted path (last component not followed)."""
    try:
        fd = os.open(path, os.O_RDONLY | NOFOLLOW | NONBLOCK)
    except OSError:
        return None
    return _read_fd(fd)


def _safe_name(name):
    return isinstance(name, str) and name not in ("", ".", "..") and "/" not in name and "\0" not in name


class Dir:
    """A folder opened with O_DIRECTORY|O_NOFOLLOW; files and subfolders are
    opened relative to its descriptor, never through a symlink. A folder that
    is missing, not a folder or a symlink reads as empty."""

    def __init__(self, fd=None):
        self.fd = fd

    @classmethod
    def open(cls, path):
        try:
            return cls(os.open(path, DIRFLAGS))
        except OSError:
            return cls(None)

    def sub(self, name):
        if self.fd is None or not _safe_name(name):
            return Dir(None)
        try:
            return Dir(os.open(name, DIRFLAGS, dir_fd=self.fd))
        except OSError:
            return Dir(None)

    def raw(self, name):
        if self.fd is None or not _safe_name(name):
            return None
        try:
            fd = os.open(name, os.O_RDONLY | NOFOLLOW | NONBLOCK, dir_fd=self.fd)
        except OSError:
            return None
        return _read_fd(fd)

    def names(self):
        if self.fd is None:
            return []
        try:
            return os.listdir(self.fd)
        except OSError:
            return []

    def is_dir(self, name):
        if self.fd is None or not _safe_name(name):
            return False
        try:
            return stat.S_ISDIR(os.stat(name, dir_fd=self.fd, follow_symlinks=False).st_mode)
        except OSError:
            return False

    def read(self, name):
        """Text of a regular file in this folder, '' when absent."""
        t = self.raw(name)
        if t is None:
            return ""
        return CTRL_RE.sub("", t.replace("\t", "    ").replace("\r", ""))

    def tsv(self, name, cols):
        """Rows of a TSV file (tabs kept as separators), each padded to cols."""
        out = []
        for line in (self.raw(name) or "").split("\n"):
            if not line.strip():
                continue
            parts = [CTRL_RE.sub("", p) for p in line.split("\t")]
            out.append((parts + [""] * cols)[:cols])
        return out

    def kv(self, name):
        d = {}
        for line in self.read(name).split("\n"):
            if "=" in line:
                k, v = line.split("=", 1)
                d.setdefault(k.strip(), v)
        return d


def e(s):
    return html.escape(str(s), quote=True)


def inline(s):
    """Escaped text with `code` and **bold** (applied after escaping)."""
    t = e(s)
    t = re.sub(r'`([^`]+)`', r'<code>\1</code>', t)
    t = re.sub(r'\*\*([^*]+)\*\*', r'<strong>\1</strong>', t)
    return t


def md(text):
    """A small Markdown subset: paragraphs, '-'/'*' lists, headings as bold."""
    out = []
    for block in re.split(r'\n\s*\n', text.strip()):
        lines = [ln.rstrip() for ln in block.split("\n") if ln.strip()]
        if not lines:
            continue
        if all(re.match(r'^\s*[-*] ', ln) for ln in lines):
            out.append("<ul>" + "".join("<li>%s</li>" % inline(re.sub(r'^\s*[-*] ', '', ln)) for ln in lines) + "</ul>")
        elif len(lines) == 1 and lines[0].startswith("#"):
            out.append('<p><strong>%s</strong></p>' % inline(lines[0].lstrip("#").strip()))
        else:
            out.append("<p>%s</p>" % "<br>".join(inline(ln) for ln in lines))
    return "\n".join(out)


def note(notes, key):
    """The rendered note for a key; only keys plan.sh's NOTE_RE allows are read."""
    if not NOTE_RE.fullmatch(key):
        return ""
    t = notes.read(key.replace(":", ".") + ".md")
    return md(t) if t.strip() else ""


PILL = {
    "covered": "ok", "settled": "ok", "stands": "ok", "answered": "ok", "confirmed": "ok", "accepted": "ok",
    "ready": "ok", "checked": "ok",
    "partial": "warn", "weakened": "warn", "contested": "warn", "challenging": "warn", "open": "warn",
    "inconclusive": "warn", "pending": "no", "out-of-scope": "no", "aborted": "no",
    "missing": "bad", "invalidated": "bad", "needs-human": "bad", "unanswerable": "bad", "refuted": "bad",
    "not ready": "bad", "run unreadable": "bad",
}


def pill(state):
    return '<span class="pill %s">%s</span>' % (PILL.get(state, "no"), e(state))


# ---------------------------------------------------------------- template

def template(path):
    """(fonts link, style block, trailing script block) from explain's SKILL.md."""
    t = _open_regular(path)
    if not t:
        raise TemplateError("cannot read the page template %s (install /explain)" % path)
    i = t.find("<!-- explain-page-template -->")
    if i < 0:
        raise TemplateError("no explain-page-template block in %s" % path)
    m = re.search(r'```html\n(.*?)\n```', t[i:], re.S)
    if not m:
        raise TemplateError("no fenced html template after the marker in %s" % path)
    tpl = m.group(1)
    link = re.search(r'<link rel="stylesheet" href="https://fonts\.googleapis\.com/[^"<>]*">', tpl)
    style = re.search(r'<style>.*?</style>', tpl, re.S)
    scripts = re.findall(r'<script>.*?</script>', tpl, re.S)
    if not (link and style and scripts and "location.reload" in scripts[-1]):
        raise TemplateError("the template in %s lacks its fonts link, style or reload script" % path)
    return link.group(0), style.group(0), scripts[-1]


def doc(tpl, title, body):
    link, style, script = tpl
    return ("<!doctype html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n"
            "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1, viewport-fit=cover\">\n"
            "<meta http-equiv=\"Content-Security-Policy\" content=\"%s\">\n"
            "<meta name=\"referrer\" content=\"no-referrer\">\n<meta name=\"robots\" content=\"noindex\">\n"
            "<title>%s</title>\n%s\n%s\n</head>\n<body>\n<div class=\"wrap\">\n<article lang=\"en\">\n%s\n</article>\n</div>\n"
            "<span id=\"opsx-toast\"></span>\n%s\n</body>\n</html>\n"
            % (e(CSP), e(title), link, style, body, script))


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)
    h = hashlib.sha256(text.encode("utf-8")).hexdigest()
    with open(path + ".sha256.tmp", "w") as f:
        f.write('"%s"' % h)
    os.replace(path + ".sha256.tmp", path + ".sha256")


class Labels:
    """Stable per-render block labels with ids equal to them (explain's convention)."""

    def __init__(self):
        self.n = {}

    def __call__(self, prefix):
        self.n[prefix] = self.n.get(prefix, 0) + 1
        lab = "%s%d" % (prefix, self.n[prefix])
        return 'id="%s" data-label="%s"' % (lab, lab)


def empty(lab, msg):
    return '<p %s class="prose"><em>%s</em></p>' % (lab("P"), e(msg))


def table(lab, heads, rows):
    return ('<div class="tscroll" %s>\n<table>\n<thead><tr>%s</tr></thead>\n<tbody>\n%s\n</tbody>\n</table>\n</div>'
            % (lab("T"), "".join("<th>%s</th>" % e(h) for h in heads), "\n".join(rows)))


def evidence_list(ev):
    if not ev:
        return ""
    return "<ul>" + "".join('<li><code>%s:%s</code> &ldquo;%s&rdquo;</li>' % (e(p), e(l), e(x)) for p, l, x in ev) + "</ul>"


# ---------------------------------------------------------------- render

def render(pd_path, data_path, out, name, tpl):
    now = time.strftime("%Y-%m-%d %H:%M UTC", time.gmtime())
    lab = Labels()
    pd = Dir.open(pd_path)
    data = Dir.open(data_path)
    notes = pd.sub("notes")
    answers = pd.sub("answers")

    def nt(key):
        return note(notes, key)
    meta = pd.kv("meta")
    source = meta.get("source", "")
    conf = data.tsv("conformance.tsv", 6)
    accepted = set(x.strip() for x in pd.read("accepted").split("\n") if CRIT_RE.fullmatch(x.strip()))
    budget = data.kv("budget")
    ready_lines = [x for x in data.read("ready").split("\n") if x.strip()]
    ready = bool(ready_lines) and ready_lines[0] == "ready"
    blocking = [x[9:] for x in ready_lines if x.startswith("blocking ")]
    unreadable = set(x.strip() for x in data.read("unreadable").split("\n") if RUN_RE.fullmatch(x.strip()))
    checkout = data.read("checkout").strip().replace("\n", " ")

    evid = {}
    for key, path, line, excerpt in pd.tsv("evidence.tsv", 4):
        if QKEY_RE.fullmatch(key):
            evid.setdefault(key, []).append((path, line, excerpt))

    # runs: questions and decisions
    runs = [r.strip() for r in pd.read("runs").split("\n") if RUN_RE.fullmatch(r.strip())]
    questions, decisions, residue_q = [], [], []
    for run in runs:
        if run in unreadable:
            continue
        mode = data.read(run + ".mode").strip() or "?"
        states = {}
        for line in data.read(run + ".status").split("\n"):
            parts = line.split()
            if len(parts) >= 2 and QID_RE.fullmatch(parts[0]):
                f = dict(p.split("=", 1) for p in parts[2:] if "=" in p)
                states[parts[0]] = (parts[1], f.get("history", "-"), f.get("round", ""))
        for qid, kind, src, text in data.tsv(run + ".questions.tsv", 4):
            if not QID_RE.fullmatch(qid):
                continue
            st, hist, rnd = states.get(qid, ("pending", "-", ""))
            entry = (run + ":" + qid, run, qid, kind, src, text, st, hist, rnd, mode)
            (questions if kind == "open" else decisions).append(entry)
            if st in ("needs-human", "contested", "unanswerable"):
                residue_q.append(entry)

    def challenge_verdict(hist):
        rank = {"stands": 1, "weakened": 2, "invalidated": 3}
        best = ""
        for h in hist.split(","):
            if h.startswith("challenge-") and ":" in h:
                v = h.split(":", 1)[1]
                if rank.get(v, 0) > rank.get(best, 0):
                    best = v
        return best

    # criteria
    goal = None
    crits, residue_c = [], []
    for c, state, inv, outr, items, text in conf:
        if not CRIT_RE.fullmatch(c):
            continue
        if c == "G1":
            goal = (state, inv, text)
            if inv == "1" and c not in accepted:
                residue_c.append((c, "invalidated", text))
            continue
        shown, reason = state, ""
        if c in accepted:
            shown = "accepted"
            reason = answers.read(c + ".accept.md").strip()
        elif outr not in ("", "-"):
            shown = "out-of-scope"
            reason = outr[4:] if outr.startswith("out:") else outr
        crits.append((c, shown, items, text, reason))
        if shown in ("partial", "missing"):
            residue_c.append((c, shown, text))
    met = sum(1 for x in crits if x[1] in ("covered", "accepted", "out-of-scope"))

    # spikes
    spikes = []
    sroot = pd.sub("spikes")
    sids = sorted(d for d in sroot.names() if ITEM_RE.fullmatch(d) and sroot.is_dir(d))
    for sid in sids:
        sd = sroot.sub(sid)
        sm = sd.kv("spike.meta")
        if not sm:
            continue
        st = sm.get("state", "open")
        verdict = sm.get("verdict", "") or ("aborted" if st == "aborted" else "pending")
        execs = sd.tsv("execs.tsv", 6)
        iso = sorted(set(x[4] for x in execs if x[4])) or ["no exec"]
        result = sd.read("result.md")
        spikes.append((sid, verdict, iso, sm.get("network", "?"), result))

    def num(k):
        v = budget.get(k, "0").strip()
        return int(v) if v.isdigit() else 0
    b, used, left = num("budget"), num("used"), num("left")
    residue_n = len(residue_q) + len(residue_c)

    unc, uorder = {}, []
    for item, reason in pd.tsv("uncovered.tsv", 2):
        if item not in unc:
            uorder.append(item)
        unc[item] = reason

    P = []
    goal_text = goal[2] if goal else ""
    lede = ('%s <strong>%s</strong>' % (e(goal_text) if goal_text else "No goal recorded yet.",
                                        "Ready for /opsx:propose." if ready else "Not ready for /opsx:propose yet."))
    P.append('<header class="hero">\n<p class="eyebrow">plan · %s · source %s · updated %s</p>\n<h1>%s</h1>\n<p class="lede">%s</p>\n</header>'
             % (e(name), e(source), e(now), e(name), lede))
    P.append('<div class="key" %s>\n'
             '<div><div class="k">status</div><div class="v %s">%s</div></div>\n'
             '<div><div class="k">criteria met</div><div class="v %s">%d of %d</div></div>\n'
             '<div><div class="k">open residue</div><div class="v %s">%d</div></div>\n'
             '<div><div class="k">budget used</div><div class="v accent">%d of %d</div></div>\n'
             '<div><div class="k">spikes</div><div class="v accent">%d</div></div>\n</div>'
             % (lab("T"), "ok" if ready else "bad", "ready" if ready else "not ready",
                "ok" if crits and met == len(crits) else "warn", met, len(crits),
                "bad" if residue_n else "ok", residue_n, used, b, len(spikes)))
    summary = nt("summary")
    if summary:
        P.append('<div class="prose" %s>%s</div>' % (lab("P"), summary))

    def sec(sl, title, inner):
        return '<section %s>\n<h2 class="prose">%s</h2>\n%s\n</section>' % (sl, e(title), inner)

    # S1 goal and scope
    sl = lab("S")
    g = []
    if goal:
        gs = "accepted" if "G1" in accepted else ("invalidated" if goal[1] == "1" else "checked")
        g.append('<p %s class="prose"><code>G1</code> %s %s</p>' % (lab("P"), pill(gs), e(goal[2])))
        gn = nt("G1")
        if gn:
            g.append('<div class="prose" %s>%s</div>' % (lab("P"), gn))
    else:
        g.append(empty(lab, "No goal recorded yet."))
    si, so = nt("scope-in"), nt("scope-out")
    g.append('<section %s class="prose">\n<h3>In scope</h3>\n%s\n</section>' % (lab("S"), si or "<p><em>Not written yet.</em></p>"))
    g.append('<section %s class="prose">\n<h3>Out of scope</h3>\n%s\n</section>' % (lab("S"), so or "<p><em>Not written yet.</em></p>"))
    P.append(sec(sl, SECTIONS[0], "\n".join(g)))

    # S2 criteria
    sl = lab("S")
    if crits:
        rows = []
        for c, shown, items, text, reason in crits:
            extra = ""
            if reason:
                extra = '<br><small>%s: %s</small>' % ("accepted" if shown == "accepted" else "out of scope", e(reason))
            cn = nt(c)
            rows.append('<tr><td class="mono">%s</td><td>%s%s%s</td><td>%s</td><td class="mono">%s</td></tr>'
                        % (e(c), e(text), extra, cn, pill(shown), e(items if items != "-" else "none")))
        inner = table(lab, ["Id", "Criterion", "Status", "Covered by"], rows)
    else:
        inner = empty(lab, "No acceptance criteria recorded yet.")
    P.append(sec(sl, SECTIONS[1], inner))

    # S3 open questions
    sl = lab("S")
    qs = []
    for key, run, qid, kind, src, text, st, hist, rnd, mode in questions:
        body = nt(key) or "<p><em>No answer written yet.</em></p>"
        qs.append('<section %s class="prose">\n<h3><code>%s</code> %s %s</h3>\n'
                  '<p><small>source %s · run <code>%s</code> (%s)%s</small></p>\n%s\n%s\n</section>'
                  % (lab("S"), e(qid), pill(st), e(text), e(src), e(run), e(mode),
                     (" · round " + e(rnd)) if rnd else "", body, evidence_list(evid.get(key))))
    P.append(sec(sl, SECTIONS[2], "\n".join(qs) or empty(lab, "No open questions researched yet.")))

    # S4 decisions
    sl = lab("S")
    if decisions:
        rows = []
        for key, run, qid, kind, src, text, st, hist, rnd, mode in decisions:
            verdict = st if st in ("stands", "weakened", "invalidated") else (challenge_verdict(hist) or st)
            v = pill(verdict) + ("" if verdict == st else " " + pill(st))
            rows.append('<tr><td class="mono">%s</td><td>%s<br><small>run <code>%s</code> · source %s</small>%s%s</td><td>%s</td></tr>'
                        % (e(qid), e(text), e(run), e(src), nt(key), evidence_list(evid.get(key)), v))
        inner = table(lab, ["Id", "Decision and evidence", "Verdict"], rows)
    else:
        inner = empty(lab, "No decisions challenged yet.")
    P.append(sec(sl, SECTIONS[3], inner))

    # S5 spikes
    sl = lab("S")
    if spikes:
        rows, partial = [], []
        for sid, verdict, iso, net, result in spikes:
            link = ""
            if result.strip():
                write(os.path.join(out, "spikes", sid + ".html"),
                      doc(tpl, "Spike %s · %s" % (sid, name),
                          '<header class="hero">\n<p class="eyebrow">plan %s · spike result</p>\n<h1>Spike %s</h1>\n'
                          '<p class="lede"><a href="../">Back to the plan</a></p>\n</header>\n<pre id="C1" data-label="C1"><code>%s</code></pre>'
                          % (e(name), e(sid), e(result))))
                link = '<a href="spikes/%s.html">result</a>' % e(sid)
            if any(x.startswith("isolation: partial") for x in iso):
                partial.append(sid)
            rows.append('<tr><td class="mono">%s</td><td>%s</td><td class="mono">%s<br>network approved: %s</td><td>%s</td></tr>%s'
                        % (e(sid), pill(verdict), "<br>".join(e(x) for x in iso), e(net), link or "&ndash;",
                           ('<tr><td></td><td colspan="3">%s</td></tr>' % nt("spike:" + sid)) if nt("spike:" + sid) else ""))
        inner = table(lab, ["Spike", "Verdict", "Isolation", "Result"], rows)
        if partial:
            inner += ('\n<div class="callout warn" %s><p><strong>Partial isolation.</strong> %s ran with a layer missing on this host, '
                      'so it could have acted outside its worktree.</p></div>' % (lab("N"), ", ".join("<code>%s</code>" % e(x) for x in partial)))
    else:
        inner = empty(lab, "No spikes run.")
    P.append(sec(sl, SECTIONS[4], inner))

    # S6 out of scope
    sl = lab("S")
    scope, order = {}, []
    for item, inout, reason in pd.tsv("scope.tsv", 3):
        if item not in scope:
            order.append(item)
        scope[item] = (inout, reason)
    outs = [(i, scope[i][1]) for i in order if scope[i][0] == "out"]
    if outs:
        inner = '<dl class="terms" %s>%s</dl>' % (lab("T"), "".join("<dt>%s</dt><dd>%s</dd>" % (e(i), e(r)) for i, r in outs))
    else:
        inner = empty(lab, "Nothing was found out of scope.")
    P.append(sec(sl, SECTIONS[5], inner))

    # S7 residue and the user's answers
    sl = lab("S")
    r = []
    if residue_n:
        lis = ["<li><code>%s</code> %s %s</li>" % (e(x[0]), pill(x[6]), e(x[5])) for x in residue_q]
        lis += ["<li><code>%s</code> %s %s</li>" % (e(c), pill(st), e(t)) for c, st, t in residue_c]
        r.append('<div class="callout warn" %s><p><strong>Waiting for you.</strong> The evidence could not settle these:</p><ul>%s</ul></div>'
                 % (lab("N"), "".join(lis)))
    else:
        r.append('<div class="callout ok" %s><p><strong>Nothing is waiting for you.</strong></p></div>' % lab("N"))
    if blocking:
        r.append('<div class="callout bad" %s><p><strong>Blocking the proposal.</strong></p><ul>%s</ul></div>'
                 % (lab("N"), "".join("<li>%s</li>" % e(x) for x in blocking)))
    afiles = sorted(f for f in answers.names() if ANSWER_RE.fullmatch(f))
    ans = []
    for f in afiles:
        txt = answers.read(f)
        if txt.strip():
            ans.append("<dt>%s</dt><dd>%s</dd>" % (e(f[:-3].replace(".accept", " (accepted)")), md(txt)))
    r.append('<h3 class="prose">Your answers</h3>')
    r.append(('<dl class="terms" %s>%s</dl>' % (lab("T"), "".join(ans))) if ans else empty(lab, "No answers recorded yet."))
    P.append(sec(sl, SECTIONS[6], "\n".join(r)))

    # S8 not covered
    sl = lab("S")
    if uorder:
        inner = '<dl class="terms" %s>%s</dl>' % (lab("T"), "".join("<dt>%s</dt><dd>%s</dd>" % (e(i), e(unc[i])) for i in uorder))
    else:
        inner = empty(lab, "Everything planned was researched.")
    P.append(sec(sl, SECTIONS[7], inner))

    # S9 budget
    sl = lab("S")
    rows = ['<tr><td>subagents used</td><td class="mono">%d%s</td></tr>' % (used, " (incomplete: unreadable runs left out)" if unreadable else ""),
            '<tr><td>left</td><td class="mono">%d</td></tr>' % left,
            '<tr><td>budget</td><td class="mono">%d</td></tr>' % b,
            '<tr><td>linked runs</td><td class="mono">%s</td></tr>' % ("<br>".join(
                e(x) + (" " + pill("run unreadable") if x in unreadable else "") for x in runs) or "none")]
    inner = table(lab, ["", "Count"], rows)
    if unreadable:
        inner += ('\n<div class="callout bad" %s><p><strong>Run unreadable.</strong> %s could not be read '
                  '(questions.sh status failed, or its files are missing or symlinked): its questions and decisions '
                  'are not shown and its subagents are not counted.</p></div>'
                  % (lab("N"), ", ".join("<code>%s</code>" % e(x) for x in runs if x in unreadable)))
    P.append(sec(sl, SECTIONS[8], inner))

    risks = nt("risks")
    if risks:
        P.append('<section %s class="prose">\n<h2>Risks and notes for the proposal</h2>\n%s\n</section>' % (lab("S"), risks))
    P.append('<footer>Sources: the plan state in <code>.opsx/plans/%s/</code>, its linked question runs and spike results. '
             'Regenerated by <code>plan.sh page</code> at every checkpoint. Nothing confidential is shown.</footer>' % e(name))

    write(os.path.join(out, "index.html"), doc(tpl, "Plan %s" % name, "\n".join(P)))
    with open(os.path.join(out, ".meta"), "w", encoding="utf-8") as f:
        f.write("name=%s\ngoal=%s\nready=%s\nupdated=%s\ncheckout=%s\n" % (
            name, goal_text.replace("\n", " ")[:300], "yes" if ready else "no", now, checkout))


def index(root, tpl, project):
    items = []
    rd = Dir.open(root)
    for d in sorted(rd.names()):
        if not ID_RE.fullmatch(d) or not rd.is_dir(d):
            continue
        m = rd.sub(d).kv(".meta")
        if m:
            items.append((m.get("updated", ""), d, m))
    items.sort(reverse=True)
    rows = ['<tr><td class="mono"><a href="%s/">%s</a></td><td>%s</td><td>%s</td><td class="mono">%s</td></tr>'
            % (e(d), e(d), e(m.get("goal", "")), pill("ready" if m.get("ready") == "yes" else "not ready"), e(upd))
            for upd, d, m in items] or ['<tr><td colspan="4">No plans yet.</td></tr>']
    lab = Labels()
    body = ('<header class="hero">\n<p class="eyebrow">plans · %s</p>\n<h1>Plans</h1>\n</header>\n%s'
            % (e(project), table(lab, ["Plan", "Goal", "Status", "Updated"], rows)))
    write(os.path.join(root, "index.html"), doc(tpl, "Plans — %s" % project, body))


def main(argv):
    if len(argv) < 2 or argv[1] not in ("render", "index", "csp"):
        sys.stderr.write(__doc__)
        return 2
    if argv[1] == "csp":
        print(CSP)
        return 0
    opts = {}
    a = argv[2:]
    while a:
        if len(a) < 2 or not a[0].startswith("--"):
            sys.stderr.write("plan-page: bad arguments\n")
            return 2
        opts[a[0][2:]] = a[1]
        a = a[2:]
    os.umask(0o077)
    need = ("plan-dir", "data", "out", "name", "template") if argv[1] == "render" else ("root", "template", "project")
    for k in need:
        if k not in opts:
            sys.stderr.write("plan-page: %s needs --%s\n" % (argv[1], k))
            return 2
    try:
        tpl = template(opts["template"])
    except TemplateError as x:
        sys.stderr.write("plan-page: %s\n" % x)
        return 3
    if argv[1] == "render":
        if not ID_RE.fullmatch(opts["name"]):
            sys.stderr.write("plan-page: invalid plan name\n")
            return 2
        render(opts["plan-dir"], opts["data"], opts["out"], opts["name"], tpl)
    else:
        index(opts["root"], tpl, opts["project"])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
