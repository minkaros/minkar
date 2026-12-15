# Reference hardware

Minkar is tested on a short list of machines: one QEMU virtual machine and
two documented physical PCs. Bugs on these are fixed first; other hardware
is best effort. This page records what works on each machine, what does
not yet, and how each fix was found. The [roadmap](ROADMAP.md) (Phase 1)
tracks the list as a whole. Last reviewed: 2026-11-27.

| Machine | Role | State |
|---|---|---|
| QEMU VM | Every change: `boottest`, the local test suite, the CI | Boots to login under TCG and KVM |
| PC 1: Gigabyte H270N-WIFI | First physical PC | Installed from the USB medium, boots to the graphical login from SATA or NVMe; the RX 6600's display on Minkar's driver (R1, R2), keyboard, network, the board's and HDMI sound work |
| PC 2: Intel Xeon E5-2697 v2 | Second physical PC (gate M1); the vendor's original hardware, to measure the reference | Boots to login from NVMe; 24 threads, display, keyboard and network work |
| AMD PC | An AMD processor | Pending: no hardware yet (see below) |

**Requirement (decided 7 Nov 2026): an x86-64 processor with AVX** (Intel from Sandy Bridge, 2011; AMD from Bulldozer and Jaguar, 2011 and 2013). Software built for the reference platform may use AVX without asking, and JavaScriptCore's JIT does, as every machine the reference system runs on has it; older processors are left to more generic operating systems. The VMs emulate an Ivy Bridge (`-cpu IvyBridge`). Under TCG, QEMU emulates AVX from 7.2 on (Ubuntu 24.04 has 8.2); with an older QEMU the VM boots, but code that uses AVX stops on an illegal instruction.

## QEMU virtual machine

`q35` machine, OVMF firmware, AHCI disk, `qemu-xhci` with a USB keyboard and
tablet, e1000e or e1000 network card; `-cpu IvyBridge` (AVX, the
requirement above; it was `-cpu Westmere` until 7 Nov 2026; with
`-cpu host` QEMU fails on an MSR the kernel reads).

- **TCG and KVM** (2026-10-27): the kernel read two MSRs KVM does not have
  (core/thread count, flex ratio) before it could handle a fault; under a
  hypervisor it now uses CPUID and the PIT. The test suite's three VMs run
  under KVM (the xHCI driver now sleeps until its interrupt instead of
  polling every millisecond): the full suite takes about 9 minutes
  instead of 32. *Partial:* on the CI runners the kernel does not boot
  under KVM yet, so `boottest` uses TCG unless KVM is asked for.
