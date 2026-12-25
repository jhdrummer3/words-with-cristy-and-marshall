#!/usr/bin/env bash
# Plays Words with Cristy & Marshall in a private test setup: its own runtime folder, home,
# D-Bus session, hidden display (Xvfb :88), silent sound server and a
# stand-in for Linda. Nothing reaches your screen, speakers or the screen
# reader you are using.
# It makes a player, chooses a grade, plays Word Trivia, Word Memory Match,
# Spelling Bee, Robot Rescue and Silly Story Maker, and saves pictures in
# tests/shots/.
# Run: nix-shell -p 'python3.withPackages(p:[p.pygobject3])' dbus xvfb pulseaudio xdotool imagemagick --run tests/linux_check.sh
# It tests result/bin/word-fun, so run nix-build first.
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
APP=${APP:-$HERE/result/bin/word-fun}
if [ -z "${HF_PRIVATE:-}" ]; then
  T=$(mktemp -d /tmp/wftest.XXXX); mkdir -p "$T/run" "$T/home"; chmod 700 "$T/run"
  unset DISPLAY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS
  HF_PRIVATE=1 XDG_RUNTIME_DIR="$T/run" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share" \
    APP="$APP" T="$T" HERE="$HERE" dbus-run-session -- "$0"; rc=$?
  rm -rf "$T"; exit $rc
fi
case "$XDG_RUNTIME_DIR" in /tmp/wftest.*) ;; *) echo "Not in the private setup, stopping."; exit 1;; esac
SHOTS=$HERE/tests/shots; mkdir -p "$SHOTS"
LOG=$T/spoken.txt; : > "$LOG"
printf 'pcm.!default { type null }\n' > "$T/asound.conf"; export ALSA_CONFIG_PATH=$T/asound.conf
G=""; FL=""; SPD=""; XVFB=""; PA=""; REC=""
# Stops only the process numbers this test started, even if it ends early.
cleanup() { kill $G $REC $FL $SPD $XVFB $PA 2>/dev/null; sleep 1; kill -9 $G 2>/dev/null; }
trap cleanup EXIT
pulseaudio -n --daemonize=no --exit-idle-time=-1 -L module-null-sink -L module-native-protocol-unix >/dev/null 2>&1 & PA=$!
python3 "$HERE/tests/fake_linda.py" "$LOG" & FL=$!
Xvfb :88 -screen 0 1280x1000x24 -nolisten tcp >/dev/null 2>&1 & XVFB=$!
mkdir -p "$T/bin"
for b in speech-dispatcher spd-say; do printf '#!/bin/sh\nexit 0\n' > "$T/bin/$b"; chmod +x "$T/bin/$b"; done
python3 "$HERE/tests/fake_speechd.py" "$T/run/speechd.sock" "$LOG" & SPD=$!
export PATH="$T/bin:$PATH" SPEECHD_ADDRESS="unix_socket:$T/run/speechd.sock"
[ "$(command -v speech-dispatcher)" = "$T/bin/speech-dispatcher" ] || { echo "Stand-in not found first, stopping."; exit 1; }
sleep 2
export DISPLAY=:88
# Keys are held for a moment, like a person presses them, so the game sees
# them as held down (a robot voice stops when a key goes down).
k() { for key in "$@"; do xdotool keydown "$key"; sleep 0.06; xdotool keyup "$key"; sleep 0.6; done; }
# Robot voices: the game writes its robot lines to a file (only when this
# marker is there), and the silent sound server is recorded so Whisper can
# check that the robots really talked (if WHISPER and WHISPER_MODEL are set).
mkdir -p "$XDG_DATA_HOME/SonaGroop/WordFun" && : > "$XDG_DATA_HOME/SonaGroop/WordFun/robot_test_log"
ROBOT=$XDG_DATA_HOME/SonaGroop/WordFun/robot_lines.txt
REC=""
parec -d null.monitor --file-format=wav "$T/heard.wav" & REC=$!
"$APP" >"$T/app.log" 2>&1 & G=$!
sleep 5
import -window root "$SHOTS/0-welcome.png"
k Return; sleep 1.5                                  # Make my player
xdotool type --delay 80 "Tester"; sleep 0.5; k Return; sleep 1.5
k Return; sleep 2.5                                  # No PIN
import -window root "$SHOTS/1-grade.png"
k Down Return; sleep 3                               # Grades 3 to 5
import -window root "$SHOTS/2-main.png"
k Return; sleep 1.5                                  # Play: 40 word games
import -window root "$SHOTS/3-games.png"
k Return; sleep 1.5                                  # Word Trivia
k Return; sleep 1.5                                  # Level 1
k Return; sleep 4                                    # Start
for q in 1 2 3 4 5 6; do k Down; sleep 0.8; [ $q = 2 ] && import -window root "$SHOTS/4-trivia.png"; k Return; sleep 4; done
sleep 2; import -window root "$SHOTS/5-trivia-end.png"
k Escape; sleep 1.5                                  # leave What next: back to the games
k Down Return; sleep 1.5                             # Word Memory Match
k Return; sleep 1.5; k Return; sleep 4               # level 1, Start
for move in Return Right Return Down Return Left Return; do k $move; sleep 0.8; done
sleep 1.5; import -window root "$SHOTS/6-memory.png"
k Escape; sleep 1; k Down Down Return; sleep 2       # pause, Stop this game
k Escape; sleep 1.5                                  # What next: back to the games
k Down Down Down Return; sleep 1.5                   # Spelling Bee (the 5th game)
k Return; sleep 1.5; k Return; sleep 5               # level 1, Start
xdotool type --delay 120 "xyz"; sleep 1; k BackSpace; sleep 0.5
import -window root "$SHOTS/7-spelling.png"
k Return; sleep 4
k Escape; sleep 1; k Down Down Return; sleep 2       # pause, Stop
k Escape; sleep 1.5                                  # What next: back to the games
for i in $(seq 1 15); do xdotool key Down; sleep 0.15; done; k Return; sleep 1.5   # Robot Rescue
k Return; sleep 1.5; k Return; sleep 5               # level 1, Start
for l in e a s t r o; do xdotool type "$l"; sleep 1.2; done
import -window root "$SHOTS/8-rescue.png"
k F2; sleep 1.5
k Escape; sleep 1; k Down Down Return; sleep 2
k Escape; sleep 1.5                                  # What next: back to the games
for i in $(seq 1 21); do xdotool key Down; sleep 0.15; done; k Return; sleep 1.5   # Silly Story Maker (game 41)
k Return; sleep 1.5; k Return; sleep 5               # level 1, Start
# Type a word for each blank, then one of Marshall's ideas, until the story is read.
n=0
for w in zebra purple spaghetti wiggle grumpy kapow Bob seven elbow amazed giggle pickle; do
  grep -q "Here is your silly story" "$LOG" "$ROBOT" 2>/dev/null && break
  n=$((n+1))
  if [ $n = 3 ]; then k Down Return; else xdotool type --delay 60 "$w"; sleep 0.5; k Return; fi
  sleep 3
