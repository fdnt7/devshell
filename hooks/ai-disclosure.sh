# Require a commit message to disclose the AI tools used for it, as one
# Assisted-by trailer per tool, the way nixpkgs asks. A commit without
# one is refused until its author declares that no AI was used: with an
# `Assisted-by: none` trailer, or ASSISTED_BY=none in the environment.
# Forgetting is then impossible, and a false declaration is the
# author's to answer for.
#
# Committed from inside an agent, which shows in its environment, only
# a trailer naming a tool will do.
#
# A commit that brings no new content needs no declaration: a merge git
# resolved by itself, and a message-only change such as an amend or a
# rebase reword, though that must keep HEAD's Assisted-by trailers.
#
# Under a README badge saying AI writes none of the work, a commit needs
# no declaration once its committer has agreed to the badge, which takes
# one ASSISTED_BY=none. A trailer naming a tool contradicts the badge.
#
# Co-authored-by stays for people. A trailer crediting an agent there
# fails, pointing to Assisted-by instead; agents are told apart by
# email, since a person can be named Claude.
#
# ai-disclosure.toml adds agents to the ones built in:
#
#   agent-emails = ["bot@example.com"]  # in Co-authored-by
#   agent-env = ["SOME_AGENT"]          # set in an agent's shell
#
# It judges the commit being made, from the index and any merge in
# progress, so it can't check commits that exist already, as in CI:
# each would look like a change to the message alone.
#
# Usage: ai-disclosure [--config <path>] <message file>

config=ai-disclosure.toml
if [ "${1-}" = --config ]; then
  config=$2
  shift 2
fi
msg=$1

# Matched case-insensitively anywhere in a Co-authored-by value
emails='noreply@anthropic.com
cursoragent@cursor.com
+copilot@users.noreply.github.com
[bot]@users.noreply.github.com'

# Set, and not empty, in the shells agents run commands in
vars='CLAUDECODE
AI_AGENT'

# Print the config's list under a key, one entry per line, leaving out
# blank ones: as an email, one would match every co-author. A missing
# key or an empty list prints nothing.
entries() {
  local json
  json=$(taplo get -f "$config" -o json "$1" 2>/dev/null) || return 0
  [ "$json" != "[]" ] || return 0
  taplo get -f "$config" -o value "$1[*]" | { grep -vx '[[:space:]]*' || true; }
}

if [ -e "$config" ]; then
  taplo get -f "$config" -o json >/dev/null || exit 2
  extra=$(entries agent-emails) || exit 2
  [ -z "$extra" ] || emails+=$'\n'$extra
  extra=$(entries agent-env) || exit 2
  if [ -n "$extra" ]; then
    if printf '%s\n' "$extra" | grep -qvx '[A-Za-z_][A-Za-z0-9_]*'; then
      echo "$config: agent-env holds a name that is not a variable's"
      exit 2
    fi
    vars+=$'\n'$extra
  fi
fi

# The README being committed may declare for every commit: a badge
# saying AI writes none of the work means no commit needs a trailer,
# and one crediting a tool contradicts it. That is a 0rwx badge for AI:0
# or AI:R, or a brainmade one, which 0rwx files under AI:R, as either's
# own images or a shields.io badge. Neither gives markup to embed, so a
# badge is known by its image's URL, and
# only where an image goes, not when prose mentions it: after `](` or
# `]:` in Markdown, in src or srcset in HTML, or after `image::` in
# reStructuredText.
urls=
while IFS= read -r readme; do
  urls+=$(git cat-file blob ":$readme" |
    grep -oiE "(\]\(|\]:[[:space:]]*|(src|srcset)=[\"']?|image::[[:space:]]*)[^[:space:]\"'()<>]+" ||
    true)$'\n'
done < <(git ls-files --cached -- ':(icase)README*')

