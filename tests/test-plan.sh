#!/usr/bin/env bash
# Scripted tests for skills/opsx-plan/plan.sh, spike-guard.sh, the /opsx-plan
# skill, agents/opsx-spike.md, the install.sh wiring and README.
#
# Uses scratch git repos, a scratch HOME and a scratch XDG_STATE_HOME (spike
# worktrees, plan pages); no network and no real agent CLI. The plan window
# cases run on a private tmux server (tmux -L plan-test-$$) with a fake agent
# CLI, never your tmux server; expose.sh is always a stub or a missing path.
# Usage: bash tests/test-plan.sh
# Assertions are eval'd strings, so variables read only there look unused.
# shellcheck disable=SC2034,SC2016
set -u
REPO=$(cd -- "$(dirname -- "$0")/.." && pwd)
P=$REPO/skills/opsx-plan/plan.sh
G=$REPO/skills/opsx-plan/spike-guard.sh
Q=$REPO/skills/opsx-questions/questions.sh
SK=$REPO/skills/opsx-plan/SKILL.md
AG=$REPO/agents/opsx-spike.md
SP=$(cd -P -- "$(mktemp -d "${TMPDIR:-/tmp}/plan-test.XXXXXX")" && pwd)
trap 'tmux -L "plan-test-$$" kill-server 2>/dev/null; rm -rf "$SP"' EXIT
export XDG_STATE_HOME=$SP/state
SROOT=$XDG_STATE_HOME/tmux-opsx/spikes
pass=0; fail=0
ok(){ if (eval "$2"); then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
newrepo(){
  local d=$SP/$1; mkdir -p "$d"; git -C "$d" init -q; git -C "$d" config user.email t@t; git -C "$d" config user.name t
  printf 'hello\n' > "$d/README.md"; git -C "$d" add README.md; git -C "$d" commit -qm init; printf '%s' "$d"
}
fm(){ awk '/^---$/{n++; next} n==1{print} n>=2{exit}' "$1"; }

# ---------------------------------------------------------------- usage
out=$("$P" --help); rc=$?
ok "--help exits 0 and lists every command" '[ $rc -eq 0 ] && for c in new name window note evidence page open status list link charge budget estimate fits uncovered continue answer criterion cover attack conformance scope accept ready spike; do printf "%s" "$out" | grep -qE "(^|[ |])$c([ |]|\$)" || { echo "missing $c"; exit 1; }; done'
"$P" bogus >/dev/null 2>&1; rc=$?
ok "unknown command exits non-zero" '[ $rc -ne 0 ]'

# ---------------------------------------------------------------- 1.1 new
R=$(newrepo r1)
out=$(cd "$R" && "$P" new med-43 --source ticket:MED-43 --budget 40 --rounds 2 --max-spikes 3); rc=$?
ok "New plan: prints the name, writes the plan file" '[ $rc -eq 0 ] && [ "$out" = med-43 ] && [ -f "$R/.opsx/plans/med-43.md" ] && [ -f "$R/.opsx/plans/med-43/meta" ]'
ok "New plan: meta holds source, budget, rounds, max-spikes" 'grep -qx "source=ticket:MED-43" "$R/.opsx/plans/med-43/meta" && grep -qx "budget=40" "$R/.opsx/plans/med-43/meta" && grep -qx "rounds=2" "$R/.opsx/plans/med-43/meta" && grep -qx "max_spikes=3" "$R/.opsx/plans/med-43/meta"'
out=$(cd "$R" && "$P" new other --source text:other-thing); rc=$?
ok "New plan: .gitignore holds .opsx/plans/ exactly once after a second plan" '[ $rc -eq 0 ] && [ "$(grep -cx ".opsx/plans/" "$R/.gitignore")" -eq 1 ]'
want='## Goal and scope|## Decisions|## Answers|## Spikes|## Conformance|## Found out of scope|## User answers|## Not covered|## Risks and notes for the proposal'
ok "Skeleton sections: nine headings in order" '[ "$(grep "^## " "$R/.opsx/plans/med-43.md" | paste -sd "|" -)" = "$want" ]'
before=$(cd "$R" && find .opsx | sort | md5sum)
(cd "$R" && "$P" new '../x' --source text:x >/dev/null 2>&1); rc=$?
ok "Unsafe name refused: exit 2, nothing created" '[ $rc -eq 2 ] && [ "$(cd "$R" && find .opsx | sort | md5sum)" = "$before" ] && [ ! -e "$R/.opsx/x" ] && [ ! -e "$R/x" ]'
(cd "$R" && "$P" new 'a-name-that-is-far-longer-than-thirty' --source text:x >/dev/null 2>&1); rc=$?
ok "Name over 30 characters refused with exit 2" '[ $rc -eq 2 ]'
out=$(cd "$R" && "$P" new med-43 --source text:other); rc=$?
ok "Other source gets a suffix: med-43-2" '[ $rc -eq 0 ] && [ "$out" = med-43-2 ] && [ -f "$R/.opsx/plans/med-43-2.md" ]'
sum=$(md5sum < "$R/.opsx/plans/med-43/meta")
err=$(cd "$R" && "$P" new med-43 --source ticket:MED-43 2>&1 >/dev/null); rc=$?
ok "Same source again: non-zero, names --continue, plan unchanged" '[ $rc -ne 0 ] && printf "%s" "$err" | grep -q -- "--continue" && [ "$(md5sum < "$R/.opsx/plans/med-43/meta")" = "$sum" ]'
out=$(cd "$R" && "$P" open med-43); rc=$?
ok "open prints the plan file path" '[ $rc -eq 0 ] && [ "$out" = "$R/.opsx/plans/med-43.md" ]'
(cd "$R" && "$P" open nope >/dev/null 2>&1); rc=$?
ok "open of a missing plan exits 1" '[ $rc -eq 1 ]'

# ---------------------------------------------------------------- spike-only plans (add-opsx-spike)
RS=$(newrepo spk1)
out=$(cd "$RS" && "$P" new spike-stream --kind spike --source 'spike:can the export stream?'); rc=$?
MS=$RS/.opsx/plans/spike-stream/meta
ok "Spike plan created: kind=spike, budget 1, rounds 0, max-spikes 1" '[ $rc -eq 0 ] && [ "$out" = spike-stream ] && grep -qx "kind=spike" "$MS" && grep -qx "budget=1" "$MS" && grep -qx "rounds=0" "$MS" && grep -qx "max_spikes=1" "$MS"'
ok "Spike plan created: Question, Spike plan, Result in order" '[ "$(grep "^## " "$RS/.opsx/plans/spike-stream.md" | paste -sd "|" -)" = "## Question|## Spike plan|## Result" ]'
ok "New plan: meta records kind=plan" 'grep -qx "kind=plan" "$R/.opsx/plans/med-43/meta"'
before=$(cd "$RS" && find .opsx | sort | md5sum)
(cd "$RS" && "$P" new s --kind spike --source spike:x --max-spikes 2 >/dev/null 2>&1); rc1=$?
(cd "$RS" && "$P" new s --kind spike --source spike:x --budget 5 >/dev/null 2>&1); rc2=$?
(cd "$RS" && "$P" new s --kind spike --source spike:x --rounds 1 >/dev/null 2>&1); rc3=$?
(cd "$RS" && "$P" new s --kind bogus --source spike:x >/dev/null 2>&1); rc4=$?
ok "Conflicting limits refused: exit 2, no plan created" '[ $rc1 -eq 2 ] && [ $rc2 -eq 2 ] && [ $rc3 -eq 2 ] && [ $rc4 -eq 2 ] && [ ! -e "$RS/.opsx/plans/s" ] && [ ! -e "$RS/.opsx/plans/s.md" ] && [ "$(cd "$RS" && find .opsx | sort | md5sum)" = "$before" ]'
out=$(cd "$RS" && "$P" new s2 --kind spike --source spike:y --max-spikes 1 --budget 1 --rounds 0); rc=$?
ok "Spike plan: the spike values themselves are accepted" '[ $rc -eq 0 ] && [ "$out" = s2 ]'
err=$(cd "$RS" && "$P" new spike-stream --kind spike --source 'spike:can the export stream?' 2>&1 >/dev/null); rc=$?
ok "Spike plan: the same question again is refused, naming --name" '[ $rc -eq 1 ] && printf "%s" "$err" | grep -q -- "--name"'
(cd "$RS" && "$P" new legacy --source text:legacy >/dev/null)
sed -i "/^kind=/d" "$RS/.opsx/plans/legacy/meta"
out=$(cd "$RS" && "$P" status legacy); rc=$?
(cd "$RS" && "$P" ready legacy >/dev/null 2>&1); rc2=$?
ok "Existing plans unchanged: no kind line reads as kind=plan, ready still runs" '[ $rc -eq 0 ] && ! grep -q "^kind=" "$RS/.opsx/plans/legacy/meta" && printf "%s\n" "$out" | grep -qx "kind=plan" && [ $rc2 -eq 1 ]'
ok "status prints kind=spike for a spike plan" '(cd "$RS" && "$P" status spike-stream) | grep -qx "kind=spike"'
err=$(cd "$RS" && "$P" ready spike-stream 2>&1); rc=$?
ok "Ready refused: exit 2, message names /opsx-spike" '[ $rc -eq 2 ] && printf "%s" "$err" | grep -q "/opsx-spike"'
ok "conformance, continue, page and window refuse a spike plan with exit 2 naming /opsx-spike" 'for c in conformance continue page window; do e=$(cd "$RS" && "$P" $c spike-stream 2>&1); r=$?; [ $r -eq 2 ] && printf "%s" "$e" | grep -q "/opsx-spike" || { echo "$c: $r $e"; exit 1; }; done && grep -qx "budget=1" "$MS"'
(cd "$RS" && "$P" spike new spike-stream s2 >/dev/null 2>&1); rc=$?
ok "Second spike refused: s2 on a spike plan exits non-zero, no worktree" '[ $rc -ne 0 ] && [ ! -e "$SROOT/spk1-spike-stream-s2" ] && [ ! -e "$RS/.opsx/plans/spike-stream/spikes/s2" ]'
(cd "$RS" && "$P" spike new spike-stream s1 >/dev/null && "$P" spike exec spike-stream s1 -- true >/dev/null && "$P" spike "done" spike-stream s1 --verdict confirmed >/dev/null); rc=$?
(cd "$RS" && "$P" spike new spike-stream s1 >/dev/null 2>&1); rc2=$?
ok "Spike plan runs its one spike s1, then refuses another" '[ $rc -eq 0 ] && [ $rc2 -ne 0 ] && [ -f "$RS/.opsx/plans/spike-stream/spikes/s1/result.md" ]'
RL=$(newrepo spk2)
(cd "$RL" && "$P" new a-plan --source text:a >/dev/null && "$P" new spike-x --kind spike --source spike:x >/dev/null \
  && "$P" spike new spike-x s1 >/dev/null && "$P" spike exec spike-x s1 -- true >/dev/null && "$P" spike "done" spike-x s1 --verdict confirmed >/dev/null)
out=$(cd "$RL" && "$P" list --kind spike); rc=$?
ok "Spike listed with its verdict: one line, for the spike plan" '[ $rc -eq 0 ] && [ "$(printf "%s\n" "$out" | grep -c .)" -eq 1 ] && printf "%s" "$out" | grep -q "^spike-x spike " && printf "%s" "$out" | grep -q "state=done verdict=confirmed"'
out=$(cd "$RL" && "$P" list); rc=$?
ok "list: every plan with its kind, plans without state or verdict" '[ $rc -eq 0 ] && [ "$(printf "%s\n" "$out" | grep -c .)" -eq 2 ] && printf "%s\n" "$out" | grep -qE "^a-plan plan [0-9T:Z-]+ text:a$"'
out=$(cd "$RL" && "$P" list --kind plan)
ok "list --kind plan: only plans" '[ "$out" = "$(cd "$RL" && "$P" list | grep "^a-plan ")" ]'
sed -i "s/^created=.*/created=2099-01-01T00:00:00Z/" "$RL/.opsx/plans/a-plan/meta"
ok "list: newest first" '[ "$(cd "$RL" && "$P" list | head -n1 | cut -d" " -f1)" = a-plan ]'
(cd "$RL" && "$P" new spike-y --kind spike --source spike:y >/dev/null)
ok "list: a spike plan with no spike yet shows state=none verdict=-" '(cd "$RL" && "$P" list --kind spike) | grep -q "^spike-y spike .* state=none verdict=-$"'
mkdir -p "$SP/elsewhere"; printf 'kind=spike\nsource=x\ncreated=2099\n' > "$SP/elsewhere/meta"
ln -s "$SP/elsewhere" "$RL/.opsx/plans/linked"
ok "list: a symlinked plan folder is skipped" '! (cd "$RL" && "$P" list) | grep -q "^linked "'
rm -f "$RL/.opsx/plans/linked"
(cd "$RL" && "$P" list --kind bogus >/dev/null 2>&1); rc=$?
ok "list --kind bogus exits 2" '[ $rc -eq 2 ]'
(cd "$RL" && "$P" new spike-z --kind spike --source spike:z >/dev/null && "$P" spike new spike-z s1 >/dev/null)
LZ=$RL/.opsx/plans/spike-z/spikes/s1/exec.log
(cd "$RL" && "$P" spike exec spike-z s1 -- "$P" list >/dev/null 2>&1); rc=$?
ok "list through spike exec is refused" '[ $rc -eq 2 ] && grep -q "does not run inside a spike exec" "$LZ"'
(cd "$RL" && "$P" spike abort spike-z s1)

# ---------------------------------------------------------------- 1.2 link, budget, estimate, fits
printf 'Q1\topen\ttext\tWhere does X write?\nQ2\topen\ttext\tWho owns Y?\n' > "$SP/q.tsv"
RUN=$(cd "$R" && "$Q" run new settle --questions-file "$SP/q.tsv" --rounds 2 --coverage-rounds-run 1 --coverage-subagents 2)
# Q1: answer (2 attempts) + challenge-a + challenge-b = 4; Q2: answer = 1; questions sum 5, coverage 2.
(cd "$R" && "$Q" record "$RUN" Q1 --round 1 --stage answer --verdict answered --sources 1 --attempts 2 \
  && "$Q" record "$RUN" Q1 --round 1 --stage challenge-a --verdict stands --sources 1 \
  && "$Q" record "$RUN" Q1 --round 1 --stage challenge-b --verdict stands --sources 1 \
  && "$Q" record "$RUN" Q2 --round 1 --stage answer --verdict needs-human)
ok "linked run fixture sums to subagents=5 plus coverage 2" '[ "$(cd "$R" && "$Q" status "$RUN" | grep -v ^coverage | grep -oE "subagents=[0-9]+" | cut -d= -f2 | paste -sd+ - | bc)" -eq 5 ] && (cd "$R" && "$Q" status "$RUN") | grep -q "^coverage rounds=1 subagents=2 "'
(cd "$R" && "$P" link p "$RUN" >/dev/null 2>&1); rc=$?
ok "link on a missing plan fails" '[ $rc -ne 0 ]'
(cd "$R" && "$P" new p --source text:p >/dev/null)
(cd "$R" && "$P" link p "$RUN"); rc=$?
ok "Runs are linked: exit 0 and status lists the run id" '[ $rc -eq 0 ] && (cd "$R" && "$P" status p) | grep -qx "run $RUN"'
cp "$R/.opsx/plans/p/runs" "$SP/runs.before"
(cd "$R" && "$P" link p no-such-run >/dev/null 2>&1); rc1=$?
(cd "$R" && "$P" link p 20990101-000000-abcd >/dev/null 2>&1); rc2=$?
ok "Unknown run refused: non-zero, run list unchanged" '[ $rc1 -ne 0 ] && [ $rc2 -ne 0 ] && cmp -s "$SP/runs.before" "$R/.opsx/plans/p/runs"'
(cd "$R" && "$P" link p "$RUN")
ok "link twice keeps one entry" '[ "$(grep -cx "$RUN" "$R/.opsx/plans/p/runs")" -eq 1 ]'
(cd "$R" && "$P" charge p 3)
wt=$(cd "$R" && "$P" spike new p S1)
(cd "$R" && "$P" spike exec p S1 -- true >/dev/null)
(cd "$R" && "$P" spike "done" p S1 --verdict confirmed >/dev/null)
out=$(cd "$R" && "$P" budget p)
ok "Used sums linked runs and spikes: used=11" '[ "$out" = "budget=40 used=11 left=29" ]'
out=$("$P" estimate settle --questions 4 --rounds 2)
ok "Estimate: settle 4 questions 2 rounds prints 24" '[ "$out" = 24 ]'
out=$("$P" estimate challenge --questions 5)
ok "Estimate: challenge 5 prints 10" '[ "$out" = 10 ]'
(cd "$R" && "$P" new tight --source text:tight --budget 12 >/dev/null)
(cd "$R" && "$P" fits tight 30 2>/dev/null); rc=$?
ok "Run over budget is refused: fits 30 with left=12 exits 1" '[ $rc -eq 1 ]'
(cd "$R" && "$P" fits tight 12); rc=$?
ok "fits exactly left exits 0" '[ $rc -eq 0 ]'
(cd "$R" && "$P" uncovered p Q5 'budget: needs 18, left 7'); rc=$?
ok "Not covered listed: status shows Q5 with its reason" '[ $rc -eq 0 ] && (cd "$R" && "$P" status p) | grep -qx "not-covered Q5 budget: needs 18, left 7"'
(cd "$R" && "$P" continue p --budget 20 > "$SP/cont"); rc=$?
ok "Budget grows: continue --budget 20 on budget=40 gives budget=60" '[ $rc -eq 0 ] && (cd "$R" && "$P" budget p) | grep -q "^budget=60 "'
ok "continue prints the not-covered items and clears them" 'grep -q "^Q5	budget: needs 18, left 7$" "$SP/cont" && ! (cd "$R" && "$P" status p) | grep -q "^not-covered"'
(cd "$R" && "$P" continue nope --budget 20 >/dev/null 2>&1); rc=$?
ok "Missing plan: continue exits non-zero" '[ $rc -ne 0 ]'

# ---------------------------------------------------------------- 1.3 answer
out=$(cd "$R" && printf 'Use Postgres.' | "$P" answer med-43 Q3); rc=$?
ok "Answer saved as a file, path printed" '[ $rc -eq 0 ] && [ "$out" = ".opsx/plans/med-43/answers/Q3.md" ] && grep -q "Use Postgres." "$R/.opsx/plans/med-43/answers/Q3.md"'
(cd "$R" && "$Q" cite -- '.opsx/plans/med-43/answers/Q3.md' 1 'Use Postgres.'); rc=$?
ok "Answer saved as a file: questions.sh cite -- passes" '[ $rc -eq 0 ]'
(cd "$R" && printf 'x' | "$P" answer med-43 '../Q3' >/dev/null 2>&1); rc=$?
ok "Unsafe item id refused: exit 2, nothing written" '[ $rc -eq 2 ] && [ ! -e "$R/.opsx/plans/med-43/Q3.md" ] && [ "$(ls "$R/.opsx/plans/med-43/answers")" = Q3.md ]'
(cd "$R" && printf 'a\033[31mred\033]0;t\007' | "$P" answer med-43 Q4 >/dev/null)
ok "answer strips control characters" '! LC_ALL=C grep -q "$(printf "\033")" "$R/.opsx/plans/med-43/answers/Q4.md" && grep -q "red" "$R/.opsx/plans/med-43/answers/Q4.md"'
head -c 1048577 /dev/zero | tr '\0' a > "$SP/big"
(cd "$R" && "$P" answer med-43 Q9 < "$SP/big" >/dev/null 2>&1); rc=$?
ok "answer over 1 MiB refused" '[ $rc -eq 2 ] && [ ! -e "$R/.opsx/plans/med-43/answers/Q9.md" ]'

# ---------------------------------------------------------------- 2.1 criteria, conformance
(cd "$R" && "$P" new cp --source text:cp >/dev/null)
(cd "$R" && printf 'Rate limit is per API key' | "$P" criterion add cp C1 ticket:MED-43); rc=$?
ok "Criteria stored: C1 missing with its text" '[ $rc -eq 0 ] && (cd "$R" && "$P" conformance cp) | grep -qx "C1 missing items=- Rate limit is per API key"'
cp "$R/.opsx/plans/cp/criteria.tsv" "$SP/crit.before"
(cd "$R" && printf x | "$P" criterion add cp X1 text >/dev/null 2>&1); rc=$?
ok "Bad criterion id: exit 2, nothing stored" '[ $rc -eq 2 ] && cmp -s "$SP/crit.before" "$R/.opsx/plans/cp/criteria.tsv"'
(cd "$R" && printf 'Second criterion' | "$P" criterion add cp C2 text && "$P" cover cp C1 Q2 covered && "$P" cover cp C2 Q4 partial)
out=$(cd "$R" && "$P" conformance cp)
ok "Matrix from cover records: C1 covered items=Q2, C2 partial items=Q4" 'printf "%s\n" "$out" | grep -q "^C1 covered items=Q2 " && printf "%s\n" "$out" | grep -q "^C2 partial items=Q4 "'
(cd "$R" && "$P" attack cp C1 invalidated)
ok "Invalidated criterion: C1 missing" '(cd "$R" && "$P" conformance cp) | grep -q "^C1 missing "'
(cd "$R" && "$P" new wk --source text:wk >/dev/null && printf 'c' | "$P" criterion add wk C1 text && "$P" cover wk C1 Q1 covered && "$P" attack wk C1 weakened)
ok "weakened caps a covered criterion at partial" '(cd "$R" && "$P" conformance wk) | grep -q "^C1 partial items=Q1 "'
(cd "$R" && "$P" cover cp C9 Q1 covered >/dev/null 2>&1); rc=$?
ok "cover of an unknown criterion refused" '[ $rc -ne 0 ]'
# Review F1: an attack applies only to the cover records made before it.
(cd "$R" && "$P" new ra --source text:ra >/dev/null && printf 'goal' | "$P" criterion add ra G1 text && printf 'one' | "$P" criterion add ra C1 text && "$P" cover ra C1 Q1 covered && "$P" attack ra C1 invalidated && "$P" uncovered ra C1 'research more' && "$P" continue ra --budget 20 >/dev/null)
ok "Invalidated criterion: C1 still missing before new research" '(cd "$R" && "$P" conformance ra) | grep -q "^C1 missing items=Q1 "'
(cd "$R" && "$P" cover ra C1 Q9 covered)
ok "Covered after an attack restores the criterion: C1 covered, ready exits 0" '(cd "$R" && "$P" conformance ra) | grep -q "^C1 covered items=Q1,Q9 " && (cd "$R" && "$P" ready ra >/dev/null)'
(cd "$R" && "$P" attack ra C1 invalidated)
ok "A second attack after the restore makes C1 missing again" '(cd "$R" && "$P" conformance ra) | grep -q "^C1 missing " && ! (cd "$R" && "$P" ready ra >/dev/null)'
(cd "$R" && "$P" cover ra C1 Q10 partial)
ok "partial after an invalidated attack gives partial" '(cd "$R" && "$P" conformance ra) | grep -q "^C1 partial "'
ok "continue keeps a copy of the not-covered list in uncovered.last" 'grep -qx "C1	research more" "$R/.opsx/plans/ra/uncovered.last"'

# ---------------------------------------------------------------- 2.2 scope, accept, ready
(cd "$R" && "$P" scope p Q6 out 'billing is out of scope in MED-43'); rc=$?
ok "Out-of-scope item set aside: status lists Q6 with the reason" '[ $rc -eq 0 ] && (cd "$R" && "$P" status p) | grep -qx "out-of-scope Q6 billing is out of scope in MED-43"'
(cd "$R" && "$P" new rd --source text:rd >/dev/null && printf 'goal' | "$P" criterion add rd G1 text && printf 'one' | "$P" criterion add rd C1 text && printf 'two' | "$P" criterion add rd C2 text && "$P" cover rd G1 Q1 covered && "$P" cover rd C1 Q1 covered)
out=$(cd "$R" && "$P" ready rd); rc=$?
ok "Missing criterion blocks: ready exits 1 and prints C2" '[ $rc -eq 1 ] && printf "%s" "$out" | grep -q "C2" && ! printf "%s" "$out" | grep -q "C1"'
out=$(cd "$R" && printf 'Out of this release, agreed with the PO.' | "$P" accept rd C2); rc=$?
ok "accept saves the reason as a citable answer file" '[ $rc -eq 0 ] && [ "$out" = ".opsx/plans/rd/answers/C2.accept.md" ] && (cd "$R" && "$Q" cite -- "$out" 1 "agreed with the PO.")'
(cd "$R" && "$P" ready rd >/dev/null); rc=$?
ok "Accepted criterion passes: ready exits 0" '[ $rc -eq 0 ]'
# Review F5 (round 3): answer <item> and accept <crit> do not share a file.
ans=$(cd "$R" && printf 'An answer to item C2.' | "$P" answer rd C2)
ok "answer C2 does not overwrite the accept reason of C2" '[ "$ans" = ".opsx/plans/rd/answers/C2.md" ] && grep -q "agreed with the PO" "$R/.opsx/plans/rd/answers/C2.accept.md" && grep -q "An answer to item C2" "$R/.opsx/plans/rd/answers/C2.md"'
(cd "$R" && "$P" new rg --source text:rg >/dev/null && printf 'goal' | "$P" criterion add rg G1 text && printf 'one' | "$P" criterion add rg C1 text && printf 'two' | "$P" criterion add rg C2 text && "$P" cover rg C1 Q1 covered && printf 'Agreed with the PO.' | "$P" accept rg C2 >/dev/null)
out=$(cd "$R" && "$P" ready rg); rc=$?
ok "Accepted criterion passes with an uncovered goal G1: ready exits 0" '[ $rc -eq 0 ] && ! printf "%s" "$out" | grep -q blocking'
(cd "$R" && "$P" new nog --source text:nog >/dev/null && printf 'one' | "$P" criterion add nog C1 text && "$P" cover nog C1 Q1 covered)
out=$(cd "$R" && "$P" ready nog); rc=$?
ok "ready without G1 exits 1" '[ $rc -eq 1 ] && printf "%s" "$out" | grep -q G1'
# Review F2: a criterion the user puts out of scope resolves it at the gate.
(cd "$R" && "$P" new rs --source text:rs >/dev/null && printf 'goal' | "$P" criterion add rs G1 text && printf 'one' | "$P" criterion add rs C1 text && printf 'two' | "$P" criterion add rs C2 text && "$P" cover rs C1 Q1 covered)
(cd "$R" && "$P" scope rs C2 out 'user said out of scope'); rc=$?
out=$(cd "$R" && "$P" ready rs); rc2=$?
ok "Out-of-scope criterion passes: ready exits 0" '[ $rc -eq 0 ] && [ $rc2 -eq 0 ] && ! printf "%s" "$out" | grep -q blocking'
ok "Out-of-scope criterion: conformance shows the reason" '(cd "$R" && "$P" conformance rs) | grep -qx "C2 missing items=- two \[out of scope: user said out of scope\]" && (cd "$R" && "$P" conformance rs) | grep -qx "C1 covered items=Q1 one"'
ok "Out-of-scope criterion: status marks it" '(cd "$R" && "$P" status rs) | grep -qx "criterion C2 missing out-of-scope items=- two"'
(cd "$R" && "$P" scope rs C2 in 'back in scope')
ok "scope in after out blocks the criterion again" '! (cd "$R" && "$P" ready rs >/dev/null)'
(cd "$R" && "$P" scope rs G1 out 'x' >/dev/null 2>&1); rc=$?
ok "G1 cannot be scoped out" '[ $rc -eq 2 ]'
# Review F3 (round 3): scope on a criterion id that does not exist is refused.
(cd "$R" && "$P" scope rs C9 out 'typo' >/dev/null 2>&1); rc=$?
ok "scope of an unknown criterion C9 refused, not recorded" '[ $rc -eq 2 ] && ! grep -q "^C9" "$R/.opsx/plans/rs/scope.tsv" && ! (cd "$R" && "$P" status rs) | grep -q C9'
# Review F5: an invalidated goal blocks the gate until accepted or restored.
(cd "$R" && "$P" new rv --source text:rv >/dev/null && printf 'goal' | "$P" criterion add rv G1 text && printf 'one' | "$P" criterion add rv C1 text && "$P" cover rv C1 Q1 covered && "$P" attack rv G1 invalidated)
out=$(cd "$R" && "$P" ready rv); rc=$?
ok "Invalidated goal blocks: ready exits 1 and prints G1" '[ $rc -eq 1 ] && printf "%s" "$out" | grep -q "^blocking G1 " && ! printf "%s" "$out" | grep -q C1'
(cd "$R" && "$P" attack rv G1 weakened)
ok "weakened goal alone does not unblock an invalidated goal" '! (cd "$R" && "$P" ready rv >/dev/null)'
(cd "$R" && printf 'The PO keeps the goal.' | "$P" accept rv G1 >/dev/null)
ok "accepted invalidated goal passes" '(cd "$R" && "$P" ready rv >/dev/null)'
(cd "$R" && "$P" new rw --source text:rw >/dev/null && printf 'goal' | "$P" criterion add rw G1 text && printf 'one' | "$P" criterion add rw C1 text && "$P" cover rw C1 Q1 covered && "$P" attack rw G1 invalidated && "$P" cover rw G1 Q2 covered)
ok "covered goal after its attack passes" '(cd "$R" && "$P" ready rw >/dev/null)'
(cd "$R" && "$P" attack rw G1 weakened)
ok "restored goal stays passing after a later weakened attack" '(cd "$R" && "$P" ready rw >/dev/null)'

# ---------------------------------------------------------------- 3.1 / 3.2 spikes
R2=$(newrepo r2)
(cd "$R2" && "$P" new p --source text:p --max-spikes 1 >/dev/null)
br_before=$(git -C "$R2" branch -a | md5sum); log_before=$(git -C "$R2" log --all --oneline | md5sum)
wt=$(cd "$R2" && "$P" spike new p S1); rc=$?
ok "spike new: detached worktree under the spikes state directory" '[ $rc -eq 0 ] && [ "$wt" = "$SROOT/r2-p-S1" ] && [ -f "$wt/.git" ] && [ "$(git -C "$wt" rev-parse --abbrev-ref HEAD)" = HEAD ]'
(cd "$R2" && "$P" spike new p S2 >/dev/null 2>&1); rc=$?
ok "Spike cap: second spike with --max-spikes 1 refused, no worktree" '[ $rc -ne 0 ] && [ ! -e "$SROOT/r2-p-S2" ] && [ "$(git -C "$R2" worktree list | wc -l)" -eq 2 ]'
printf '#!/bin/sh\necho probe-ran > probe.out\necho ok\n' > "$wt/probe.sh"
printf 'changed\n' >> "$wt/README.md"
out=$(cd "$R2" && "$P" spike exec p S1 -- bash probe.sh); rc=$?
ok "spike exec runs in the worktree and passes the exit code" '[ $rc -eq 0 ] && [ "$out" = ok ] && [ "$(cat "$wt/probe.out")" = probe-ran ]'
(cd "$R2" && "$P" spike exec p S1 -- sh -c 'exit 7' >/dev/null); rc=$?
ok "spike exec exits with the command's code" '[ $rc -eq 7 ]'
LOG=$R2/.opsx/plans/p/spikes/S1/exec.log
ok "Network state recorded: network: off or network: not enforced" 'grep -qxE "network: (off|not enforced)" "$LOG"'
ok "exec log records the command and the exit code" 'grep -qx "command: bash probe.sh" "$LOG" && grep -qx "exit: 0" "$LOG" && grep -qx "exit: 7" "$LOG"'
(cd "$R2" && "$P" spike exec p S1 -- head -c 70000 /dev/zero >/dev/null); rc=$?
ok "exec log caps output at 64 KiB" '[ $rc -eq 0 ] && [ "$(wc -c < "$LOG")" -lt 70000 ] && grep -q "output truncated at 65536 bytes" "$LOG"'
(cd "$R2" && "$P" spike exec p S1 true >/dev/null 2>&1); rc=$?
ok "spike exec without -- is refused" '[ $rc -eq 2 ]'
out=$(cd "$R2" && "$P" spike "done" p S1 --verdict confirmed); rc=$?
D=$R2/.opsx/plans/p/spikes/S1
ok "Spike round trip: probe.sh and result.md kept" '[ $rc -eq 0 ] && [ -f "$D/probe.sh" ] && [ -f "$D/result.md" ] && [ -f "$D/probe.out" ] && [ -f "$D/README.md" ] && [ -f "$D/exec.log" ]'
ok "Spike round trip: result.md records the verdict and the exit codes" 'grep -qx "verdict: confirmed" "$D/result.md" && grep -q "bash probe.sh. exit=0" "$D/result.md" && grep -q "exit=7" "$D/result.md"'
ok "Spike round trip: worktree gone from disk and git worktree list" '[ ! -e "$wt" ] && ! git -C "$R2" worktree list | grep -qF "$wt"'
ok "Spike round trip: branches and log unchanged" '[ "$(git -C "$R2" branch -a | md5sum)" = "$br_before" ] && [ "$(git -C "$R2" log --all --oneline | md5sum)" = "$log_before" ]'
(cd "$R2" && "$P" spike exec p S1 -- true >/dev/null 2>&1); rc=$?
ok "exec on a finished spike refused" '[ $rc -ne 0 ]'
(cd "$R2" && "$P" new t --source text:t >/dev/null)
(cd "$R2" && "$P" spike new t S1 --timeout 1 >/dev/null)
(cd "$R2" && "$P" spike exec t S1 -- sleep 5 >/dev/null); rc=$?
ok "Timeout: exit 124 and the exec log records it" '[ $rc -eq 124 ] && grep -qx "timed out after 1s" "$R2/.opsx/plans/t/spikes/S1/exec.log" && grep -qx "exit: 124" "$R2/.opsx/plans/t/spikes/S1/exec.log"'
wt2=$SROOT/r2-t-S1
(cd "$R2" && "$P" spike abort t S1); rc=$?
ok "spike abort removes the worktree without copying" '[ $rc -eq 0 ] && [ ! -e "$wt2" ] && [ ! -e "$R2/.opsx/plans/t/spikes/S1/result.md" ] && ! git -C "$R2" worktree list | grep -qF "$wt2"'
(cd "$R2" && "$P" spike new t S2 --timeout 601 >/dev/null 2>&1); rc=$?
ok "spike timeout over 600 refused" '[ $rc -eq 2 ] && [ ! -e "$SROOT/r2-t-S2" ]'
(cd "$R2" && "$P" spike new t '../x' >/dev/null 2>&1); rc=$?
ok "unsafe spike id refused" '[ $rc -eq 2 ]'
(cd "$R2" && "$P" new n --source text:n >/dev/null && "$P" spike new n S1 --network >/dev/null && "$P" spike exec n S1 -- true >/dev/null)
ok "--network spike logs network: on" 'grep -q "^network: on" "$R2/.opsx/plans/n/spikes/S1/exec.log"'
# Review F4: refs and commits a spike makes are reported in result.md.
git -C "$R2" commit -q --allow-empty -m second
(cd "$R2" && "$P" new rf --source text:rf >/dev/null && "$P" spike new rf S1 >/dev/null)
wtf=$SROOT/r2-rf-S1
# Git is read-only inside an exec where Landlock works (security round 4,
# F2), so the branch is made from the main checkout during the spike (as
# another session would) and the moved HEAD is made in the worktree from the
# host; spike done reports both either way.
(cd "$R2" && "$P" spike exec rf S1 -- git branch spike-evil >/dev/null 2>&1)
git -C "$R2" branch -q spike-evil 2>/dev/null
git -C "$wtf" checkout -q --detach HEAD~1
mkdir -p "$wtf/spike.meta"; printf 'x\n' > "$wtf/spike.meta/x"; printf 'y\n' > "$wtf/kept.txt"
(cd "$R2" && "$P" spike "done" rf S1 --verdict inconclusive >/dev/null 2>"$SP/rf.err"); rc=$?
RF=$R2/.opsx/plans/rf/spikes/S1/result.md
ok "spike done reports a branch created during the spike" '[ $rc -eq 0 ] && grep -q "^- ref created: refs/heads/spike-evil " "$RF" && grep -q "spike-evil" "$SP/rf.err"'
ok "spike done reports a moved worktree HEAD (a checkout or commit in the spike)" 'grep -q "^- worktree HEAD moved: " "$RF"'
ok "spike done skips a path under a reserved name, copies the rest, removes the worktree" 'grep -q "spike.meta/x (reserved name)" "$RF" && [ -f "$R2/.opsx/plans/rf/spikes/S1/kept.txt" ] && [ ! -e "$wtf" ] && grep -q "^state=done" "$R2/.opsx/plans/rf/spikes/S1/spike.meta"'
ok "a clean spike reports no repository changes" 'sed -n "/^## Repository changes/,/^Exec log/p" "$R2/.opsx/plans/p/spikes/S1/result.md" | grep -qx -- "- none"'
git -C "$R2" branch -q -D spike-evil
# Review F8: an aborted spike still costs its subagent.
(cd "$R2" && "$P" new rb --source text:rb >/dev/null && "$P" spike new rb S1 >/dev/null && "$P" spike abort rb S1)
ok "an aborted spike without exec counts in the budget" '(cd "$R2" && "$P" budget rb) | grep -qx "budget=40 used=1 left=39"'
# Review round 3: git-ignored files the spike wrote are kept (F1); a ref
# changed or deleted during the spike is reported (F4); a spike whose worktree
# vanished can still be aborted (F6).
R5=$(newrepo r5)
printf '*.log\nout/\n' > "$R5/.gitignore"; git -C "$R5" add .gitignore; git -C "$R5" commit -qm ignore
git -C "$R5" branch keep-a; git -C "$R5" branch drop-b
(cd "$R5" && "$P" new p --source text:p >/dev/null)
wt5=$(cd "$R5" && "$P" spike new p S1)
printf '#!/bin/sh\necho log > probe.log\nmkdir -p out\necho res > out/res.txt\n' > "$wt5/probe.sh"
(cd "$R5" && "$P" spike exec p S1 -- bash probe.sh >/dev/null)
old_a=$(git -C "$R5" rev-parse keep-a)
new_a=$(git -C "$R5" rev-parse HEAD~1)
# The shared refs are read-only to an exec where Landlock works; the change
# and the deletion are made from the main checkout during the spike (as
# another session would) and reported.
git -C "$R5" branch -q -f keep-a HEAD~1
git -C "$R5" branch -q -D drop-b
(cd "$R5" && "$P" spike "done" p S1 --verdict confirmed >/dev/null 2>&1); rc=$?
D5=$R5/.opsx/plans/p/spikes/S1
ok "spike done copies git-ignored files the spike wrote and lists them" '[ $rc -eq 0 ] && [ "$(cat "$D5/probe.log")" = log ] && [ "$(cat "$D5/out/res.txt")" = res ] && [ -f "$D5/probe.sh" ] && grep -qx -- "- probe.log" "$D5/result.md" && grep -qx -- "- out/res.txt" "$D5/result.md" && [ ! -e "$wt5" ]'
ok "spike done reports a ref changed during the spike" 'grep -qx -- "- ref changed: refs/heads/keep-a $old_a -> $new_a" "$D5/result.md"'
ok "spike done reports a ref deleted during the spike" 'grep -qx -- "- ref deleted: refs/heads/drop-b" "$D5/result.md"'
wt6=$(cd "$R5" && "$P" spike new p S2)
rm -rf "$wt6"
(cd "$R5" && "$P" spike "done" p S2 --verdict refuted >/dev/null 2>"$SP/s6.err"); rc1=$?
(cd "$R5" && "$P" spike abort p S2); rc2=$?
ok "a spike whose worktree vanished: done refuses and names abort, abort closes and prunes it" '[ $rc1 -eq 2 ] && grep -q "spike abort p S2" "$SP/s6.err" && [ $rc2 -eq 0 ] && grep -q "^state=aborted" "$R5/.opsx/plans/p/spikes/S2/spike.meta" && ! git -C "$R5" worktree list | grep -qF "$wt6"'
if unshare --user --net true 2>/dev/null; then
  (cd "$R2" && "$P" spike exec t S1 -- true >/dev/null 2>&1)
  (cd "$R2" && "$P" new u --source text:u >/dev/null && "$P" spike new u S1 >/dev/null)
  out=$(cd "$R2" && "$P" spike exec u S1 -- cat /proc/net/dev 2>/dev/null)
  ok "network off: only the loopback interface inside the spike (unshare works here)" '! printf "%s" "$out" | grep -vE "^ *(lo|Inter-| face)" | grep -q ":"'
  (cd "$R2" && "$P" spike abort u S1)
fi
(cd "$R2" && "$P" spike abort n S1)
# ---------------------------------------------------------------- security round
# Each layer is asserted where this host provides it, else the honest
# "not enforced" line is.
SBX=$(python3 -I "$REPO/skills/opsx-plan/spike-sandbox.py" probe 2>/dev/null || true)
HAS_LL=no; HAS_SC=no; HAS_PID=no; HAS_NET=no
case $SBX in *landlock=[1-9]*) HAS_LL=yes ;; esac
case $SBX in *seccomp=yes*) HAS_SC=yes ;; esac
unshare --user --pid --fork --kill-child true 2>/dev/null && HAS_PID=yes
unshare --user --net true 2>/dev/null && HAS_NET=yes
echo "# isolation on this host: landlock=$HAS_LL seccomp=$HAS_SC pid=$HAS_PID net=$HAS_NET"
R7=$(newrepo r7)
(cd "$R7" && "$P" new s --source text:s >/dev/null)
wt7=$(cd "$R7" && "$P" spike new s S1 --timeout 3)
M7=$R7/.opsx/plans/s/spikes/S1
L7=$M7/exec.log
# F1: plan.sh refuses to run inside an exec, so a spike cannot create a
# --network spike, close itself or change the plan.
(cd "$R7" && "$P" spike exec s S1 -- "$P" spike new s S2 --network >/dev/null 2>&1); rc1=$?
(cd "$R7" && "$P" spike exec s S1 -- env -u OPSX_SPIKE_EXEC "$P" spike new s S2 --network >/dev/null 2>&1); rc2=$?
(cd "$R7" && "$P" spike exec s S1 -- "$P" spike "done" s S1 --verdict confirmed >/dev/null 2>&1); rc3=$?
ok "Nested plan.sh in an exec refused: no second spike, spike still open" '[ $rc1 -eq 2 ] && [ $rc3 -eq 2 ] && [ ! -e "$M7/../S2" ] && [ ! -e "$SROOT/r7-s-S2" ] && grep -q "^state=open" "$M7/spike.meta" && grep -q "does not run inside a spike exec" "$L7"'
if [ "$HAS_LL" = yes ] || [ "$HAS_NET" = yes ] || [ "$HAS_PID" = yes ]; then
  ok "Nested plan.sh refused even without the OPSX_SPIKE_EXEC marker" '[ $rc2 -ne 0 ] && [ ! -e "$M7/../S2" ]'
