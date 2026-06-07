# sc9863a_tweaks

Magisk module. Runtime sysfs tweaks for SC9863A (sp9863a) devices — tuned specifically for the FOXXD A67L but applicable to any SC9863A device running a phhusson/crDroid GSI or similar.

Applies correct values for the SC9863A's actual governor, memory profile, and I/O stack.

---

## Target

| Field | Value |
|---|---|
| SoC | Unisoc SC9863A (sp9863a) |
| CPU | 8× Cortex-A55 (uscfreq governor) |
| Kernel | 5.15.x GKI |
| RAM | 3 GB (LPDDR4) |
| Storage | eMMC (mq-deadline) |
| ZRAM | ~1.75 GB, lz4 |
| Android | 14 (GSI, Treble) |

---

## What it does

### uscfreq
Sets `down_rate_limit_us=8000` on all 8 cores. Default 1ms steps down too fast during ZRAM decompression bursts. 8ms holds peak frequency longer, reducing latency spikes under memory pressure.

### Scheduler
| Node | Value | Reason |
|---|---|---|
| `sched_child_runs_first` | 1 | Forked child runs before parent, reduces fork latency |
| `sched_schedstats` | 0 | Disable scheduler stat collection overhead |
| `sched_pelt_multiplier` | 4 | Faster PELT ramp-up on load, better freq response |
| `sched_util_clamp_min` | 128 | Minimum util floor for foreground tasks |
| `sched_util_clamp_min_rt_default` | 0 | No util boost for RT tasks by default |
| `timer_migration` | 0 | Disable timer migration between cores |
| `perf_cpu_time_max_percent` | 10 | Cap perf event CPU usage |
| `printk` | silent | Suppress kernel log overhead at runtime |

### VM / RAM
`swappiness` and `dirty_ratio` are intentionally omitted — owned by `lmk_controller_feerd` which runs a live PSI monitor and adjusts these dynamically. Overwriting them causes conflicts.

| Node | Value | Reason |
|---|---|---|
| `dirty_background_ratio` | 5 | Start background writeback early |
| `vfs_cache_pressure` | 100 | Balanced inode/dentry reclaim |
| `page-cluster` | 0 | Single-page reads from ZRAM — lower latency than cluster reads |
| `stat_interval` | 30 | Reduce VM stat update jitter |
| `compaction_proactiveness` | 0 | Disable background memory compaction stalls |

### MGLRU
Sets `min_ttl_ms=5000` if the kernel supports it. Prevents recently-used pages from being evicted too soon, reducing cold-start latency on page faults.

### I/O
| Setting | Value | Reason |
|---|---|---|
| `scheduler` (mmcblk0) | mq-deadline | Better latency than cfq/bfq on eMMC |
| `read_ahead_kb` (mmcblk0) | 128 | Tuned for sequential eMMC reads |
| `read_ahead_kb` (zram0) | 64 | Smaller read-ahead for random ZRAM access pattern |
| `nr_requests` | 64 | Applied to real block devices only (not dm/ram/zram) |
| `iostats` | 0 | Disable I/O stat collection on all queues |
| `add_random` | 0 | Don't feed block I/O into entropy pool |
| `mmc_core` SPI CRC | 0 | Disable CRC check overhead on eMMC transfers |

### TCP
| Node | Value |
|---|---|
| `tcp_timestamps` | 0 (disabled) |
| `tcp_low_latency` | 1 (enabled) |

---

## Compatibility notes

- `workqueue/parameters/power_efficient` is SELinux-locked on sp9863a vendor and is intentionally skipped
- Scheduler nodes absent on this kernel (`sched_autogroup_enabled`, `sched_migration_cost_ns`, `sched_min_granularity_ns`) are not targeted
- Script runs at `late_start service` stage with a 60s sleep to ensure boot is fully settled before applying

---

## Install

Flash via Magisk Manager. Reboot. Check log at:

```
/data/adb/modules/sc9863a_tweaks/tweak.log
```

---

## Coexistence

| Module | Status |
|---|---|
| lmk_controller_feerd | ✅ Compatible — owns swappiness/dirty_ratio, no conflict |
| Zygisk Next / LSPosed / Tricky Store | ✅ No interaction |

---

## License

WTFPL
