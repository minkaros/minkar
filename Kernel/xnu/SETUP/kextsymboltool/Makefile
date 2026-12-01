export MakeInc_cmd=${SRCROOT}/makedefs/MakeInc.cmd
export MakeInc_def=${SRCROOT}/makedefs/MakeInc.def
export MakeInc_rule=${SRCROOT}/makedefs/MakeInc.rule
export MakeInc_dir=${SRCROOT}/makedefs/MakeInc.dir

include $(MakeInc_cmd)
include $(MakeInc_def)

OBJS = kextsymboltool.o

CFLAGS = -g -O0 -Wno-implicit-function-declaration -Wno-int-conversion -I$(TOOLCHAIN_SRC)/include -include bsd/stdlib.h -I$(SOURCE) -I.

WARNFLAGS = -Wall

LDFLAGS = -lstdc++
export LIBS = -L$(TOOLCHAIN_SRC)/cctools/libmacho -L$(TOOLCHAIN_SRC)/cctools/libstuff \
	-luuid -L$(TOOLCHAIN)/usr/lib -lmacho -lstuff -lbsd

kextsymboltool: $(OBJS)
	@$(LOG_HOST_LD) "$@"
	$(_v)$(HOST_CC) $(LDFLAGS) -o $@ $^ $(LIBS)
	@$(LOG_HOST_CODESIGN) "$@"
	$(_v)env CODESIGN_ALLOCATE=$(HOST_CODESIGN_ALLOCATE) $(HOST_CODESIGN) -s - $@

%.o: %.c
	@$(LOG_HOST_CC) "$@"
	$(_v)$(HOST_CC) $(WARNFLAGS) $(CFLAGS) -c -o $@ $<

do_build_setup:: kextsymboltool

include $(MakeInc_rule)
include $(MakeInc_dir)
