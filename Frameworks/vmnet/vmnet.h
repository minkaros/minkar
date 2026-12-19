/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * vmnet: virtual network interfaces for virtual machines, and the
 * networks they join. Minkar offers no such interfaces: starting one
 * fails, the list of shared host interfaces is empty and no network is
 * made.
 */

#ifndef _VMNET_VMNET_H_
#define _VMNET_VMNET_H_

#include <stdint.h>
#include <stddef.h>
#include <sys/uio.h>
#include <netinet/in.h>
#include <dispatch/dispatch.h>
#include <xpc/xpc.h>

#ifdef __cplusplus
extern "C" {
#endif

/*
 * MINKAR-INTERFACE-UNSOURCED: the values of the vmnet_return_t constants
 * (VMNET_SUCCESS, VMNET_FAILURE, VMNET_MEM_FAILURE, VMNET_INVALID_ARGUMENT,
 * VMNET_SETUP_INCOMPLETE, VMNET_INVALID_ACCESS, VMNET_PACKET_TOO_BIG,
 * VMNET_BUFFER_EXHAUSTED, VMNET_TOO_MANY_PACKETS, ...), of the operating
 * modes (VMNET_HOST_MODE, VMNET_SHARED_MODE, VMNET_BRIDGED_MODE) and of the
 * interface events (VMNET_INTERFACE_PACKETS_AVAILABLE): the documentation
 * gives their names and meanings, not their numbers, so none is defined.
 * Every failure is reported as Mach's KERN_NOT_SUPPORTED
 * (<mach/kern_return.h>), which is not a success.
 */
typedef uint32_t vmnet_return_t;
typedef uint32_t operating_modes_t;
typedef uint32_t interface_event_t;

typedef struct vmnet_interface *interface_ref;
typedef struct vmnet_network_configuration *vmnet_network_configuration_ref;
typedef struct vmnet_network *vmnet_network_ref;

/* A packet: its size and the buffers it is read into or written from. */
struct vmpktdesc {
    size_t vm_pkt_size;
    struct iovec *vm_pkt_iov;
    uint32_t vm_pkt_iovcnt;
    uint32_t vm_flags;
};

/* The keys of an interface's description and parameters. */
extern const char *const vmnet_allocate_mac_address_key;
extern const char *const vmnet_enable_isolation_key;
extern const char *const vmnet_end_address_key;
extern const char *const vmnet_max_packet_size_key;
extern const char *const vmnet_mtu_key;
extern const char *const vmnet_nat66_prefix_key;
extern const char *const vmnet_network_identifier_key;
extern const char *const vmnet_operation_mode_key;
extern const char *const vmnet_shared_interface_name_key;
extern const char *const vmnet_start_address_key;
extern const char *const vmnet_subnet_mask_key;

interface_ref vmnet_start_interface(xpc_object_t interface_desc, dispatch_queue_t queue,
                                    void (^handler)(vmnet_return_t status, xpc_object_t interface_param));
vmnet_return_t vmnet_stop_interface(interface_ref interface, dispatch_queue_t queue,
                                    void (^handler)(vmnet_return_t status));
vmnet_return_t vmnet_interface_set_event_callback(interface_ref interface, interface_event_t event_mask,
                                                  dispatch_queue_t queue,
                                                  void (^callback)(interface_event_t event_id, xpc_object_t event));
vmnet_return_t vmnet_read(interface_ref interface, struct vmpktdesc *packets, int *pktcnt);
vmnet_return_t vmnet_write(interface_ref interface, struct vmpktdesc *packets, int *pktcnt);
xpc_object_t vmnet_copy_shared_interface_list(void);

vmnet_network_configuration_ref vmnet_network_configuration_create(operating_modes_t mode,
                                                                   vmnet_return_t *status);
vmnet_return_t vmnet_network_configuration_set_ipv4_subnet(vmnet_network_configuration_ref configuration,
                                                           const struct in_addr *subnet_addr,
                                                           const struct in_addr *subnet_mask);
vmnet_network_ref vmnet_network_create(vmnet_network_configuration_ref configuration, vmnet_return_t *status);

#ifdef __cplusplus
}
#endif

#endif