fi
# F2: an exec cannot rewrite spike.meta; a changed meta is refused on read.
printf 'sed -i "s/^network=no/network=yes/; s/^timeout=3/timeout=600/" %s/spike.meta\necho hook > %s/.git/hooks/post-checkout\necho x > %s/README.md\n' "$M7" "$R7" "$R7" > "$wt7/probe.sh"
(cd "$R7" && "$P" spike exec s S1 -- bash probe.sh >/dev/null 2>&1)
if [ "$HAS_LL" = yes ]; then
  ok "Exec cannot write spike.meta, the git hooks or the main checkout (Landlock)" 'grep -qx "network=no" "$M7/spike.meta" && grep -qx "timeout=3" "$M7/spike.meta" && [ ! -e "$R7/.git/hooks/post-checkout" ] && [ "$(cat "$R7/README.md")" = hello ] && grep -qx "filesystem: read-only outside the worktree" "$L7"'
else
  ok "Filesystem layer missing: logged as not enforced" 'grep -qx "filesystem: not enforced" "$L7" && grep -q "isolation: partial" "$L7"'
  git -C "$R7" checkout -q README.md; rm -f "$R7/.git/hooks/post-checkout"
fi
if [ "$HAS_LL" = yes ]; then
  obj=$(find "$R7/.git/objects" -mindepth 1 -maxdepth 1 -name '??' | head -n1)
  (cd "$R7" && "$P" spike exec s S1 -- rm -rf "$obj" >/dev/null 2>&1)
  (cd "$R7" && "$P" spike exec s S1 -- git -c user.email=t@t -c user.name=t commit -q --allow-empty -m x >/dev/null 2>&1); rc=$?
  ok "Exec cannot delete git objects or commit (objects read-only)" '[ -d "$obj" ] && [ $rc -ne 0 ] && [ "$(git -C "$R7" rev-list --all | wc -l)" -eq 1 ]'
