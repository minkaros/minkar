/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#ifndef _MINKAR_HDA_DRIVER_H_
#define _MINKAR_HDA_DRIVER_H_

#include <IOKit/IOService.h>
#include <IOKit/IOLocks.h>
#include <IOKit/IOInterruptEventSource.h>
#include <IOKit/IOTimerEventSource.h>
#include <IOKit/audio/IOAudioDevice.h>
#include <IOKit/audio/IOAudioEngine.h>
#include <IOKit/IOBufferMemoryDescriptor.h>
#include <IOKit/pci/IOPCIDevice.h>
#include "HDA.h"

#define HDA_MAX_CODECS  15
#define HDA_MAX_WIDGETS 128
#define HDA_MAX_CONNECTIONS 32
#define HDA_MAX_PATH    6
#define HDA_MAX_OUTPUTS 8
#define HDA_MAX_INPUTS  8

/* A widget of an audio function group. */
struct HDAWidget {
    uint8_t  nid;
    uint8_t  type;                  /* HDA_WIDGET_* */
    uint32_t caps;                  /* WIDGET_CAPS */
    uint32_t pinCaps;               /* PIN_CAPS (pins) */
    uint32_t config;                /* CONFIG_DEFAULT (pins) */
    uint32_t inAmpCaps, outAmpCaps;
    uint8_t  connections[HDA_MAX_CONNECTIONS];
    uint8_t  connectionCount;
    bool     used;                  /* on an output path */
    bool     usedIn;                /* on an input path */
};

/* An output: a pin, the DAC that feeds it, and the widgets between (from
   the pin to the DAC), each with the input it takes from the next. */
struct HDAOutput {
    uint8_t cad;
    uint8_t pin, dac;
    uint8_t path[HDA_MAX_PATH];
    uint8_t pathInput[HDA_MAX_PATH];  /* connection index into path[i + 1] */
    uint8_t length;
    uint8_t device;                 /* HDA_DEVICE_* of the pin */
};

/* An input: an ADC, the pin it records, and the widgets between (from the
   ADC to the pin), each with the input it takes from the next. */
struct HDAInput {
    uint8_t cad;
    uint8_t adc, pin;
    uint8_t path[HDA_MAX_PATH];
    uint8_t pathInput[HDA_MAX_PATH];  /* connection index into path[i + 1] */
    uint8_t length;
    uint8_t device;                 /* HDA_DEVICE_* of the pin */
};

/* A codec's audio function group and its widgets. */
struct HDAAudioGroup {
    uint8_t   cad, nid;
    uint8_t   firstWidget, widgetCount;
    HDAWidget widgets[HDA_MAX_WIDGETS];
};

class MinkarHDAEngine;

/* The controller and its codecs: an audio device with an engine for its
   first analog output. */
class MinkarHDA : public IOAudioDevice {
    OSDeclareDefaultStructors(MinkarHDA);

    friend class MinkarHDAEngine;

public:
    virtual bool initHardware(IOService *provider) override;
    virtual void stop(IOService *provider) override;
    virtual void free() override;

    /* A verb to a codec and its answer; false on a timeout. */
    bool sendCommand(uint32_t command, uint32_t *response);
    bool getParameter(uint8_t cad, uint8_t nid, uint8_t param, uint32_t *value);

private:
    bool mapRegisters();
    bool resetController();
    bool startRings();
    void stopRings();
    void probeCodecs();
    void describeCodec(uint8_t cad);
    bool parseAudioGroup(uint8_t cad, uint8_t nid);
    void readConnections(HDAAudioGroup *group, HDAWidget *w);
    HDAWidget *widget(HDAAudioGroup *group, uint8_t nid);
    bool findPath(HDAAudioGroup *group, HDAOutput *out, uint8_t nid, int depth);
    void findOutputs(HDAAudioGroup *group);
    void enableOutput(HDAAudioGroup *group, const HDAOutput *out);
    void publishOutputs();
    bool findInputPath(HDAAudioGroup *group, HDAInput *in, uint8_t nid, int depth, uint32_t device);
    void findInputs(HDAAudioGroup *group);
    void enableInput(HDAAudioGroup *group, const HDAInput *in);
    void publishInputs();
    bool verb(uint8_t cad, uint8_t nid, uint32_t verb, uint32_t payload, uint32_t *response = NULL);
    bool verb4(uint8_t cad, uint8_t nid, uint32_t verb, uint32_t payload);
    bool setUpInterrupts();
    void handleInterrupt(IOInterruptEventSource *source, int count);
    static void interruptOccurred(OSObject *owner, IOInterruptEventSource *source, int count);
    HDAWidget *widgetAt(uint8_t cad, uint8_t nid);

    /* The register offset of output stream n (inputs come first). */
    uint32_t outputStream(unsigned n) { return HDA_SD_BASE + (HDA_GCAP_ISS(fCaps) + n) * HDA_SD_SIZE; }
    unsigned outputStreamIndex(unsigned n) { return HDA_GCAP_ISS(fCaps) + n; }
    /* Input stream n's: they come first. */
    uint32_t inputStream(unsigned n) { return HDA_SD_BASE + n * HDA_SD_SIZE; }
    unsigned inputStreamIndex(unsigned n) { return n; }