- **SMP** (2026-10-30): every processor the MADT lists as enabled runs.
  Three fixes: ACPICPU registers the processors with the kernel and starts
  them, the boot one first, as the reference system's ACPI platform does (`startCPU` was
  a stub, and each CPU made its own interrupt controller of one, which set
  the kernel's maximum to one processor); the kernel's number of
  processors is set only once all are registered (the commpage takes the
  count of logical ones then, and libmalloc makes a magazine for each: a
  thread on cpu1 read past the last one); and an AP switches to long mode
  in `slave_pstart` (the BSP comes from UEFI already in long mode, so the
  switch was left out of the common path, and an AP triple faulted).
  The kernel also numbered packages and dies by dividing APIC IDs by the
  real number of threads; with 3 or 6 cores a package and more than one
  package, the IDs leave gaps and that made too many packages (a panic in
  `x86_validate_topology`): the package now comes from the CPUID
  topology leaf's shift. Tested with 2, 3, 4 and 5 processors, 2 packages
  of 3 cores (with and without 2 threads a core) and one package of 4
  cores of 2 threads; the test suite's VMs run with 2. Running on two
  processors showed two more things: `kprintf` wrote straight to the
  serial port while the console wrote there too, and two processors'
  lines came out mixed character by character (a message now goes out
  holding the console's serial lock); and `hdiutil` looked the
  new image device up before its registration ended, now finished on
  another processor (it waits for it). Disk numbers are not fixed any
  more either: drivers match in parallel, as on the reference system.
- **Limits** (2026-10-30): the kernel takes 64 processors (`MAX_CPUS`, a
  64-bit mask) with local APIC IDs up to 255 (xAPIC). A bigger machine
  runs on its first 64, and a processor with a higher APIC ID is left
  out, both said in the log (the kernel used to panic on a topology with
  fewer processors than its packages have). Tested with 64 processors
  (all run) and 128 (64 run).
- **NVMe reads through the block device are slow** (about 1 MB/s with
  4 KB reads, one or two processors alike): to look at.
- **Console test** (`run.sh console`): boots an image with a PC's boot
  arguments and no serial console, types on the USB keyboard through QMP
  and reads the screen back through the console's font.
- **Known bug:** without `pci_keep_console=1` the boot stops when PCI
  configuration turns the console back on. The PC images and the console
  test pass that argument.

## PC 1: Gigabyte H270N-WIFI

| Part | Device | State |
|---|---|---|
| Board | Gigabyte H270N-WIFI (Intel H270), AMI UEFI firmware | Boots |
| CPU | Intel Core i7-7700 (4 cores, 8 threads) | All eight run (SMP, 2026-10-30): `hw.ncpu` 8, 4 physical; eight busy loops take 99.8% |
| Disk | SATA through AHCI (`MinkarAHCIPort`) | Root file system, fsck |
| Disk | NVMe (M.2), "SK 256GB" (Silicon Motion, PCI 126f:2263) | Root file system: boots from it (`MinkarNVMe`, 2026-10-29), completions by interrupt |
| USB | xHCI (`MinkarXHCIPort`), USB 2 hub of a KVM switch | Keyboard and mouse, directly and through the switch; back after the switch goes to another computer and returns (2026-11-16, in QEMU). Here, after starting with the switch on another computer (2026-11-16), its hub and both devices are found but their driver hangs in SetConfiguration: no keyboard or mouse until a restart |
| Display | AMD Radeon RX 6600 (Navi 23, RDNA2, PCI 1002:73ff), Xiaomi 34" ultrawide over HDMI | Native 3440x1440 on `MinkarDRM` (2026-11-15, [GPU.md](GPU.md#rdna2-pc-1) R1 and R2), at the refresh rate the firmware set (50 Hz through the KVM; 60 Hz is offered as a mode, since 2026-12-14): its own framebuffer, flips in the vertical blank, the EDID, display sleep, hot plug, back after a KVM switch; a display the firmware left dark (started with the switch elsewhere) lit when it comes (R2b, 2026-11-16; the smaller sizes remain). The i7-7700's HD 630 is unused |
| Network | Intel I219-V (PCH LAN) | ping on the LAN (`MinkarE1000`); TSO only at 1000 Mb/s, after the transmit unit hung at 100 Mb/s (2026-11-15) |
| Network | Intel I211 | DHCP and ping on the LAN (`MinkarE1000`) |
| Sound | HDMI through the RX 6600 (`MinkarHDA`) | The display's speakers, 48 kHz stereo (2026-11-15, R2) |
| Wi-Fi and Bluetooth | Broadcom BCM94360CS2 (BCM4360, 802.11ac; PCI 14e4:43a0, subsystem 106b:0117), the Bluetooth half on USB | No driver; the PCI device is seen (2026-12-13). The Bluetooth device on the root hub's port 7 is not configured: its descriptor is read only in part |

Images for it are built with `GRAPHICS_MODE=native` and the boot arguments
`-v debug=0x14e keepsyms=1 kprintf_console=1 pci_keep_console=1
ahci_debug=1`, and written to a SATA disk. `LOADER_PAUSE=10` keeps the
loader's output on screen for photos.

### Still open

- IOKit does not get quiet within 30 seconds, so some drivers (the
  display's) start after the login prompt; `kextstart` now names the
  services still busy.
- SMP (2026-10-30): the first image with it panicked here, in the
  topology check: the threads a core has came from the real number of
  threads a package has (CPUID's topology leaf, 8) over leaf 4's bound
  on cores (8), one thread a core, so the topology showed 8 cores where
  4 were expected. QEMU's leaf 4 gives the real count, so it never
  showed there. A core's threads now come from the topology leaf's SMT
  level; all eight threads run.
- NVMe (2026-10-30, the SK hynix 256 GB): about 1.4 GB/s reading the
  raw device and 1.1 GB/s writing a file, nearly every completion by
  interrupt.
- Power (2026-10-30): the model and UUID from SMBIOS, `powerd` and
  `pmset` (settings, assertions, schedules, sleep refused as not
  supported) work. Display sleep turns the display off since the RX
  6600's driver (R2, 2026-11-15); with the GOP framebuffer it did
  nothing.
  The power button did nothing: IOACPIFamily now takes ACPI's power
  button (the fixed event, or a PNP0C0C device) and `powerd` asks for an
  orderly shutdown (sleep instead where the machine can sleep and
  "Sleep On Power Button" is on). Here (hw-test38): the firmware has
  both the fixed event and a PNP0C0C device; a press shuts down and the
  PC powers off; `pmset` settings survive a reboot.
- `shutdown`, `reboot` and `poweroff` took 20 seconds more since
  DiskArbitration came: `diskarbitrationd` only stops mounting on
  SIGTERM, and its job lacked the `EnableTransactions` key of the original, with which
  launchd ends it at once when it is idle. About 2 seconds now, here
  too (hw-test38: `reboot` and `shutdown -h now`, which powers off).
- `dmesg` keeps 16 KB, as a release kernel of the reference system: a verbose boot pushes
  its start out. The PC test images boot with `msgbuf=1048576` for that
  (hw-test38: about 100 KB from the first line).
- IPv6 on the LAN: RDNSS (the router's name servers in resolv.conf) and
  DNS answers over IPv6, which QEMU's user network cannot give.
- Booting without `pci_keep_console=1` (see the QEMU known bug).

### How it got there

**NVMe** (2026-10-29). `MinkarNVMe`, written from the NVM Express
specification, found the SSD (a Silicon Motion 126f:2263 "SK 256GB"), the
image written to it booted with its root file system there, and of 958
completions 19 came by the timer that stands in for a late interrupt
(`ioreg -r -c MinkarNVMe -l`). The SATA and the Intel SSD stay visible.

**Loader** (2026-10-26). From the SATA disk, the loader read the kernel
from another disk's EFI partition, then overwrote firmware memory: the
kernel was copied to 1 MB while boot services ran (QEMU's firmware happens
to leave that range alone). Then the kernel reset the machine on its first
no-execute page: the AMI firmware leaves `EFER.NXE` off, OVMF turns it on.
With the loader fixed, the kernel boots through `bsd_init`, the APIC, the
eight CPUs and the root UUID, and stopped in PCI configuration, where the
console is off.

**PCI** (2026-10-26). With `kprintf_console=1 pci_keep_console=1` to watch
it: PCI configuration froze rewriting the x16 bridge's memory window;
IOPCIFamily now keeps the firmware's windows at boot when they hold what
was allocated. AHCI and xHCI then waited forever for their interrupt: the
I/O APIC was named after its APIC ID (2) while every device asks for
`io-apic@0`; it is now named by its place in the MADT. An intermittent
panic in QEMU (2026-10-27) came from IOPCIFamily reading MSI-X's
pending-bit array for a plain MSI device while a driver disabled its last
vector; plain MSI now calls its first vector instead.

**SATA** (2026-10-27). The disks were found but IDENTIFY never ran: the
port was reset while its command engine ran and `PxSERR` was not cleared
after, so Intel's HBA kept BSY set; the port now follows the AHCI
specification's order. **PC 1 boots to the `login:` prompt**: root on the
SATA disk, launchd, fsck, sshd and a shell. The AHCI and xHCI drivers are
named `MinkarAHCIPort` and `MinkarXHCIPort` (`org.minkar.driver.*`),
keeping their authors' copyright.

**USB** (2026-10-27). Each interrupt-IN endpoint has its own ring and
every one of a device is configured (the keyboard's media keys, the
mouse's extra interfaces); keyboards in report protocol and interfaces
with a keyboard and a mouse are driven (`MinkarUSBHIDInterface`); a device
that cannot be read no longer floods the console. The keyboard behind the
KVM switch (a USB 2 hub): the driver cleared a SuperSpeed-only port
feature, the hub answered STALL and its control endpoint stayed halted; it
now sends that only to SuperSpeed hubs and resets a halted control
endpoint after any STALL. A device with one bulk direction no longer
panics the kernel.

**Display** (2026-10-27 and 28). The loader sets the display mode from
`graphics-mode` in the boot plist (`GRAPHICS_MODE=`); `native` reads the
display's EDID, and the 34" ultrawide runs at 3440x1440 (3456 pixels per
line). The text was scrambled because the loader cleared the screen
through the firmware's console after reading the mode, and the firmware
put its own mode back; the loader now clears the framebuffer itself and
reads the mode last.

**Network** (2026-10-28). The I219-V answers ping on the LAN since
MinkarE1000 runs Intel's shared e1000 code (FreeBSD's, BSD-3) for the PCH
LAN and the I210/I211.

**Console terminal** (2026-10-28). Backspace erased the whole line and the
history drew commands in the wrong place. The console now does what
xterm's terminfo asks (CHA, insert and delete characters and lines,
scrolling, the alternate screen, 256 colors as its 8) and decodes UTF-8;
line editing and the history redraw in place, and btop draws its boxes in
ASCII (`km.c` had cut every byte to 7 bits).

**After the login** (2026-10-28, hw-test28). The display's driver started
after the login prompt and set the console up again: the cursor went back
to the top and the prompt was drawn over the boot messages. The console now
keeps its text and cursor when a driver hands it the mode it already has,
and once the login is up the kernel's messages stay off the screen
(`kern.console_quiet`, set by `kextstart`; they still reach `dmesg` and the
log, and a panic or a shutdown shows them again). The console's getty
clears the screen for every login but the first.

**Two network cards** (2026-10-28). Moving the cable from the I219-V to the
I211 gave the I211 an address, but ping went out through the I219-V, which
kept its address and routes with no link. As on the reference system, `dhcpclient` now
gives up an interface's addresses (IPv4 and IPv6) and routes when its link
goes down, and asks for it again when the link comes back.

**The ACPI interpreter** (2026-10-28, hw-test32). ACPICA never finished
starting: it waited in `\_SB.PCI0._INI` for the Global Lock, which PC 1's
DSDT takes and QEMU's does not. We read the FACS's signature ("FACS",
whose owned bit is set) as the lock, so it never came free. Reading the
lock field, the interpreter starts and the start-up messages are gone;
`shutdown -h` still powers off.

**Powering off** (2026-10-28, hw-test30). `shutdown -h` stopped with the
machine on: the ACPI interpreter had never finished starting. With no
interpreter the kernel now takes SLP_TYP from the DSDT's `_S5_` and writes
SLP_EN itself, and PC 1 turns off. `arp -a` answers at once there; it was
slow only while the network was misconfigured.

**Full-screen programs** (2026-10-28). The console draws box lines, block
elements and Braille dots, so btop shows its boxes and graphs as on a
terminal emulator instead of `+ - | #`.

## PC 2: Intel Xeon E5-2697 v2, AMD FirePro D500

Chosen on 2026-11-01. Gate M1 passed on it that day: `minkar-hwcheck`
ran unattended with 20 checks passing (boot from the internal NVMe, the
24 threads online and loaded for 30 s with a 12.7x speedup, 40 GB of
memory, 1 GB written and read back, services, ACPI, and a reboot that came
back in 68 s), after an hour of idle with network traffic every 10
minutes and no error.

| Part | Device | State |
|---|---|---|
| Board | The vendor's board and EFI firmware | Boots the Minkar loader from the internal disk |
| CPU | Intel Xeon E5-2697 v2 (12 cores, 24 threads) | All 24 run (SMP) |
| Memory | 40 GB | Full size seen, round trip checked |
| Disk | NVMe, Samsung MZVLB256HAHQ (PCI 144d:a808) | Root file system (`MinkarNVMe`) |
| USB | Fresco Logic FL1100 xHCI (1b73:1100) | Keyboards, directly and through a KVM switch's hub; card reader |
| USB | Intel USB 2 EHCI (8086:1d26) | No driver |
| Display | Two AMD FirePro D500 (Tahiti, GCN 1.0, PCI 1002:679e); GOP framebuffer, Xiaomi 34" ultrawide | Native 3440x1440 text console on the card that drives it |
| Network | Two Broadcom BCM57762 (14e4:1682) | DHCP, ssh (`MinkarBGE`); 100 Mb/s on a 100 Mb/s switch |

Images for it are the usual test images; `minkar-hwcheck --display`
checks the display, and the loader writes `\Minkar\loader.log` on the
EFI partition, since this firmware never shows the loader's text.

### Still open

- Once, during the hardware check's storage test, both network links went
  down at the same moment and came back about 30 s later (with their
  addresses); in an hour of traffic before it, never. To be seen again
  before blaming the driver or the switch.
- PCI configuration assigns no window to devices behind a bridge (GPUs,
  network, USB): the firmware's stay in place, so they work, but drivers
  get no `IODeviceMemory` for 64-bit BARs and `MinkarBGE` maps its own.
- The power button device (PNP0C0C) is not in the ACPI tree; the fixed
  event is not checked yet. The EHCI controller has no driver.

### How it got there

- Up to 2026-10-31 the machine hung with noise growing on the screen,
  sometimes in the vendor's own diagnostics too. On 2026-11-01 the cause
  turned out to be the KVM switch it was connected through, powered from
  the machine's USB: through it the display's EDID changed from boot to
  boot (3440x1440 one boot, 1024x768 the next, seen in the loader's log)
  and a keyboard sometimes failed Address Device. Connected directly, the
  display and the machine ran clean for over an hour.
- Fixes found on the way: one IOGOPFramebuffer per GPU claimed the same
  framebuffer (now only the card whose window holds it, `9c3dbe9873`);
  Address Device is retried after a port reset (`c129adf018`); the loader
  logs its output to the EFI partition (`e9a4446222`); the kernel's
  topology code cut a die every 24 APIC IDs (now rounded to a power of
  two), and the PCI family's 64-bit BARs were mapped by hand in
  `MinkarBGE` (2026-10-31).

## AMD

Pending, with no date (2026-10-30): no AMD machine is at hand. The kernel
recognizes AMD processors since an earlier change, and starts the other
processors the same way as on Intel (INIT and SIPI through the local
APIC), but Minkar has not run on one. First step without hardware: QEMU
with an emulated AMD processor (`-cpu EPYC` under TCG, as KVM on an Intel
host cannot present one). What to look at: the MSRs only Intel has
(power, temperature), the TSC and the start of the other processors.