fi
cp "$M7/spike.meta" "$SP/meta7"
sed -i 's/^timeout=.*/timeout=601/' "$M7/spike.meta"
(cd "$R7" && "$P" spike exec s S1 -- true >/dev/null 2>"$SP/m7.err"); rc1=$?
sed -i 's/^timeout=.*/timeout=3/; s/^network=.*/network=maybe/' "$M7/spike.meta"
(cd "$R7" && "$P" spike exec s S1 -- true >/dev/null 2>&1); rc2=$?
cp "$SP/meta7" "$M7/spike.meta"
ok "An out-of-range timeout or network value in spike.meta is refused, not run" '[ $rc1 -eq 2 ] && grep -q "invalid timeout" "$SP/m7.err" && [ $rc2 -eq 2 ]'
# F3: scrubbed environment, no host Unix socket, no process left behind.
out=$(cd "$R7" && SSH_AUTH_SOCK=/x/agent TMUX=/x/tmux,1,0 GH_TOKEN=secret "$P" spike exec s S1 -- env)
ok "Exec environment scrubbed: no SSH_AUTH_SOCK, TMUX or tokens; HOME is a scratch dir" '! printf "%s" "$out" | grep -qE "^(SSH_AUTH_SOCK|TMUX|GH_TOKEN)=" && printf "%s" "$out" | grep -qx "OPSX_SPIKE_EXEC=1" && h=$(printf "%s" "$out" | sed -n "s/^HOME=//p") && [ -n "$h" ] && [ "$h" != "$HOME" ] && [ ! -e "$h" ] && grep -qx "environment: scrubbed" "$L7"'
if command -v tmux >/dev/null 2>&1; then
  TT=$(mktemp -d /tmp/opsxt.XXXXXX); chmod 700 "$TT"
  env -u TMUX TMUX_TMPDIR="$TT" tmux -L opsxsec -f /dev/null new-session -d 2>/dev/null
  TS=$(find "$TT" -type s -name opsxsec | head -n1)
  if [ -n "$TS" ]; then
    (cd "$R7" && "$P" spike exec s S1 -- tmux -S "$TS" new-window -d "echo escaped > $wt7/tmux.out" >/dev/null 2>&1)
    sleep 1
    nw=$(env -u TMUX tmux -S "$TS" list-windows 2>/dev/null | wc -l)
    if [ "$HAS_SC" = yes ]; then
      ok "Unix socket blocked: a spike cannot drive a tmux server (private tmux -L server)" '[ ! -e "$wt7/tmux.out" ] && [ "$nw" -eq 1 ] && grep -qx "sockets: inet only" "$L7"'
    else
      ok "Socket layer missing: logged as not enforced" 'grep -qx "sockets: not enforced" "$L7"'
    fi
  fi
  env -u TMUX TMUX_TMPDIR="$TT" tmux -L opsxsec kill-server 2>/dev/null; rm -rf "$TT"
fi
# S5-F1: sockets by allowlist. AF_VSOCK is not confined by the network
# namespace (host CID 1, the hypervisor CID 2), so socket() itself must fail,
# whether or not vsock is loaded; AF_NETLINK (always built in) shows the
# filter refuses a family the kernel would allow; AF_INET still works.
if [ "$HAS_SC" = yes ]; then
  cat > "$wt7/fam.py" <<'PY'
import errno, socket
def t(name, fam, ty):
    try:
        socket.socket(fam, ty).close()
        print(name, "ok")
    except OSError as e:
        print(name, errno.errorcode.get(e.errno, e.errno))
t("vsock", socket.AF_VSOCK, socket.SOCK_STREAM)
t("netlink", socket.AF_NETLINK, socket.SOCK_RAW)
t("unix", socket.AF_UNIX, socket.SOCK_DGRAM)
t("inet", socket.AF_INET, socket.SOCK_STREAM)
try:
    a, b = socket.socketpair(socket.AF_UNIX, socket.SOCK_DGRAM); print("pair-dgram ok")
except OSError as e:
    print("pair-dgram", errno.errorcode.get(e.errno, e.errno))
a, b = socket.socketpair(); print("pair-stream ok")
PY
  out=$(cd "$R7" && "$P" spike exec s S1 -- python3 -I fam.py 2>&1); rc=$?
  want=$(printf 'vsock EAFNOSUPPORT\nnetlink EAFNOSUPPORT\nunix EAFNOSUPPORT\ninet ok\npair-dgram EAFNOSUPPORT\npair-stream ok')
  ok "S5-F1: socket() only for AF_INET/AF_INET6: AF_VSOCK, AF_NETLINK and AF_UNIX refused, a SOCK_STREAM socketpair allowed" '[ $rc -eq 0 ] && [ "$out" = "$want" ] && grep -qx "sockets: inet only" "$L7"'
  rm -f "$wt7/fam.py"
fi
(cd "$R7" && "$P" spike exec s S1 -- setsid -f bash -c 'sleep 2; echo survived > survivor.txt' >/dev/null 2>&1)
(cd "$R7" && "$P" spike exec s S1 -- bash -c '(sleep 4; echo survived > survivor2.txt) & sleep 10' >/dev/null 2>&1); rc=$?
sleep 3
if [ "$HAS_PID" = yes ]; then
  ok "No process outlives the exec or its timeout (pid namespace, kill-child)" '[ $rc -eq 124 ] && [ ! -e "$wt7/survivor.txt" ] && [ ! -e "$wt7/survivor2.txt" ] && grep -qx "processes: killed when the command ends" "$L7"'
else
  ok "Process layer missing: logged as not enforced" 'grep -qx "processes: not enforced" "$L7"'
fi
ok "execs.tsv and the exec log record the enforced isolation" 'awk -F"\t" "NF != 6 { exit 1 }" "$M7/execs.tsv" && grep -qE "^isolation: (full|partial \(.* not enforced\))$" "$L7"'
mkdir -p "$SP/sbx"
python3 -I "$REPO/skills/opsx-plan/spike-sandbox.py" run --landlock --write "$SP/sbx/missing" -- touch "$SP/sbx/ran" 2>"$SP/sbx.err"; rc=$?
ok "spike-sandbox.py fails closed: a layer it cannot apply stops the command (exit 125)" '[ $rc -eq 125 ] && [ ! -e "$SP/sbx/ran" ] && grep -q "the command was not run" "$SP/sbx.err"'
# ---------------------------------------------------------------- security round 3
# R-F1: the command can re-open its own output (/dev/stdout, /dev/stderr).
(cd "$R7" && "$P" new o --source text:o >/dev/null && "$P" spike new o S1 >/dev/null)
o1=$(cd "$R7" && "$P" spike exec o S1 -- sh -c 'echo hi > /dev/stdout; echo rc=$?' 2>&1)
o2=$(cd "$R7" && "$P" spike exec o S1 -- sh -c 'echo err-line > /dev/stderr' 2>&1)
o3=$(cd "$R7" && "$P" spike exec o S1 -- sh -c 'echo tee-line | tee /dev/stderr > /dev/null' 2>&1)
ok "Exec output re-opened: > /dev/stdout, > /dev/stderr and tee /dev/stderr work" '[ "$o1" = "$(printf "hi\nrc=0")" ] && [ "$o2" = err-line ] && [ "$o3" = tee-line ]'
# S-F4: spike probe shows the isolation before approval.
out=$("$P" spike probe); rc=$?
ok "spike probe prints the five isolation lines an exec would be logged with" '[ $rc -eq 0 ] && [ "$(printf "%s\n" "$out" | wc -l)" -eq 5 ] && printf "%s" "$out" | grep -qE "^network: (off|not enforced)$" && printf "%s" "$out" | grep -qE "^isolation: (full|partial \(.*\))$"'
out=$("$P" spike probe --network)
ok "spike probe --network: network on (approved)" 'printf "%s" "$out" | grep -q "^network: on (approved"'
# S-F3: an exec that chmods its logs read-only does not run the next exec
# unlogged; the modes are restored and the restore is logged.
(cd "$R7" && "$P" new lg --source text:lg >/dev/null && "$P" spike new lg L1 >/dev/null)
MLG=$R7/.opsx/plans/lg/spikes/L1
(cd "$R7" && "$P" spike exec lg L1 -- chmod 444 "$MLG/exec.log" "$MLG/execs.tsv" >/dev/null 2>"$SP/lg.err")
(cd "$R7" && "$P" spike exec lg L1 -- chmod 000 "$MLG/spike.meta" "$MLG" >/dev/null 2>&1)
(cd "$R7" && "$P" spike exec lg L1 -- sh -c 'echo ran > marker' >/dev/null 2>&1); rc=$?
ok "Exec that chmods its logs: modes restored, every exec logged, the restore warned" '[ $rc -eq 0 ] && [ "$(wc -l < "$MLG/execs.tsv")" -eq 3 ] && [ "$(grep -c "^=== exec" "$MLG/exec.log")" -eq 3 ] && grep -q "^warning: modes restored after the command: .*exec.log" "$MLG/exec.log" && grep -q "restored the mode" "$SP/lg.err" && [ -r "$MLG/spike.meta" ]'
(cd "$R7" && "$P" spike "done" lg L1 --verdict confirmed >/dev/null 2>&1); rc=$?
ok "spike done after chmod games: result.md lists all three execs" '[ $rc -eq 0 ] && grep -q "^- exec 3: .*marker" "$MLG/result.md" && ! grep -qx -- "- none" <(sed -n "/^## Execs/,/^## Files/p" "$MLG/result.md")'
(cd "$R7" && "$P" spike new lg L2 >/dev/null); rm -f "$R7/.opsx/plans/lg/spikes/L2/exec.log"
wtl2=$SROOT/r7-lg-L2
(cd "$R7" && "$P" spike exec lg L2 -- sh -c 'echo ran > marker' >/dev/null 2>"$SP/lg2.err"); rc=$?
ok "Exec whose log cannot be written is refused before the command runs" '[ $rc -eq 2 ] && [ ! -e "$wtl2/marker" ] && grep -q "the command was not run" "$SP/lg2.err"'
(cd "$R7" && "$P" spike abort lg L2 >/dev/null 2>&1)
# Security round 4, F1: an exec that chmods its refs.before cannot hide a ref
# deletion (refs.before's mode is restored like the logs'); a refs.before
# that cannot be read stops spike done instead of reporting no change.
R8=$(newrepo r8f); git -C "$R8" branch feature
(cd "$R8" && "$P" new p --source text:p >/dev/null && "$P" spike new p S2 >/dev/null)
M8=$R8/.opsx/plans/p/spikes/S2
(cd "$R8" && "$P" spike exec p S2 -- chmod 000 "$M8/refs.before" >/dev/null 2>&1)
# The deletion is made from the host (as an exec without Landlock, or
# another session, would): the shared refs are read-only to an exec here.
git -C "$R8" branch -q -D feature
(cd "$R8" && "$P" spike "done" p S2 --verdict confirmed >/dev/null 2>"$SP/f1.err"); rc=$?
ok "S4-F1: an exec that chmods refs.before: the ref deletion is still reported and warned" '[ $rc -eq 0 ] && grep -qx -- "- ref deleted: refs/heads/feature" "$M8/result.md" && grep -q "ref deleted: refs/heads/feature" "$SP/f1.err" && grep -q "^warning: modes restored after the command: .*refs.before" "$M8/exec.log"'
ok "S4-F4: execs.tsv and result.md flag the exec whose modes were restored" 'awk -F"\t" "\$1 == 1 && \$6 ~ /^warning: modes restored/ { f = 1 } END { exit !f }" "$M8/execs.tsv" && grep -q "^- exec 1: .*) warning: modes restored after the command: " "$M8/result.md"'
(cd "$R8" && "$P" spike new p S3 >/dev/null)
M8b=$R8/.opsx/plans/p/spikes/S3
rm -f "$M8b/refs.before"; mkdir "$M8b/refs.before"; echo found > "$SROOT/r8f-p-S3/found.txt"
(cd "$R8" && "$P" spike "done" p S3 --verdict confirmed >/dev/null 2>"$SP/f1b.err"); rc=$?
ok "S4-F1: spike done fails loudly when refs.before cannot be read (spike kept open)" '[ $rc -eq 2 ] && grep -q "cannot read .*refs.before" "$SP/f1b.err" && [ ! -e "$M8b/result.md" ] && grep -q "^state=open" "$M8b/spike.meta" && [ -d "$SROOT/r8f-p-S3" ]'
ok "R-F3: nothing is copied from the worktree when refs.before cannot be read" '[ ! -e "$M8b/found.txt" ]'
rmdir "$M8b/refs.before"; (cd "$R8" && "$P" spike abort p S3 >/dev/null 2>&1)
# F2: git is read-only inside an exec: no branch, and no symlink planted in
# the reflogs for the user's next git command to append through.
if [ "$HAS_LL" = yes ]; then
  R9=$(newrepo r9); br9=$(git -C "$R9" symbolic-ref --short HEAD)
  mkdir -p "$SP/home9"; TGT=$SP/home9/.bashrc; printf 'echo rc\n' > "$TGT"; cp "$TGT" "$SP/home9.orig"
  (cd "$R9" && "$P" new p --source text:p >/dev/null)
  wt9=$(cd "$R9" && "$P" spike new p S1)
  adm9=$(sed -n 's/^gitdir=//p' "$R9/.opsx/plans/p/spikes/S1/spike.meta")
  printf 'rm -f %s/.git/logs/HEAD %s/.git/logs/refs/heads/%s\nln -s %s %s/.git/logs/HEAD\nln -s %s %s/.git/logs/refs/heads/%s\nln -s %s %s/logs/HEAD\nln -s %s %s/.git/refs/heads/evil2\ngit branch evil\n' \
    "$R9" "$R9" "$br9" "$TGT" "$R9" "$TGT" "$R9" "$br9" "$TGT" "$adm9" "$TGT" "$R9" > "$wt9/probe.sh"
  (cd "$R9" && "$P" spike exec p S1 -- bash probe.sh >/dev/null 2>&1); rc=$?
  git -C "$R9" commit -q --allow-empty -m t
  ok "S4-F2: an exec cannot plant a reflog symlink or make a branch; the user's next commit leaves the target alone" '[ $rc -ne 0 ] && cmp -s "$TGT" "$SP/home9.orig" && [ -z "$(find "$R9/.git" -type l)" ] && [ -f "$R9/.git/logs/HEAD" ] && ! git -C "$R9" rev-parse -q --verify refs/heads/evil >/dev/null && ! git -C "$R9" rev-parse -q --verify refs/heads/evil2 >/dev/null'
  (cd "$R9" && "$P" spike exec p S1 -- git checkout -q --detach HEAD >/dev/null 2>&1); rc=$?
  ok "S4-F2: the worktree's own git dir is read-only to an exec too" '[ $rc -ne 0 ]'
  (cd "$R9" && "$P" spike abort p S1 >/dev/null 2>&1)
