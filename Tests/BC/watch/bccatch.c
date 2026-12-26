/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

/*
 * bccatch: where a process was when it faulted, for gate BC's log. Minkar
 * writes no crash reports, and some apps refuse debuggers and core dumps.
 * As root it takes the host's port for crashes (EXC_CRASH, sent when a
 * signal a fault raised is ending the process), prints the thread's
 * registers and its stack, as offsets in the images they are in, what they
 * point to and where the other threads were, and lets the process end.
 * SIGINT or SIGTERM give the port back. In the test image only.
 */

#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <mach/ndr.h>
#include <mach-o/dyld_images.h>
#include <mach-o/loader.h>
#include <libproc.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#pragma pack(push, 4)
typedef struct { mach_msg_header_t h; mach_msg_body_t b; mach_msg_port_descriptor_t thread, task;
    NDR_record_t ndr; exception_type_t exc; mach_msg_type_number_t n; int64_t code[2]; char pad[512]; } Req;
typedef struct { mach_msg_header_t h; NDR_record_t ndr; kern_return_t ret; } Rep;
#pragma pack(pop)
static exception_mask_t masks[32]; static mach_port_t ports[32]; static exception_behavior_t beh[32];
static thread_state_flavor_t flav[32]; static mach_msg_type_number_t nm = 32; static host_priv_t host;
static void restore(void) { for (unsigned i = 0; i < nm; i++) host_set_exception_ports(host, masks[i], ports[i], beh[i], flav[i]); }
static void onsig(int s) { restore(); _exit(0); }
static int rd(task_t t, uint64_t a, void *p, size_t n) { mach_vm_size_t got = 0; return mach_vm_read_overwrite(t, a, n, (mach_vm_address_t)p, &got) == 0 && got == n; }
static struct { uint64_t base; char path[512]; } img[2048]; static unsigned nimg;
static void images(task_t t) {
    struct task_dyld_info d; mach_msg_type_number_t c = TASK_DYLD_INFO_COUNT; nimg = 0;
    if (task_info(t, TASK_DYLD_INFO, (task_info_t)&d, &c)) return;
    struct dyld_all_image_infos a; if (!rd(t, d.all_image_info_addr, &a, 32)) return;
    for (unsigned i = 0; i < a.infoArrayCount && nimg < 2048; i++) {
        struct dyld_image_info ii; if (!rd(t, (uint64_t)a.infoArray + i * sizeof ii, &ii, sizeof ii)) continue;
        img[nimg].base = (uint64_t)ii.imageLoadAddress; memset(img[nimg].path, 0, 512);
        for (int k = 0; k < 511; k += 64) { if (!rd(t, (uint64_t)ii.imageFilePath + k, img[nimg].path + k, k + 64 > 511 ? 511 - k : 64)) break; if (memchr(img[nimg].path + k, 0, 64)) break; }
        nimg++;
    }
}
static void where(uint64_t pc) {
    int best = -1; for (unsigned i = 0; i < nimg; i++) if (img[i].base <= pc && (best < 0 || img[i].base > img[best].base)) best = i;
    if (best < 0) printf("  0x%llx ?\n", pc); else printf("  0x%llx %s\n", pc - img[best].base, img[best].path);
}
static void frames(task_t t, uint64_t bp, int n) {
    uint64_t f[2]; for (int i = 0; i < n && bp && rd(t, bp, f, 16); i++) { where(f[1]); if (f[0] <= bp) break; bp = f[0]; }
}
/* An address outside the stack that can be read: its first four words, as
   offsets where they are in an image (an object's class is the first). */