    uint8_t  read8(uint32_t reg)  { return *(volatile uint8_t *)(fRegs + reg); }
    uint16_t read16(uint32_t reg) { return *(volatile uint16_t *)(fRegs + reg); }
    uint32_t read32(uint32_t reg) { return *(volatile uint32_t *)(fRegs + reg); }
    void write8(uint32_t reg, uint8_t v)   { *(volatile uint8_t *)(fRegs + reg) = v; }
    void write16(uint32_t reg, uint16_t v) { *(volatile uint16_t *)(fRegs + reg) = v; }
    void write32(uint32_t reg, uint32_t v) { *(volatile uint32_t *)(fRegs + reg) = v; }

    IOPCIDevice              *fPCI;
    IOMemoryMap              *fMap;
    IOMemoryDescriptor       *fDesc;
    volatile uint8_t         *fRegs;
    uint16_t                  fCaps;
    uint16_t                  fCodecMask;       /* STATESTS after the reset */

    IOBufferMemoryDescriptor *fRingMem;         /* CORB, then RIRB */
    volatile uint32_t        *fCORB;
    volatile HDAResponse     *fRIRB;
    uint16_t                  fCORBEntries, fRIRBEntries;
    uint16_t                  fRIRBRead;        /* last RIRB entry read */
    IOLock                   *fCommandLock;

    HDAAudioGroup            *fGroups[HDA_MAX_CODECS];
    HDAOutput                 fOutputs[HDA_MAX_OUTPUTS];
    int                       fOutputCount;
    HDAInput                  fInputs[HDA_MAX_INPUTS];
    int                       fInputCount;

    IOInterruptEventSource   *fInterruptSource;
    MinkarHDAEngine          *fEngine;

    bool                      fDisplay;         /* a display's codec (HDMI, DisplayPort) */
    bool                      fDisplayTold;     /* its framebuffer told the audio plays */
    void                      tellDisplayAudioStarts();
};

/* One output stream of the controller, feeding one output's DAC, and,
   when the codec has one, an input stream from an input's ADC, each with a
   buffer the hardware runs through in a loop; both start together, so a
   frame of one is the same frame of the other. */
class MinkarHDAEngine : public IOAudioEngine {
    OSDeclareDefaultStructors(MinkarHDAEngine);

public:
    bool initWithController(MinkarHDA *controller, int output, unsigned stream, int input);
    virtual bool initHardware(IOService *provider) override;
    virtual void free() override;
    virtual IOReturn performAudioEngineStart() override;
    virtual IOReturn performAudioEngineStop() override;
    virtual UInt32 getCurrentSampleFrame() override;
    virtual UInt32 getCurrentInputSampleFrame() override;
    virtual IOReturn performFormatChange(IOAudioStream *audioStream,
        const IOAudioStreamFormat *newFormat, const IOAudioSampleRate *newSampleRate) override;

    /* The buffer wrapped (the controller's interrupt). */
    void bufferCompleted();

private:
    bool createControls();
    void createInputControls();
    static IOReturn volumeChanged(OSObject *target, IOAudioControl *control, SInt32 oldValue, SInt32 newValue);
    static IOReturn muteChanged(OSObject *target, IOAudioControl *control, SInt32 oldValue, SInt32 newValue);
    void applyOutputAmp();
    void applyInputAmp();
    static IOReturn inputGainChanged(OSObject *target, IOAudioControl *control, SInt32 oldValue, SInt32 newValue);
    void findHeadphones();
    void headphonesPlugged(bool plugged);
    static void checkJack(OSObject *owner, IOTimerEventSource *timer);
    void resetStream(uint32_t sd);
    void programStream(uint32_t sd, IOBufferMemoryDescriptor *bdl, uint8_t tag);

    MinkarHDA                *fController;
    int                       fOutput;          /* index into fOutputs */
    unsigned                  fStream;          /* output stream number */
    IOBufferMemoryDescriptor *fBuffer;          /* samples */
    IOBufferMemoryDescriptor *fBDL;             /* buffer descriptor list */
    uint32_t                  fBytesPerFrame;
    uint16_t                  fFormat;          /* SDnFMT */
    SInt32                    fVolume;          /* amplifier steps */
    bool                      fMuted;

    int                       fInput;           /* index into fInputs, or -1 */
    IOBufferMemoryDescriptor *fInBuffer;        /* recorded samples */
    IOBufferMemoryDescriptor *fInBDL;
    SInt32                    fInputGain;       /* the ADC's amplifier steps */

    /* Headphones on a jack of their own (a case's front one): the same
       sound on their DAC, and the other outputs silent while something
       is plugged in there. */
    int                       fHeadphones;      /* index into fOutputs, or -1 */
    bool                      fHeadphonesIn;
    IOTimerEventSource       *fJackTimer;
};

#endif /* _MINKAR_HDA_DRIVER_H_ */