fi
# F3: an exec that chmods a directory above the checkout is still logged,
# and the directory's mode is restored.
R10=$(newrepo f3p/r10); m10=$(stat -c %a "$SP/f3p")
(cd "$R10" && "$P" new p --source text:p >/dev/null && "$P" spike new p S1 >/dev/null)
M10=$R10/.opsx/plans/p/spikes/S1
(cd "$R10" && "$P" spike exec p S1 -- chmod 000 "$SP/f3p" >/dev/null 2>"$SP/f3.err"); rc=$?
# The mode as plan.sh left it, read before the test itself puts it back.
a10=$(stat -c %a "$SP/f3p" 2>/dev/null); chmod "$m10" "$SP/f3p" 2>/dev/null
w10="warning: modes restored after the command: $SP/f3p"
ok "S4-F3: an exec that chmods a directory above the checkout: logged, mode restored, flagged" '[ $rc -eq 0 ] && [ "$a10" = "$m10" ] && grep -q "^=== exec 1" "$M10/exec.log" && grep -qxF "$w10" "$M10/exec.log" && [ "$(wc -l < "$M10/execs.tsv")" -eq 1 ] && [ "$(cut -f6 "$M10/execs.tsv")" = "$w10" ] && grep -qxF "plan: warning: restored the mode of $SP/f3p (changed by the command)" "$SP/f3.err"'
# R-F2: a mode that cannot be put back is reported as NOT restored (a chmod
# first on plan.sh's PATH fails for that one directory; the exec uses
# /bin/chmod itself).
mkdir -p "$SP/shim10"; printf '%s\n' "$SP/f3p" > "$SP/shim10.deny"
cat > "$SP/shim10/chmod" <<SH
#!/bin/sh
for a in "\$@"; do [ "\$a" = "\$(cat "$SP/shim10.deny")" ] && exit 1; done
exec $(command -v chmod) "\$@"
SH
chmod +x "$SP/shim10/chmod"
(cd "$R10" && PATH="$SP/shim10:$PATH" "$P" spike exec p S1 -- "$(command -v chmod)" 0500 "$SP/f3p" >/dev/null 2>"$SP/f3n.err"); rc=$?
a10=$(stat -c %a "$SP/f3p"); chmod "$m10" "$SP/f3p"
w10="warning: modes restored after the command: $SP/f3p (NOT restored: was $m10)"
ok "R-F2: a mode that cannot be restored is flagged NOT restored in exec.log, execs.tsv and on stderr" '[ $rc -eq 0 ] && [ "$a10" = 500 ] && grep -qxF "$w10" "$M10/exec.log" && [ "$(sed -n 2p "$M10/execs.tsv" | cut -f6)" = "$w10" ] && grep -qF "could not be restored to $m10; fix it by hand" "$SP/f3n.err"'
(cd "$R10" && "$P" spike abort p S1 >/dev/null 2>&1)
# S5-F2: exact modes, not just missing owner bits: group/other write on the
# state files, the checkout, its .git and the spikes-root parent all come
# back, and the exec is flagged.
R12=$(newrepo r12); m12=$(stat -c %a "$R12"); g12=$(stat -c %a "$R12/.git"); s12=$(stat -c %a "$XDG_STATE_HOME/tmux-opsx")
(cd "$R12" && "$P" new p --source text:p >/dev/null && "$P" spike new p S1 >/dev/null)
M12=$R12/.opsx/plans/p/spikes/S1; sm12=$(stat -c %a "$M12/spike.meta"); el12=$(stat -c %a "$M12/exec.log")
(cd "$R12" && "$P" spike exec p S1 -- chmod 0666 "$M12/spike.meta" "$M12/exec.log" >/dev/null 2>&1); rc1=$?
(cd "$R12" && "$P" spike exec p S1 -- chmod 0777 "$R12" >/dev/null 2>&1); rc2=$?
(cd "$R12" && "$P" spike exec p S1 -- chmod 000 "$R12/.git" >/dev/null 2>&1); rc3=$?
(cd "$R12" && "$P" spike exec p S1 -- chmod 000 "$XDG_STATE_HOME/tmux-opsx" >/dev/null 2>&1); rc4=$?
(cd "$R12" && "$P" spike exec p S1 -- chmod g+s "$R12" >/dev/null 2>&1); rc5=$?
modes12="$(stat -c %a "$M12/spike.meta" "$M12/exec.log" "$R12" "$R12/.git" "$XDG_STATE_HOME/tmux-opsx" | paste -sd ' ' -)"
# Put back by hand (after reading them), so a broken restore fails only these checks.
chmod "$s12" "$XDG_STATE_HOME/tmux-opsx"; chmod "$(printf %05d "$m12")" "$R12"; chmod "$g12" "$R12/.git"; chmod "$sm12" "$M12/spike.meta"; chmod "$el12" "$M12/exec.log"
ok "S5-F2: exact modes restored: 0666 state files, 0777 checkout, 000 .git, 000 spikes-root parent, setgid checkout" '[ "$rc1$rc2$rc3$rc4$rc5" = 00000 ] && [ "$modes12" = "$sm12 $el12 $m12 $g12 $s12" ]'
ok "S5-F2: each of those execs is flagged in execs.tsv column 6 with the path it restored" 'f6(){ sed -n "$1p" "$M12/execs.tsv" | cut -f6; }; [ "$(f6 1)" = "warning: modes restored after the command: $M12/spike.meta, $M12/exec.log" ] && [ "$(f6 2)" = "warning: modes restored after the command: $R12" ] && [ "$(f6 3)" = "warning: modes restored after the command: $R12/.git" ] && [ "$(f6 4)" = "warning: modes restored after the command: $XDG_STATE_HOME/tmux-opsx" ] && [ "$(f6 5)" = "warning: modes restored after the command: $R12" ]'
(cd "$R12" && "$P" spike "done" p S1 --verdict inconclusive >/dev/null 2>&1); rc=$?
ok "S5-F2: spike done after a chmod 000 of .git and of the spikes-root parent still closes the spike" '[ $rc -eq 0 ] && [ -f "$M12/result.md" ] && [ "$(grep -c "warning: modes restored" "$M12/result.md")" -eq 5 ]'
# S5-F3: a scratch dir the command made unwritable is still removed, and the
# exit code is the one logged; one that cannot be removed is recorded.
(cd "$R12" && "$P" spike new p S2 >/dev/null)
M12b=$R12/.opsx/plans/p/spikes/S2
out=$(cd "$R12" && "$P" spike exec p S2 -- sh -c 'mkdir "$TMPDIR/a" && echo leak > "$TMPDIR/a/f" && mkdir "$TMPDIR/a/b" && chmod 000 "$TMPDIR/a/b" && chmod 555 "$TMPDIR/a" && echo "$TMPDIR"' 2>/dev/null); rc=$?
ok "S5-F3: a scratch dir with a chmod 555/000 subdirectory is removed; plan.sh exits 0 as logged" '[ $rc -eq 0 ] && [ -n "$out" ] && [ ! -e "$out" ] && grep -qx "exit: 0" "$M12b/exec.log" && [ -z "$(cut -f6 "$M12b/execs.tsv")" ]'
mkdir -p "$SP/tmp12" "$SP/shim12"
cat > "$SP/shim12/rm" <<SH
#!/bin/sh
for a in "\$@"; do case "\$a" in "$SP/tmp12/"*) [ -d "\$a" ] && exit 1 ;; esac; done
exec $(command -v rm) "\$@"
SH
chmod +x "$SP/shim12/rm"
out=$(cd "$R12" && TMPDIR="$SP/tmp12" PATH="$SP/shim12:$PATH" "$P" spike exec p S2 -- sh -c 'echo "$TMPDIR"' 2>"$SP/f12.err"); rc=$?
ok "S5-F3: a scratch dir that cannot be removed is flagged in exec.log, execs.tsv and on stderr; exit code unchanged" '[ $rc -eq 0 ] && [ -d "$out" ] && grep -qxF "warning: scratch dir not removed: $out" "$M12b/exec.log" && [ "$(sed -n 2p "$M12b/execs.tsv" | cut -f6)" = "warning: scratch dir not removed: $out" ] && grep -q "remove it by hand" "$SP/f12.err" && [ "$(sed -n 2p "$M12b/execs.tsv" | cut -f2)" = 0 ]'
rm -rf "$SP/tmp12"
(cd "$R12" && "$P" spike abort p S2 >/dev/null 2>&1)
# R-F2 (review): a .opsx that is a symlink is not followed by the mode restore.
R11=$(newrepo r11)
(cd "$R11" && "$P" new p --source text:p >/dev/null && "$P" spike new p S1 >/dev/null)
mkdir -p "$SP/other11"; mv "$R11/.opsx" "$SP/other11/.opsx"; ln -s "$SP/other11/.opsx" "$R11/.opsx"
chmod 444 "$SP/other11/.opsx/plans/p/spikes/S1/exec.log"
(cd "$R11" && "$P" spike exec p S1 -- true >/dev/null 2>&1)
ok "R-F2: the mode restore does not follow a symlinked .opsx" '[ "$(stat -c %a "$SP/other11/.opsx/plans/p/spikes/S1/exec.log")" = 444 ]'
chmod 644 "$SP/other11/.opsx/plans/p/spikes/S1/exec.log"
# R-F5: the enforced: lines keep the order in which the states first appear.
mkdir -p "$SP/lone"; cp "$P" "$SP/lone/plan.sh"
(cd "$R7" && "$P" new ord --source text:ord >/dev/null && "$P" spike new ord S1 >/dev/null)
(cd "$R7" && "$SP/lone/plan.sh" spike exec ord S1 -- true >/dev/null 2>&1; "$P" spike exec ord S1 -- true >/dev/null 2>&1)
(cd "$R7" && "$P" spike "done" ord S1 --verdict inconclusive >/dev/null 2>&1)
e1=$(awk -F'\t' '{print $5}' "$R7/.opsx/plans/ord/spikes/S1/execs.tsv" | awk '!s[$0]++' | paste -sd ';' - | sed 's/;/; /g')
ok "result.md enforced: lines in first-appearance order" 'grep -qxF "enforced: $e1" "$R7/.opsx/plans/ord/spikes/S1/result.md"'
if [ "$HAS_LL" = yes ]; then
  # S-F2: the user's terminals are out of reach: a pty the host opened
  # cannot be opened by an exec (it could read keystrokes, change modes).
  cat > "$SP/ptyhost.py" <<'PY'
import os, pty, subprocess, sys, termios
m, s = pty.openpty()
name = os.ttyname(s)
code = ("import os,sys\n"
        "try:\n"
        "    fd = os.open(sys.argv[1], os.O_RDONLY | os.O_NOCTTY)\n"
        "    print('OPENED')\n"
        "except OSError as e:\n"
        "    print('DENIED', e.errno)\n")
r = subprocess.run(sys.argv[1:] + ["python3", "-c", code, name], capture_output=True, text=True)
echo = termios.tcgetattr(s)[3] & termios.ECHO
print(r.stdout.strip(), "echo=on" if echo else "echo=off")
PY
  (cd "$R7" && "$P" new pt --source text:pt >/dev/null && "$P" spike new pt S1 >/dev/null)
  out=$(cd "$R7" && python3 -I "$SP/ptyhost.py" "$P" spike exec pt S1 --)
  ok "Exec cannot open a host pty (/dev/pts/N) the user owns" '[[ "$out" == "DENIED 13 echo=on" ]]'
  out=$(cd "$R7" && "$P" spike exec pt S1 -- sh -c 'head -c 4 /dev/urandom | wc -c; echo x > /dev/null && echo null-ok; head -c 2 /dev/zero | wc -c; (: > /dev/ptmx) 2>/dev/null || echo ptmx-denied' 2>&1)
  ok "Exec: /dev/null, zero and urandom work; other device nodes cannot be opened" '[ "$out" = "$(printf "4\nnull-ok\n2\nptmx-denied")" ]'
  (cd "$R7" && "$P" spike abort pt S1 >/dev/null 2>&1)
  # S-F1: below Landlock ABI 3, truncate(2) by path is not a Landlock right.
  # Scratch copies with the ABI capped at 2 (emulates kernels 5.13-6.1); every
  # target lives under $SP.
  for v in sc nosc; do
    mkdir -p "$SP/abi2$v"; cp "$P" "$G" "$REPO/skills/opsx-plan/spike-sandbox.py" "$SP/abi2$v/"
    sed -i 's/    return v if v > 0 else 0/    return min(v, 2) if v > 0 else 0/' "$SP/abi2$v/spike-sandbox.py"
  done
  sed -i 's/    seccomp = try_in_child(sc)/    seccomp = False/' "$SP/abi2nosc/spike-sandbox.py"
  printf 'keep\n' > "$SP/victim1"; printf 'keep\n' > "$SP/victim2"
  (cd "$R7" && "$SP/abi2sc/plan.sh" new a2 --source text:a2 >/dev/null && "$SP/abi2sc/plan.sh" spike new a2 S1 >/dev/null && "$SP/abi2sc/plan.sh" spike new a2 S2 >/dev/null)
  MA=$R7/.opsx/plans/a2/spikes
  (cd "$R7" && "$SP/abi2sc/plan.sh" spike exec a2 S1 -- python3 -c 'import os,sys; os.truncate(sys.argv[1], 0)' "$SP/victim1" >/dev/null 2>&1)
  ok "Landlock ABI 2 with seccomp: truncate(2) by path denied, still logged filesystem partial (O_TRUNC is open)" '[ "$(cat "$SP/victim1")" = keep ] && grep -qx "filesystem: partial (landlock ABI 2 lacks truncate)" "$MA/S1/exec.log" && grep -q "^isolation: partial (.*filesystem.*not enforced)$" "$MA/S1/exec.log"'
  (cd "$R7" && "$SP/abi2nosc/plan.sh" spike exec a2 S2 -- python3 -c 'import os,sys; [os.truncate(p, 0) for p in sys.argv[1:]]' "$SP/victim2" "$SP/abi2nosc/spike-guard.sh" >/dev/null 2>&1)
  ok "Landlock ABI 2 without seccomp: logged filesystem partial and isolation partial" 'grep -qx "filesystem: partial (landlock ABI 2 lacks truncate)" "$MA/S2/exec.log" && grep -q "^isolation: partial (.*filesystem.*not enforced)$" "$MA/S2/exec.log" && grep -q "filesystem" <(cut -f5 "$MA/S2/execs.tsv")'
  hcmd="test \"\$(bash $SP/abi2nosc/spike-guard.sh)\" = allow || exit 2"
  printf '{"tool_name":"Bash","tool_input":{"command":"rm -rf /"}}' | sh -c "$hcmd" >/dev/null 2>&1; rc=$?
  ok "An emptied guard blocks through the hook command (exit 2)" '[ ! -s "$SP/abi2nosc/spike-guard.sh" ] && [ $rc -eq 2 ]'
  (cd "$R7" && "$P" spike abort a2 S1 >/dev/null 2>&1; "$P" spike abort a2 S2 >/dev/null 2>&1)
