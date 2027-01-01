# Kernel command line arguments reference

These arguments can be specified in `org.minkar.boot.plist` and on the booter
(`efiloader`) command line.

## Loader keys in `org.minkar.boot.plist`

The loader (`\Minkar\org.minkar.boot.plist` on the EFI partition) reads
these keys; any other key is ignored.

| Key               | Type    | Description                                     |
|-------------------|---------|-------------------------------------------------|
| boot-args         | string  | The kernel's command line (the flags below)     |
| boot-file         | string  | The kernelcache, by default `\Minkar\kernelcache` |
| boot-uuid         | string  | The root volume's UUID                          |
| platform-uuid     | string  | The machine's UUID                              |
| csr-active-config | integer | What System Integrity Protection allows; absent, `0x3FB` (see below) |
| csr-boot          | string  | `yes`: the kernel allows everything but device configuration and recovery systems, as when started from a recovery system; absent, `csr-active-config` alone decides (see below) |
| graphics-mode     | string  | `native`, `max` or `WIDTHxHEIGHT`: the display mode the kernel gets; absent, the firmware's |
| loader-pause      | integer | Seconds the loader's output stays on the screen (at most 120) |
| startup-sound     | string  | `off` or `on`: the firmware's startup sound, on machines whose firmware plays one (it keeps its volume in the NVRAM variable `SystemAudioVolume`); takes effect at the next power-on. Absent, it is left as it is |

## System Integrity Protection

The kernel checks System Integrity Protection's flags (`bsd/sys/csr.h`) against
`csr-active-config`. Until 12 Dec 2026 the loader also passed `kBootArgsFlagCSRBoot`
on every boot, so the kernel allowed everything (Minkar 19.6.0 shipped that way); now
only `csr-boot` `yes` passes it.

The default, `0x3FB`, is an intermediate step (Decisions.md, 12 Dec 2026):

| Bit | Flag | In `0x3FB` | What it allows in Minkar |
|---|---|---|---|
| 0x001 | `CSR_ALLOW_UNTRUSTED_KEXTS` | yes | kexts not in the trust cache (kext_tools) |
| 0x002 | `CSR_ALLOW_UNRESTRICTED_FS` | yes | writing files marked `SF_RESTRICTED` and the shared cache's directory |
| 0x004 | `CSR_ALLOW_TASK_FOR_PID` | **no** | `DYLD_*` variables in platform binaries; `host_set_special_port` from a process other than launchd |
| 0x008 | `CSR_ALLOW_KERNEL_DEBUGGER` | yes | the kernel debugger and the kernel's task port |
| 0x010 | `CSR_ALLOW_APPLE_INTERNAL` | yes | internal paths of dtrace, Security, kext_tools, libdarwin and dyld |
| 0x020 | `CSR_ALLOW_UNRESTRICTED_DTRACE` | yes | dtrace on protected processes, destructive actions |
| 0x040 | `CSR_ALLOW_UNRESTRICTED_NVRAM` | yes | nothing checks it |
| 0x080 | `CSR_ALLOW_DEVICE_CONFIGURATION` | yes | checked even with `csr-boot`; nothing else in the tree |
| 0x100 | `CSR_ALLOW_ANY_RECOVERY_OS` | yes | booting an image without a verified chunklist; checked even with `csr-boot` |
| 0x200 | `CSR_ALLOW_UNAPPROVED_KEXTS` | yes | nothing checks it |
| 0x400 | `CSR_ALLOW_EXECUTABLE_POLICY_OVERRIDE` | no | nothing checks it |
| 0x800 | `CSR_ALLOW_UNAUTHENTICATED_ROOT` | no | nothing checks it |
| 0x1000 | `CSR_ALLOW_RESEARCH_GUESTS` | no | nothing checks it |

`task_for_pid` does not depend on these flags: root may still inspect any process
(sample, leaks, lldb, `dtrace -p`).

To relax it on one machine, edit `\Minkar\org.minkar.boot.plist` on its EFI partition:

