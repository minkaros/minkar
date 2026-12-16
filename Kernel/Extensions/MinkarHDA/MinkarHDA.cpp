/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * MinkarHDA: Intel High Definition Audio controllers (PCI class 0x0403).
 * It resets the controller, runs the command rings (CORB and RIRB) and
 * finds the codecs on the link: each codec's vendor, revision and function
 * groups are in the registry (HDACodecs), and their analog outputs
 * (HDAOutputs). It is an IOAudioDevice with an engine for the first output
 * (MinkarHDAEngine.cpp).
 */

#include "MinkarHDA.h"
#include <IOKit/IOLib.h>
#include <libkern/c++/OSArray.h>
#include <libkern/c++/OSDictionary.h>
#include <libkern/c++/OSNumber.h>

#define super IOAudioDevice
#define LOG(fmt, ...) IOLog("MinkarHDA: " fmt "\n", ##__VA_ARGS__)

OSDefineMetaClassAndStructors(MinkarHDA, IOAudioDevice);

static inline void
barrier(void)
{
    __asm__ volatile("mfence" ::: "memory");
}

/* ---- Registers --------------------------------------------------------- */

/* BAR0, uncached; from the BAR itself when the platform made no
   IODeviceMemory for it (a 64-bit BAR continues in BAR1). */
bool
MinkarHDA::mapRegisters()
{
    const UInt8 reg = kIOPCIConfigBaseAddress0;

    fMap = fPCI->mapDeviceMemoryWithRegister(reg, kIOMapInhibitCache);
    if (fMap == NULL) {
        uint32_t lo = fPCI->configRead32(reg);
        uint64_t base = lo & ~0xFULL;

        if ((lo & 1) != 0)
            return false;
        if ((lo & 0x6) == 0x4)
            base |= (uint64_t)fPCI->configRead32(reg + 4) << 32;
        if (base == 0)
            return false;
        fDesc = IOMemoryDescriptor::withPhysicalAddress(base, 0x4000, kIODirectionNone);
        if (fDesc == NULL)
            return false;
        fMap = fDesc->map(kIOMapAnywhere | kIOMapInhibitCache);
        if (fMap == NULL)
            return false;
    }
    fRegs = (volatile uint8_t *)fMap->getVirtualAddress();
    return true;
}

/* ---- Controller -------------------------------------------------------- */

/* Takes the link through reset; the codecs that answer set their bit in
   STATESTS. */
bool
MinkarHDA::resetController()
{
    write32(HDA_GCTL, read32(HDA_GCTL) & ~HDA_GCTL_CRST);
    for (int i = 0; i < 1000 && (read32(HDA_GCTL) & HDA_GCTL_CRST) != 0; i++)
        IODelay(100);
    if ((read32(HDA_GCTL) & HDA_GCTL_CRST) != 0)
        return false;
    IODelay(200);
    write32(HDA_GCTL, read32(HDA_GCTL) | HDA_GCTL_CRST);
    for (int i = 0; i < 1000 && (read32(HDA_GCTL) & HDA_GCTL_CRST) == 0; i++)
        IODelay(100);
    if ((read32(HDA_GCTL) & HDA_GCTL_CRST) == 0)
        return false;
    /* The codecs ask for an address within 25 frames (521 us) of the
       reset; give them a millisecond. */
    IODelay(1000);
    fCodecMask = read16(HDA_STATESTS) & 0x7FFF;
    write16(HDA_STATESTS, fCodecMask);
    return true;
}

static uint16_t
ringEntries(uint8_t sizeRegister, uint8_t *choice)
{
    if (sizeRegister & HDA_RINGSIZE_CAP256) {
        *choice = HDA_RINGSIZE_256;
        return 256;
    }
    if (sizeRegister & HDA_RINGSIZE_CAP16) {
        *choice = HDA_RINGSIZE_16;
        return 16;
    }
    *choice = HDA_RINGSIZE_2;
    return 2;
}

/* The command ring (CORB) and the response ring (RIRB), in one page below
   4 GB: the CORB's 1 KB, then the RIRB's 2 KB. */