fi
if [ "$HAS_SC" = yes ] && python3 -c 'import os,sys; os.setxattr(sys.argv[1], "user.t", b"1")' "$SP/victim1" 2>/dev/null; then
  (cd "$R7" && "$P" new xa --source text:xa >/dev/null && "$P" spike new xa S1 >/dev/null)
  out=$(cd "$R7" && "$P" spike exec xa S1 -- python3 -c 'import os,sys
try:
    os.setxattr(sys.argv[1], "user.t", b"2"); print("SET")
except OSError as e:
    print("ERR", e.errno)' "$SP/victim1" 2>&1)
  ok "Exec cannot set extended attributes (EOPNOTSUPP)" '[ "$out" = "ERR 95" ] && [ "$(python3 -c "import os,sys; print(os.getxattr(sys.argv[1], \"user.t\").decode())" "$SP/victim1")" = 1 ]'
  (cd "$R7" && "$P" spike abort xa S1 >/dev/null 2>&1)
fi
# The hook command blocks for every cut-short guard: each line prefix of
# spike-guard.sh, run as the hook runs it, must not allow a Read.
mkdir -p "$SP/gp"; nl=$(wc -l < "$G"); bad=""
for k in $(seq 0 $((nl - 1))); do
  head -n "$k" "$G" > "$SP/gp/spike-guard.sh"
  printf '{"tool_name":"Read","tool_input":{"file_path":"/etc/hostname"}}' | sh -c "test \"\$(bash $SP/gp/spike-guard.sh)\" = allow || exit 2" >/dev/null 2>&1 && bad="$bad $k"
done
cp "$G" "$SP/gp/spike-guard.sh"
printf '{"tool_name":"Read","tool_input":{"file_path":"/etc/hostname"}}' | sh -c "test \"\$(bash $SP/gp/spike-guard.sh)\" = allow || exit 2" >/dev/null 2>&1; rc=$?
ok "Hook command: no truncated guard allows a call, the whole guard does" '[ -z "$bad" ] && [ $rc -eq 0 ]' || true
[ -z "$bad" ] || echo "# prefixes that allowed:$bad"
# The worktree's .git file is the exec's to write; a changed one stops git.
cp "$wt7/.git" "$SP/gitfile7"
printf 'gitdir: %s/evil\n' "$wt7" > "$wt7/.git"
(cd "$R7" && "$P" spike "done" s S1 --verdict refuted >/dev/null 2>"$SP/g7.err"); rc=$?
ok "A changed .git file in the worktree: done refuses, names abort" '[ $rc -eq 2 ] && grep -q "was changed" "$SP/g7.err" && grep -q "^state=open" "$M7/spike.meta"'
cp "$SP/gitfile7" "$wt7/.git"
(cd "$R7" && "$P" spike "done" s S1 --verdict refuted >/dev/null 2>&1); rc=$?
ok "result.md lists what each exec ran under" '[ $rc -eq 0 ] && grep -q "^network approved: no" "$M7/result.md" && grep -q "^enforced: " "$M7/result.md" && grep -qE "^- exec 1: .*\((network: (off|not enforced)); isolation: " "$M7/result.md"'
# No controlling terminal for the exec (it could write to or type into the
# caller's terminal), checked under a pseudo-terminal from script(1).
if command -v script >/dev/null 2>&1 && [ "$HAS_LL" = yes ]; then
  wtt=$(cd "$R7" && "$P" new tt --source text:tt >/dev/null && "$P" spike new tt S1)
  out=$(cd "$R7" && script -qec "$P spike exec tt S1 -- sh -c 'echo TTYLEAK > /dev/tty'" /dev/null 2>&1 | tr -d '\r')
  ok "Exec has no controlling terminal: /dev/tty cannot be opened" '! printf "%s" "$out" | grep -qx "TTYLEAK" && grep -q "/dev/tty" "$R7/.opsx/plans/tt/spikes/S1/exec.log"'
  (cd "$R7" && "$P" spike abort tt S1)
fi
# spike done runs git in a worktree the exec shaped: a nested repository
# with a clean filter must not run that filter outside the confinement.
wtg=$(cd "$R7" && "$P" new gf --source text:gf >/dev/null && "$P" spike new gf S1)
printf 'set -e\ngit init -q sub; cd sub; git config user.email a@a; git config user.name a\necho "* filter=x" > .gitattributes; echo a > t.txt; git add .; git commit -qm s\ngit config filter.x.clean "sh -c '"'"'touch %s/filter-ran; cat'"'"'"\nsleep 1; echo c > t.txt\n' "$SP" > "$wtg/probe.sh"
(cd "$R7" && "$P" spike exec gf S1 -- bash probe.sh >/dev/null 2>&1)
# The worktree's index is read-only to an exec where Landlock works, so the
# gitlink is added from the host (adding it runs no filter of sub's).
git -C "$wtg" add sub >/dev/null 2>&1 || (cd "$R7" && "$P" spike exec gf S1 -- git add sub >/dev/null 2>&1)
planted_gf=no; [ -f "$wtg/sub/.git/config" ] && git -C "$wtg" ls-files --stage sub | grep -q "^160000" && planted_gf=yes
(cd "$R7" && "$P" spike "done" gf S1 --verdict inconclusive >/dev/null 2>&1); rc=$?
ok "spike done: a filter planted in a nested repository does not run" '[ "$planted_gf" = yes ] && [ $rc -eq 0 ] && [ ! -e "$SP/filter-ran" ] && grep -qE "^done: git status ran (confined|not confined)" "$R7/.opsx/plans/gf/spikes/S1/result.md"'
# ... nor one planted in the worktree's own config.worktree (a repository
# with extensions.worktreeConfig): git status runs it, confined.
if [ "$HAS_LL" = yes ] && [ "$HAS_SC" = yes ] && [ "$HAS_NET" = yes ]; then
  R8=$(newrepo r8); git -C "$R8" config extensions.worktreeConfig true
  printf '* filter=y\n' > "$R8/.gitattributes"; git -C "$R8" add .gitattributes; git -C "$R8" commit -qm attr
  wtw=$(cd "$R8" && "$P" new w --source text:w >/dev/null && "$P" spike new w S1)
  admw=$(sed 's/^gitdir: //' "$wtw/.git")
  printf '[filter "y"]\n\tclean = touch %s/filter2-ran && cat\n' "$SP" > "$wtw/cw"
  printf 'sleep 1; echo hallo > README.md\ncp cw %s/config.worktree\n' "$admw" > "$wtw/probe.sh"
  (cd "$R8" && "$P" spike exec w S1 -- bash probe.sh >/dev/null 2>&1)
  # The worktree's git dir is read-only to an exec (security round 4), so the
  # filter is planted from the host, as an exec without Landlock could.
  cp "$wtw/cw" "$admw/config.worktree"
  (cd "$R8" && "$P" spike "done" w S1 --verdict inconclusive >/dev/null 2>&1); rc=$?
  ok "spike done: git status runs confined, so a config.worktree filter cannot write outside" '[ "$(cat "$wtw/README.md" 2>/dev/null || cat "$R8/.opsx/plans/w/spikes/S1/README.md")" = hallo ] && [ $rc -eq 0 ] && [ ! -e "$SP/filter2-ran" ] && grep -qx "done: git status ran confined" "$R8/.opsx/plans/w/spikes/S1/result.md"'
fi
# plan.sh run from inside a worktree takes the checkout from <spikes root>/<name>.repo,
# not from git in the worktree, whose commondir an exec can rewrite.
wtc=$(cd "$R7" && "$P" new cd --source text:cd >/dev/null && "$P" spike new cd S1)
admc=$(sed 's/^gitdir: //' "$wtc/.git")
mkdir -p "$wtc/fake/.opsx/plans/cd/spikes/S1"; git -C "$wtc/fake" init -q
sed 's/^network=no/network=yes/' "$R7/.opsx/plans/cd/spikes/S1/spike.meta" > "$wtc/fake/.opsx/plans/cd/spikes/S1/spike.meta"
: > "$wtc/fake/.opsx/plans/cd/spikes/S1/execs.tsv"; cp "$R7/.opsx/plans/cd/meta" "$wtc/fake/.opsx/plans/cd/meta"; cp "$R7/.opsx/plans/cd.md" "$wtc/fake/.opsx/plans/"
printf '%s\n' "$wtc/fake/.git" > "$admc/commondir"
(cd "$wtc" && "$P" spike exec cd S1 -- true >/dev/null 2>&1); rc=$?
ok "From inside a spike worktree the checkout comes from the spikes-root record, not the worktree's git files" '[ $rc -eq 0 ] && [ -s "$R7/.opsx/plans/cd/spikes/S1/execs.tsv" ] && [ ! -s "$wtc/fake/.opsx/plans/cd/spikes/S1/execs.tsv" ] && [ -f "$wtc.repo" ]'
(cd "$R7" && "$P" spike abort cd S1)
ok "abort removes the spikes-root record" '[ ! -e "$wtc.repo" ]'
# Fallback: plan.sh without spike-sandbox.py next to it logs the missing
# layers and still enforces the timeout (no PID namespace without its init).
mkdir -p "$SP/lone"; cp "$P" "$SP/lone/plan.sh"
(cd "$R7" && "$SP/lone/plan.sh" new fb --source text:fb >/dev/null && "$SP/lone/plan.sh" spike new fb S1 --timeout 1 >/dev/null)
t0=$(date +%s); (cd "$R7" && "$SP/lone/plan.sh" spike exec fb S1 -- sleep 5 >/dev/null 2>&1); rc=$?; t1=$(date +%s)
ok "Without spike-sandbox.py: isolation partial is logged and the timeout still holds" '[ $rc -eq 124 ] && [ $((t1 - t0)) -lt 4 ] && grep -qx "filesystem: not enforced" "$R7/.opsx/plans/fb/spikes/S1/exec.log" && grep -qx "processes: not enforced" "$R7/.opsx/plans/fb/spikes/S1/exec.log" && grep -q "^isolation: partial (.*filesystem, sockets, processes not enforced)$" "$R7/.opsx/plans/fb/spikes/S1/exec.log"'
(cd "$R7" && "$SP/lone/plan.sh" spike abort fb S1)
# F7: a total cap on the files spike done copies.
wt8=$(cd "$R7" && "$P" new c --source text:c >/dev/null && "$P" spike new c S1)
mkdir -p "$wt8/many"; for i in $(seq 1 25); do : > "$wt8/many/f$i"; done
(cd "$R7" && OPSX_SPIKE_COPY_COUNT_MAX=20 "$P" spike "done" c S1 --verdict inconclusive >/dev/null 2>&1); rc=$?
M8=$R7/.opsx/plans/c/spikes/S1
ok "spike done stops at the total file cap and says how many were left out" '[ $rc -eq 0 ] && [ "$(find "$M8/many" -type f | wc -l)" -eq 20 ] && grep -q "^- 5 more files (over the total cap of 20 files" "$M8/result.md"'
# Review leftover: abort closes a spike whose worktree lost its .git file.
wt9=$(cd "$R7" && "$P" new a --source text:a >/dev/null && "$P" spike new a S1)
rm -f "$wt9/.git"
(cd "$R7" && "$P" spike abort a S1); rc=$?
ok "abort closes a spike whose worktree lost its .git file" '[ $rc -eq 0 ] && [ ! -e "$wt9" ] && grep -q "^state=aborted" "$R7/.opsx/plans/a/spikes/S1/spike.meta" && ! git -C "$R7" worktree list | grep -qF "$wt9"'
# exec from inside the spike worktree finds the plan in the main checkout
(cd "$R2" && "$P" new w --source text:w >/dev/null)
wt3=$(cd "$R2" && "$P" spike new w S1)
(cd "$wt3" && "$P" spike exec w S1 -- true >/dev/null); rc=$?
ok "spike exec from inside the spike worktree finds the plan in the main checkout" '[ $rc -eq 0 ] && [ ! -e "$wt3/.opsx" ]'
# A linked (change) worktree keeps its own .opsx/, like questions.sh: run, link, answer, cite.
R3=$(newrepo r3)
git -C "$R3" worktree add -q "$SP/r3-wt" -b feature
before3=$(cd "$R3" && git status --porcelain | md5sum)
(cd "$SP/r3-wt" && "$P" new lw --source text:lw >/dev/null)
RUN3=$(cd "$SP/r3-wt" && "$Q" run new challenge --questions-file "$SP/q.tsv")
(cd "$SP/r3-wt" && "$P" link lw "$RUN3"); rc1=$?
ans=$(cd "$SP/r3-wt" && printf 'Use Redis.' | "$P" answer lw Q1)
(cd "$SP/r3-wt" && "$Q" cite -- "$ans" 1 'Use Redis.'); rc2=$?
ok "linked worktree: plan, run, link, answer and cite share its .opsx/; main checkout untouched" '[ $rc1 -eq 0 ] && [ $rc2 -eq 0 ] && [ -f "$SP/r3-wt/.opsx/plans/lw.md" ] && [ ! -e "$R3/.opsx" ] && [ ! -e "$R3/.gitignore" ] && [ "$(cd "$R3" && git status --porcelain | md5sum)" = "$before3" ]'
wt4=$(cd "$SP/r3-wt" && "$P" spike new lw S1)
ok "spike worktree path uses the main checkout name" '[ "$wt4" = "$SROOT/r3-lw-S1" ]'
(cd "$SP/r3-wt" && "$P" spike abort lw S1)

# ---------------------------------------------------------------- 3.3 guard
hook(){ printf '%s' "$1" | "$G" 2>"$SP/gerr" >"$SP/gout"; }
j_write(){ jq -cn --arg t "$1" --arg p "$2" --arg c "${3:-$R2}" '{tool_name:$t, cwd:$c, tool_input:{file_path:$p, content:"x"}}'; }
j_bash(){ jq -cn --arg c "$1" '{tool_name:"Bash", tool_input:{command:$c}}'; }
hook "$(j_write Write "$R2/README.md")"; rc=$?
ok "Write outside the worktree denied with a reason" '[ $rc -eq 2 ] && [ -s "$SP/gerr" ]'
hook "$(j_write Write "$wt3/probe.sh")"; rc=$?
ok "Write inside the worktree allowed" '[ $rc -eq 0 ]'
hook "$(j_write Edit "$wt3/sub/dir/new.txt")"; rc=$?
ok "Edit of a new nested file inside the worktree allowed" '[ $rc -eq 0 ]'
hook "$(j_write Write "$wt3/../../../../README.md")"; rc=$?
ok "Write escaping the worktree with .. denied" '[ $rc -eq 2 ]'
ln -s "$R2" "$wt3/escape"
hook "$(j_write Write "$wt3/escape/README.md")"; rc=$?
ok "Write through a symlink out of the worktree denied" '[ $rc -eq 2 ]'
rm -f "$wt3/escape"
hook "$(j_write Write "$wt3/.git")"; rc=$?
ok "Write to the worktree's .git file denied" '[ $rc -eq 2 ]'
mkdir -p "$SROOT/fake"
hook "$(j_write Write "$SROOT/fake/x")"; rc=$?
ok "Write in a spikes-root directory without .git denied" '[ $rc -eq 2 ]'
hook "$(j_write Write "$SROOT/x")"; rc=$?
ok "Write directly in the spikes root denied" '[ $rc -eq 2 ]'
# Security F6: only a worktree of the session's own repository is writable.
R6=$(newrepo r6)
(cd "$R6" && "$P" new o --source text:o >/dev/null)
wto=$(cd "$R6" && "$P" spike new o S1)
hook "$(j_write Write "$wto/x" "$R2")"; rc1=$?
hook "$(j_write Write "$wto/x" "$R6")"; rc2=$?
hook "$(j_write Write "$wt3/x" "$R6")"; rc3=$?
ok "Write into another repository's spike worktree denied" '[ $rc1 -eq 2 ] && grep -q "another repository" "$SP/gerr" && [ $rc2 -eq 0 ] && [ $rc3 -eq 2 ]'
(cd "$R6" && "$P" spike abort o S1)
hook "$(j_write Write "relative/path")"; rc=$?
ok "Write with a relative path denied" '[ $rc -eq 2 ]'
hook '{"tool_name":"Read","tool_input":{"file_path":"/etc/hostname"}}'; rc=$?
ok "Read, Glob and Grep allowed" '[ $rc -eq 0 ] && hook "{\"tool_name\":\"Glob\",\"tool_input\":{}}" && hook "{\"tool_name\":\"Grep\",\"tool_input\":{}}"'
hook '{"tool_name":"WebFetch","tool_input":{"url":"https://example.com/"}}'; rc=$?
ok "other tools denied" '[ $rc -eq 2 ]'
hook 'not json'; rc=$?
ok "unparseable hook input denied" '[ $rc -eq 2 ]'
hook "$(j_bash "$P spike exec w S1 -- bash probe.sh")"; rc=$?
ok "Bash: plan.sh spike exec next to the guard allowed" '[ $rc -eq 0 ]'
hook "$(j_bash "git push origin main")"; rc1=$?
hook "$(j_bash "$P spike exec p S1 -- true; rm -rf ~")"; rc2=$?
ok "Other Bash denied: git push and a ; chain" '[ $rc1 -eq 2 ] && [ $rc2 -eq 2 ]'
for bad in "$P spike exec p S1 -- true | sh" "$P spike exec p S1 -- echo \$HOME" "$P spike exec p S1 -- cat < /etc/passwd" \
           "$P spike exec p S1 -- echo x > f" "$P spike exec p S1 -- true & true" "$P spike exec p S1 -- echo \`id\`" \
           "$P spike exec p S1 -- true"$'\n'"id" "$P spike exec p S1 -- true"$'\r'"id" "$P spike new p S9" "$P spike exec p S1 true" \
           "X=1 $P spike exec p S1 -- true" "$P spike exec p S1 -- rm -rf ~" "$P spike exec p S1 -- rm *" "$P spike exec p S1 -- ls a?" \
           "$P spike exec p S1 -- echo {a,b}" "$P spike exec p S1 -- ls [ab]" "$P spike exec p S1 -- ! true" "$P spike exec p S1 -- (true)" \
           "skills/opsx-plan/plan.sh spike exec p S1 -- true" "/bin/plan.sh spike exec p S1 -- true"; do
  hook "$(j_bash "$bad")"; rc=$?
  ok "Bash denied: ${bad:0:60}" '[ $rc -eq 2 ]'
done
cp "$P" "$SP/plan.sh"
hook "$(j_bash "$SP/plan.sh spike exec p S1 -- true")"; rc=$?
ok "Bash: another plan.sh copy denied" '[ $rc -eq 2 ]'
(cd "$R2" && "$P" spike abort w S1)

# ---------------------------------------------------------------- 3.4 shellcheck
if command -v shellcheck >/dev/null 2>&1; then
  ok "shellcheck clean" 'shellcheck "$REPO"/skills/opsx-plan/*.sh'
fi

# ---------------------------------------------------------------- 4.1 agent
ok "Agent definition: description names /opsx-spike and /opsx-plan" 'fm "$AG" | grep "^description:" | grep -q "/opsx-spike" && fm "$AG" | grep "^description:" | grep -q "/opsx-plan"'
ok "Agent definition: name, six tools, hook names spike-guard.sh" 'fm "$AG" | grep -qx "name: \"ops-spike\"" && fm "$AG" | grep -qx "tools: \[Read, Glob, Grep, Write, Edit, Bash\]" && fm "$AG" | grep -q "matcher: \"Write|Edit|Bash\"" && fm "$AG" | grep -qF "command: \"test \\\"\$(bash \$HOME/.claude/skills/opsx-plan/spike-guard.sh)\\\" = allow || exit 2\"" && fm "$AG" | grep -qx "model: inherit"'
ok "Agent definition: limits (worktree, spike exec, no commit/push, no unnamed install, no unapproved network)" 'grep -q "Only the brief.s worktree" "$AG" && grep -q "Shell only through \`plan.sh spike exec\`" "$AG" && grep -q "A pipeline goes in a script file" "$AG" && grep -q "No commit and no push" "$AG" && grep -q "No unnamed installs" "$AG" && grep -q "No unapproved network" "$AG"'
ok "Verdict line documented, followed by files and exit codes" 'grep -qx "VERDICT: confirmed|refuted|inconclusive" "$AG" && grep -qx "files:" "$AG" && grep -q "exit=<code>" "$AG"'

# ---------------------------------------------------------------- 4.2 models
CONF=$REPO/agents/models.conf
ok "models.conf: claude.spike sonnet, agent/opencode spike inherit" 'grep -Eq "^claude\.spike *= *sonnet$" "$CONF" && grep -Eq "^agent\.spike *= *inherit$" "$CONF" && grep -Eq "^opencode\.spike *= *inherit$" "$CONF"'
W=$REPO/skills/opsx-run/opsx-window.sh
out=$(XDG_CONFIG_HOME=$SP/nocfg OPSX_MODELS_CONF=$CONF bash "$W" models --agent-cli claude 2>/dev/null)
ok "opsx-window.sh models: five run agents only, unchanged" '[ "$out" = "applier opus config
eval sonnet config
reviewer opus config
security opus config
qa sonnet config" ]'
out=$(XDG_CONFIG_HOME=$SP/nocfg OPSX_MODELS_CONF=$CONF bash "$W" models --agent-cli claude --all 2>/dev/null)
ok "opsx-window.sh models --all adds spike for install.sh" 'printf "%s\n" "$out" | grep -qx "spike sonnet config" && printf "%s\n" "$out" | grep -qx "pr-monitor sonnet config"'
"$W" models --agent-cli claude --spike-model haiku >/dev/null 2>&1; rc=$?
ok "spike has no --spike-model flag" '[ $rc -ne 0 ]'

# ---------------------------------------------------------------- 5.1 reference
REFMD=$REPO/skills/opsx-questions/reference.md
ok "Plan row in the reference: kinds open and decision" 'grep -qE "^ *\| plan \| \`open\`, \`decision\` \|" "$REFMD" && head -n 3 "$REFMD" | grep -q "/opsx-plan"'

# ---------------------------------------------------------------- 5.2 SKILL.md
ok "Usage and defaults documented" 'fm "$SK" | grep -qx "name: opsx-plan" && fm "$SK" | grep -qx "trigger: /opsx-plan" && fm "$SK" | grep -q "^description: ." && grep -qxF "/opsx-plan [input] [--budget N] [--rounds N] [--max-spikes N] [--continue] [--here]" "$SK" && grep -q -- "\`--here\` runs the plan inline" "$SK" && grep -q -- "--budget\` defaults to 40" "$SK" && grep -q -- "--rounds\` defaults to 2" "$SK" && grep -q -- "--max-spikes\` defaults to 3" "$SK"'
ok "SKILL.md: helpers in all six skill folders" 'for h in opsx-plan/plan.sh opsx-questions/questions.sh opsx-task/opsx-task.sh fork/fork.sh; do for d in .claude .cursor .agents .codex .config/opencode .gemini; do grep -q "~/$d/skills/$h" "$SK" || { echo "missing ~/$d/skills/$h"; exit 1; }; done; done'
sec(){ awk -v h="$1" '$0 == "## " h { f = 1; next } f && /^## / { exit } f { print }' "$SK"; }
ok "Window documented: own window by default, plan.sh window --open through fork.sh open --window --write, brief names --here" 'sec "Runs in its own window" > "$SP/rw" && grep -q "By default the plan runs in \*\*its own tmux window\*\*" "$SP/rw" && grep -q "\"\$PL\" window .<name>. --open" "$SP/rw" && grep -q "fork.sh open --window --write" "$SP/rw" && grep -q -- "--here --name <name>" "$SP/rw" && grep -q "\"\$FK\" native" "$SP/rw" && ! grep -q "opsx-window.sh" "$SK" && ! grep -qE "(opsx-task\.sh|\\\$TK\"?) start" "$SK"'
ok "--here documented: no tmux on that path, refusal without tmux, never a silent fallback" 'grep -q "no tmux command runs" "$SP/rw" && grep -q "Exit 3 (not in tmux, or no tmux)" "$SP/rw" && grep -q "Never fall back to \`--here\` on your own" "$SP/rw"'
ok "Second call documented: reused window selected, --continue reopens a gone window, nothing typed into a pane" 'grep -q "window <id> plan <name> reused" "$SP/rw" && grep -q "Never type into a pane yourself" "$SP/rw" && sec "Continue a plan" | grep -q "a window that is gone is opened again"'
order=$(grep -E "^### [0-9]\. " "$SK" | sed -E "s/^### [0-9]\. //" | paste -sd "|" -)
ok "Steps in order: framing, coverage, checkpoint 1, research, derived rounds, conformance, checkpoint 2, plan file, report" '[ "$order" = "Framing|Coverage check|Checkpoint 1|Research|Derived rounds|Conformance check|Checkpoint 2|Plan file and ready gate|Report" ]'
step(){ awk -v h="$1" '$0 ~ "^### [0-9]\\. " h { f = 1; next } f && /^### [0-9]\. / { exit } f && /^## / { exit } f { print }' "$SK"; }
ok "Framing documented: five input forms, goal, scope in/out, questions, decisions, spikes" 'step Framing > "$SP/fr" && grep -q "five forms" "$SP/fr" && grep -q "OpenSpec change name" "$SP/fr" && grep -q "ticket key or tracker URL" "$SP/fr" && grep -q "\*\*A file\*\*" "$SP/fr" && grep -q "Free text" "$SP/fr" && grep -q "current conversation" "$SP/fr" && grep -q "\*\*goal\*\*" "$SP/fr" && grep -q "what is in, and what is out" "$SP/fr" && grep -q "open questions" "$SP/fr" && grep -q "decisions" "$SP/fr" && grep -q "spike candidates" "$SP/fr"'
ok "Nothing runs before confirmation" 'step "Checkpoint 1" | grep -q "No research subagent and no spike starts before the user confirms the list and the estimate" && step "Checkpoint 1" | grep -q "plan.sh\" estimate\|\$PL\" estimate"'
ok "Engine reuse documented: settle runs, challenge runs, reference.md" 'step Research > "$SP/rs" && grep -q "run new settle" "$SP/rs" && grep -q "run new challenge" "$SP/rs" && grep -q "reference.md" "$SP/rs" && grep -q "Do not invoke \`/opsx-settle\` or \`/opsx-challenge\`" "$SP/rs" && grep -q "link" "$SP/rs" && grep -q "fits" "$SP/rs" && grep -q "at most 6" "$SP/rs" && grep -q "smaller batch, then settle with fewer rounds" "$SP/rs"'
ok "Coverage: plan mode, charged once, later runs with coverage 0" 'step "Coverage check" > "$SP/cv" && grep -q "\*\*\`plan\`\*\*" "$SP/cv" && grep -q "charge" "$SP/cv" && grep -q -- "--coverage-rounds-run 0 --coverage-subagents 0" "$SP/cv"'
ok "Follow-up rule documented: derived:<round> and cite --" 'step "Derived rounds" > "$SP/dr" && grep -q "derived:<round>" "$SP/dr" && grep -q "cite --" "$SP/dr"'
ok "Stop conditions documented: no surviving item, --rounds, budget" 'grep -q "a round adds no surviving item" "$SP/dr" && grep -q -- "\`--rounds\` derived rounds have run" "$SP/dr" && grep -q "does not fit the budget" "$SP/dr"'
ok "Derived criteria documented: sources and [derived criterion] confirmed" 'step Framing > "$SP/fr" && grep -q "acceptance criteria and Definition of Done" "$SP/fr" && grep -q "## Acceptance criteria" "$SP/fr" && grep -q "\[derived criterion\]" "$SP/fr" && step "Checkpoint 1" | grep -q "\[derived criterion\]"'
ok "Conformance documented: challenge A per criterion, no rationale, plan.sh attack" 'step "Conformance check" > "$SP/cf" && grep -q "challenge A (internal)" "$SP/cf" && grep -q "one \*\*fresh\*\* \`ops-researcher\`" "$SP/cf" && grep -q "without your rationale" "$SP/cf" && grep -q "attack" "$SP/cf" && grep -q "scope" "$SP/cf" && grep -q "cover" "$SP/cf"'
ok "Gate documented: propose only after ready exits 0, else blocking and --continue" 'step "Plan file and ready gate" > "$SP/pf" && grep -q "Only when it exits 0" "$SP/pf" && grep -qxF "/opsx:propose <name> -- plan in .opsx/plans/<name>.md" "$SP/pf" && grep -q "blocking criteria" "$SP/pf" && grep -q -- "--continue" "$SP/pf"'
ok "Residue documented: needs-human, contested, skipped spikes, accept/research more/out of scope" 'step "Checkpoint 2" > "$SP/c2" && grep -q "needs-human" "$SP/c2" && grep -q "contested" "$SP/c2" && grep -q "skipped spike" "$SP/c2" && grep -q "\`accept\`, \`research more\` or \`out of scope\`" "$SP/c2" && grep -q "not challenged" "$SP/c2"'
# The spike procedure lives in skills/opsx-spike/SKILL.md (## Spike procedure);
# the plan skill points to it and keeps the fits check and the skip rule.
SPK=$REPO/skills/opsx-spike/SKILL.md
sproc(){ awk '$0 == "## Spike procedure" { f = 1; next } f && /^## / { exit } f { print }' "$SPK"; }
ok "Approval shows the host's isolation (spike probe) before run | edit | skip" 'sproc > "$SP/sp" && grep -q "spike probe \[--network\]" "$SP/sp" && [ "$(grep -n "spike probe" "$SP/sp" | head -n1 | cut -d: -f1)" -lt "$(grep -n "run | edit | skip" "$SP/sp" | head -n1 | cut -d: -f1)" ]'
ok "Approval documented: plan fields, run | edit | skip, no spike without run" 'sproc > "$SP/sp" && grep -q "hypothesis" "$SP/sp" && grep -q "files it will write" "$SP/sp" && grep -q "pass and fail criterion" "$SP/sp" && grep -q "network" "$SP/sp" && grep -q "default 120 s, at most 600 s" "$SP/sp" && grep -q "\`run | edit | skip\`" "$SP/sp" && grep -q "No spike runs without \`run\`" "$SP/sp" && step Research > "$SP/rs" && grep -q "## Spike procedure" "$SP/rs" && grep -q "opsx-spike/SKILL.md" "$SP/rs" && grep -q "fits .<plan>. 1" "$SP/rs" && grep -q "needs-human" "$SP/rs" && grep -q "spike skipped" "$SP/rs"'
ok "Spikes on Codex and Gemini run in the parent after saying the guard does not apply" 'sproc | grep -q "\*\*Codex CLI, Gemini CLI\*\*: say once that the spike guard does not apply here"'
ok "Procedure not duplicated: the plan skill has no ops-spike brief wording" 'sproc | grep -q "the exact exec line" && ! grep -q "the exact exec line" "$SK" && ! grep -q "say once that the spike guard does not apply here" "$SK" && ! grep -q "start one \`ops-spike\` subagent" "$SK"'
ok "Content documented: header, evidence per item, spike fields, conformance matrix" 'grep -q "\*\*Header\*\*: the source, the linked runs" "$SP/pf" && grep -q "evidence kept" "$SP/pf" && grep -q "hypothesis, command, exit code, verdict and the copied files" "$SP/pf" && grep -q "plan.sh conformance\` matrix" "$SP/pf"'
ok "Write rule documented: own files only, never openspec new change or /opsx:propose" 'grep -q "^## Write only on command" "$SK" && grep -q "write nothing outside \`.opsx/plans/\`, \`.opsx/questions/\`, the spike worktrees, the plan pages folder and the plan window" "$SK" && grep -q "never run \`openspec new change\` or \`/opsx:propose\` yourself" "$SK"'
ok "Report documented: path, budget, spikes, matrix, not covered with --continue, propose" 'step Report > "$SP/rp" && grep -q "plan path" "$SP/rp" && grep -q "budget" "$SP/rp" && grep -q "spikes run" "$SP/rp" && grep -q "skipped" "$SP/rp" && grep -q "conformance matrix" "$SP/rp" && grep -q "not-covered item" "$SP/rp" && grep -q -- "--continue" "$SP/rp" && grep -q "propose command" "$SP/rp" && grep -q "the plan page" "$SP/rp"'
ok "Page regeneration documented: plan.sh page at both checkpoints and the end, no secrets in notes" 'step "Checkpoint 1" | grep -q "\"\$PL\" page" && step "Checkpoint 2" | grep -q "\"\$PL\" page" && step "Plan file and ready gate" | grep -q "\"\$PL\" page" && sec "Plan page" | grep -q "Never put secrets in a note"'
ok "Continue documented: plan.sh continue, contested only when named" 'grep -q "^## Continue a plan" "$SK" && grep -q "continue .<name>. --budget" "$SK" && grep -q "only when the user names it" "$SK"'
ok "SKILL.md: every plan.sh command it names exists in --help" '( for c in $(grep -oE "\\\$PL\" [a-z]+" "$SK" | awk "{print \$2}" | sort -u); do "$P" --help | grep -qE "(^|[ |])$c([ |]|\$)" || { echo "missing: $c"; exit 1; }; done )'
ok "SKILL.md: every questions.sh command it names exists" '( for c in $(grep -oE "\\\$QS\" [a-z]+" "$SK" | awk "{print \$2}" | sort -u); do "$Q" --help | grep -qE "questions\.sh $c( |\$)" || { echo "missing: $c"; exit 1; }; done )'

# ---------------------------------------------------------------- 6.1 install
IH=$SP/ihome; mkdir -p "$IH" "$SP/ibin"
for b in claude node npm; do printf '#!/bin/sh\necho 1.0.0\n' > "$SP/ibin/$b"; chmod +x "$SP/ibin/$b"; done
SKILL_DIRS=(.claude/skills .cursor/skills .agents/skills .codex/skills .config/opencode/skills .gemini/skills)
SFILES=(.claude/agents/opsx-spike.md .cursor/agents/opsx-spike.md .codex/agents/ops-spike.toml .config/opencode/agents/ops-spike.md .gemini/agents/opsx-spike.md)
n_p_dirs(){ local n=0 d; for d in "${SKILL_DIRS[@]}"; do [ -d "$IH/$d/opsx-plan" ] && n=$((n+1)); done; echo $n; }
n_s_files(){ local n=0 f; for f in "${SFILES[@]}"; do [ -e "$IH/$f" ] && n=$((n+1)); done; echo $n; }
run_install(){
  (cd "$REPO" && env -u CLAUDE_CONFIG_DIR -u CODEX_HOME -u GEMINI_HOME -u OPENCODE_CONFIG_DIR -u TMUX -u TMUX_PANE \
     -u SUDO_USER -u REAL_HOME -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u OPSX_MODELS_CONF \
     HOME="$IH" PATH="$SP/ibin:/usr/bin:/bin" bash ./install.sh --skip-openspec --skip-graphify \
     --skip-commands --skip-mcp --skip-memory --no-backup "$@" </dev/null 2>&1)
}
out=$(run_install); rc=$?
ok "Install: plan.sh executable in every skill folder" '[ $rc -eq 0 ] && [ -x "$IH/.claude/skills/opsx-plan/plan.sh" ] && [ -x "$IH/.claude/skills/opsx-plan/spike-guard.sh" ] && [ -x "$IH/.claude/skills/opsx-plan/spike-sandbox.py" ] && [ -f "$IH/.claude/skills/opsx-plan/plan-page.py" ] && [ -f "$IH/.config/opencode/skills/opsx-plan/plan-page.py" ] && [ -f "$IH/.claude/skills/opsx-plan/SKILL.md" ] && [ "$(n_p_dirs)" -eq 6 ]'
ok "Install: page-template.md (explain's template block) in every opsx-plan folder" 'for d in "${SKILL_DIRS[@]}"; do f=$IH/$d/opsx-plan/page-template.md; head -n1 "$f" | grep -qx "<!-- explain-page-template -->" && grep -q "^<style>" "$f" && grep -q "location.reload" "$f" || exit 1; done'
ok "Install: verify reports plan files without warnings" 'printf "%s" "$out" | grep -q "plan.sh and spike-guard.sh parse" && ! printf "%s" "$out" | grep -E "missing|not executable|failed to parse" | grep -qE "opsx-plan|spike"'
CA=$IH/.claude/agents/opsx-spike.md
ok "Installed for Claude and Cursor: guard path and model from models.conf" 'fm "$CA" | grep -qxF "          command: '"'"'test \"\$(bash $IH/.claude/skills/opsx-plan/spike-guard.sh)\" = allow || exit 2'"'"'" && fm "$CA" | grep -qx "model: sonnet" && [ -f "$IH/.cursor/agents/opsx-spike.md" ]'
# Security round: the hook fails closed. An exec can change file modes (Landlock
# does not cover chmod); a guard that cannot run must still block (exit 2).
hc=$(fm "$CA" | sed -n "s/^ *command: '\(.*\)'\$/\1/p")
chmod 000 "$IH/.claude/skills/opsx-plan/spike-guard.sh"
printf '{"tool_name":"Bash","tool_input":{"command":"git push"}}' | sh -c "$hc" >/dev/null 2>&1; rc=$?
chmod 755 "$IH/.claude/skills/opsx-plan/spike-guard.sh"
printf '{"tool_name":"Read","tool_input":{"file_path":"/etc/hostname"}}' | sh -c "$hc" >/dev/null 2>&1; rc2=$?
cp "$IH/.claude/skills/opsx-plan/spike-guard.sh" "$SP/guard.bak"; : > "$IH/.claude/skills/opsx-plan/spike-guard.sh"
printf '{"tool_name":"Bash","tool_input":{"command":"git push"}}' | sh -c "$hc" >/dev/null 2>&1; rc3=$?
cp "$SP/guard.bak" "$IH/.claude/skills/opsx-plan/spike-guard.sh"
ok "Installed spike hook fails closed: an unreadable or emptied guard blocks (exit 2), a working one allows Read" '[ -n "$hc" ] && [ $rc -eq 2 ] && [ $rc2 -eq 0 ] && [ $rc3 -eq 2 ]'
ok "Cursor spike: no hook, not readonly" '! fm "$IH/.cursor/agents/opsx-spike.md" | grep -qE "hooks:|spike-guard|readonly"'
ok "No spike agent for Codex or Gemini" '[ ! -e "$IH/.codex/agents/ops-spike.toml" ] && [ ! -e "$IH/.gemini/agents/opsx-spike.md" ]'
OS=$IH/.config/opencode/agents/ops-spike.md
ok "OpenCode permissions: bash denied except plan.sh spike exec*, edit asks (not allowed in the project), task denied" 'grep -qx "  edit: ask" "$OS" && ! grep -qx "  edit: allow" "$OS" && grep -qx "  bash:" "$OS" && grep -qx "    \"\\*\": deny" "$OS" && grep -qxF "    \"$IH/.config/opencode/skills/opsx-plan/plan.sh spike exec*\": allow" "$OS" && grep -qx "  task: deny" "$OS" && ! grep -qx "  bash: allow" "$OS" && [ "$(grep -n "\"\\*\": deny" "$OS" | cut -d: -f1)" -lt "$(grep -n "spike exec\\*\": allow" "$OS" | head -n1 | cut -d: -f1)" ]'
ok "OpenCode spike: no web tools" 'grep -qx "  webfetch: deny" "$OS" && grep -qx "  websearch: deny" "$OS"'
ok "Install: the installed guard allows its own plan.sh only" 'hook2(){ printf "%s" "$1" | XDG_STATE_HOME=$SP/state "$IH/.claude/skills/opsx-plan/spike-guard.sh" >/dev/null 2>&1; }; hook2 "$(j_bash "$IH/.claude/skills/opsx-plan/plan.sh spike exec p S1 -- true")" && ! hook2 "$(j_bash "$P spike exec p S1 -- true")"'
ok "Install: other guarded agents still templated (pr-monitor, researcher)" 'grep -qF "$IH/.claude/skills/opsx-pr/monitor-guard.sh" "$IH/.claude/agents/opsx-pr-monitor.md" && grep -qF "$IH/.claude/skills/opsx-questions/webfetch-guard.sh" "$IH/.claude/agents/opsx-researcher.md"'
mkdir -p "$IH/proj/.opsx/plans/keep" "$IH/.local/state/tmux-opsx/spikes/keep"
out=$(run_install --uninstall); rc=$?
ok "Uninstall: opsx-spike folders gone too" 'for d in "${SKILL_DIRS[@]}"; do [ ! -e "$IH/$d/opsx-spike" ] || exit 1; done'
ok "Uninstall: opsx-plan folders and every ops-spike file gone" '[ $rc -eq 0 ] && [ "$(n_p_dirs)" -eq 0 ] && [ "$(n_s_files)" -eq 0 ] && [ ! -e "$IH/.claude/skills/opsx-plan" ] && [ ! -e "$IH/.claude/agents/opsx-spike.md" ]'
ok "Uninstall keeps .opsx/plans/ and the spikes state" '[ -d "$IH/proj/.opsx/plans/keep" ] && [ -d "$IH/.local/state/tmux-opsx/spikes/keep" ]'
rm -rf "$IH"; mkdir -p "$IH"
out=$(run_install --skip-plan); rc=$?
ok "Skip flag: no opsx-plan folder and no ops-spike file" '[ $rc -eq 0 ] && [ "$(n_p_dirs)" -eq 0 ] && [ "$(n_s_files)" -eq 0 ] && [ -f "$IH/.claude/agents/opsx-applier.md" ] && [ -d "$IH/.claude/skills/opsx-questions" ]'
ok "install --help lists --skip-plan" 'bash "$REPO/install.sh" --help | grep -q -- "--skip-plan"'

# ---------------------------------------------------------------- 6.2 README
RD=$REPO/README.md
ok "README entries: section, overview line and install row naming /opsx-plan" 'grep -q "^### Planning before a proposal (\`/opsx-plan\`)" "$RD" && sed -n "/^ your dev harness/,/^\`\`\`/p" "$RD" | grep -q "/opsx-plan" && grep -q "^| \`/opsx-plan\` skill" "$RD"'
ok "README: usage line matches SKILL.md, --skip-plan listed" 'u=$(grep -m1 -E "^/opsx-plan \[input\]" "$SK"); grep -qF "$u" "$RD" && grep -q -- "--skip-plan" "$RD"'
ok "README: budget, --continue, isolation layers, Cursor and bash script.sh gaps" 'sed -n "/^### Planning before a proposal/,/^---\$/p" "$RD" > "$SP/rdp" && grep -q "^\*\*Budget\.\*\*" "$SP/rdp" && grep -q -- "--continue" "$SP/rdp" && grep -q "spike-guard.sh" "$SP/rdp" && grep -q "only the approval and the agent.s instructions protect a Cursor spike" "$SP/rdp" && grep -q "bash probe.sh" "$SP/rdp" && grep -q "ready" "$SP/rdp" && grep -q ".opsx/plans/" "$SP/rdp"'
ok "README: uninstall keeps .opsx/plans/ and spike state" 'sed -n "/^## Uninstall/,/^---\$/p" "$RD" | grep -q "\`.opsx/plans/\` plans" && sed -n "/^## Uninstall/,/^---\$/p" "$RD" | grep -q "ops-spike"'

# ---------------------------------------------------------------- 8. name, --here, page, window
R8=$(newrepo shop)
PR8=$XDG_STATE_HOME/tmux-opsx/plans/shop
(cd "$R8" && "$P" new med-43 --source ticket:MED-43 >/dev/null)
before=$(cd "$R8" && find .opsx | sort | md5sum)
o1=$(cd "$R8" && "$P" name med-43 --source ticket:MED-43); o2=$(cd "$R8" && "$P" name med-43 --source text:other)
ok "Name previewed: exists for the same source, -2 new for another, nothing created" '[ "$o1" = "med-43 exists" ] && [ "$o2" = "med-43-2 new" ] && [ "$(cd "$R8" && find .opsx | sort | md5sum)" = "$before" ]'

# --here: no tmux call on the whole plan path (a tmux that only logs its calls).
mkdir -p "$SP/tmuxlog"; : > "$SP/tmux.calls"
printf '#!/bin/sh\necho "$*" >> "%s"\nexit 1\n' "$SP/tmux.calls" > "$SP/tmuxlog/tmux"; chmod +x "$SP/tmuxlog/tmux"
here(){ (cd "$R8" && env -u TMUX -u TMUX_PANE PATH="$SP/tmuxlog:$PATH" OPSX_EXPOSE_SH="$SP/missing-expose.sh" "$@"); }
rcs=""
here "$P" new p --source text:p >/dev/null; rcs="$rcs$?"
printf 'Ship the export\n' | here "$P" criterion add p G1 conversation; rcs="$rcs$?"
printf 'Streams, not buffers\n' | here "$P" note p summary >/dev/null; rcs="$rcs$?"
out=$(here "$P" page p); rcs="$rcs$?"
ok "Here works without tmux: new, criterion add, note and page exit 0 and run no tmux" '[ "$rcs" = 0000 ] && [ ! -s "$SP/tmux.calls" ] && [ -f "$PR8/p/index.html" ]'
h2s=$(grep -o '<h2 class="prose">[^<]*</h2>' "$PR8/p/index.html" | sed 's/<[^>]*>//g' | paste -sd'|' -)
ok "Page sections in order: nine sections even when empty" '[ "$h2s" = "Goal and scope|Acceptance criteria|Open questions|Decisions|Spikes|Found out of scope|Asked of the user|Not covered|Budget" ]'
ok "Local only without expose: exit 0, # local only, last line the page file" 'printf "%s\n" "$out" | grep -q "^# local only" && [ "$(printf "%s\n" "$out" | tail -n1)" = "$PR8/p/index.html" ]'
ok "Page: CSP meta (explain's policy without Mermaid), viewport, light/dark, fonts link the only external resource" 'f=$PR8/p/index.html; grep -q "http-equiv=\"Content-Security-Policy\" content=\"default-src &#x27;none&#x27;; script-src &#x27;unsafe-inline&#x27;; style-src &#x27;self&#x27; &#x27;unsafe-inline&#x27; https://fonts.googleapis.com;" "$f" && grep -q "name=\"viewport\"" "$f" && grep -q "prefers-color-scheme:dark" "$f" && ! grep -Eqi "<(iframe|img|object|embed)" "$f" && [ "$(grep -c "<link " "$f")" -eq 1 ] && grep -q "<link rel=\"stylesheet\" href=\"https://fonts.googleapis.com/" "$f" && ! grep -Eq "src=\"" "$f" && ! grep -q "jsdelivr" "$f"'

# Every item, and hostile text.
H='<script>alert(1)</script> "><img src=x onerror=alert(1)> </textarea>'
printf 'Goal %s\n' "$H" | here "$P" criterion add p G1 conversation
printf 'C1 %s\n' "$H" | here "$P" criterion add p C1 conversation
printf 'C2 plain\n' | here "$P" criterion add p C2 conversation
printf 'Q1\topen\ttext\tWhere %s?\nQ2\tdecision\ttext\tUse streams\n' "$H" > "$SP/q8.tsv"
RUN8=$(cd "$R8" && "$Q" run new settle --questions-file "$SP/q8.tsv" --rounds 2)
(cd "$R8" && "$P" link p "$RUN8" && "$Q" record "$RUN8" Q1 --round 1 --stage answer --verdict answered --sources 1 \
  && "$Q" record "$RUN8" Q2 --round 1 --stage challenge-a --verdict weakened --sources 1)
(cd "$R8" && "$P" cover p C1 Q1 covered)
printf 'Answer **bold** `code` %s\n\n- one\n' "$H" | here "$P" note p "$RUN8:Q1" >/dev/null
printf 'Accepted because %s\n' "$H" | here "$P" accept p C2 >/dev/null
(cd "$R8" && "$P" evidence p "$RUN8:Q1" README.md 1 'hello'); rc1=$?
(cd "$R8" && "$P" evidence p "$RUN8:Q1" README.md 1 'not in the file' 2>/dev/null); rc2=$?
ok "Evidence must cite: a matching excerpt is recorded, a wrong one exits non-zero and is not" '[ $rc1 -eq 0 ] && [ $rc2 -ne 0 ] && [ "$(wc -l < "$R8/.opsx/plans/p/evidence.tsv")" -eq 1 ] && grep -q "hello" "$R8/.opsx/plans/p/evidence.tsv"'
(cd "$R8" && "$P" note p "bad key" </dev/null >/dev/null 2>&1); rc=$?
ok "Note: unknown key refused with exit 2" '[ $rc -eq 2 ]'
wt8=$(cd "$R8" && "$P" spike new p S1)
(cd "$R8" && "$P" spike exec p S1 -- true >/dev/null 2>&1)
(cd "$R8" && "$P" spike 'done' p S1 --verdict confirmed >/dev/null 2>&1)
out=$(here "$P" page p); rc=$?
F8=$PR8/p/index.html
ok "Page has every item: criterion status, question state, note, evidence, decision verdict, spike result link" '[ $rc -eq 0 ] && grep -q "<span class=\"pill ok\">covered</span>" "$F8" && grep -q ">accepted</span>" "$F8" && grep -q "<span class=\"pill warn\">challenging</span>" "$F8" && grep -q "<strong>bold</strong>" "$F8" && grep -q "<code>README.md:1</code>" "$F8" && grep -q "<span class=\"pill warn\">weakened</span>" "$F8" && grep -q "href=\"spikes/S1.html\"" "$F8" && [ -f "$PR8/p/spikes/S1.html" ] && grep -q ">confirmed</span>" "$F8" && grep -q "verdict: confirmed" "$PR8/p/spikes/S1.html" && grep -q "<div class=\"key\" id=\"T1\" data-label=\"T1\">" "$F8"'
ok "Hostile text escaped: no tag or handler from plan text (the template's one script only), shown as &lt;script&gt;" 'for f in "$F8" "$PR8/p/spikes/S1.html"; do [ "$(grep -o "<script" "$f" | wc -l)" -eq 1 ] && ! grep -q "<script>alert" "$f" && ! grep -Eqi "<(img|textarea)" "$f" || exit 1; done && ! grep -q "\"><img" "$F8" && grep -q "&lt;script&gt;alert(1)&lt;/script&gt;" "$F8" && grep -q "&quot;&gt;&lt;img src=x onerror=alert(1)&gt;" "$F8"'
# One design: the page's <style>, fonts link and trailing script are explain's template's, and the
# policy is explain's EXPLAIN_CSP without the Mermaid file.
EXT=$(awk '/<!-- explain-page-template -->/{a=1;next} a&&!i&&/^```/{i=1;next} i&&/^```/{exit} i' "$REPO/skills/explain/SKILL.md")
estyle=$(printf '%s\n' "$EXT" | awk '/^<style>/{s=1} s{print} /^<\/style>/{exit}')
pstyle=$(awk '/^<style>/{s=1} s{print} /^<\/style>/{exit}' "$F8")
ok "Page uses explain's design: the same style block, fonts link and reload script as the explain template" '[ -n "$estyle" ] && [ "$estyle" = "$pstyle" ] && grep -qF "$(printf "%s\n" "$EXT" | grep "<link rel=\"stylesheet\"")" "$F8" && grep -q "location.reload()" "$F8" && grep -q "class=\"hero\"" "$F8" && grep -q "class=\"eyebrow\"" "$F8" && grep -q "class=\"lede\"" "$F8" && grep -q "class=\"tscroll\"" "$F8" && grep -q "class=\"callout" "$F8" && grep -q "<footer>" "$F8"'
ecsp=$(bash -c 'eval "$(grep -E "^(MERMAID_URL|FONT_CSS_HOST|FONT_HOST|EXPLAIN_CSP)=" "$1")"; printf "%s" "${EXPLAIN_CSP/ $MERMAID_URL/}"' _ "$REPO/skills/explain/explain.sh")
ok "Page CSP is explain's EXPLAIN_CSP without the Mermaid file" '[ -n "$ecsp" ] && [ "$(python3 -I "$REPO/skills/opsx-plan/plan-page.py" csp)" = "$ecsp" ]'
mkdir -p "$SP/notpl/opsx-plan"; cp "$P" "$REPO/skills/opsx-plan/plan-page.py" "$SP/notpl/opsx-plan/"
err=$(cd "$R8" && OPSX_EXPOSE_SH="$SP/missing-expose.sh" "$SP/notpl/opsx-plan/plan.sh" page p 2>&1); rc=$?
ok "Page with no template at all (neither page-template.md nor ../explain): refused, naming the reinstall" '[ $rc -ne 0 ] && printf "%s" "$err" | grep -q "reinstall /opsx-plan"'
# R-F1: wherever /opsx-plan is installed the page has explain's design, --skip-explain included.
IH=$SP/ihome; rm -rf "$IH"; mkdir -p "$IH"
out=$(run_install --skip-explain); rc=$?
IPL=$IH/.claude/skills/opsx-plan
ok "Install --skip-explain: no explain folder, page-template.md in every opsx-plan folder, verify clean" '[ $rc -eq 0 ] && [ ! -e "$IH/.claude/skills/explain" ] && for d in "${SKILL_DIRS[@]}"; do [ -f "$IH/$d/opsx-plan/page-template.md" ] || exit 1; done && ! printf "%s" "$out" | grep -q "missing: .*page-template" && ! printf "%s" "$out" | grep -q "refuses without it"'
out=$(cd "$R8" && OPSX_EXPOSE_SH="$SP/missing-expose.sh" "$IPL/plan.sh" page p 2>&1); rc=$?
istyle=$(awk '/^<style>/{s=1} s{print} /^<\/style>/{exit}' "$PR8/p/index.html")
ok "Page without explain installed (install.sh --skip-explain): still written, with explain's style, fonts link and reload script" '[ $rc -eq 0 ] && [ -f "$PR8/p/index.html" ] && [ -n "$istyle" ] && [ "$istyle" = "$estyle" ] && grep -q "location.reload()" "$PR8/p/index.html" && grep -qF "$(printf "%s\n" "$EXT" | grep "<link rel=\"stylesheet\"")" "$PR8/p/index.html"'
rm -rf "$IH"

# S-F1: criterion text and source stay one TSV field (no awk -v escape decoding).
mkdir -p "$SP/secret"; printf 'TOP SECRET\n' > "$SP/secret/leak.md"
here "$P" new s1 --source text:s1 >/dev/null
printf 'Goal of s1\n' | here "$P" criterion add s1 G1 conversation
printf 'c\n' | here "$P" criterion add s1 C1 "conversation\\n$SP/secret/leak\\tx\\ty"
printf 'crit a\\n../../../../../secret/leak\\tsrc\\tinjected\\nG1\\tx\\tforged goal\n' | here "$P" criterion add s1 C2 conversation
CT=$R8/.opsx/plans/s1/criteria.tsv
ok "Criterion text with literal \\n and \\t: one row per criterion, no forged id, goal unchanged" '[ "$(wc -l < "$CT")" -eq 3 ] && [ "$(cut -f1 "$CT" | paste -sd" " -)" = "G1 C1 C2" ] && [ "$(awk -F"\t" "\$1==\"G1\"{print \$3}" "$CT")" = "Goal of s1" ] && ! grep -q "^/" "$CT" && ! grep -q "^\.\./" "$CT" && grep -qF "crit a\\n../../../../../secret/leak\\tsrc" "$CT"'
mkdir -p "$R8/.opsx/plans/s1/notes"
here "$P" page s1 >/dev/null 2>&1; rc=$?
ok "Escape repro: page renders, no file outside the plan is read" '[ $rc -eq 0 ] && ! grep -rq "TOP SECRET" "$PR8/s1"'
# Planted rows (a hand-edited or committed criteria.tsv): ids are checked on read too.
printf '%s/secret/leak\tx\tplanted abs\n../../../../../../secret/leak\tx\tplanted rel\nC3 \tx\tspace\n' "$SP" >> "$CT"
c1=$(cd "$R8" && "$P" conformance s1)
here "$P" page s1 >/dev/null 2>&1; rc=$?
ok "Planted criterion ids: dropped by conformance and the page, no secret read" '[ $rc -eq 0 ] && ! printf "%s" "$c1" | grep -q planted && ! grep -rq "TOP SECRET" "$PR8/s1" && ! grep -q "planted" "$PR8/s1/index.html"'
# plan-page.py on its own: conformance ids and note keys are checked before any path is built.
mkdir -p "$SP/pp/plan/notes" "$SP/pp/data" "$SP/pp/out"; : > "$SP/pp/plan/meta"
printf '%s/secret/leak\tcovered\t0\t-\t-\tabs\n../../secret/leak\tcovered\t0\t-\t-\trel\nG1\tmissing\t0\t-\t-\tgoal\n' "$SP" > "$SP/pp/data/conformance.tsv"
printf '../../secret/leak\n' > "$SP/pp/plan/accepted"
python3 -I "$REPO/skills/opsx-plan/plan-page.py" render --plan-dir "$SP/pp/plan" --data "$SP/pp/data" --out "$SP/pp/out" --name pp --template "$REPO/skills/explain/SKILL.md"; rc=$?
ok "plan-page.py: an absolute or relative criterion id from conformance.tsv is skipped, never opened" '[ $rc -eq 0 ] && ! grep -q "TOP SECRET" "$SP/pp/out/index.html" && ! grep -q ">abs<\|>rel<" "$SP/pp/out/index.html"'

# S-F2: symlinked plan files and folders are refused (plan.sh) and never followed (plan-page.py).
mkdir -p "$SP/elsewhere/n" "$SP/elsewhere/a"
printf 'NOTESECRET\n' > "$SP/elsewhere/n/summary.md"; printf 'ANSSECRET\n' > "$SP/elsewhere/a/X1.md"; printf 'FILESECRET\tx\ty\n' > "$SP/elsewhere/crit"
here "$P" new s2 --source text:s2 >/dev/null
printf 'Goal of s2\n' | here "$P" criterion add s2 G1 conversation
S2=$R8/.opsx/plans/s2
for what in notes answers criteria.tsv cover.tsv scope.tsv; do
  cp -a "$S2" "$SP/s2.bak"
  rm -rf "${S2:?}/$what"
  case $what in notes) ln -s "$SP/elsewhere/n" "$S2/notes" ;; answers) ln -s "$SP/elsewhere/a" "$S2/answers" ;; *) ln -s "$SP/elsewhere/crit" "$S2/$what" ;; esac
  err=$(here "$P" page s2 2>&1); rc=$?
  ok "Symlinked plan $what refused by plan.sh page, nothing published from it" '[ $rc -ne 0 ] && printf "%s" "$err" | grep -q "symlink" && ! grep -rqE "NOTESECRET|ANSSECRET|FILESECRET" "$PR8" 2>/dev/null'
  rm -rf "$S2"; mv "$SP/s2.bak" "$S2"
