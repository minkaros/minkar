# The commands of /usr/bin, from ravynOS.
# Modifications Copyright (c) 2026 The Minkar contributors

MK_TESTS = no
# Optimised: the programs were built without any -O (the top Makefile's
# CFLAGS kept sys.mk's -O2 away).
CFLAGS = -O2 --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
        -Wno-nullability-completeness
LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
        -fuse-ld=${LD}
.export CFLAGS LDFLAGS MK_TESTS

# Independent programs: built in parallel.
SUBDIR_PARALLEL =
# BIND links the OpenSSL that is staged there.
SUBDIR_DEPEND_bind =	openssl
# git links libcurl and includes its headers, which curl installs.
SUBDIR_DEPEND_git =	curl
# Ruby's openssl extension links the OpenSSL installed in the SDK.
SUBDIR_DEPEND_ruby =	openssl
SUBDIR_DEPEND_python =	openssl
# CUPS (libcups) uses OpenSSL for TLS.
SUBDIR_DEPEND_cups =	openssl
# Tk is configured against Tcl 8.6's tclConfig.sh, in the SDK's Tcl.framework.
SUBDIR_DEPEND_tk =	tcl8.6
# The longest first: with SUBDIR_PARALLEL, bmake starts them in this order
# as job slots free up, so they no longer start minutes after the stage
# opens, behind the small programs (ruby, perl and python also build a
# copy of themselves for the build host). openssl first: ruby, python,
# bind and cups wait for it. ksh builds in BSD/Makefile, alongside lib.
SUBDIR = openssl ruby perl python heimdal llvm-tools zsh btop bind vim tcl8.6 tcl tk rsync curl git cups
SUBDIR += apply basename chroot cut dirname env false find getopt grep
SUBDIR += head killall login make patch pfetch printf sed sw_vers
SUBDIR += tail tee time touch true uname users whereis which xargs yes
SUBDIR += dscacheutil id
SUBDIR += cmp du gzip logger mktemp seq stat tr uniq uptime w wc
SUBDIR += awk less sort tar who
SUBDIR += diff nc netstat
SUBDIR += fetch file su top sudo
SUBDIR += defaults plutil ditto syslog notifyutil pbcopy pbpaste log afplay lsappinfo mdls mdfind mdutil osascript say opendiff
SUBDIR += printenv hexdump paste nohup xinstall
SUBDIR += m4 cpio bc
SUBDIR += rev column comm join fold fmt split csplit tsort nl expand unexpand tty ncal getconf locale
SUBDIR += mandoc man
SUBDIR += jot lam rs col colrm look logname mkfifo renice nice lockf cksum bintrans what vis unvis xattr chflags units locate iconv \
	calendar pr sdiff diff3 script whois ul mesg wall write banner compress \
	gencat cap_mkdb last indent ctags timeout passwd \
	uuidgen asa c99 finger newgrp pagesize unzip zip at \
	ipcs ipcrm htop builtin xxd nano bash chpass shlock mail lex telnet quota \
	ftp rlogin arch vm_stat caffeinate open lsbom talk localedef csrutil hdiutil leaks sample fs_usage pmset

.include <bsd.subdir.mk>
