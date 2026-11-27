#!/bin/sh

# Stage Manager layout: active pane is the large right stage; others form a
# narrow left strip. Selecting a strip pane promotes it to the stage.

PATH=/bin:/usr/bin
TERM=screen

[ -z "$TEST_TMUX" ] && TEST_TMUX=$(readlink -f ../tmux)
TMP=$(mktemp -d) || exit 1
TMUX_TMPDIR="$TMP"
export TMUX_TMPDIR
TMUX="$TEST_TMUX -Lstage$$ -f/dev/null"

cleanup()
{
	$TMUX kill-server 2>/dev/null
	rm -rf "$TMP"
}
trap cleanup EXIT

fail()
{
	echo "$1" >&2
	exit 1
}

$TMUX new-session -d -s stage -n win -x 100 -y 30 'printf A; sleep 100' || exit 1
$TMUX set-option -g window-size manual || exit 1
$TMUX set-window-option -t stage:win pane-border-type separate || exit 1
$TMUX split-window -h -t stage:win 'printf B; sleep 100' || exit 1
$TMUX split-window -v -t stage:win 'printf C; sleep 100' || exit 1

$TMUX select-layout -t stage:win stage || fail "select-layout stage failed"

# Active pane should be wider than strip panes (stage on the right).
active_w=$($TMUX display-message -p -t stage:win '#{pane_width}')
active_x=$($TMUX display-message -p -t stage:win '#{pane_left}')
[ "$active_w" -ge 50 ] || fail "stage width $active_w too small"
[ "$active_x" -ge 10 ] || fail "stage left $active_x; expected strip on the left"

# Strip panes share a small left column.
strip_wide=0
for id in $($TMUX list-panes -t stage:win -F '#{pane_id}'); do
	w=$($TMUX display-message -p -t "$id" '#{pane_width}')
	x=$($TMUX display-message -p -t "$id" '#{pane_left}')
	if [ "$x" -lt 5 ]; then
		[ "$w" -le 30 ] || fail "strip pane $id width $w too large"
		strip_wide=1
	fi
done
[ "$strip_wide" -eq 1 ] || fail "no left strip panes found"

old_active=$($TMUX display-message -p -t stage:win '#{pane_id}')
# Pick a strip pane (left edge) and select it — should become the stage.
strip=
for id in $($TMUX list-panes -t stage:win -F '#{pane_id}'); do
	x=$($TMUX display-message -p -t "$id" '#{pane_left}')
	if [ "$x" -lt 5 ] && [ "$id" != "$old_active" ]; then
		strip=$id
		break
	fi
done
[ -n "$strip" ] || fail "could not find strip pane to promote"

$TMUX select-pane -t "$strip" || fail "select-pane strip failed"
new_active=$($TMUX display-message -p -t stage:win '#{pane_id}')
[ "$new_active" = "$strip" ] || fail "active became $new_active not $strip"

new_w=$($TMUX display-message -p -t stage:win '#{pane_width}')
new_x=$($TMUX display-message -p -t stage:win '#{pane_left}')
[ "$new_w" -ge 50 ] || fail "promoted stage width $new_w too small"
[ "$new_x" -ge 10 ] || fail "promoted stage left $new_x; expected on the right"

# Former stage should now be in the strip.
old_x=$($TMUX display-message -p -t "$old_active" '#{pane_left}')
[ "$old_x" -lt 5 ] || fail "old stage $old_active left=$old_x; expected strip"

# Directional keys must cycle every tiled pane (spatial search cannot, because
# the active pane always fills the full-height stage column).
$TMUX split-window -v -t stage:win 'printf D; sleep 100' || exit 1
$TMUX select-layout -t stage:win stage || fail "re-stage after split failed"
seen=
i=0
while [ "$i" -lt 4 ]; do
	$TMUX select-pane -t stage:win -D || fail "select-pane -D failed"
	id=$($TMUX display-message -p -t stage:win '#{pane_id}')
	w=$($TMUX display-message -p -t stage:win '#{pane_width}')
	x=$($TMUX display-message -p -t stage:win '#{pane_left}')
	[ "$w" -ge 50 ] || fail "cycled stage $id width $w too small"
	[ "$x" -ge 10 ] || fail "cycled stage $id left $x; expected right"
	case " $seen " in
	*" $id "*) fail "directional cycle repeated $id before wrapping" ;;
	esac
	seen="$seen $id"
	i=$((i + 1))
done
[ "$(echo "$seen" | wc -w)" -eq 4 ] || fail "directional cycle missed panes: $seen"

echo "layout-stage: OK"
exit 0