# Print the 0rwx levels a shields.io badge's text names, in 0rwx's own
# words: AI and the level, as label and message (AI-WRITE) or as a code
# (AI:W), or the level's label (AI COLLABORATION). The text is in the
# path, as label-message-colour, where -- and __ are a dash and an
# underscore, _ is a space, and %XX is escaped.
shields() {
  local path=${1#*img.shields.io/badge/} fields text
  path=${path%%[?#]*}
  path=${path//--/$'\1'}
  path=${path//__/$'\2'}
  IFS=- read -ra fields <<<"${path//_/ }"
  [ "${#fields[@]}" -ge 2 ] || return 0
  unset 'fields[-1]'
  text=${fields[*]}
  text=${text//$'\1'/-}
  text=${text//$'\2'/_}
  printf -v text '%b' "${text//%/\\x}"
  text=${text,,}

  local lead='(^|[^a-z])ai[: ]+' end='([^a-z0-9]|$)'
  local zero="${lead}(0|zer0|zero)$end" read="${lead}(r|read)$end"
  local write="${lead}(w|write)$end" execute="${lead}(x|execute)$end"
  if [[ $text =~ $zero || $text == *"hand made"* ]]; then echo 0; fi
  if [[ $text =~ $read || $text == *"ai inspired"* ]]; then echo r; fi
  if [[ $text =~ $write || $text == *"ai collaboration"* ]]; then echo w; fi
  if [[ $text =~ $execute || $text == *"ai made"* ]]; then echo x; fi
}

levels=
while IFS= read -r url; do
  url=${url,,}
  if [[ $url =~ ai-([0rwx])-(light|dark)\.(svg|png)([?#].*)?$ ]]; then
    levels+=${BASH_REMATCH[1]}
  # brainmade's images have plain names, so only its own copies count.
  elif [[ $url =~ brainmade\.org/([^?#]*/)?(black-logo|white-logo|88x31-[a-z]+)\.(svg|png)([?#].*)?$ ]] ||
    [[ $url == *img.shields.io/badge/brainmade* ]]; then
    levels+=b
  elif [[ $url == *img.shields.io/badge/* ]]; then
    levels+=$(shields "$url")
  fi
done <<<"$urls"

badge=
case $levels in
*[wx]*) ;; # some part of the work claims AI writing
*0*) badge="0rwx AI:0" ;;
*r*) badge="0rwx AI:R" ;;
*b*) badge=brainmade ;;
esac

agent=
while IFS= read -r var; do
  if [ -n "${!var-}" ]; then
    agent=$var
    break
  fi
done <<<"$vars"

# Only the trailer block counts, as git reads it: the last paragraph,
# without comments or anything below the scissors line.
trailers=$(git interpret-trailers --parse "$msg") || exit 2

status=0
tools=0
none=0
while IFS= read -r line; do
  key=${line%%:*}
  value=${line#*:}
  value=${value#"${value%%[![:space:]]*}"}
  value=${value%"${value##*[![:space:]]}"}
  case ${key,,} in
  co-authored-by)
    if printf '%s\n' "$value" | grep -qiF -- "$emails"; then
      echo "$line"
      echo "  an agent, not a co-author; credit it with Assisted-by: <tool>"
      status=1
    fi
    ;;
  assisted-by)
    if [ -z "$value" ]; then
      echo "$line"
      echo "  names no tool; write the tool, or none"
      status=1
    elif [ "${value,,}" = none ]; then
      none=1
    else
      tools=1
    fi
    ;;
  esac
done <<<"$trailers"

if [ "$none" = 1 ] && [ "$tools" = 1 ]; then
  echo "Assisted-by: none beside trailers naming tools"
  exit 1
fi
[ "$status" = 0 ] || exit "$status"

contradicts() {
  echo "the README's $badge badge says AI writes none of this work, but"
  echo "$1:"
  echo "change the badge, or take out the AI's part"
  exit 1
}
if [ "$tools" = 1 ]; then
  [ -z "$badge" ] || contradicts "this commit credits a tool"
  exit 0
fi
[ -z "$badge" ] || [ -z "$agent" ] || contradicts "an agent is committing ($agent is set)"

# From here on, nothing in the message names a tool.
template='  Assisted-by: <tool> (<model>), such as Claude Code (Claude Opus 5.5)'

if [ -n "$agent" ]; then
  echo "committed from inside an agent ($agent is set), so end the message"
  echo "with an Assisted-by trailer per tool used:"
  echo
  echo "$template"
  if [ "$none" = 1 ] || [ -n "${ASSISTED_BY-}" ]; then
    echo
    echo "A declaration of no AI counts only from outside an agent."
  fi
  exit 1
fi

[ "$none" = 0 ] || exit 0

# Under a badge, each committer agrees to it once, for every commit of
# theirs after: this clone's config records who, and to which badge, so
# another person or a changed badge asks again.
if [ -n "$badge" ]; then
  ident=$(git var GIT_COMMITTER_IDENT) || exit 2
  ident=${ident#*<}
  pledge="${ident%%>*} $badge"
  agreed() {
    git config --get-all ai-disclosure.agreed | grep -qFx -- "$pledge"
  }
fi

case ${ASSISTED_BY-} in
'') ;;
[Nn][Oo][Nn][Ee])
  if [ -n "$badge" ] && ! agreed; then
    git config --add ai-disclosure.agreed "$pledge" || exit 2
    # Runners hide a passing hook's output, so this goes to the terminal,
    # when there is one.
    {
      echo "agreed to the $badge badge as ${pledge%% *}: from now on, a commit"
      echo "of yours here without an Assisted-by trailer declares no AI. Undo:"
      echo "  git config --unset --fixed-value ai-disclosure.agreed '$pledge'"
    } 2>/dev/null >/dev/tty || true
  fi
  exit 0
  ;;
*)
  echo "ASSISTED_BY=$ASSISTED_BY: the variable only declares none; name"
  echo "tools in Assisted-by trailers instead"
  exit 1
  ;;
esac

# A commit that brings no new content needs no declaration.
tree=$(git write-tree) || exit 2
if head=$(git rev-parse -q --verify 'HEAD^{tree}'); then
  if [ "$tree" = "$head" ]; then
    # A message-only change keeps HEAD's disclosure.
    kept=$(git log -1 --format='%(trailers:key=Assisted-by,valueonly)' HEAD |
      grep -vix '[[:space:]]*none[[:space:]]*' | grep -v '^$' || true)
    [ -z "$kept" ] && exit 0
    echo "HEAD credits tools this message no longer does; keep its trailers:"
    echo
    while IFS= read -r tool; do
      echo "  Assisted-by: $tool"
    done <<<"$kept"
    echo
    echo "For a new empty commit that used no AI, declare none as below."
    exit 1
  fi
  merge=$(git rev-parse --git-path MERGE_HEAD)
  # An octopus merge lists several heads, which merge-tree can't take.
  if [ -f "$merge" ] && mapfile -t heads <"$merge" && [ "${#heads[@]}" = 1 ]; then
    # merge-tree fails when the merge conflicts; a tree differing from
    # its result was resolved, or edited, by someone.
    if auto=$(git merge-tree --write-tree HEAD "${heads[0]}" 2>/dev/null) &&
      [ "${auto%%$'\n'*}" = "$tree" ]; then
      exit 0
    fi
  fi
fi

if [ -n "$badge" ]; then
  agreed && exit 0
  echo "the README's $badge badge says AI writes none of this work. If that"
  echo "holds for your commits, agree to it once, and from then on a commit"
  echo "of yours without an Assisted-by trailer declares no AI:"
  echo
  echo "  ASSISTED_BY=none git commit ..."
  echo
  echo "Or, for this commit alone, end the message with"
  echo
  echo "  Assisted-by: none"
  echo
  echo "If AI did write part of it, the badge no longer holds: change it, and"
  echo "end the message with"
  echo
  echo "$template"
  exit 1
fi

echo "no Assisted-by trailer; end the message with one per AI tool used:"
echo
echo "$template"
echo
echo "If no AI was used, declare it: end the message with"
echo
echo "  Assisted-by: none"
echo
echo "or commit again with ASSISTED_BY=none in the environment."
exit 1