done
import -window root "$SHOTS/9-silly.png"
sleep 14; k Return; sleep 3                          # story read; go on
k Escape; sleep 1.5; k Escape; sleep 2                # What next, games: now the main menu
k Down Return; sleep 2; k Return; sleep 5            # Crossword of the Day, Play
k Down; sleep 1.5; k l; sleep 1.5; k h; sleep 2      # next clue, letters, a letter from Marshall
import -window root "$SHOTS/10-crossword.png"
k Return; sleep 3; xdotool type --delay 80 "zzz"; sleep 0.5; k Return; sleep 3   # a wrong answer
k Escape; sleep 1; k Down Down Return; sleep 3       # pause, stop
k Down Down Down Return; sleep 3                     # Daily goals and achievements
k Escape; sleep 1.5
for i in 1 2 3 4 5 6 7; do xdotool key Down; sleep 0.2; done; k Return; sleep 1.5   # Settings
k Down Return; sleep 1.5; k Escape; sleep 1.5        # Question timers off
k Return; sleep 2                                    # Play
for i in $(seq 1 100); do xdotool key Down; sleep 0.08; done; k Return; sleep 1.5   # Word Search (101)
k Return; sleep 1.5; k Return; sleep 6               # level 1, Start
k r; sleep 1.5; k c; sleep 1.5; k w; sleep 1.5; k h; sleep 2.5
k Right Down; sleep 0.8; k Return; sleep 1; k Right Right; sleep 0.8; k Return; sleep 2.5
import -window root "$SHOTS/11-wordsearch.png"
k Escape; sleep 1; k Down Down Return; sleep 3       # pause, stop
k Escape; sleep 1.5                                  # What next: back to the games
k Down Down Return; sleep 1.5                        # Word Hunt (103)
k Return; sleep 1.5; k Return; sleep 7               # level 1, Start
k Right; sleep 1; k Return; sleep 4; k Down Return; sleep 3; k l; sleep 2
import -window root "$SHOTS/12-wordhunt.png"
k Escape; sleep 1; k Down Down Return; sleep 3
k Escape; sleep 1.5; k Escape; sleep 1.5; k Escape; sleep 1.5; k Down Return; sleep 4   # games, main menu, quit? yes
kill $REC 2>/dev/null; sleep 1
echo "--- robot lines (first 15)"; head -15 "$ROBOT" 2>/dev/null
fail=0
grep -q "^Cristy: " "$ROBOT" 2>/dev/null || { echo "MISSING: Cristy's robot voice"; fail=1; }
grep -q "^Marshall: " "$ROBOT" 2>/dev/null || { echo "MISSING: Marshall's robot voice"; fail=1; }
# Natural voices (2.3.0): Piper made the lines, and its helper stopped with the game.
grep -q "^Note: voice: natural, Piper" "$ROBOT" 2>/dev/null || { echo "MISSING: natural Piper voice"; fail=1; }
sleep 2; pgrep -f "word-fun-voices $XDG_DATA_HOME" >/dev/null && { echo "PROBLEM: the voice helper is still running"; fail=1; }
if [ -n "${WHISPER:-}" ] && [ -n "${WHISPER_MODEL:-}" ] && [ -s "$T/heard.wav" ]; then
  "$WHISPER" -m "$WHISPER_MODEL" -f "$T/heard.wav" -nt -np -l en 2>/dev/null > "$T/heard.txt"
  echo "--- heard by Whisper (start)"; head -c 600 "$T/heard.txt"; echo
  grep -qi "cristy\|marshall\|word" "$T/heard.txt" || { echo "MISSING: robot speech in the sound"; fail=1; }
