#!/bin/bash

STATE_FILE=$HOME/tmp/cpu_usage

# Print "<total> <idle>" jiffies since boot. As in btop, iowait counts as idle
# and guest time is skipped, since it is already included in user/nice.
function read_cpu_times {
    local cpu user nice system idle iowait irq softirq steal rest
    read -r cpu user nice system idle iowait irq softirq steal rest < /proc/stat
    echo $((user + nice + system + idle + iowait + irq + softirq + steal)) $((idle + iowait))
}

# Print the CPU usage (integer %) since the previous call. The state file holds
# "<timestamp> <total> <idle> <usage>".
function get_cpu_usage {
    local now last total idle prev_total prev_idle usage
    now=$(date +%s)
    read -r last prev_total prev_idle usage 2>/dev/null < "$STATE_FILE"
    read -r total idle <<< "$(read_cpu_times)"

    # Another tmux client has just measured: reuse its value
    if [[ $usage =~ ^[0-9]+$ ]] && [ $((now - last)) -ge 0 ] && [ $((now - last)) -lt 2 ]; then
        echo "$usage"
        return
    fi

    # No usable previous sample (first run, old, or from before a reboot)
    if ! [[ $usage =~ ^[0-9]+$ ]] || [ $((now - last)) -lt 0 ] || [ $((now - last)) -gt 60 ] \
        || [ "$total" -le "$prev_total" ]; then
        prev_total=$total
        prev_idle=$idle
        sleep 1
        now=$(date +%s)
        read -r total idle <<< "$(read_cpu_times)"
    fi

    local diff_total=$((total - prev_total))
    local diff_idle=$((idle - prev_idle))
    [ "$diff_total" -le 0 ] && diff_total=1
    usage=$(((100 * (diff_total - diff_idle) + diff_total / 2) / diff_total))
    [ "$usage" -lt 0 ] && usage=0
    [ "$usage" -gt 100 ] && usage=100

    # Write then rename, so that concurrent calls never read a partial file
    echo "$now $total $idle $usage" > "$STATE_FILE.$$" && mv "$STATE_FILE.$$" "$STATE_FILE"
    echo "$usage"
}

function colour_bar {
    local num_bars=$1
    if [ $num_bars -ge 8 ]; then
        echo "red" # #FF0000"
    elif [ $num_bars -ge 6 ]; then
        echo "orange" # #FFA500"
    elif [ $num_bars -ge 4 ]; then
        echo "yellow" # "#FFFF00"
    else
        echo "green" # #008000"
    fi
}

function create_bar {
    local cpu_usage=$1
    local num_bars=$(echo "($cpu_usage + 10 - 1) / 10" | bc)
    local colour=$(colour_bar $num_bars)
    local bar="#[fg=$colour]"
    for i in $(seq 1 $num_bars); do
        bar="${bar}󰝤"
    done
    bar="${bar}#[fg=#00000]"
    number_of_spaces=$((10 - num_bars))
    echo $number_of_spaces
    for i in $(seq 1 $((10 - num_bars))); do
        bar="${bar}"
    done
    echo $bar
}


create_bar "$(get_cpu_usage)"
