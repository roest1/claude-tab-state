#!/usr/bin/env bash
# Does each event say the right thing, in the file and to the tab? Made-up events: no Claude Code,
# no login and no network. What Claude Code really sends is only seen in a live session.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d) || exit 1
trap 'rm -rf -- "$tmp"' EXIT
export XDG_RUNTIME_DIR=$tmp/run
mkdir "$XDG_RUNTIME_DIR"
fail=0
is() { # is <what> <got> <wanted>
  if [[ "$2" == "$3" ]]; then printf 'PASS  %s\n' "$1"; else printf 'FAIL  %s: got "%s", wanted "%s"\n' "$1" "$2" "$3"; fail=1; fi
}
file() { cat "$XDG_RUNTIME_DIR/claude-tab-state/${1:-a-1}" 2>/dev/null || echo "no file"; }
fire() { printf '%s' "${2-$ev}" | "$here/tab-state" "$1"; }
ev='{"session_id":"a-1","hook_event_name":"X"}'

fire asking; is "a question" "$(file)" asking
fire reminder; is "a reminder of that question" "$(file)" asking
fire idle; is "a question that ended unseen" "$(file)" complete
fire reminder; is "a prompt only the reminder tells of" "$(file)" waiting
fire waiting; is "a permission prompt" "$(file)" waiting
fire ended; is "Esc, or an error" "$(file)" complete
fire prompt; is "a new prompt" "$(file)" ""
fire idle; is "idle leaves a turn that runs" "$(file)" ""
fire stop '{"session_id":"a-1","background_tasks":[],"session_crons":[{"id":"c"}]}'; is "a turn that ended, with a cron" "$(file)" complete
fire stop '{"session_id" : "a-1", "background_tasks" : [ {"id":"t"} ]}'; is "one that left a task" "$(file)" background
fire idle; is "idle leaves a task that runs" "$(file)" background
fire start; is "a session that comes back keeps its state" "$(file)" background
fire start '{"session_id":"b-2"}'; is "a new one has no file yet" "$(file b-2)" "no file"
fire nonsense; is "an unknown event changes nothing" "$(file)" background

fire stop '{"session_id":"a-1","last_assistant_message":"send \"background_tasks\":[{\"id\":1}]"}'
is "a reply that quotes the field is not one" "$(file)" complete
fire asking '{"session_id":"a-1","tool_input":{"session_id":"z-9"}}'
is "the event's own session, not one inside it" "$(file) $(file z-9)" "asking no file"
fire asking '{"session_id":"../../x"}'
is "an id that is a path writes nothing" "$(find "$tmp" -name 'x*')" ""
python3 -I -c 'import socket, subprocess, sys
a, b = socket.socketpair()
a.sendall(sys.argv[2].encode()); a.close()
subprocess.run([sys.argv[1], "asking"], stdin=b)' "$here/tab-state" '{"session_id":"s-3"}'
is "read from a socket, as Claude Code sends it" "$(file s-3)" asking
rm "$XDG_RUNTIME_DIR/claude-tab-state/s-3"
fire prompt "{\"session_id\":\"a-1\",\"prompt\":\"$(head -c 1000000 /dev/zero | tr '\0' x)\"}"
is "a prompt of a megabyte" "$(file)" ""
is "it leaves no other files" "$(ls "$XDG_RUNTIME_DIR/claude-tab-state")" a-1
is "only its owner can read them" "$(stat -c %a "$XDG_RUNTIME_DIR/claude-tab-state")" 700
is "it prints nothing" "$(fire stop 2>&1)" ""
printf '%s' "$ev" | XDG_RUNTIME_DIR=/nowhere "$here/tab-state" stop; is "it fails nothing with nowhere to write" $? 0

# As Claude Code runs it: with no controlling terminal, the parent holding the pane's.
# shellcheck disable=SC2016 # the inner bash expands it
in_pane() { python3 -I -c 'import pty, sys; pty.spawn(sys.argv[1:])' bash -c "$1" "$here/tab-state" "$ev" </dev/null; }
said() { sed -n 's/.*agent_state=\([A-Za-z0-9+/=]*\).*/\1/p' | base64 -d; }
# shellcheck disable=SC2016
is "it reaches the tab" "$(in_pane 'printf %s "$1" | setsid -w "$0" asking; :' | said)" asking
# shellcheck disable=SC2016
is "not through a parent that is not in the tab" \
  "$(in_pane 'printf %s "$1" | bash -c "setsid -w \"\$0\" asking; :" "$0" | cat' | said)" ""
echo kept >"$tmp/answer"
# shellcheck disable=SC2016
bash -c 'printf %s "$1" | "$0" stop; :' "$here/tab-state" "$ev" >>"$tmp/answer"
is "a parent that writes to a file keeps it" "$(cat "$tmp/answer")" kept

for word in $(grep -oE '"(start|prompt|asking|waiting|reminder|idle|stop|ended)"$' "$here/hooks/hooks.json" | tr -d '"' | sort -u); do
  grep -qE "(^|\| )$word( \||\))" "$here/tab-state"; is "hooks.json's \"$word\" is one it knows" $? 0
done
exit $fail