bool
MinkarHDA::startRings()
{
    uint8_t corbSize, rirbSize;
    uint64_t phys;

    stopRings();
    fRingMem = IOBufferMemoryDescriptor::inTaskWithPhysicalMask(kernel_task,
        kIOMemoryPhysicallyContiguous | kIODirectionInOut, PAGE_SIZE, 0x00000000FFFFF000ULL);
    if (fRingMem == NULL)
        return false;
    bzero(fRingMem->getBytesNoCopy(), PAGE_SIZE);
    phys = fRingMem->getPhysicalAddress();
    fCORB = (volatile uint32_t *)fRingMem->getBytesNoCopy();
    fRIRB = (volatile HDAResponse *)((uint8_t *)fRingMem->getBytesNoCopy() + 1024);

    fCORBEntries = ringEntries(read8(HDA_CORBSIZE), &corbSize);
    fRIRBEntries = ringEntries(read8(HDA_RIRBSIZE), &rirbSize);
    write8(HDA_CORBSIZE, (read8(HDA_CORBSIZE) & ~0x3) | corbSize);
    write8(HDA_RIRBSIZE, (read8(HDA_RIRBSIZE) & ~0x3) | rirbSize);

    write32(HDA_CORBLBASE, (uint32_t)phys);
    write32(HDA_CORBUBASE, (uint32_t)(phys >> 32));
    write32(HDA_RIRBLBASE, (uint32_t)(phys + 1024));
    write32(HDA_RIRBUBASE, (uint32_t)((phys + 1024) >> 32));

    /* The read pointer back to 0: set the reset bit, see it set, clear it,
       see it clear (some controllers never show it set). */
    write16(HDA_CORBRP, HDA_CORBRP_RST);
    for (int i = 0; i < 100 && (read16(HDA_CORBRP) & HDA_CORBRP_RST) == 0; i++)
        IODelay(10);
    write16(HDA_CORBRP, 0);
    for (int i = 0; i < 100 && (read16(HDA_CORBRP) & HDA_CORBRP_RST) != 0; i++)
        IODelay(10);
    write16(HDA_CORBWP, 0);
    write16(HDA_RIRBWP, HDA_RIRBWP_RST);
    fRIRBRead = 0;
    /* An interrupt count of 0 stops some controllers' RIRB. */
    write16(HDA_RINTCNT, 1);

    write8(HDA_CORBCTL, HDA_CORBCTL_RUN);
    /* The response interrupt on: QEMU counts responses against RINTCNT and
       takes no command after that until the status it sets is cleared;
       without the interrupt it never sets it. Nothing reaches the CPU
       while INTCTL's global enable is off. */
    write8(HDA_RIRBCTL, HDA_RIRBCTL_RUN | HDA_RIRBCTL_INT);
    for (int i = 0; i < 100 && (read8(HDA_CORBCTL) & HDA_CORBCTL_RUN) == 0; i++)
        IODelay(10);
    return (read8(HDA_CORBCTL) & HDA_CORBCTL_RUN) != 0;
}

void
MinkarHDA::stopRings()
{
    if (fRegs == NULL)
        return;
    write8(HDA_CORBCTL, 0);
    write8(HDA_RIRBCTL, 0);
    for (int i = 0; i < 100 && ((read8(HDA_CORBCTL) | read8(HDA_RIRBCTL)) & 0x2) != 0; i++)
        IODelay(10);
}

/* ---- Commands ---------------------------------------------------------- */

/* One verb at a time: it goes in the CORB, and its answer is the next
   solicited entry of the RIRB (unsolicited ones are skipped for now). */
bool
MinkarHDA::sendCommand(uint32_t command, uint32_t *response)
{
    bool answered = false;

    if (fCORB == NULL)
        return false;
    IOLockLock(fCommandLock);
    uint16_t wp = (uint16_t)((read16(HDA_CORBWP) & 0xFF) + 1) % fCORBEntries;
    fCORB[wp] = command;
    barrier();
    /* The response count (RINTCNT) reached stops some controllers (QEMU's
       among them) from taking commands until the status is cleared. */
    write8(HDA_RIRBSTS, HDA_RIRBSTS_INTFL | HDA_RIRBSTS_OIS);
    write16(HDA_CORBWP, wp);

    /* A codec answers within a frame (21 us); allow 10 ms. */
    for (int i = 0; i < 1000 && !answered; i++) {
        uint16_t rirbWP = read16(HDA_RIRBWP) & 0xFF;

        while (fRIRBRead != rirbWP && !answered) {
            fRIRBRead = (uint16_t)((fRIRBRead + 1) % fRIRBEntries);
            barrier();
            if (fRIRB[fRIRBRead].extended & HDA_RESPONSE_UNSOL)
                continue;
            if (response != NULL)
                *response = fRIRB[fRIRBRead].response;
            answered = true;
        }
        if (!answered) {
            if (read8(HDA_RIRBSTS) & HDA_RIRBSTS_INTFL)
                write8(HDA_RIRBSTS, HDA_RIRBSTS_INTFL);
            IODelay(10);
        }
    }
    write8(HDA_RIRBSTS, HDA_RIRBSTS_INTFL | HDA_RIRBSTS_OIS);
    IOLockUnlock(fCommandLock);
    return answered;
}

bool
MinkarHDA::getParameter(uint8_t cad, uint8_t nid, uint8_t param, uint32_t *value)
{
    return sendCommand(HDA_CMD12(cad, nid, HDA_VERB_GET_PARAMETER, param), value);
}

/* ---- Codecs ------------------------------------------------------------ */

static void
setNumber(OSDictionary *dict, const char *key, uint64_t value, int bits)
{
    OSNumber *n = OSNumber::withNumber(value, bits);

    if (n != NULL) {
        dict->setObject(key, n);
        n->release();
    }
}