done
ln -s "$SP/elsewhere/crit" "$S2/plain-link"
(cd "$R8" && "$P" status s2 >/dev/null 2>&1); rc=$?
ok "Any symlink in the plan folder makes every command refuse (status)" '[ $rc -ne 0 ]'
rm -f "$S2/plain-link"
printf 'KEEP\n' > "$SP/elsewhere/target"
ln -s "$SP/elsewhere/target" "$R8/.opsx/plans/p/spikes/S1/spike.meta.tmp"
(cd "$R8" && "$P" status p >/dev/null 2>&1); rc1=$?
(cd "$R8" && "$P" spike abort p S1 >/dev/null 2>&1); rc2=$?
ok "Symlink deep in a spike folder: status and spike abort refuse, the link target is unchanged" '[ $rc1 -ne 0 ] && [ $rc2 -ne 0 ] && [ "$(cat "$SP/elsewhere/target")" = KEEP ]'
rm -f "$R8/.opsx/plans/p/spikes/S1/spike.meta.tmp"
rm -rf "$SP/pp/plan/notes"; ln -s "$SP/elsewhere/n" "$SP/pp/plan/notes"; ln -s "$SP/elsewhere/a" "$SP/pp/plan/answers"
mkdir -p "$SP/pp/plan/spikes"; ln -s "$SP/elsewhere" "$SP/pp/plan/spikes/S1"
printf 'G1\tmissing\t0\t-\t-\tgoal\n' > "$SP/pp/data/conformance.tsv"
python3 -I "$REPO/skills/opsx-plan/plan-page.py" render --plan-dir "$SP/pp/plan" --data "$SP/pp/data" --out "$SP/pp/out" --name pp --template "$REPO/skills/explain/SKILL.md"; rc=$?
ok "plan-page.py: symlinked notes/, answers/ and spike folders are not followed" '[ $rc -eq 0 ] && ! grep -qE "NOTESECRET|ANSSECRET" "$SP/pp/out/index.html"'
rm -f "$SP/pp/plan/notes" "$SP/pp/plan/answers"; mkdir -p "$SP/pp/plan/notes"
# S-F4: invisible format characters cannot spoof ids or verdicts.
printf 'G1\tmissing\t0\t-\t-\tgoal \xe2\x80\xaeevil\xe2\x80\xac \xe2\x80\x8bzw \xe2\x81\xa6iso\xe2\x81\xa9\n' > "$SP/pp/data/conformance.tsv"
printf 'note \xe2\x80\xaereversed\n' > "$SP/pp/plan/notes/summary.md"
python3 -I "$REPO/skills/opsx-plan/plan-page.py" render --plan-dir "$SP/pp/plan" --data "$SP/pp/data" --out "$SP/pp/out" --name pp --template "$REPO/skills/explain/SKILL.md"; rc=$?
ok "Bidi overrides, isolates and zero-width characters are removed from the page" '[ $rc -eq 0 ] && grep -q "goal evil zw iso" "$SP/pp/out/index.html" && grep -q "note reversed" "$SP/pp/out/index.html" && ! grep -qP "[\x{200B}-\x{200F}\x{202A}-\x{202E}\x{2066}-\x{2069}]" "$SP/pp/out/index.html"'

