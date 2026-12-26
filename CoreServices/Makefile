# ------------------------------------------------------------------------
#  MINKAR BUILD SYSTEM - CoreServices
# ------------------------------------------------------------------------
#
# The window server is built in PrivateFrameworks/SkyLight (WindowServer
# plan); WindowServer/Demo is its demo client. The keymap (WSKeymap and
# libxkbcommon) lives in PrivateFrameworks/SkyLight/Keymap.
#
# FIXME: DMIHelper still uses the old build rules and is not built yet.

# directoryd's static libraries (BSD/lib, whose stage comes after this
# one): built first.
SUBDIR = ../BSD/lib/libbsdcompat ../BSD/lib/libpw \
	../PrivateFrameworks/SkyLight/Keymap/libxkbcommon .WAIT WindowServer/Demo
# The window server and its test client (SkyLight.framework is built
# in the Frameworks stage, and pixman, its compositor's library, with
# Carbon there).
SUBDIR += .WAIT ../PrivateFrameworks/SkyLight/Server \
	../PrivateFrameworks/SkyLight/Tests ../PrivateFrameworks/SkyLight/Tests/eventtap ../PrivateFrameworks/SkyLight/Tests/cgwindow \
	../PrivateFrameworks/SkyLight/Tools/wsctl
# LaunchServices' session daemon (LaunchServices.framework is built in the
# Frameworks stage).
SUBDIR += launchservicesd launchservicesd/tests
# Services' tests (AppKit and launchservicesd).
SUBDIR += ../Frameworks/AppKit/tests/services
# IOUSBLib, the USB plug-in apps load (IOUSBFamily's kext names it; CoreFoundation
# and IOKit.framework are built by then).
SUBDIR += ../Kernel/Extensions/IOUSBFamily/IOUSBLib
# The USB printer class driver CUPS's usb backend loads.
SUBDIR += USBGenericPrintingClass
# The minimal loginwindow, the session's owner (WindowServer plan, 10.3).
SUBDIR += loginwindow
# The login window app loginwindow runs (M5).
SUBDIR += loginwindow/LoginWindow
# The IOSurface registry (roadmap step 4).
SUBDIR += iosurfaced ../Frameworks/IOSurface/tests
# The provisioning profile service MinkarCodeIntegrity asks
# (Docs/ProvisioningProfiles.md).
SUBDIR += profilecheckd
# The broker of accessibility between processes, its tool and its tests
# (Docs/Atlas.md, "Accessibility between processes").
SUBDIR += accessibilityd keychaind
# The pasteboard server (Phase 4).
SUBDIR += pboard pboard/tests
SUBDIR += audiod
# The MIDI server (AU8).
SUBDIR += midiserver
# The notification center's session service (Atlas.md, 5.6, N0).
SUBDIR += notificationd
SUBDIR += distnoted
# os_log's messages kept (Phase 3).
SUBDIR += logd
# The file system's events for FSEvents (Atlas.md, K0).
SUBDIR += fseventsd
# Users and groups for sandboxed processes (libinfo's directory module).
SUBDIR += directoryd
# Users' own folders under /var/folders (confstr's user directories).
SUBDIR += dirhelper
# The system's font cache, written at boot for sandboxed processes.
SUBDIR += fontcache
# The window that asks before an application becomes the default for web
# links or web pages (launchservicesd/DefaultAppRequest.h).
SUBDIR += launchservicesd/DefaultAppAgent
SUBDIR += accessibilityd/AccessibilityAgent
# Whether apps may notify and record, and the window that asks (ADR 0010).
SUBDIR += permissionsd permissionsd/PermissionAgent
# The desktop session apps loginwindow starts (Phase 5): the Dock and
# the desktop (Atlas.md, D1), Files, the file manager (K1), and the Menu Extras
# (Atlas.md, MB1).
SUBDIR += Dock Files ForceQuit AuthorizationAgent KeychainAgent Installer Setup SystemUIServer SystemUIServer/MenuExtras/Clock SystemUIServer/MenuExtras/Volume SystemUIServer/MenuExtras/TextInput \
	SystemUIServer/MenuExtras/Displays SystemUIServer/MenuExtras/Network
# Text Editor (opens plain text through LaunchServices).
SUBDIR += TextEditor
# System Monitor (Atlas.md, A3).
SUBDIR += SystemMonitor
# Logs (Atlas.md, A4).
SUBDIR += Logs
# Calculator (Atlas.md, A9).
SUBDIR += Calculator
# System Information (Atlas.md, A8).
SUBDIR += SystemInformation
# Image Viewer (Atlas.md, A6a).
SUBDIR += ImageViewer
# Archive Manager (Atlas.md, A10).
SUBDIR += ArchiveManager
# Screenshot (Atlas.md, A5).
SUBDIR += Screenshot
# Document Viewer (Atlas.md, A6b).
SUBDIR += DocumentViewer
# Disks (Atlas.md, A7).
SUBDIR += Disks
# Terminal (Atlas.md, A1), with libvterm built in.
SUBDIR += Terminal
# System Preferences and its panes (Phase 5, item 6).
SUBDIR += SystemPreferences SystemPreferences/Panes/General SystemPreferences/Panes/Displays SystemPreferences/Panes/Dock \
	SystemPreferences/Panes/DateTime SystemPreferences/Panes/Keyboard SystemPreferences/Panes/Mouse SystemPreferences/Panes/Sound SystemPreferences/Panes/Printers \
	SystemPreferences/Panes/Network SystemPreferences/Panes/Notifications SystemPreferences/Panes/Users \
	SystemPreferences/Panes/Applications
# The code integrity policy's test program (it needs IOKit).
SUBDIR += ../Kernel/Extensions/MinkarCodeIntegrity/tests
# IOHIDSystem's event queue reader, for the input tests (it needs IOKit).
SUBDIR += ../Kernel/Extensions/IOHIDFamily/tests/hidevents
# The AMD GPU driver's user client from a program (G2; it needs IOKit).
SUBDIR += ../Kernel/Extensions/MinkarDRM/tests/gputest
# Darwin 25's Mach IPC hardening, from a platform binary (minkar-tests
# image/mach-hardening.sh; it needs IOKit and SystemConfiguration).
SUBDIR += ../Kernel/tests/mach-hardening

.include <bsd.subdir.mk>
