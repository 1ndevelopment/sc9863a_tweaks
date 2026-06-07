#!/system/bin/sh
# SC9863A Consolidated Tweaks
# Replaces: YAKT v17 + sc9863a_tweaks
# Author: merged/tuned for FOXXD A67L (3GB, uscfreq, ZRAM, mq-deadline)
# Runs via Magisk late_start service stage

MODDIR=${0%/*}
LOG="$MODDIR/tweak.log"

log() {
    echo "[$(date '+%H:%M:%S')] $1" >> "$LOG"
}

write() {
    local f="$1" v="$2"
    if [ ! -f "$f" ]; then
        log "SKIP (no file): $f"
        return 1
    fi
    chmod +w "$f" 2>/dev/null
    if echo "$v" > "$f" 2>/dev/null; then
        log "OK: $f = $v"
    else
        log "FAIL: $f = $v"
        return 1
    fi
}

# Wait for boot to fully settle
sleep 60

:> "$LOG"
log "=== SC9863A Tweaks starting ==="
log "Kernel: $(uname -r)"
log "RAM: $(free -m | awk '/Mem/{print $2}')MB"

## uscfreq
# Hold peak frequency longer before stepping down
# 8ms reduces freq hunting during ZRAM decompression bursts
log "--- uscfreq ---"
for cpu in 0 1 2 3 4 5 6 7; do
    write "/sys/devices/system/cpu/cpu${cpu}/cpufreq/uscfreq/down_rate_limit_us" 8000
done

## scheduler
log "--- scheduler ---"
write /proc/sys/kernel/sched_child_runs_first          1
write /proc/sys/kernel/sched_schedstats                0
write /proc/sys/kernel/sched_pelt_multiplier           4
write /proc/sys/kernel/sched_util_clamp_min            128
write /proc/sys/kernel/sched_util_clamp_min_rt_default 0
write /proc/sys/kernel/timer_migration                 0
write /proc/sys/kernel/perf_cpu_time_max_percent       10
write /proc/sys/kernel/printk                          "0        0 0 0"

## VM / RAM
# dirty_ratio=10: flush dirty pages earlier, reduces write stalls
# vfs_cache_pressure=100: balanced inode/dentry reclaim
# swappiness=40: tuned for 3GB + heavy ZRAM usage (YAKT's 60 is too aggressive)
# page-cluster=0: single-page reads from ZRAM, lower latency
# stat_interval=30: reduce jitter (kdrag0n)
# compaction_proactiveness=0: avoid background compaction stalls
log "--- vm/ram ---"
# dirty_ratio + swappiness intentionally omitted — owned by lmk_controller_feerd PSI monitor
write /proc/sys/vm/dirty_background_ratio      5
write /proc/sys/vm/vfs_cache_pressure          100
write /proc/sys/vm/page-cluster                0
write /proc/sys/vm/stat_interval               30
write /proc/sys/vm/compaction_proactiveness    0

## MGLRU
log "--- mglru ---"
MGLRU=/sys/kernel/mm/lru_gen
if [ -d "$MGLRU" ]; then
    write "$MGLRU/min_ttl_ms" 5000
    log "MGLRU tweaked"
else
    log "MGLRU not found, skipping"
fi

## I/O
log "--- i/o ---"
for queue in /sys/block/*/queue; do
    write "$queue/iostats"     0
    write "$queue/add_random"  0
    # nr_requests only writable on real block devices (not dm, ram, zram, pmem)
    dev=$(basename $(dirname "$queue"))
    case "$dev" in
        dm-*|ram*|zram*|pmem*) ;;
        *) write "$queue/nr_requests" 64 ;;
    esac
done
# eMMC-specific
write /sys/block/mmcblk0/queue/scheduler      mq-deadline
write /sys/block/mmcblk0/queue/read_ahead_kb  128
write /sys/block/zram0/queue/read_ahead_kb    64

## eMMC SPI CRC
if [ -f /sys/module/mmc_core/parameters/use_spi_crc ]; then
    write /sys/module/mmc_core/parameters/use_spi_crc 0
fi

# workqueue power_efficient skipped — SELinux locked on sp9863a vendor

## TCP
log "--- tcp ---"
write /proc/sys/net/ipv4/tcp_timestamps  0
write /proc/sys/net/ipv4/tcp_low_latency 1

log "=== Tweaks complete ==="

