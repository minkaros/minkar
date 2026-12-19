/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See vmnet.h. Minkar offers no virtual network interfaces: no interface,
 * network configuration or network is ever made. A handler is still
 * called, on the queue given, with the failure, so that a caller waiting
 * for it goes on.
 */

#include <vmnet/vmnet.h>
#include <mach/kern_return.h>
#include <minkar/stub.h>

/* See vmnet.h: VMNET_FAILURE's value has no source. */
#define VMNET_NOT_HERE ((vmnet_return_t)KERN_NOT_SUPPORTED)

/* MINKAR-INTERFACE-UNSOURCED: the strings; the documentation gives the
   names, not the strings. Each holds its own name (decided 16 Dec 2026). */
const char *const vmnet_allocate_mac_address_key = "vmnet_allocate_mac_address_key";
const char *const vmnet_enable_isolation_key = "vmnet_enable_isolation_key";
const char *const vmnet_end_address_key = "vmnet_end_address_key";
const char *const vmnet_max_packet_size_key = "vmnet_max_packet_size_key";
const char *const vmnet_mtu_key = "vmnet_mtu_key";
const char *const vmnet_nat66_prefix_key = "vmnet_nat66_prefix_key";
const char *const vmnet_network_identifier_key = "vmnet_network_identifier_key";
const char *const vmnet_operation_mode_key = "vmnet_operation_mode_key";
const char *const vmnet_shared_interface_name_key = "vmnet_shared_interface_name_key";
const char *const vmnet_start_address_key = "vmnet_start_address_key";
const char *const vmnet_subnet_mask_key = "vmnet_subnet_mask_key";

interface_ref vmnet_start_interface(xpc_object_t interface_desc, dispatch_queue_t queue,
                                    void (^handler)(vmnet_return_t status, xpc_object_t interface_param)) {
    (void)interface_desc;
    MINKAR_STUB();
    if (handler != NULL) {
        if (queue != NULL)
            dispatch_async(queue, ^{ handler(VMNET_NOT_HERE, NULL); });
        else
            handler(VMNET_NOT_HERE, NULL);
    }
    return NULL;
}

/* No interface was ever started, so none can be stopped. */
vmnet_return_t vmnet_stop_interface(interface_ref interface, dispatch_queue_t queue,
                                    void (^handler)(vmnet_return_t status)) {
    (void)interface;
    if (handler != NULL) {
        if (queue != NULL)
            dispatch_async(queue, ^{ handler(VMNET_NOT_HERE); });
        else
            handler(VMNET_NOT_HERE);
    }
    return VMNET_NOT_HERE;
}

vmnet_return_t vmnet_interface_set_event_callback(interface_ref interface, interface_event_t event_mask,
                                                  dispatch_queue_t queue,
                                                  void (^callback)(interface_event_t event_id, xpc_object_t event)) {
    (void)interface; (void)event_mask; (void)queue; (void)callback;
    return VMNET_NOT_HERE;
}

vmnet_return_t vmnet_read(interface_ref interface, struct vmpktdesc *packets, int *pktcnt) {
    (void)interface; (void)packets;
    if (pktcnt != NULL)
        *pktcnt = 0;
    return VMNET_NOT_HERE;
}

vmnet_return_t vmnet_write(interface_ref interface, struct vmpktdesc *packets, int *pktcnt) {
    (void)interface; (void)packets;
    if (pktcnt != NULL)
        *pktcnt = 0;
    return VMNET_NOT_HERE;
}

/* No host interface can be shared with a virtual machine: an empty list. */
xpc_object_t vmnet_copy_shared_interface_list(void) {
    return xpc_array_create(NULL, 0);
}

vmnet_network_configuration_ref vmnet_network_configuration_create(operating_modes_t mode,
                                                                   vmnet_return_t *status) {
    (void)mode;
    MINKAR_STUB();
    if (status != NULL)
        *status = VMNET_NOT_HERE;
    return NULL;
}

vmnet_return_t vmnet_network_configuration_set_ipv4_subnet(vmnet_network_configuration_ref configuration,
                                                           const struct in_addr *subnet_addr,
                                                           const struct in_addr *subnet_mask) {
    (void)configuration; (void)subnet_addr; (void)subnet_mask;
    return VMNET_NOT_HERE;
}

vmnet_network_ref vmnet_network_create(vmnet_network_configuration_ref configuration, vmnet_return_t *status) {
    (void)configuration;
    MINKAR_STUB();
    if (status != NULL)
        *status = VMNET_NOT_HERE;
    return NULL;
}
