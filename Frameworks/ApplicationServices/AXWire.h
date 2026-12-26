/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The messages between the accessibility client (AXUIElement.c), AppKit's
 * accessibility server (NSAccessibilityServer.m) and the system service
 * that decides who may ask (CoreServices/accessibilityd). Not installed:
 * no binary outside the tree sees these messages, so their layout, the
 * service's name and the numbers below are Minkar's own (Docs/Atlas.md,
 * "Accessibility between processes"). The interface is the public
 * AXUIElement, AXObserver and NSAccessibility functions only.
 *
 * Every message has the same layout: a port descriptor (MACH_PORT_NULL
 * when unused), an out-of-line descriptor with the encoded payload (empty
 * when unused) and a few fixed fields.
 *
 *   client -> accessibilityd   AXW_OP_TRUST, the request ops
 *   app    -> accessibilityd   AXW_OP_REGISTER (the app's server port)
 *   accessibilityd -> app      the request ops, forwarded with the client's
 *                              reply right; AXW_OP_DROP_OWNER
 *   app    -> client           the reply (op AXW_OP_REPLY), on that right
 *   app    -> observer         AXW_OP_NOTIFY
 *   accessibilityctl -> accessibilityd   AXW_OP_RELOAD
 */

#ifndef _APPLICATIONSERVICES_AXWIRE_H_
#define _APPLICATIONSERVICES_AXWIRE_H_

#include <mach/mach.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define AXW_SERVICE_NAME "org.minkar.accessibility"
#define AXW_MSG_ID 0x4d4b4158 /* "MKAX" */
/* The most an encoded payload may hold. */
#define AXW_MAX_PAYLOAD (8u * 1024u * 1024u)
/* How deep arrays and dictionaries may nest in a payload. */
#define AXW_MAX_DEPTH 32

enum {
    AXW_OP_REPLY = 1,
    AXW_OP_REGISTER = 2,
    AXW_OP_TRUST = 3,
    AXW_OP_NOTIFY = 4,
    AXW_OP_DROP_OWNER = 5,
    AXW_OP_RELOAD = 6,
    AXW_OP_GRANT = 7,
    AXW_OP_LIST = 8,
    AXW_OP_REVOKE = 9,

    /* The requests about an element, forwarded to the app. */
    AXW_OP_FIRST_REQUEST = 16,
    AXW_OP_ATTRIBUTE_NAMES = 16,
    AXW_OP_ATTRIBUTE_VALUE = 17,
    AXW_OP_ATTRIBUTE_COUNT = 18,
    AXW_OP_ATTRIBUTE_VALUES = 19,
    AXW_OP_ATTRIBUTE_SETTABLE = 20,
    AXW_OP_SET_ATTRIBUTE = 21,
    AXW_OP_PARAMETERIZED_NAMES = 22,
    AXW_OP_PARAMETERIZED_VALUE = 23,
    AXW_OP_ACTION_NAMES = 24,
    AXW_OP_ACTION_DESCRIPTION = 25,
    AXW_OP_PERFORM_ACTION = 26,
    AXW_OP_ELEMENT_AT_POSITION = 27,
    AXW_OP_ADD_NOTIFICATION = 28,
    AXW_OP_REMOVE_NOTIFICATION = 29,
    AXW_OP_LAST_REQUEST = 29,
};

/* AXW_OP_TRUST's flags: ask the user (AXIsProcessTrustedWithOptions with
   kAXTrustedCheckOptionPrompt true). */
#define AXW_FLAG_PROMPT 1u

/* The agent that asks the user (CoreServices/accessibilityd/
   AccessibilityAgent), in the user's session: a request, an empty XPC pipe
   dictionary answered with another at once, is about the process that
   sends it. */
#define AXW_AGENT_SERVICE_NAME "org.minkar.accessibility.agent"

/* AXW_OP_GRANT, from that agent only, once the user allowed it: who is
   granted. accessibilityd then asks for an administrator's authorization
   itself. Its answer, as AXW_OP_TRUST's, 1 or 0. */
#define AXW_GRANT_RIGHT "org.minkar.accessibility.grant"
typedef struct {
    audit_token_t app;
    char prompt[512];   /* what the password is for, in the user's language */
} axw_grant_t;

/* From System Preferences only (or root): AXW_OP_LIST answers with who has
   the permission, the bytes of accessibilityd.h's Trusted.plist; and
   AXW_OP_REVOKE, whose payload is an entry's Requirement in UTF-8, takes it
   away from that code, at once. Taking away needs no password. */

/* The element of the application itself, in every app. */
#define AXW_APPLICATION_TOKEN 0ull

typedef struct {
    mach_msg_header_t head;
    mach_msg_body_t body;
    mach_msg_port_descriptor_t port;
    mach_msg_ool_descriptor_t data;
    uint32_t op;
    int32_t status;   /* a reply's AXError; AXW_OP_TRUST's answer, 1 or 0 */
    int32_t pid;      /* the app a request is for; the app a notice is from */
    uint32_t flags;
    uint64_t token;   /* the element */
    uint64_t owner;   /* set by accessibilityd: the client's key */
    int32_t client;   /* set by accessibilityd: the client's pid */
    uint32_t spare;
} axw_msg_t;

typedef struct {
    axw_msg_t msg;
    mach_msg_max_trailer_t trailer;
} axw_rcv_t;

/* A message: remote and local with their dispositions, an optional port
   and the payload (deallocated from the sender when dealloc is set). */
static inline void axw_msg_init(axw_msg_t *m, uint32_t op, mach_port_t remote, mach_msg_type_name_t remoteType,
                                mach_port_t local, mach_msg_type_name_t localType, mach_port_t port,
                                mach_msg_type_name_t portType, const void *data, uint32_t size, int dealloc) {
    memset(m, 0, sizeof(*m));
    m->head.msgh_bits = MACH_MSGH_BITS_SET(remoteType, local != MACH_PORT_NULL ? localType : 0, 0,
                                           MACH_MSGH_BITS_COMPLEX);
    m->head.msgh_size = sizeof(*m);
    m->head.msgh_remote_port = remote;
    m->head.msgh_local_port = local;
    m->head.msgh_id = AXW_MSG_ID;
    m->body.msgh_descriptor_count = 2;
    m->port.name = port;
    m->port.disposition = port != MACH_PORT_NULL ? portType : MACH_MSG_TYPE_COPY_SEND;
    m->port.type = MACH_MSG_PORT_DESCRIPTOR;
    m->data.address = (void *)data;
    m->data.size = data != NULL ? size : 0;
    m->data.deallocate = (data != NULL && dealloc) ? 1 : 0;
    m->data.copy = MACH_MSG_VIRTUAL_COPY;
    m->data.type = MACH_MSG_OOL_DESCRIPTOR;
    m->op = op;
}

/* Whether a received message has this layout (checked before any field is
   read: anyone holding a send right may send anything). */
static inline int axw_msg_valid(const mach_msg_header_t *h, mach_msg_size_t received) {
    const axw_msg_t *m = (const axw_msg_t *)h;
    if (received < sizeof(axw_msg_t) || h->msgh_id != AXW_MSG_ID || !(h->msgh_bits & MACH_MSGH_BITS_COMPLEX))
        return 0;
    if (m->body.msgh_descriptor_count != 2 || m->port.type != MACH_MSG_PORT_DESCRIPTOR ||
        m->data.type != MACH_MSG_OOL_DESCRIPTOR || m->data.size > AXW_MAX_PAYLOAD)
        return 0;
    return 1;
}

/* Frees what a received message carries that the receiver did not take:
   its out-of-line payload and the right in its port descriptor. */
static inline void axw_msg_release_body(axw_msg_t *m) {
    if (m->data.address != NULL && m->data.size > 0)
        vm_deallocate(mach_task_self(), (vm_address_t)m->data.address, m->data.size);
    m->data.address = NULL;
    m->data.size = 0;
    if (MACH_PORT_VALID(m->port.name))
        mach_port_deallocate(mach_task_self(), m->port.name);
    m->port.name = MACH_PORT_NULL;
}

/*
 * The payload: a sequence of tagged values, little-endian.
 *
 *   'N'                 nothing (nil, NULL)
 *   'S' u32 n, n bytes  a string, UTF-8
 *   'I' i64             an integer
 *   'D' f64             a floating-point number
 *   'B' u8              a boolean
 *   'P' f64 x, f64 y    a point (AXPosition's space: origin at the top left)
 *   'Z' f64 w, f64 h    a size
 *   'R' f64 x4          a rectangle (x, y, w, h)
 *   'G' i64 loc, i64 n  a range
 *   'X' i32             an AXError (an AXValue of kAXValueAXErrorType)
 *   'E' i32 pid, u64    an element: its app's pid and its token there
 *   'A' u32 n, n values an array
 *   'M' u32 n, n (S key, value) a dictionary with string keys
 *   'U' S               a URL, as its absolute string
 *   'T' u32 n, n bytes  data
 *   'Q' S, u32 n, n (i64 loc, i64 len, M attributes)  an attributed string
 */

typedef struct {
    uint8_t *bytes;
    size_t length;
    size_t capacity;
    int failed;
} axw_buf_t;

static inline void axw_put(axw_buf_t *b, const void *p, size_t n) {
    if (b->failed)
        return;
    if (b->length + n > AXW_MAX_PAYLOAD) {
        b->failed = 1;
        return;
    }
    if (b->length + n > b->capacity) {
        size_t capacity = b->capacity ? b->capacity * 2 : 256;
        uint8_t *bytes;
        while (capacity < b->length + n)
            capacity *= 2;
        bytes = (uint8_t *)realloc(b->bytes, capacity);
        if (bytes == NULL) {
            b->failed = 1;
            return;
        }
        b->bytes = bytes;
        b->capacity = capacity;
    }
    memcpy(b->bytes + b->length, p, n);
    b->length += n;
}

static inline void axw_put_tag(axw_buf_t *b, char tag) { uint8_t t = (uint8_t)tag; axw_put(b, &t, 1); }
static inline void axw_put_u32(axw_buf_t *b, uint32_t v) { axw_put(b, &v, 4); }
static inline void axw_put_i32(axw_buf_t *b, int32_t v) { axw_put(b, &v, 4); }
static inline void axw_put_u64(axw_buf_t *b, uint64_t v) { axw_put(b, &v, 8); }
static inline void axw_put_i64(axw_buf_t *b, int64_t v) { axw_put(b, &v, 8); }
static inline void axw_put_f64(axw_buf_t *b, double v) { axw_put(b, &v, 8); }

static inline void axw_put_string(axw_buf_t *b, const char *s, size_t n) {
    axw_put_tag(b, 'S');
    axw_put_u32(b, (uint32_t)n);
    axw_put(b, s, n);
}

static inline void axw_put_cstring(axw_buf_t *b, const char *s) {
    axw_put_string(b, s, strlen(s));
}

static inline void axw_put_element(axw_buf_t *b, int32_t pid, uint64_t token) {
    axw_put_tag(b, 'E');
    axw_put_i32(b, pid);
    axw_put_u64(b, token);
}

static inline void axw_buf_free(axw_buf_t *b) {
    free(b->bytes);
    b->bytes = NULL;
    b->length = b->capacity = 0;
}

typedef struct {
    const uint8_t *p;
    const uint8_t *end;
    int failed;
} axw_reader_t;

static inline void axw_reader_init(axw_reader_t *r, const void *p, size_t n) {
    r->p = (const uint8_t *)p;
    r->end = r->p + (p != NULL ? n : 0);
    r->failed = 0;
}

static inline int axw_get(axw_reader_t *r, void *out, size_t n) {
    if (r->failed || (size_t)(r->end - r->p) < n) {
        r->failed = 1;
        if (out != NULL)
            memset(out, 0, n);
        return 0;
    }
    if (out != NULL)
        memcpy(out, r->p, n);
    r->p += n;
    return 1;
}

static inline int axw_at_end(const axw_reader_t *r) { return r->failed || r->p >= r->end; }
static inline char axw_peek_tag(const axw_reader_t *r) { return axw_at_end(r) ? 0 : (char)*r->p; }
static inline char axw_get_tag(axw_reader_t *r) { uint8_t t = 0; axw_get(r, &t, 1); return (char)t; }
static inline uint32_t axw_get_u32(axw_reader_t *r) { uint32_t v; axw_get(r, &v, 4); return v; }
static inline int32_t axw_get_i32(axw_reader_t *r) { int32_t v; axw_get(r, &v, 4); return v; }
static inline uint64_t axw_get_u64(axw_reader_t *r) { uint64_t v; axw_get(r, &v, 8); return v; }
static inline int64_t axw_get_i64(axw_reader_t *r) { int64_t v; axw_get(r, &v, 8); return v; }
static inline double axw_get_f64(axw_reader_t *r) { double v; axw_get(r, &v, 8); return v; }

/* The bytes of n bytes ahead, or NULL. */
static inline const uint8_t *axw_get_bytes(axw_reader_t *r, uint32_t n) {
    const uint8_t *p = r->p;
    return axw_get(r, NULL, n) ? p : NULL;
}

/* A string value ('S'): its bytes and length, or NULL. */
static inline const char *axw_get_string(axw_reader_t *r, uint32_t *n) {
    if (axw_get_tag(r) != 'S') {
        r->failed = 1;
        *n = 0;
        return NULL;
    }
    *n = axw_get_u32(r);
    return (const char *)axw_get_bytes(r, *n);
}

/*
 * Sending. A payload always travels in memory of its own (vm_allocate),
 * given away with the message (deallocate), and the ports with COPY_SEND,
 * MAKE_SEND, MAKE_SEND_ONCE, MOVE_SEND or MOVE_SEND_ONCE. Then, when a send
 * fails, mach_msg_destroy frees exactly what is still the sender's: if the
 * kernel took the message and gave it back (xnu's pseudo-receive after a
 * failed enqueue, osfmk/ipc/mach_msg.c), the rights and memory come back as
 * received ones and are released; if it never took it, the COPY and MAKE
 * dispositions are ignored by mach_msg_destroy (the sender keeps what it
 * had) and the MOVE ones and the memory are released, as the sender gave
 * them away.
 */

/* The payload in memory of its own, or NULL (empty or out of memory). */
static inline void *axw_payload(const axw_buf_t *b, uint32_t *size) {
    vm_address_t address = 0;
    *size = 0;
    if (b == NULL || b->failed || b->length == 0)
        return NULL;
    if (vm_allocate(mach_task_self(), &address, b->length, VM_FLAGS_ANYWHERE) != KERN_SUCCESS)
        return NULL;
    memcpy((void *)address, b->bytes, b->length);
    *size = (uint32_t)b->length;
    return (void *)address;
}

/* Sends without waiting longer than timeout milliseconds (0: not at all);
   on failure what the message carries is freed as above. */
static inline mach_msg_return_t axw_send(axw_msg_t *m, mach_msg_timeout_t timeout) {
    mach_msg_return_t kr = mach_msg(&m->head, MACH_SEND_MSG | MACH_SEND_TIMEOUT, sizeof(*m), 0, MACH_PORT_NULL,
                                    timeout, MACH_PORT_NULL);
    if (kr != MACH_MSG_SUCCESS)
        mach_msg_destroy(&m->head);
    return kr;
}

/*
 * In the app's own process, requests about its own elements made on its
 * main thread are answered there, without messages (the main thread is the
 * one that answers them). AppKit's server sets the function; it takes the
 * request's op, element and payload, and a send right to give with it
 * (ownership passes; MACH_PORT_NULL when none), and returns the AXError and
 * the reply's payload (malloc'ed; the caller frees it).
 */
typedef int32_t (*axw_server_fn)(uint32_t op, uint64_t token, const void *in, size_t inLength, mach_port_t port,
                                 uint64_t owner, void **out, size_t *outLength);

#ifdef __cplusplus
extern "C" {
#endif
/* In ApplicationServices; Minkar's own, declared only here. */
extern void minkar_ax_set_local_server(axw_server_fn server);
#ifdef __cplusplus
}
#endif

#endif
