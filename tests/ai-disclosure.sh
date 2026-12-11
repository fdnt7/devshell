# Run ai-disclosure through real commits, amends and merges, and fail
# on any case that passes or fails the wrong way.
#
# Usage: ai-disclosure.sh <path to the ai-disclosure command>

set -u
hook=$1

export GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@a.test
export GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@a.test
# Nobody's own git config, such as commit signing, gets in the way.
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null HOME=${TMPDIR:-/tmp}
# The hook reads these; each case sets its own.
unset CLAUDECODE AI_AGENT ASSISTED_BY

# The hook leaves a mark when it fails, so that a commit git refuses
# for another reason, such as having nothing to commit, isn't taken
# for the hook failing it.
hooks=$(mktemp -d)
failed=$hooks/failed
printf '#!/bin/sh\n%s "$1" && exit\ns=$?\ntouch %s\nexit $s\n' "$hook" "$failed" \
  >"$hooks/commit-msg"
chmod +x "$hooks/commit-msg"

# The hook run by hand, on a message file, marking a failure the same
hook() { "$hook" "$@" || { touch "$failed" && return 1; }; }

wrong=0
cases=0

# expect <pass|fail> <name> <command...>
expect() {
  local want=$1 name=$2 out got
  shift 2
  cases=$((cases + 1))
  rm -f "$failed"
  if out=$("$@" 2>&1); then
    got=pass
  elif [ -e "$failed" ]; then
    got=fail
  else
    got="a failure outside the hook"
  fi
  if [ "$got" != "$want" ]; then
    wrong=$((wrong + 1))
    echo "WRONG: $name: expected $want, got $got"
    printf '%s\n' "$out" | sed 's/^/  | /'
  fi
}

# A fresh repository, with the hook, as the current directory
repo() {
  cd "$(mktemp -d)" || exit 2
  git init -q -b main
  git config core.hooksPath "$hooks"
}

# Stage a change to f, different each time
n=0
change() {
  n=$((n + 1))
  echo "$n" >>f
  git add f
}

commit() { git commit -q "$@"; }
tool='Assisted-by: Claude Code (Claude Opus 5.5)'

repo # declarations
change
expect fail "the first commit, nothing declared" commit -m a
expect pass "Assisted-by: none" commit -m $'a\n\nAssisted-by: none'
change
expect pass "ASSISTED_BY=none" env ASSISTED_BY=none git commit -qm b
change
expect pass "ASSISTED_BY=NONE" env ASSISTED_BY=NONE git commit -qm c
change
expect fail "ASSISTED_BY naming a tool" env ASSISTED_BY=claude git commit -qm d
expect pass "a tool trailer" commit -m $'d\n\n'"$tool"
change
expect pass "two tool trailers" commit -m $'e\n\nAssisted-by: Claude Code\nAssisted-by: Copilot'
change
expect pass "trailer key in any case" commit -m $'f\n\nassisted-BY:  NONE '
change
expect fail "none beside a tool" commit -m $'g\n\nAssisted-by: none\nAssisted-by: Copilot'
expect fail "an empty trailer" commit -m $'g\n\nAssisted-by:'
expect fail "a trailer outside the last paragraph" commit -m $'g\n\nAssisted-by: none\n\nmore'
# git may strip these before the hook runs, so they go to it directly.
printf 'g\n\n# Assisted-by: none\n' >msg
expect fail "a trailer only in a comment" hook msg
printf 'g\n\nbody\n# ------------------------ >8 ------------------------\nAssisted-by: none\n' >msg
expect fail "a trailer below the scissors" hook msg
printf 'g\n\n# a comment\nAssisted-by: none\n# another\n' >msg
expect pass "a trailer between comments" hook msg
rm msg

repo # co-authors
change
expect pass "a person as co-author" commit -m $'a\n\nCo-authored-by: Claude Monet <claude@monet.test>\nAssisted-by: none'
expect fail "Claude Code as co-author" commit --allow-empty -m $'a\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\n'"$tool"
expect fail "Copilot as co-author" commit --allow-empty -m $'a\n\nCo-authored-by: Copilot <198982749+Copilot@users.noreply.github.com>'
expect fail "Cursor as co-author" commit --allow-empty -m $'a\n\nCo-authored-by: Cursor Agent <cursoragent@cursor.com>\n'"$tool"
expect fail "a GitHub App bot as co-author" commit --allow-empty -m $'a\n\nCo-authored-by: x[bot] <1+x[bot]@users.noreply.github.com>\n'"$tool"