/* A codec's vendor, revision and function groups, in the registry. */
void
MinkarHDA::describeCodec(uint8_t cad)
{
    uint32_t vendor = 0, revision = 0, nodes = 0;
    OSDictionary *codec;
    OSArray *groups;
    OSArray *codecs;

    if (!getParameter(cad, 0, HDA_PARAM_VENDOR_ID, &vendor) ||
        !getParameter(cad, 0, HDA_PARAM_REVISION_ID, &revision) ||
        !getParameter(cad, 0, HDA_PARAM_SUB_NODE_COUNT, &nodes)) {
        LOG("codec %u does not answer", cad);
        return;
    }
    codec = OSDictionary::withCapacity(4);
    groups = OSArray::withCapacity(2);
    if (codec == NULL || groups == NULL) {
        OSSafeReleaseNULL(codec);
        OSSafeReleaseNULL(groups);
        return;
    }
    setNumber(codec, "address", cad, 8);
    setNumber(codec, "vendor-id", vendor, 32);
    setNumber(codec, "revision-id", revision, 32);

    for (uint32_t i = 0; i < HDA_SUB_NODE_TOTAL(nodes); i++) {
        uint8_t nid = (uint8_t)(HDA_SUB_NODE_START(nodes) + i);
        uint32_t type = 0, widgets = 0;
        OSDictionary *group;

        if (!getParameter(cad, nid, HDA_PARAM_FUNCTION_GROUP_TYPE, &type))
            continue;
        getParameter(cad, nid, HDA_PARAM_SUB_NODE_COUNT, &widgets);
        group = OSDictionary::withCapacity(4);
        if (group == NULL)
            continue;
        setNumber(group, "node", nid, 8);
        setNumber(group, "type", HDA_FG_TYPE(type), 8);
        setNumber(group, "first-widget", HDA_SUB_NODE_START(widgets), 8);
        setNumber(group, "widgets", HDA_SUB_NODE_TOTAL(widgets), 8);
        groups->setObject(group);
        group->release();
        if (HDA_FG_TYPE(type) == HDA_FG_TYPE_AUDIO && fGroups[cad] == NULL)
            parseAudioGroup(cad, nid);
        LOG("codec %u: %04x:%04x rev %08x, function group %u type %u, %u widgets from %u",
            cad, vendor >> 16, vendor & 0xFFFF, revision, nid, HDA_FG_TYPE(type),
            HDA_SUB_NODE_TOTAL(widgets), HDA_SUB_NODE_START(widgets));
    }
    codec->setObject("function-groups", groups);
    groups->release();

    codecs = OSDynamicCast(OSArray, getProperty("HDACodecs"));
    codecs = codecs != NULL ? OSArray::withArray(codecs) : OSArray::withCapacity(1);
    if (codecs != NULL) {
        codecs->setObject(codec);
        setProperty("HDACodecs", codecs);
        codecs->release();
    }
    codec->release();
}

void
MinkarHDA::probeCodecs()
{
    for (uint8_t cad = 0; cad < HDA_MAX_CODECS; cad++)
        if (fCodecMask & (1U << cad))
            describeCodec(cad);
}

/* ---- Audio function groups -------------------------------------------- */

bool
MinkarHDA::verb(uint8_t cad, uint8_t nid, uint32_t v, uint32_t payload, uint32_t *response)
{
    return sendCommand(HDA_CMD12(cad, nid, v, payload), response);
}

bool
MinkarHDA::verb4(uint8_t cad, uint8_t nid, uint32_t v, uint32_t payload)
{
    return sendCommand(HDA_CMD4(cad, nid, v, payload), NULL);
}

HDAWidget *
MinkarHDA::widget(HDAAudioGroup *group, uint8_t nid)
{
    if (nid < group->firstWidget || nid >= group->firstWidget + group->widgetCount)
        return NULL;
    return &group->widgets[nid - group->firstWidget];
}

/* A widget's connection list: entries 4 (short form) or 2 (long form) at a
   time; an entry with the range bit stands for every node from the
   previous entry to it. */
void
MinkarHDA::readConnections(HDAAudioGroup *group, HDAWidget *w)
{
    uint32_t length = 0;
    uint32_t prev = 0;

    w->connectionCount = 0;
    if (!(w->caps & HDA_WCAP_CONN_LIST) ||
        !getParameter(group->cad, w->nid, HDA_PARAM_CONN_LIST_LENGTH, &length))
        return;
    bool longForm = (length & HDA_CONN_LONG_FORM) != 0;
    uint32_t count = length & 0x7F;
    uint32_t perResponse = longForm ? 2 : 4, bits = longForm ? 16 : 8;
    uint32_t rangeBit = 1U << (bits - 1), mask = rangeBit - 1;

    for (uint32_t i = 0; i < count; i += perResponse) {
        uint32_t list = 0;

        if (!verb(group->cad, w->nid, HDA_VERB_GET_CONNECTION_LIST, i, &list))
            return;
        for (uint32_t j = 0; j < perResponse && i + j < count; j++) {
            uint32_t entry = (list >> (j * bits)) & ((1U << bits) - 1);
            uint32_t nid = entry & mask;

            if ((entry & rangeBit) && prev != 0 && nid > prev) {
                for (uint32_t n = prev + 1; n <= nid && w->connectionCount < HDA_MAX_CONNECTIONS; n++)
                    w->connections[w->connectionCount++] = (uint8_t)n;
            } else if (w->connectionCount < HDA_MAX_CONNECTIONS)
                w->connections[w->connectionCount++] = (uint8_t)nid;
            prev = nid;
        }
    }
}