static void pointee(task_t t, uint64_t a, uint64_t sp) {
    static uint64_t seen[64]; static unsigned n; uint64_t w[4];
    if (a < 0x1000 || (a & 7) || (a > sp - 0x100000 && a < sp + 0x800000)) return;
    for (unsigned i = 0; i < 64; i++) if (seen[i] == a) return;
    if (!rd(t, a, w, sizeof w)) return;
    seen[n++ % 64] = a; printf(" *%llx: %llx %llx %llx %llx\n", a, w[0], w[1], w[2], w[3]);
    if (w[0] & 0x7ffffffffff8) where(w[0] & 0x7ffffffffff8);
}
/* The memory around an address: what was written there, and beside it. */
static void around(task_t t, const char *reg, uint64_t a) {
    uint64_t w[12], from = (a & ~7ull) - 32;
    if (a < 0x100000 || !rd(t, from, w, sizeof w)) return;
    printf(" %s %llx, memory from %llx:", reg, a, from);
    for (unsigned i = 0; i < 12; i++) printf(" %llx", w[i]);
    printf("\n");
}
static void threads(task_t t, thread_t faulted) {
    thread_act_array_t l; mach_msg_type_number_t n = 0; if (task_threads(t, &l, &n)) return;
    for (unsigned i = 0; i < n; i++) {
        x86_thread_state64_t s; mach_msg_type_number_t c = x86_THREAD_STATE64_COUNT;
        if (l[i] != faulted && thread_get_state(l[i], x86_THREAD_STATE64, (thread_state_t)&s, &c) == 0) {
            printf(" thread %u:\n", i); where(s.__rip); frames(t, s.__rbp, 14);
        }
        mach_port_deallocate(mach_task_self(), l[i]);
    }
    mach_vm_deallocate(mach_task_self(), (mach_vm_address_t)l, n * sizeof *l);
}
int main(void) {
    mach_port_t p; setvbuf(stdout, 0, _IOLBF, 0);
    if (host_get_host_priv_port(mach_host_self(), &host)) { puts("not root"); return 1; }
    mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &p); mach_port_insert_right(mach_task_self(), p, p, MACH_MSG_TYPE_MAKE_SEND);
    /* Only the last word of a dying process: the port of the faults
       themselves is the kernel's own, which turns them into signals;
       taking it left the process faulting for ever. */
    exception_mask_t m = EXC_MASK_CRASH;
    kern_return_t k = host_swap_exception_ports(host, m, p, EXCEPTION_DEFAULT | MACH_EXCEPTION_CODES, THREAD_STATE_NONE, masks, &nm, ports, beh, flav);
    if (k) { printf("swap: %s\n", mach_error_string(k)); return 1; }
    signal(SIGINT, onsig); signal(SIGTERM, onsig); puts("catching");
    for (;;) {
        Req r; if (mach_msg(&r.h, MACH_RCV_MSG, 0, sizeof r, p, 0, 0)) continue;
        int pid = 0; char name[128] = ""; pid_for_task(r.task.name, &pid); proc_name(pid, name, sizeof name);
        /* A process whose handler returns faults again and again: once. */
        static int seen[64]; static unsigned nseen; int known = 0;
        for (unsigned i = 0; i < 64; i++) known |= seen[i] == pid;
        if (!known) { seen[nseen++ % 64] = pid; printf("fault: pid %d %s type %d code 0x%llx 0x%llx\n", pid, name, r.exc, r.code[0], r.code[1]); images(r.task.name); }
        x86_thread_state64_t s; mach_msg_type_number_t c = x86_THREAD_STATE64_COUNT;
        if (!known && thread_get_state(r.thread.name, x86_THREAD_STATE64, (thread_state_t)&s, &c) == 0) {
            printf(" rip %llx rsp %llx rbp %llx\n rax %llx rbx %llx rcx %llx rdx %llx rdi %llx rsi %llx\n"
                   " r8 %llx r9 %llx r10 %llx r11 %llx r12 %llx r13 %llx r14 %llx r15 %llx\n",
                   s.__rip, s.__rsp, s.__rbp, s.__rax, s.__rbx, s.__rcx, s.__rdx, s.__rdi, s.__rsi,
                   s.__r8, s.__r9, s.__r10, s.__r11, s.__r12, s.__r13, s.__r14, s.__r15);
            char sel[80] = ""; if (rd(r.task.name, s.__rsi, sel, 60)) printf(" rsi as text: %.60s\n", sel);
            where(s.__rip); uint64_t top; if (rd(r.task.name, s.__rsp, &top, 8)) { printf(" top of stack:\n"); where(top); }
            frames(r.task.name, s.__rbp, 60);
            const char *names[] = { "rax", "rbx", "rcx", "rdx", "rdi", "rsi", "r8", "r9", "r10", "r11", "r12", "r13", "r14", "r15" };
            uint64_t regs[] = { s.__rax, s.__rbx, s.__rcx, s.__rdx, s.__rdi, s.__rsi, s.__r8, s.__r9, s.__r10, s.__r11, s.__r12, s.__r13, s.__r14, s.__r15 };
            for (unsigned i = 0; i < 14; i++) around(r.task.name, names[i], regs[i]);
            printf(" what its registers and the stack's first words point to:\n");
            uint64_t v[] = { s.__rax, s.__rbx, s.__rcx, s.__rdx, s.__rdi, s.__rsi, s.__r8, s.__r9, s.__r10, s.__r11, s.__r12, s.__r13, s.__r14, s.__r15 };
            for (unsigned i = 0; i < sizeof v / sizeof *v; i++) pointee(r.task.name, v[i], s.__rsp);
            for (unsigned i = 0; i < 160; i++) if (rd(r.task.name, s.__rsp + i * 8, &top, 8)) pointee(r.task.name, top, s.__rsp);
            threads(r.task.name, r.thread.name);
        }
        Rep q; memset(&q, 0, sizeof q); q.h.msgh_bits = MACH_MSGH_BITS(MACH_MSGH_BITS_REMOTE(r.h.msgh_bits), 0); q.h.msgh_remote_port = r.h.msgh_remote_port;
        q.h.msgh_size = sizeof q; q.h.msgh_id = r.h.msgh_id + 100; q.ndr = NDR_record; q.ret = KERN_FAILURE;
        mach_msg(&q.h, MACH_SEND_MSG, sizeof q, 0, 0, 0, 0);
        mach_port_deallocate(mach_task_self(), r.task.name); mach_port_deallocate(mach_task_self(), r.thread.name);
    }
}