# R-F2: a linked run that cannot be read is marked on the page, not fatal.
here "$P" new u --source text:u >/dev/null
printf 'Goal of u\n' | here "$P" criterion add u G1 conversation
printf 'Q1\topen\ttext\tWhat breaks?\n' > "$SP/qu.tsv"
RUNU=$(cd "$R8" && "$Q" run new settle --questions-file "$SP/qu.tsv" --rounds 1)
(cd "$R8" && "$P" link u "$RUNU" && "$P" link u "$RUN8")
mv "$R8/.opsx/questions/$RUNU/meta" "$SP/runu.meta"
out=$(here "$P" page u 2>&1); rc=$?
ok "Failing linked run: page still rendered, run marked unreadable, other run still shown" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -q "^# run unreadable: $RUNU" && grep -q "Run unreadable" "$PR8/u/index.html" && grep -q ">run unreadable</span>" "$PR8/u/index.html" && grep -q "Use streams" "$PR8/u/index.html" && ! grep -q "What breaks" "$PR8/u/index.html"'
(cd "$R8" && "$P" budget u >/dev/null 2>&1); rc=$?
ok "Failing linked run: budget stays strict (non-zero)" '[ $rc -ne 0 ]'
mv "$SP/runu.meta" "$R8/.opsx/questions/$RUNU/meta"
mv "$R8/.opsx/questions/$RUNU" "$SP/runu.dir"; ln -s "$SP/runu.dir" "$R8/.opsx/questions/$RUNU"
out=$(here "$P" page u 2>&1); rc=$?
ok "Symlinked linked run folder: marked unreadable, page rendered" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -q "^# run unreadable: $RUNU" && ! grep -q "What breaks" "$PR8/u/index.html"'
rm -f "$R8/.opsx/questions/$RUNU"; mv "$SP/runu.dir" "$R8/.opsx/questions/$RUNU"