/* Every widget of the group: its kind, capabilities and connections, and
   a pin's capabilities and default configuration. */
bool
MinkarHDA::parseAudioGroup(uint8_t cad, uint8_t nid)
{
    uint32_t nodes = 0;
    HDAAudioGroup *group;

    if (!getParameter(cad, nid, HDA_PARAM_SUB_NODE_COUNT, &nodes) || HDA_SUB_NODE_TOTAL(nodes) == 0)
        return false;
    group = (HDAAudioGroup *)IOMallocZero(sizeof(*group));
    if (group == NULL)
        return false;
    group->cad = cad;
    group->nid = nid;
    group->firstWidget = (uint8_t)HDA_SUB_NODE_START(nodes);
    group->widgetCount = (uint8_t)min(HDA_SUB_NODE_TOTAL(nodes), (uint32_t)HDA_MAX_WIDGETS);
    /* The group and its widgets powered (D0) before they are read. */
    verb(cad, nid, HDA_VERB_SET_POWER_STATE, 0);
    for (int i = 0; i < group->widgetCount; i++) {
        HDAWidget *w = &group->widgets[i];

        w->nid = (uint8_t)(group->firstWidget + i);
        getParameter(cad, w->nid, HDA_PARAM_WIDGET_CAPS, &w->caps);
        w->type = (uint8_t)HDA_WCAP_TYPE(w->caps);
        if (w->caps & HDA_WCAP_POWER)
            verb(cad, w->nid, HDA_VERB_SET_POWER_STATE, 0);
        if (w->caps & HDA_WCAP_IN_AMP)
            getParameter(cad, (w->caps & HDA_WCAP_AMP_OVERRIDE) ? w->nid : nid,
                         HDA_PARAM_IN_AMP_CAPS, &w->inAmpCaps);
        if (w->caps & HDA_WCAP_OUT_AMP)
            getParameter(cad, (w->caps & HDA_WCAP_AMP_OVERRIDE) ? w->nid : nid,
                         HDA_PARAM_OUT_AMP_CAPS, &w->outAmpCaps);
        if (w->type == HDA_WIDGET_PIN) {
            getParameter(cad, w->nid, HDA_PARAM_PIN_CAPS, &w->pinCaps);
            verb(cad, w->nid, HDA_VERB_GET_CONFIG_DEFAULT, 0, &w->config);
        }
        readConnections(group, w);
    }
    fGroups[cad] = group;
    return true;
}

/* A way from the node to a free DAC, through mixers and selectors. */
bool
MinkarHDA::findPath(HDAAudioGroup *group, HDAOutput *out, uint8_t nid, int depth)
{
    HDAWidget *w = widget(group, nid);

    if (w == NULL || depth >= HDA_MAX_PATH || (depth > 0 && w->used))
        return false;
    out->path[depth] = nid;
    if (w->type == HDA_WIDGET_OUTPUT) {
        /* A digital converter for a digital pin (HDMI, DisplayPort), an
           analog one for the others. */
        if (((w->caps & HDA_WCAP_DIGITAL) != 0) != (out->device == HDA_DEVICE_DIGITAL_OUT))
            return false;
        out->dac = nid;
        out->length = (uint8_t)(depth + 1);
        return true;
    }
    if (depth > 0 && w->type != HDA_WIDGET_MIXER && w->type != HDA_WIDGET_SELECTOR)
        return false;
    for (uint8_t i = 0; i < w->connectionCount; i++) {
        out->pathInput[depth] = i;
        if (findPath(group, out, w->connections[i], depth + 1))
            return true;
    }
    return false;
}

/* Rank of an output pin: its association, then its sequence, as the
   board's maker set them (association 15 last); digital pins after the
   analog ones, in the order of their nodes, which is their endpoints'
   on a display's codec (endpoint 0 first). */
static uint32_t
outputRank(const HDAWidget *w)
{
    uint32_t association = HDA_CONFIG_ASSOCIATION(w->config);

    if (HDA_CONFIG_DEVICE(w->config) == HDA_DEVICE_DIGITAL_OUT)
        return 0x10000 + w->nid;

    if (association == 0 || association == 15)
        association = 16;
    return association * 16 + HDA_CONFIG_SEQUENCE(w->config);
}

/* The outputs of a group, best first: each connected output pin (line
   out, speaker, headphones; then digital, HDMI or DisplayPort) with its
   own converter. */