repo # agents
change
expect fail "agent, nothing" env CLAUDECODE=1 git commit -qm a
expect fail "agent, Assisted-by: none" env CLAUDECODE=1 git commit -qm $'a\n\nAssisted-by: none'
expect fail "agent, ASSISTED_BY=none" env CLAUDECODE=1 ASSISTED_BY=none git commit -qm a
expect pass "agent (AI_AGENT), a tool" env AI_AGENT=x git commit -qm $'a\n\n'"$tool"
expect fail "agent, an empty commit" env CLAUDECODE=1 git commit -q --allow-empty -m e
expect pass "agent variable set but empty" env CLAUDECODE= ASSISTED_BY=none git commit -q --allow-empty -m e

repo # changes without new content
change
commit -m $'a\n\n'"$tool"
expect pass "reword keeping the tool" commit --amend -m $'a2\n\n'"$tool"
change
expect pass "amend with content keeping the tool" commit --amend --no-edit
expect fail "reword dropping the tool" commit --amend -m a3
expect pass "reword dropping the tool, declaring none" env ASSISTED_BY=none git commit -q --amend -m a3
change
commit -m $'b\n\nAssisted-by: none'
expect pass "reword of a none commit" commit --amend -m b2
change
expect fail "amend with content of a none commit" commit --amend -m b3
git reset -q --hard
expect pass "an empty commit" commit --allow-empty -m empty
expect pass "rebase reword" env GIT_SEQUENCE_EDITOR='sed -i 1s/^pick/reword/' GIT_EDITOR=true \
  git rebase -q -i HEAD~1

repo # merges
change
env ASSISTED_BY=none git commit -q -m base
git checkout -qb side
echo s >s
git add s
env ASSISTED_BY=none git commit -q -m side
git checkout -q main
echo m >m
git add m
env ASSISTED_BY=none git commit -q -m main
expect pass "a clean merge" git merge -q --no-edit side
git reset -q --hard HEAD~1
git merge -q --no-commit side >/dev/null 2>&1
echo evil >>m
git add m
expect fail "a merge edited by hand" commit --no-edit
git merge --abort
git checkout -q side
sed -i 1s/.*/S/ f
env ASSISTED_BY=none git commit -q -am cs
git checkout -q main
sed -i 1s/.*/M/ f
env ASSISTED_BY=none git commit -q -am cm
git merge -q side >/dev/null 2>&1
echo R >f
git add f
expect fail "a merge with conflicts resolved" commit --no-edit
expect pass "a merge with conflicts resolved, declaring none" env ASSISTED_BY=none git commit -q --no-edit

repo # config
change
printf 'agent-emails = ["noreply@aider.test"]\nagent-env = ["AIDER"]\n' >ai-disclosure.toml
expect fail "an email from the config" commit -m $'a\n\nCo-authored-by: aider <noreply@aider.test>\n'"$tool"
expect fail "a variable from the config" env AIDER=1 git commit -qm a
expect pass "a person, with a config" commit -m $'a\n\nCo-authored-by: Jane <jane@x.test>\nAssisted-by: none'
printf 'agent-emails = ["", "  ", "jane@x.test"]\n' >ai-disclosure.toml
change
expect fail "blank emails ignored, the rest kept" commit -m $'a\n\nCo-authored-by: Jane <jane@x.test>\nAssisted-by: none'
expect pass "blank emails match no one" commit -m $'a\n\nCo-authored-by: Joe <joe@x.test>\nAssisted-by: none'
printf 'agent-env = ["1BAD"]\n' >ai-disclosure.toml
expect fail "a config naming no variable" commit --allow-empty -m $'a\n\nAssisted-by: none'
printf 'agent-env = []\n' >ai-disclosure.toml
expect pass "an empty list" commit --allow-empty -m $'a\n\nAssisted-by: none'
printf 'x = [\n' >ai-disclosure.toml
expect fail "a broken config" commit --allow-empty -m $'a\n\nAssisted-by: none'
printf 'agent-env = ["ELSEWHERE"]\n' >other.toml
rm ai-disclosure.toml
printf 'a\n\nAssisted-by: none\n' >msg
export ELSEWHERE=1
expect fail "a config passed with --config" hook --config other.toml msg
expect pass "no config without --config" hook msg
unset ELSEWHERE

# badge <README content>: stage it as the README
badge() {
  printf '%s\n' "$1" >README.md
  git add README.md
}
B0='[![AI:0](https://0rwx.com/static/AI-0-light.svg)](https://0rwx.com)'