- `csr-active-config` `0x3FF` (1023): `0x3FB` plus `CSR_ALLOW_TASK_FOR_PID`, so
  `DYLD_INSERT_LIBRARIES`, `DYLD_PRINT_*`, libgmalloc through launchd and `dtrace -c`
  reach platform binaries again;
- `csr-boot` `yes`: everything, as Minkar 19.6.0 did.

An image gets the first from the build: `bmake image CSR_ACTIVE_CONFIG=0x3FF`. The clean
room's reference images are built that way, because their measurements interpose on
platform binaries with `DYLD_INSERT_LIBRARIES`.

The next steps: `0x3F1` (without `CSR_ALLOW_UNRESTRICTED_FS` and
`CSR_ALLOW_KERNEL_DEBUGGER`) after block 4, and `0`, everything enforced, before Minkar
leaves Pre Alpha.

## Kernel flags

| Flag             | Description                                                |
|------------------|------------------------------------------------------------|
| -x               | "Safe mode" with minimal driver loading. (DEBUG/DEV)       |
| -s               | Single-user startup                                        |
| -disable_x86_64h | Force pre-Haswell CPU support                              |
| -enable_x86_64h  | Require Haswell or later CPU architecture                  |
| -topo            | Enable CPU topology debug logging
| -textconsole     | Keep the kernel's text console on the screen: the window server and loginwindow exit at start (Minkar; for console tests and machines worked on from the console) |
|                  |                                                            |
| acpi_pci_dt_dump | Dump generated PCI DT subtree after ACPI MCFG parse (`=1`) |
| debug            | Flags for Kernel Debugger/KDP (see: osfmk/kern/debug.h)    |
| dart             | Flags for IOPlatformExpert (see: iokit/IOKit/IOKitDebug.h) |
| io               | Debug flags for IOKit                                      |
| iotrace          | Debug flags for IOKit                                      |
| pmtimeout        | Debug flags for IOKit (power management timeout)           |
| dk               | Debug flags for DriverKit(?) (IODK)                        |
| vm_compressor    | Configure the compressed VM pager                          |

### Minkar's drivers

Numbers are given as `name=value`. For the AMD GPU checks, `1` runs them on
the GPUs that light no display and `2` on every GPU.