void
MinkarHDA::findOutputs(HDAAudioGroup *group)
{
    for (;;) {
        HDAWidget *best = NULL;

        for (int i = 0; i < group->widgetCount; i++) {
            HDAWidget *w = &group->widgets[i];
            uint32_t device = HDA_CONFIG_DEVICE(w->config);

            if (w->type != HDA_WIDGET_PIN || w->used || !(w->pinCaps & HDA_PINCAP_OUTPUT) ||
                HDA_CONFIG_CONNECTIVITY(w->config) == HDA_CONNECT_NONE ||
                (device != HDA_DEVICE_LINE_OUT && device != HDA_DEVICE_SPEAKER &&
                 device != HDA_DEVICE_HP_OUT && device != HDA_DEVICE_DIGITAL_OUT))
                continue;
            if (best == NULL || outputRank(w) < outputRank(best))
                best = w;
        }
        if (best == NULL || fOutputCount == HDA_MAX_OUTPUTS)
            return;
        best->used = true;              /* tried, with or without a path */
        HDAOutput *out = &fOutputs[fOutputCount];
        bzero(out, sizeof(*out));
        out->cad = group->cad;
        out->pin = best->nid;
        out->device = (uint8_t)HDA_CONFIG_DEVICE(best->config);
        if (!findPath(group, out, best->nid, 0))
            continue;
        for (int i = 1; i < out->length; i++)
            widget(group, out->path[i])->used = true;
        fOutputCount++;
    }
}

/* Unmuted at 0 dB (an amplifier's offset is its 0 dB step). */
static uint32_t
unmuted(uint32_t ampCaps)
{
    return HDA_AMPCAP_OFFSET(ampCaps);
}

/* The path set up: inputs chosen, amplifiers open, the pin driving its
   jack (with its external amplifier on). */
void
MinkarHDA::enableOutput(HDAAudioGroup *group, const HDAOutput *out)
{
    uint8_t cad = out->cad;

    for (int i = 0; i < out->length; i++) {
        HDAWidget *w = widget(group, out->path[i]);
        bool hasNext = i + 1 < out->length;

        if (hasNext && w->connectionCount > 1 && w->type != HDA_WIDGET_MIXER)
            verb(cad, w->nid, HDA_VERB_SET_CONNECTION_SELECT, out->pathInput[i]);
        if (w->caps & HDA_WCAP_OUT_AMP)
            verb4(cad, w->nid, HDA_VERB_SET_AMP, HDA_AMP_SET_OUTPUT | HDA_AMP_SET_LEFT |
                  HDA_AMP_SET_RIGHT | unmuted(w->outAmpCaps));
        if (hasNext && (w->caps & HDA_WCAP_IN_AMP))
            verb4(cad, w->nid, HDA_VERB_SET_AMP, HDA_AMP_SET_INPUT | HDA_AMP_SET_LEFT |
                  HDA_AMP_SET_RIGHT | HDA_AMP_SET_INDEX(out->pathInput[i]) | unmuted(w->inAmpCaps));
    }
    /* A digital converter sends only once enabled. */
    HDAWidget *dac = widget(group, out->dac);
    if (dac != NULL && (dac->caps & HDA_WCAP_DIGITAL))
        verb(cad, out->dac, HDA_VERB_SET_DIGITAL_CONVERT_1, HDA_DIGITAL_ENABLE);
    HDAWidget *pin = widget(group, out->pin);
    uint32_t control = HDA_PIN_CONTROL_OUT;

    if (out->device == HDA_DEVICE_HP_OUT && (pin->pinCaps & HDA_PINCAP_HP))
        control |= HDA_PIN_CONTROL_HP;
    verb(cad, out->pin, HDA_VERB_SET_PIN_CONTROL, control);
    if (pin->pinCaps & HDA_PINCAP_EAPD)
        verb(cad, out->pin, HDA_VERB_SET_EAPD, HDA_EAPD_ENABLE);
}

/* The outputs in the registry (HDAOutputs), best first. */
void
MinkarHDA::publishOutputs()
{
    OSArray *outputs = OSArray::withCapacity((unsigned)fOutputCount);

    if (outputs == NULL)
        return;
    for (int i = 0; i < fOutputCount; i++) {
        const HDAOutput *out = &fOutputs[i];
        OSDictionary *d = OSDictionary::withCapacity(5);
        OSArray *path = OSArray::withCapacity(out->length);

        if (d == NULL || path == NULL) {
            OSSafeReleaseNULL(d);
            OSSafeReleaseNULL(path);
            continue;
        }
        for (int j = 0; j < out->length; j++) {
            OSNumber *n = OSNumber::withNumber(out->path[j], 8);
            if (n != NULL) {
                path->setObject(n);
                n->release();
            }
        }
        setNumber(d, "codec", out->cad, 8);
        setNumber(d, "pin", out->pin, 8);
        setNumber(d, "dac", out->dac, 8);
        setNumber(d, "device", out->device, 8);
        d->setObject("path", path);
        path->release();
        outputs->setObject(d);
        d->release();
        LOG("output %d: codec %u pin %u (device %u) <- DAC %u, %u widgets", i, out->cad,
            out->pin, out->device, out->dac, out->length);
    }
    setProperty("HDAOutputs", outputs);
    outputs->release();
}

/* ---- Inputs ------------------------------------------------------------ */

/* A way from the node (an ADC first) to a pin of the device, through
   selectors and mixers. */