repo # badges, and what counts as one
for readme in \
  "$B0" \
  '![AI:R](assets/AI-R-dark.png)' \
  '<picture><source srcset="s/AI-0-dark.svg"><img src="s/AI-0-light.svg" alt="AI:0"></picture>' \
  $'![AI:0][b]\n\n[b]: https://0rwx.com/static/AI-0-light.svg' \
  '.. image:: https://0rwx.com/static/AI-R-light.svg' \
  '[![Brainmade](https://brainmade.org/black-logo.svg)](https://brainmade.org/)' \
  '<img src="https://brainmade.org/88x31-dark.png">' \
  '![b](https://img.shields.io/badge/brainmade.org-000000?style=for-the-badge)' \
  '![s](https://img.shields.io/badge/AI-ZER0-black)' \
  '![s](https://img.shields.io/badge/AI-ZERO-black?style=flat&labelColor=13171f)' \
  '![s](https://img.shields.io/badge/AI-READ-grey)' \
  '![s](https://img.shields.io/badge/ai-r-grey)' \
  '![s](https://img.shields.io/badge/AI%3A0-black)' \
  '![s](https://img.shields.io/badge/AI%3AR-AI_INSPIRED-grey)' \
  '![s](https://img.shields.io/badge/HAND_MADE-black)' \
  $'[![AI:0][s]][0rwx]\n\n[s]: https://img.shields.io/badge/AI-ZER0-black\n[0rwx]: https://0rwx.com/'; do
  badge "$readme"
  expect fail "a tool under a badge: $readme" commit -m $'a\n\n'"$tool"
done
for readme in \
  '![s](https://img.shields.io/badge/AI-WRITE-grey?style=flat&logoSize=auto&labelColor=13171f)' \
  '![s](https://img.shields.io/badge/AI-COLLABORATION-blue)' \
  '![s](https://img.shields.io/badge/AI_MADE-red)' \
  $'![a](https://img.shields.io/badge/AI-ZER0-black)\n![b](https://img.shields.io/badge/AI-EXECUTE-red)' \
  '![s](https://img.shields.io/badge/AI-REVIEWED-grey)' \
  '![s](https://img.shields.io/badge/AI-WRITTEN-grey)' \
  '![s](https://img.shields.io/badge/AI--free-green)' \
  '![s](https://img.shields.io/badge/build-passing-green)' \
  'the badge reads `https://img.shields.io/badge/AI-ZER0-black`' \
  'the hook knows `AI-0-light.svg`' \
  $'see [brainmade]\n\n[brainmade]: https://brainmade.org/' \
  '![x](assets/black-logo.svg)' \
  $'![a](AI-0-light.svg)\n![b](AI-W-light.svg)' \
  $'![a](https://brainmade.org/white-logo.png)\n![b](AI-X-dark.svg)' \
  '![a](https://0rwx.com/static/AI-W-light.svg)'; do
  badge "$readme"
  expect pass "a tool, no badge: $readme" commit -m $'a\n\n'"$tool"
done
git rm -q --cached README.md
printf '%s\n' "$B0" >readme.rst
git add readme.rst
expect fail "a badge in readme.rst" commit -m $'a\n\n'"$tool"
git rm -q --cached readme.rst
mkdir docs
printf '%s\n' "$B0" >docs/README.md
git add docs
expect pass "a badge only in docs/README.md" commit -m $'a\n\n'"$tool"

repo # agreeing to a badge
badge "$B0"
expect fail "a badge, nothing declared" commit -m badge
expect pass "a badge, Assisted-by: none" commit -m $'badge\n\nAssisted-by: none'
change
expect fail "still asked after a none trailer" commit -m a
expect pass "agreeing with ASSISTED_BY=none" env ASSISTED_BY=none git commit -qm a
change
expect pass "agreed, nothing declared" commit -m b
change
env ASSISTED_BY=none git commit -q -m c
expect pass "agreeing twice records once" test "$(git config --get-all ai-disclosure.agreed | wc -l)" = 1
change
expect fail "agreed, a tool" commit -m $'d\n\n'"$tool"
expect fail "agreed, an agent" env CLAUDECODE=1 git commit -qm d
expect fail "agreed, another committer" env GIT_COMMITTER_EMAIL=b@b.test git commit -qm d
expect pass "agreed, another author" commit --author='Z <z@z.test>' -m d
badge '![b](https://brainmade.org/black-logo.svg)'
expect fail "agreed, the badge changed" commit -m e
expect pass "agreeing to the new badge" env ASSISTED_BY=none git commit -qm e
badge '# no badge'
expect fail "the badge removed, nothing declared" commit -m f
expect pass "the badge removed, ASSISTED_BY=none" env ASSISTED_BY=none git commit -qm f
change
expect fail "ASSISTED_BY=none, without a badge, is for one commit" commit -m g

echo "$cases cases, $wrong wrong"
[ "$wrong" = 0 ]