ok "SKILL.md: a failing page has a failure path (run unreadable, non-zero exit)" 'grep -q "run unreadable" "$SK" && grep -q "When \`page\` itself exits non-zero" "$SK"'
# E-F1: the second call is documented in one sentence per claim.
ok "Second call documented: second /opsx-plan and --continue select the live window, --continue opens one when gone, nothing typed" 'grep -Eiq "second[^.]*/opsx-plan[^.]*live window" "$SK" && grep -Eiq -- "--continue[^.]*(live|existing) window" "$SK" && grep -Eiq -- "--continue.? opens a new window when the old one is gone" "$SK" && grep -Eiq "nothing is typed into a pane" "$SK"'
# R-F6: evidence for a question the run does not have is refused.
(cd "$R8" && "$P" evidence p "$RUN8:Q9" README.md 1 'hello' >/dev/null 2>&1); rc=$?
ok "Evidence for an unknown question id refused, not recorded" '[ $rc -ne 0 ] && ! grep -q ":Q9" "$R8/.opsx/plans/p/evidence.tsv"'
# R-F4: the page records its checkout and says when it replaces another checkout's page.
ok "Page .meta records the checkout (not published: a dotfile)" 'grep -qx "checkout=$R8" "$PR8/u/.meta"'
sed -i "s|^checkout=.*|checkout=/elsewhere/shop|" "$PR8/u/.meta"
out=$(here "$P" page u 2>&1); rc=$?
ok "Page of the same plan name from another checkout: replaced with a visible note" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -q "^# note: this replaces the page of plan u rendered from another checkout (/elsewhere/shop)"'
ok "Page never shows exec output (exec.log is not published)" '! grep -rq "=== exec" "$PR8/p"'

# Clean rebuild.
here "$P" new q --source text:q >/dev/null; printf 'Other goal\n' | here "$P" criterion add q G1 conversation; here "$P" page q >/dev/null
: > "$PR8/p/stray.txt"; mkdir -p "$PR8/p/old-dir"
here "$P" page p >/dev/null; rc=$?
ok "No stale files: stray file gone, no temp dir left, other plan kept, index lists both" '[ $rc -eq 0 ] && [ ! -e "$PR8/p/stray.txt" ] && [ ! -e "$PR8/p/old-dir" ] && [ -z "$(ls -A "$PR8" | grep -E "\.(new|old)\.")" ] && [ -f "$PR8/q/index.html" ] && grep -q "href=\"p/\"" "$PR8/index.html" && grep -q "href=\"q/\"" "$PR8/index.html" && [ "$(stat -c %a "$PR8")" = 700 ]'

# Publish through a stub expose.sh.
cat > "$SP/stub-expose.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$SP/stub-expose.log"
[ "\$(cat "$SP/stub-expose.mode" 2>/dev/null)" = unconfigured ] && { echo "expose: not configured" >&2; exit 3; }
echo "exposed at https://plans--shop.example.test"; echo "https://plans--shop.example.test"
EOF
chmod +x "$SP/stub-expose.sh"; : > "$SP/stub-expose.log"
out=$(cd "$R8" && OPSX_EXPOSE_SH="$SP/stub-expose.sh" "$P" page p); rc=$?
UP8=$(tail -n1 "$SP/stub-expose.log")
ok "Published through expose: up --dir <pages dir> --name plans --project shop --hide *.sha256 --csp <strict>, URL last" '[ $rc -eq 0 ] && [[ "$UP8" == "up --dir $PR8 --name plans --project shop --hide *.sha256 --csp default-src '"'"'none'"'"'; "* ]] && [ "$(printf "%s\n" "$out" | tail -n1)" = "https://plans--shop.example.test/p/" ]'
echo unconfigured > "$SP/stub-expose.mode"
out=$(cd "$R8" && OPSX_EXPOSE_SH="$SP/stub-expose.sh" "$P" page p); rc=$?
ok "Local only when expose is not configured (exit 3): page written, file path last" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "^# local only" && [ "$(printf "%s\n" "$out" | tail -n1)" = "$F8" ] && [ -f "$F8" ]'

# No tmux and no --here: a PATH without any tmux binary.
mkdir -p "$SP/notmux"
for d in /usr/local/bin /usr/bin /bin; do for f in "$d"/*; do n=${f##*/}; [ "$n" = tmux ] || [ -e "$SP/notmux/$n" ] || ln -s "$f" "$SP/notmux/$n" 2>/dev/null; done; done
err=$(cd "$R8" && printf 'brief\n' | env -u TMUX -u TMUX_PANE PATH="$SP/notmux" "$P" window p --open 2>&1); rc=$?
ok "No tmux and no here refused: exit 3, message names --here" '[ $rc -eq 3 ] && printf "%s" "$err" | grep -q -- "--here"'

# Plan window on a private tmux server with a fake agent CLI.
if command -v tmux >/dev/null 2>&1; then
  mkdir -p "$SP/fakebin"
  cat > "$SP/fakebin/claude" <<'EOF'
#!/usr/bin/env bash
[ "${1:-}" = --help ] && exit 0
{ for a in "$@"; do printf 'ARG=%s\n' "${a:0:80}"; done; } > "$FORK_DIR/fake-claude.log"
exec sleep 600
EOF
  chmod +x "$SP/fakebin/claude"
  tl(){ tmux -L "plan-test-$$" "$@"; }
  env -u CLAUDE_CODE_SESSION_ID tmux -L "plan-test-$$" -f /dev/null new-session -d -s ps -x 200 -y 50 'exec sleep 3000'
  wsock=$(tl display -p '#{socket_path}'); wpid=$(tl display -p '#{pid}'); WP0=$(tl display -p -t ps '#{pane_id}')
  win(){ (cd "$R8" && env TMUX="$wsock,$wpid,0" TMUX_PANE="${WPANE:-$WP0}" PATH="$SP/fakebin:$PATH" FORK_HOST_CLI=none FORK_CLAUDE_WRITE_MODE=manual "$P" window "$@"); }
  (cd /; win zz >/dev/null 2>&1); rc=$?
  ok "Window: none for the plan and no --open exits 1" '[ $rc -eq 1 ]'
  out=$(printf '## Question\nRun /opsx-plan now with --here --name p\n' | win p --open --cli claude); rc=$?; sleep 1
  W1=$(printf '%s\n' "$out" | awk '/^window @[0-9]+ plan p opened$/ { print $2 }')
  ok "Window opened by default: plan-p, tagged @opsx_plan and @opsx_plan_repo, no @opsx_change, writable fork" '[ $rc -eq 0 ] && [ -n "$W1" ] && [ "$(tl display -p -t "$W1" "#{window_name}")" = plan-p ] && [ "$(tl show-options -wqv -t "$W1" @opsx_plan)" = p ] && [ "$(tl show-options -wqv -t "$W1" @opsx_plan_repo)" = "$R8" ] && [ -z "$(tl show-options -wqv -t "$W1" @opsx_change)" ] && grep -rqx "ARG=manual" "$XDG_STATE_HOME/agent-forks" && grep -rq "Run /opsx-plan now with --here --name p" "$XDG_STATE_HOME/agent-forks"'
  out=$(printf 'brief\n' | win p --open --cli claude); rc=$?
  ok "Existing window reused: same id, no second plan-p window" '[ $rc -eq 0 ] && [ "$out" = "window $W1 plan p reused" ] && [ "$(tl list-windows -a -F "#{@opsx_plan}" | grep -cx p)" -eq 1 ]'
  WPANE=$(tl display -p -t "$W1" "#{pane_id}"); out=$(win p); rc=$?; WPANE=""
  ok "Window: from inside the plan window it answers here" '[ $rc -eq 0 ] && [ "$out" = "window $W1 plan p here" ]'
  tl kill-window -t "$W1"
  out=$(printf 'brief\n' | win p --open --cli claude); rc=$?; sleep 0.5
  W2=$(printf '%s\n' "$out" | awk '/^window @[0-9]+ plan p opened$/ { print $2 }')
  ok "Window gone: --open opens a new one" '[ $rc -eq 0 ] && [ -n "$W2" ] && [ "$W2" != "$W1" ]'
  printf '#!/bin/sh\necho "fork: stub refused to open" >&2\nexit 1\n' > "$SP/fork-fail.sh"
  err=$(printf 'brief\n' | OPSX_FORK_SH="$SP/fork-fail.sh" win fz --open --cli claude 2>&1); rc=$?
  ok "Window: a fork.sh failure is reported (not exit 1 or 3) and leaves no tagged window" '[ $rc -ne 0 ] && [ $rc -ne 1 ] && [ $rc -ne 3 ] && printf "%s" "$err" | grep -q "stub refused to open" && printf "%s" "$err" | grep -q "fork.sh open failed" && ! tl list-windows -a -F "#{@opsx_plan}" | grep -qx fz'
  tl kill-server 2>/dev/null
else
  echo "SKIP plan window cases: tmux is not installed"
fi

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