bool
MinkarHDA::findInputPath(HDAAudioGroup *group, HDAInput *in, uint8_t nid, int depth, uint32_t device)
{
    HDAWidget *w = widget(group, nid);

    if (w == NULL || depth >= HDA_MAX_PATH)
        return false;
    in->path[depth] = nid;
    if (w->type == HDA_WIDGET_PIN) {
        if (depth == 0 || !(w->pinCaps & HDA_PINCAP_INPUT) || w->usedIn ||
            HDA_CONFIG_CONNECTIVITY(w->config) == HDA_CONNECT_NONE || HDA_CONFIG_DEVICE(w->config) != device)
            return false;
        in->pin = nid;
        in->device = (uint8_t)device;
        in->length = (uint8_t)(depth + 1);
        return true;
    }
    if (depth > 0 && w->type != HDA_WIDGET_MIXER && w->type != HDA_WIDGET_SELECTOR)
        return false;
    for (uint8_t i = 0; i < w->connectionCount; i++) {
        in->pathInput[depth] = i;
        if (findInputPath(group, in, w->connections[i], depth + 1, device))
            return true;
    }
    return false;
}

/* The analog inputs of a group: for each ADC, the line in it reaches, or
   else a microphone (best first, as the outputs). */
void
MinkarHDA::findInputs(HDAAudioGroup *group)
{
    static const uint32_t devices[] = { HDA_DEVICE_LINE_IN, HDA_DEVICE_MIC_IN };

    for (int d = 0; d < 2; d++)
        for (int i = 0; i < group->widgetCount && fInputCount < HDA_MAX_INPUTS; i++) {
            HDAWidget *w = &group->widgets[i];
            HDAInput *in = &fInputs[fInputCount];

            if (w->type != HDA_WIDGET_INPUT || (w->caps & HDA_WCAP_DIGITAL) || w->usedIn)
                continue;
            bzero(in, sizeof(*in));
            in->cad = group->cad;
            in->adc = w->nid;
            if (!findInputPath(group, in, w->nid, 0, devices[d]))
                continue;
            w->usedIn = true;
            widget(group, in->pin)->usedIn = true;
            fInputCount++;
        }
}

/* The path set up: inputs chosen, amplifiers open at 0 dB, the pin
   receiving (a microphone with its bias). */
void
MinkarHDA::enableInput(HDAAudioGroup *group, const HDAInput *in)
{
    uint8_t cad = in->cad;

    for (int i = 0; i < in->length; i++) {
        HDAWidget *w = widget(group, in->path[i]);
        bool hasNext = i + 1 < in->length;

        if (hasNext && w->connectionCount > 1 && w->type != HDA_WIDGET_MIXER)
            verb(cad, w->nid, HDA_VERB_SET_CONNECTION_SELECT, in->pathInput[i]);
        if (hasNext && (w->caps & HDA_WCAP_IN_AMP))
            verb4(cad, w->nid, HDA_VERB_SET_AMP, HDA_AMP_SET_INPUT | HDA_AMP_SET_LEFT |
                  HDA_AMP_SET_RIGHT | HDA_AMP_SET_INDEX(in->pathInput[i]) | unmuted(w->inAmpCaps));
        if (w->caps & HDA_WCAP_OUT_AMP && w->type != HDA_WIDGET_PIN)
            verb4(cad, w->nid, HDA_VERB_SET_AMP, HDA_AMP_SET_OUTPUT | HDA_AMP_SET_LEFT |
                  HDA_AMP_SET_RIGHT | unmuted(w->outAmpCaps));
    }
    HDAWidget *pin = widget(group, in->pin);
    uint32_t control = HDA_PIN_CONTROL_IN;

    if (in->device == HDA_DEVICE_MIC_IN && (pin->pinCaps & HDA_PINCAP_VREF_80))
        control |= HDA_PIN_CONTROL_VREF_80;
    verb(cad, in->pin, HDA_VERB_SET_PIN_CONTROL, control);
    if (pin->caps & HDA_WCAP_IN_AMP)        /* a microphone's boost, at 0 dB */
        verb4(cad, in->pin, HDA_VERB_SET_AMP, HDA_AMP_SET_INPUT | HDA_AMP_SET_LEFT |
              HDA_AMP_SET_RIGHT | unmuted(pin->inAmpCaps));
}

/* The inputs in the registry (HDAInputs). */
void
MinkarHDA::publishInputs()
{
    OSArray *inputs = OSArray::withCapacity((unsigned)fInputCount + 1);

    if (inputs == NULL)
        return;
    for (int i = 0; i < fInputCount; i++) {
        const HDAInput *in = &fInputs[i];
        OSDictionary *d = OSDictionary::withCapacity(5);
        OSArray *path = OSArray::withCapacity(in->length);

        if (d == NULL || path == NULL) {
            OSSafeReleaseNULL(d);
            OSSafeReleaseNULL(path);
            continue;
        }
        for (int j = 0; j < in->length; j++) {
            OSNumber *n = OSNumber::withNumber(in->path[j], 8);
            if (n != NULL) {
                path->setObject(n);
                n->release();
            }
        }
        setNumber(d, "codec", in->cad, 8);
        setNumber(d, "adc", in->adc, 8);
        setNumber(d, "pin", in->pin, 8);
        setNumber(d, "device", in->device, 8);
        d->setObject("path", path);
        path->release();
        inputs->setObject(d);
        d->release();
        LOG("input %d: codec %u ADC %u <- pin %u (device %u), %u widgets", i, in->cad, in->adc,
            in->pin, in->device, in->length);
    }
    setProperty("HDAInputs", inputs);
    inputs->release();
}