fi
# Robot lines count as spoken for the checks below.
sed 's/^[A-Za-z]*: //' "$ROBOT" >> "$LOG" 2>/dev/null
cp "$ROBOT" "$SHOTS/robot_lines.txt" 2>/dev/null; cp "$LOG" "$SHOTS/spoken.txt"
echo "--- spoken"; tail -n 30 "$LOG"
echo "--- app log"; tail -5 "$T/app.log"
grep -q "Grades 3 to 5" "$LOG" || { echo "MISSING: grade"; fail=1; }
grep -q "Word Trivia, level 1" "$LOG" || { echo "MISSING: trivia intro"; fail=1; }
grep -Eq "Great job|Correct|You got it|right|Super|Wonderful|Excellent|word star|Oops|Nice try|Almost|Good guess|Not this time" "$LOG" || { echo "MISSING: answer feedback"; fail=1; }
grep -q "right out of" "$LOG" || { echo "MISSING: trivia end"; fail=1; }
grep -q "Row 1, card" "$LOG" || { echo "MISSING: memory"; fail=1; }
grep -q "Spell " "$LOG" || { echo "MISSING: spelling"; fail=1; }
grep -q "x deleted\|z deleted" "$LOG" || { echo "MISSING: backspace"; fail=1; }
grep -Eq "rope slips|Yes! " "$LOG" || { echo "MISSING: rescue"; fail=1; }
grep -q "Here is your silly story" "$LOG" || { echo "MISSING: silly story"; fail=1; }
[ -s "$XDG_DATA_HOME/SonaGroop/WordFun/players/Tester/silly-stories.txt" ] || { echo "MISSING: saved silly story"; fail=1; }
grep -q "Crossword of the Day for" "$LOG" || { echo "MISSING: crossword of the day"; fail=1; }
grep -Eq "(Across|Down), [0-9]+ letters" "$LOG" || { echo "MISSING: crossword clue"; fail=1; }
grep -q "Marshall says: letter" "$LOG" || { echo "MISSING: crossword hint"; fail=1; }
grep -q "Today's goals" "$LOG" || { echo "MISSING: daily goals"; fail=1; }
grep -q "Timers off" "$LOG" || { echo "MISSING: timer setting"; fail=1; }
grep -q "timers=0" "$XDG_DATA_HOME/SonaGroop/WordFun/players/Tester/settings.cfg" || { echo "MISSING: saved timer setting"; fail=1; }
grep -q "Row 1:" "$LOG" || { echo "MISSING: word search row"; fail=1; }
grep -q "Still hidden" "$LOG" || { echo "MISSING: word search list"; fail=1; }
grep -q "starts in row" "$LOG" || { echo "MISSING: word search hint"; fail=1; }
grep -q "you see" "$LOG" || { echo "MISSING: word hunt search"; fail=1; }
grep -q "Still to find" "$LOG" || { echo "MISSING: word hunt list"; fail=1; }
grep -q "Achievement unlocked" "$LOG" || { echo "MISSING: achievement"; fail=1; }
grep -q "Bye bye" "$LOG" || { echo "MISSING: goodbye"; fail=1; }
[ -f "$XDG_DATA_HOME/SonaGroop/WordFun/players/Tester/progress.txt" ] || { echo "MISSING: saved progress"; fail=1; }
grep -q "grade=3" "$XDG_DATA_HOME/SonaGroop/WordFun/players/Tester/settings.cfg" || { echo "MISSING: saved grade"; fail=1; }
[ $fail = 0 ] && echo "LINUX CHECK PASSED" || echo "LINUX CHECK FAILED"
exit $fail