| Flag                 | Driver          | Description |
|----------------------|-----------------|-------------|
| ahci_debug=1         | MinkarAHCIPort  | The driver's own trace |
| bge_debug=1          | MinkarBGE       | The driver's own trace |
| bge_disable=1        | MinkarBGE       | Leave the Broadcom chip alone (to tell its faults from others') |
| bge_poll=1           | MinkarBGE       | No interrupts: a timer polls the status block |
| e1000_debug=1        | MinkarE1000     | Intel's shared code's own messages, for a chip that does not come up |
| e1000_shared=1       | MinkarE1000     | Intel's shared code sets up every chip, not only the PCH LAN (I217 to I219) and the I210/I211 (to test it in QEMU) |
| xhci_quiet=1         | MinkarXHCIPort  | No trace from the xHCI driver, so that other drivers' messages stay on a PC's screen |
| minkaramd_fb=0       | MinkarDRM       | No framebuffer driver: the firmware's framebuffer stays (IOGOPFramebuffer) |
| minkaramd_hdmi=0     | MinkarDRM       | Keep an HDMI display the firmware lit as DVI on DVI (no HDMI audio) |
| minkaramd_dpms=0     | MinkarDRM       | The display stays lit when the system's display sleeps |
| minkaramd_psp=0      | MinkarDRM       | Leave Navi 23's security processor (PSP) alone: no SMU firmware, the firmware's display clocks |
| minkaramd_gfx=1      | MinkarDRM       | Navi 23's graphics engine on at start (R4), its memory trained and its clocks with the load, for administrators and the window server |
| minkaramd_smu=2      | MinkarDRM       | Navi 23's memory trained at start, and its SMU left to an administrator's steps by hand, in amdgpu's order (25 first) |
| minkaramd_fliptest=1 | MinkarDRM       | R1's flip test on DCN at start |
| minkaramd_pattern=1  | MinkarDRM       | R1's pitch pattern on DCN at start (green, then blue frame) |
| minkaramd_gart=1\|2  | MinkarDRM       | The GART on for the driver's life, for clients' buffers |
| minkaramd_irq=1\|2   | MinkarDRM       | The interrupt ring on (with the GART) |
| minkaramd_dmatest=1\|2 | MinkarDRM     | G2's DMA check: 8 MB copied by DMA0 and compared |
| minkaramd_garttest=1\|2 | MinkarDRM    | After the DMA check, the same through the GART |
| minkaramd_gfxtest=1\|2 | MinkarDRM     | G2's command processor check, AMD's microcode loaded |

### Kernel tracing at boot (kdebug, Darwin 25)

On `devel` (Darwin 25) kdebug reads two boot arguments (`bsd/kern/kdebug.c`,
`kdebug_startup`). Numbers are given as `name=value`.

| Flag           | Description |
|----------------|-------------|
| trace=n        | Starts kernel tracing at boot, with storage for `n` events: the request is capped at half of memory, and the storage is at least 128 blocks of 2048 events plus 4 blocks per processor (those the firmware reports, capped by `cpus=`). Boot tracing does not wrap: when the storage is full it stops and keeps the first events. `0` or absent: no tracing at boot |
| trace_wake=n   | Read only without `trace=`. The storage for `n` events is made at boot, and tracing starts once, on the first wake from sleep, if user space has not reset tracing since boot. This tracing wraps |
| trace_wrap, trace_panic, any other `trace_` name | Not read. Each such name on the command line is reported once on the console: `kdebug: boot-arg <name> is not supported, ignored` |

### Architecture-specific flags: ARM64
```
    alternate_debugger_init
    alternate_debugger_init_pages
    alternate_debugger_pause_for_load_at_boot
```

### Not documented yet
```
    -corpse_threshold_system_limit
    -cpuid
    -disable_aslr
    -disable_atm
    -disable_cseg_write_protection
    -disable_mtx_chk
    -disable_osreason_debug
    -disable_procref_tracking
    -disable_syscallfilter
    -gzalloc_mode
    -gzalloc_no_dfree_check
    -gzalloc_noconsistency
    -gzalloc_uf_mode
    -gzalloc_wp
    -interrupt_latency_assert_enable
    -kernel_text_ps_4K
    -kill_on_no_paging_space
    -l
    -minimalboot
    -multiq-deep-drain
    -multiq-sanity-check
    -no-copyio-zalloc-check
    -no-zp
    -no_corpses
    -no_shared_cr3
    -no_sigsys
    -no_slto_panic
    -no_vnode_drain
    -no_vnode_jetsam
    -nogzalloc_mode
    -nomsr35h
    -nomt_core
    -novfscache
    -panic_on_exception_triage
    -pmap_disable_kheap_nx
    -pmap_disable_kstack_nx
    -pmap_pagetable_corruption_deassert
    -pmap_pcid_disable
    -pmap_smap_disable
    -pmap_smep_disable
    -pmap_trace
    -progress
    -qos-policy-allow
    -rootdmg-ramdisk
    -rwroot_hack
    -show_pointers
    -unsafe_kernel_text
    -use_hwpagesize
    -vm16k
    -vm_compressor_hybrid
    -vm_compressor_wk
    -vnode_cache_defeat
    -x2apic
    -zc
    -zcache_all
    -zl
    -zleakoff
    -zleakon
    -zp
    -zt
    IgnoreFBTBlacklist
    TSC_deadline_timer
    TSC_sync_margin
    _fpu
    _panicd_corename
    _panicd_ip
    _router_ip
    alt-dyld
    aotlinger
    arm64_maxoffset
    arm_maxoffset
    arp0
    assert
    assertions
    atm_diagnostic_config
    avx512
    bg_preempt
    bootprofile_buffer_size
    bootprofile_interval_ms
    bootprofile_proc_name
    bootprofile_stackshot_flags
    bootprofile_type
    bpret
    clump_size
    colors
    corefile_size_mb
    corpse_for_fatal_memkill
    cpu-factor
    cpumon_ustackshots_trigger_pct
    cpus
    cpus_defeatures
    cs_debug
    cs_enforcement_disable
    cs_enforcement_panic
    cs_library_val_enable
    cs_relax_platform_task_ports
    cwad
    cwae
    darkwake
    dataconstro
    dcc
    delay_above_gb
    developer
    dextrelaunch
    diag
    diagnostic_api
    disable_NO_SMT_threads
    disable_exc_resource
    disable_persona_propogate_check
    drain_uart_sync
    dtrace_dof_mode
    dtrace_kernel_symbol_mode
    dyld_flags
    enable_copyout_shim
    enable_skstb
    enable_skstsct
    enforce_quiesce_safety
    exc_resource_threads
    exc_via_corpse_forking
    execfailurecrashes
    fast_jetsam_enabled
    fastipi
    fastipitimeout
    fill
    firehose_chunk_count
    firehose_io_pages
    fpsimd_fault_popc
    fq_codel
    gzalloc_fc_size
    gzalloc_max
    gzalloc_min
    gzalloc_size
    gzalloc_zscale
    gzname
    halt_restart_timeout
    haltmslog
    haltmspanic
    hfile
    himemory_mode
    hwm_user_cores
    idle_wfe_to_deadline
    ifa_debug
    ifnet_debug
    immediate_NMI
    imp_interactive_receiver
    ina6ddr_nhash
    inaddr_nhash
    initmcl
    intcoproc_unrestricted
    intcpumax
    interrupt_accounting
    interrupt_latency_cap_us
    interrupt_masked_debug_timeout
    interrupt_watchdog
    io_telemetry_limit
    io_throttle_period_tier1
    io_throttle_period_tier2
    io_throttle_period_tier3
    io_throttle_window_tier1
    io_throttle_window_tier2
    io_throttle_window_tier3
    iokit_iomd_setownership_enabled
    iosched
    ip6_checkinterface
    ip_checkinterface
    ipc_portbt
    ipc_strict_reply
    jcon
    jetsam_aging_policy
    jetsam_idle_snapshot
    jtag
    kasan
    kasan.checks
    kasan.free_yield_ms
    kasan.leak_fatal_threshold
    kasan.leak_threshold
    kdp_crashdump_pkt_size
    kdp_ip_addr
    kdp_match_name
    keepsyms
    kern.jetsam_critical_threshold
    kern.jetsam_delta
    kernPOST
    kernPOST_config
    kernel_stack_pages
    kevent_debug
    kextlog
    kmapoff
    kmem
    lapic_dont_panic
    launchdsuffix
    lcks
    legacy_footprint_entitlement_mode
    lo_txstart
    log_executable_mem_entry
    longterm
    lt_tbl_size
    malloc_no_cow
    max_cpumon_interval
    max_cpumon_percentage
    max_jetsam_threads
    max_task_pmem
    max_valid_dma_addr
    maxloreserve
    maxmem
    mbuf_debug
    mbuf_pool
    mcache_flags
    memmap
    meter
    mleak_sample_factor
    mmio_uart
    mseg
    msgbuf
    mtxspin
    multiq_drain_band_limit
    multiq_drain_ceiling
    multiq_drain_depth_limit
    nbuf
    ncl
    nested_panic_max
    net_affinity
    net_rtref
    net_rxpoll
    nexpg
    no-dockfifo-uart
    no32exec
    no_interrupt_masked_debug
    noidle
    npvhash
    nvram_paniclog
    panic_halt
    panic_io_port
    panic_on_cs_killed
    panic_on_unsigned_execute
    panic_restart_timeout
    panic_trace
    panicd_port
    pcie_mmio_uart
    pgtrace
    phyreadmaxus
    phys_carveout_mb
    phywritemaxus
    pmap_asserts
    pmap_inp_max
    pmap_ledgers_panic
    pmap_ledgers_panic_leeway
    pmap_stats_assert
    pmap_trace
    pmsafe_debug
    policy_check
    poll
    preempt
    prioritize_launch
    qos_override_mode
    radar_20804515
    rd
    rlog
    rootdev
    rootpath
    rp
    rp0
    rp1
    rt_ini_count
    rte_debug
    sched_clutch_bucket_interactive_pri
    sched_clutch_bucket_interactivity_delta_usecs
    sched_clutch_bucket_pri_boost
    sched_debug
    sched_decay_penalty
    sched_decay_usage_age_factor
    sched_pri_decay_limit
    secluded_for_apps
    secluded_for_fbdp
    secluded_for_filecache
    secluded_for_iokit
    secluded_mem_mb
    secluded_shutoff_mb
    serial
    serialbaud
    serverperfmode
    setpowerstate_panic
    sigrestrict
    slto_us
    socket_debug
    stackshot_maxsz
    statistics
    stop_clocks
    swd_panic
    swd_sleeptimeout
    swd_timeout
    swd_wakereason_panic
    swd_waketimeout
    task_exc_guard_default
    task_iomon_interval_secs
    task_iomon_limit_mb
    task_policy_suppression_flags
    task_wakeups_monitor_interval
    task_wakeups_monitor_rate
    task_wakeups_monitor_ustackshots_trigger_pct
    tbi
    tcp_log
    telemetry_buffer_size
    telemetry_notification_leeway
    telemetry_sample_all_tasks
    telemetry_sample_rate
    tg_adaptive
    timebase_validation
    tlbto_us
    tlto_us
    tracephyreadus
    tracephywriteus
    ts_htable_buckets
    turnstile_max_hop
    uncore_pmi_mask
    unique_persona
    unrestrict_coalition_syscalls
    unsafe
    up_style_idle_exit
    urgency_notification_abstime
    use_contiguous_hint
    user_jop
    user_ts_jop
    validation_disables
    vm_check_map_sanity
    vm_compression_limit
    vm_compressor_codec
    vm_compressor_validation
    vm_footprint_suspend_allowed
    vm_map_debug_apple_protect
    vm_map_debug_fourk
    vm_map_executable_immutable
    vm_map_executable_immutable_verbose
    vm_memory_malloc_no_cow_mask
    vm_object_tracking
    vm_page_bg_exclude_external
    vm_page_bg_mode
    vm_page_bg_target
    vm_protect_privileged_from_untrusted
    vm_restricted_to_single_processor
    vm_rtfault_records
    vmcomp_ecluster
    vmcomp_threads
    vmpgo_pcluster
    vmpgoi_maxlaundry
    vnguard
    vps_dynamic_priority_enabled
    vti
    wdt
    wfe_events_sec
    wfi
    workaround_41447923
    wpkernel
    wql_tsize
    wqp_tsize
    wqsize
    wqt_min_free
    yield
    yield_delay_us
    zalloc_debug
    zcc_depot_element_count
    zcc_magazine_element_count
    zelems
    zfactor
    zleak-allocs
    zleak-traces
    zlog
    zone_map_jetsam_limit
    zp-factor
    zp-scale
    zrecs
    zsize
```

## Boot interface

Besides the boot arguments, Minkar's EFI loader sets these device tree
entries. All of them are set in `MdeModulePkg/Application/Loader/loader.c`
of `efiloader` (ravynsoft/efiloader at the commit `Image/Makefile` pins;
the patches in `Image/patches` leave them as they are).

| Node                 | Entry              | Value                                                                   |
|----------------------|--------------------|-------------------------------------------------------------------------|
| `/chosen/memory-map` | DeviceTree         | Start and end of the device tree blob (kernel virtual addresses), read during IOKit startup |
| `/defaults`          | kern.max_task_pmem | 1024                                                                    |
| `/defaults`          | kern.vm_compressor | 4 (`VM_PAGER_COMPRESSOR_WITH_SWAP`)                                     |