/* ---- Interrupts -------------------------------------------------------- */

/* The controller's MSI when the platform gave one, else its line, on the
   device's work loop. Only stream interrupts are enabled (INTCTL's SIE
   bits, set when an engine starts); responses are read by polling. */
bool
MinkarHDA::setUpInterrupts()
{
    int index = 0, type;

    for (int i = 0; fPCI->getInterruptType(i, &type) == kIOReturnSuccess; i++)
        if (type & kIOInterruptTypePCIMessaged) {
            index = i;
            break;
        }
    fInterruptSource = IOInterruptEventSource::interruptEventSource(this,
        &MinkarHDA::interruptOccurred, fPCI, index);
    if (fInterruptSource == NULL || getWorkLoop()->addEventSource(fInterruptSource) != kIOReturnSuccess) {
        OSSafeReleaseNULL(fInterruptSource);
        return false;
    }
    fInterruptSource->enable();
    write32(HDA_INTCTL, HDA_INTCTL_GIE);
    LOG("using %s interrupt (source %d)", index > 0 ? "MSI" : "legacy", index);
    return true;
}

void
MinkarHDA::interruptOccurred(OSObject *owner, IOInterruptEventSource *source, int count)
{
    MinkarHDA *self = OSDynamicCast(MinkarHDA, owner);

    if (self != NULL)
        self->handleInterrupt(source, count);
}

/* Each stream that finished a buffer descriptor with its interrupt bit
   (the buffer's last: a wrap) tells its engine. */
void
MinkarHDA::handleInterrupt(IOInterruptEventSource *source, int count)
{
    uint32_t status = read32(HDA_INTSTS);

    if ((status & HDA_INTSTS_GIS) == 0)
        return;
    for (unsigned s = 0; s < 30; s++) {
        if ((status & (1U << s)) == 0)
            continue;
        uint32_t sd = HDA_SD_BASE + s * HDA_SD_SIZE;
        uint8_t sts = read8(sd + HDA_SD_STS);

        write8(sd + HDA_SD_STS, sts & (HDA_SDSTS_BCIS | HDA_SDSTS_FIFOE | HDA_SDSTS_DESE));
        if ((sts & HDA_SDSTS_BCIS) && fEngine != NULL &&
            s == outputStreamIndex(0))
            fEngine->bufferCompleted();
    }
}

HDAWidget *
MinkarHDA::widgetAt(uint8_t cad, uint8_t nid)
{
    return cad < HDA_MAX_CODECS && fGroups[cad] != NULL ? widget(fGroups[cad], nid) : NULL;
}

/* ---- IOAudioDevice ----------------------------------------------------- */

/* The controller set up, its codecs found, their outputs enabled, and an
   engine for the first one. */
