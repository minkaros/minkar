# System launchd jobs: /System/Library/LaunchDaemons (architecture plan,
# Phase 2). launchctl reads these XML property lists at boot.
# org.minkar.WindowServer.plist (the window server) and
# org.minkar.loginwindow.plist (the session) start at boot and take the
# screen from the text console; the -textconsole boot argument keeps it.
# org.minkar.dynamic_pager.plist sets the swap files' prefix once at boot:
# Darwin 25's kernel defaults to /System/Volumes/VM, which Minkar's single
# volume does not have, so the compressor could not swap.

SUBDIR =

SYSDAEMONS =	com.apple.configd.plist com.apple.mDNSResponder.plist com.apple.notifyd.plist \
		com.apple.syslogd.plist com.apple.aslmanager.plist com.apple.auditd.plist \
		com.openssh.sshd.plist \
		org.minkar.dhcpclient.plist org.minkar.kextstart.plist org.minkar.dynamic_pager.plist \
		org.minkar.getty.console.plist com.vix.cron.plist org.minkar.atrun.plist \
		org.minkar.newsyslog.plist org.minkar.ntalkd.plist \
		org.minkar.coreservices.launchservicesd.plist \
		org.minkar.WindowServer.plist \
		org.minkar.loginwindow.plist org.minkar.iosurfaced.plist org.minkar.pboard.plist \
		org.minkar.logd.plist org.minkar.fseventsd.plist org.minkar.directoryd.plist \
		org.minkar.dirhelper.plist org.minkar.fontcache.plist org.minkar.audiod.plist org.minkar.midiserver.plist \
		org.minkar.notificationd.plist org.minkar.distnoted.plist \
		org.minkar.profilecheckd.plist
DIR =		${SYSROOT_DIR}/System/Library/LaunchDaemons

all: install-daemons

install-daemons: .PHONY
	mkdir -p ${DIR}
.for d in ${SYSDAEMONS}
	python3 -c 'import plistlib, sys; plistlib.load(open(sys.argv[1], "rb"))' ${.CURDIR}/${d}
	install -C -o 0 -g 0 -m 0644 ${.CURDIR}/${d} ${DIR}/
.endfor

.include <bsd.prog.mk>