bool
MinkarHDA::initHardware(IOService *provider)
{
    fPCI = OSDynamicCast(IOPCIDevice, provider);
    if (fPCI == NULL || !super::initHardware(provider))
        return false;
    fPCI->retain();
    fCommandLock = IOLockAlloc();
    if (fCommandLock == NULL)
        return false;
    fPCI->setMemoryEnable(true);
    fPCI->setBusMasterEnable(true);
    /* Intel controllers: no traffic class (TCSEL, at 0x44) but TC0. */
    if (fPCI->configRead16(kIOPCIConfigVendorID) == 0x8086)
        fPCI->configWrite8(0x44, fPCI->configRead8(0x44) & ~0x07);

    if (!mapRegisters()) {
        LOG("cannot map the controller's registers");
        return false;
    }
    fCaps = read16(HDA_GCAP);
    if (!resetController()) {
        LOG("the controller does not come out of reset");
        return false;
    }
    if (!startRings()) {
        LOG("the command rings do not start");
        return false;
    }
    LOG("version %u.%u, %u output, %u input and %u bidirectional streams, codecs %04x",
        read8(HDA_VMAJ), read8(HDA_VMIN), HDA_GCAP_OSS(fCaps), HDA_GCAP_ISS(fCaps),
        HDA_GCAP_BSS(fCaps), fCodecMask);
    probeCodecs();
    for (int cad = 0; cad < HDA_MAX_CODECS; cad++)
        if (fGroups[cad] != NULL)
            findOutputs(fGroups[cad]);
    for (int i = 0; i < fOutputCount; i++)
        enableOutput(fGroups[fOutputs[i].cad], &fOutputs[i]);
    publishOutputs();
    for (int cad = 0; cad < HDA_MAX_CODECS; cad++)
        if (fGroups[cad] != NULL)
            findInputs(fGroups[cad]);
    for (int i = 0; i < fInputCount; i++)
        enableInput(fGroups[fInputs[i].cad], &fInputs[i]);
    publishInputs();

    /* A display's codec (only digital outputs): named as its display is,
       from the ELD the display driver gives the pin, as HDMI otherwise. */
    char name[20] = "HDMI";
    bool display = fOutputCount > 0;
    for (int i = 0; i < fOutputCount; i++)
        if (fOutputs[i].device != HDA_DEVICE_DIGITAL_OUT)
            display = false;
    if (display) {
        uint32_t b4 = 0;
        if (verb(fOutputs[0].cad, fOutputs[0].pin, HDA_VERB_GET_ELD, 4, &b4) && (b4 & 0x80000000)) {
            unsigned length = b4 & 0x1f, n = 0;
            for (unsigned k = 0; k < length && n + 1 < sizeof(name); k++) {
                uint32_t c = 0;
                if (!verb(fOutputs[0].cad, fOutputs[0].pin, HDA_VERB_GET_ELD, 20 + k, &c) ||
                    !(c & 0x80000000))
                    break;
                name[n++] = (char)(c & 0xff);
            }
            if (n > 0)
                name[n] = 0;
        }
        LOG("a display's audio: \"%s\"", name);
    }
    fDisplay = display;
    setDeviceName(display ? name : "High Definition Audio");
    setDeviceShortName(display ? "HDMI" : "HDA");
    setManufacturerName("Intel High Definition Audio");
    setDeviceTransportType(display ? kIOAudioDeviceTransportTypeHdmi : kIOAudioDeviceTransportTypeBuiltIn);
    if (fOutputCount == 0 || HDA_GCAP_OSS(fCaps) == 0)
        return true;            /* nothing to play to */
    if (!setUpInterrupts()) {
        LOG("no interrupt for the streams");
        return true;
    }
    fEngine = new MinkarHDAEngine;
    /* The first output, and the first input when the controller has an
       input stream: one engine, so they share a clock. */
    int input = fInputCount > 0 && HDA_GCAP_ISS(fCaps) > 0 ? 0 : -1;
    if (fEngine == NULL || !fEngine->initWithController(this, 0, 0, input)) {
        OSSafeReleaseNULL(fEngine);
        return true;
    }
    if (activateAudioEngine(fEngine) != kIOReturnSuccess)
        LOG("the output's engine does not start");
    fEngine->release();     /* the device holds it */
    return true;
}

void
MinkarHDA::stop(IOService *provider)
{
    if (fRegs != NULL)
        write32(HDA_INTCTL, 0);
    if (fInterruptSource != NULL) {
        fInterruptSource->disable();
        if (getWorkLoop() != NULL)
            getWorkLoop()->removeEventSource(fInterruptSource);
        OSSafeReleaseNULL(fInterruptSource);
    }
    fEngine = NULL;
    super::stop(provider);
    stopRings();
    if (fRegs != NULL)
        write32(HDA_GCTL, read32(HDA_GCTL) & ~HDA_GCTL_CRST);
}

void
MinkarHDA::free()
{
    for (int cad = 0; cad < HDA_MAX_CODECS; cad++)
        if (fGroups[cad] != NULL) {
            IOFree(fGroups[cad], sizeof(*fGroups[cad]));
            fGroups[cad] = NULL;
        }
    OSSafeReleaseNULL(fRingMem);
    OSSafeReleaseNULL(fMap);
    OSSafeReleaseNULL(fDesc);
    OSSafeReleaseNULL(fPCI);
    if (fCommandLock != NULL) {
        IOLockFree(fCommandLock);
        fCommandLock = NULL;
    }
    super::free();
}

/*
 * A display's audio plays for the first time: the display driver of the
 * same graphics card (PCI function 0 of this device) may have kept the
 * link as the firmware lit it (DVI, no audio) and makes it HDMI now
 * ("MinkarHDMIAudioStart"). Once; a driver without the function ignores it.
 */
void
MinkarHDA::tellDisplayAudioStarts()
{
    if (!fDisplay || fDisplayTold || fPCI == NULL)
        return;
    fDisplayTold = true;
    LOG("a display's audio starts");
    OSIterator *it = IOService::getMatchingServices(IOService::serviceMatching("IOFramebuffer"));
    if (it == NULL)
        return;
    const OSSymbol *fn = OSSymbol::withCString("MinkarHDMIAudioStart");
    while (OSObject *o = it->getNextObject()) {
        IOService *fb = OSDynamicCast(IOService, o);
        IOPCIDevice *pci = fb != NULL ? OSDynamicCast(IOPCIDevice, fb->getProvider()) : NULL;
        if (pci == NULL || pci->getBusNumber() != fPCI->getBusNumber() ||
            pci->getDeviceNumber() != fPCI->getDeviceNumber())
            continue;
        if (fn != NULL) {
            IOReturn r = fb->callPlatformFunction(fn, false, NULL, NULL, NULL, NULL);
            LOG("a display's audio starts: told %s (0x%x)", fb->getName(), r);
        }
    }
    OSSafeReleaseNULL(fn);
    it->release();
}
