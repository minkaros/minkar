/*-
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * <launch.h>: the public interface between programs and launchd.
 *
 * launch_msg() sends a request to launchd and returns its answer. Requests
 * and answers are trees of launch_data_t values (dictionaries, arrays,
 * strings, numbers, file descriptors, Mach ports, errors). A request is
 * either a string naming a command (LAUNCH_KEY_CHECKIN, ...) or a
 * dictionary with one entry whose key names the command and whose value is
 * its argument (LAUNCH_KEY_SUBMITJOB, LAUNCH_KEY_STARTJOB, ...).
 *
 * The LAUNCH_JOBKEY_* strings are the keys of a job's property list, as
 * launchd.plist(5) describes them; launchd compares them without regard to
 * case. The launch_data_* interface is kept for the programs that still use
 * it; new code takes its sockets with launch_activate_socket().
 */

#ifndef _MINKAR_LAUNCH_H_
#define _MINKAR_LAUNCH_H_

#include <sys/cdefs.h>
/* <mach/mach.h>, not only <mach/port.h>: programs that include
 * <xpc/xpc.h> (which includes this header) use Mach calls without
 * including it themselves. */
#include <mach/mach.h>
#include <stdbool.h>
#include <stddef.h>

__BEGIN_DECLS

/* Commands: sent as a string, or as the key of a one-entry dictionary. */
#define LAUNCH_KEY_SUBMITJOB			"SubmitJob"
#define LAUNCH_KEY_REMOVEJOB			"RemoveJob"
#define LAUNCH_KEY_STARTJOB			"StartJob"
#define LAUNCH_KEY_STOPJOB			"StopJob"
#define LAUNCH_KEY_GETJOB			"GetJob"
#define LAUNCH_KEY_GETJOBS			"GetJobs"
#define LAUNCH_KEY_CHECKIN			"CheckIn"

/* Keys of a job's property list (launchd.plist(5)). */
#define LAUNCH_JOBKEY_LABEL			"Label"
#define LAUNCH_JOBKEY_DISABLED			"Disabled"
#define LAUNCH_JOBKEY_USERNAME			"UserName"
#define LAUNCH_JOBKEY_GROUPNAME			"GroupName"
#define LAUNCH_JOBKEY_TIMEOUT			"TimeOut"
#define LAUNCH_JOBKEY_EXITTIMEOUT		"ExitTimeOut"
#define LAUNCH_JOBKEY_INITGROUPS		"InitGroups"
#define LAUNCH_JOBKEY_SOCKETS			"Sockets"
#define LAUNCH_JOBKEY_MACHSERVICES		"MachServices"
#define LAUNCH_JOBKEY_INETDCOMPATIBILITY	"inetdCompatibility"
#define LAUNCH_JOBKEY_ENABLEGLOBBING		"EnableGlobbing"
#define LAUNCH_JOBKEY_PROGRAMARGUMENTS		"ProgramArguments"
#define LAUNCH_JOBKEY_PROGRAM			"Program"
#define LAUNCH_JOBKEY_ONDEMAND			"OnDemand"
#define LAUNCH_JOBKEY_KEEPALIVE			"KeepAlive"
#define LAUNCH_JOBKEY_LIMITLOADTOHOSTS		"LimitLoadToHosts"
#define LAUNCH_JOBKEY_LIMITLOADFROMHOSTS	"LimitLoadFromHosts"
#define LAUNCH_JOBKEY_LIMITLOADTOSESSIONTYPE	"LimitLoadToSessionType"
#define LAUNCH_JOBKEY_LIMITLOADTOHARDWARE	"LimitLoadToHardware"
#define LAUNCH_JOBKEY_LIMITLOADFROMHARDWARE	"LimitLoadFromHardware"
#define LAUNCH_JOBKEY_RUNATLOAD			"RunAtLoad"
#define LAUNCH_JOBKEY_ROOTDIRECTORY		"RootDirectory"
#define LAUNCH_JOBKEY_WORKINGDIRECTORY		"WorkingDirectory"
#define LAUNCH_JOBKEY_ENVIRONMENTVARIABLES	"EnvironmentVariables"
#define LAUNCH_JOBKEY_USERENVIRONMENTVARIABLES	"UserEnvironmentVariables"
#define LAUNCH_JOBKEY_UMASK			"Umask"
#define LAUNCH_JOBKEY_NICE			"Nice"
#define LAUNCH_JOBKEY_HOPEFULLYEXITSLAST	"HopefullyExitsLast"
#define LAUNCH_JOBKEY_LOWPRIORITYIO		"LowPriorityIO"
#define LAUNCH_JOBKEY_SESSIONCREATE		"SessionCreate"
#define LAUNCH_JOBKEY_STARTONMOUNT		"StartOnMount"
#define LAUNCH_JOBKEY_SOFTRESOURCELIMITS	"SoftResourceLimits"
#define LAUNCH_JOBKEY_HARDRESOURCELIMITS	"HardResourceLimits"
#define LAUNCH_JOBKEY_STANDARDINPATH		"StandardInPath"
#define LAUNCH_JOBKEY_STANDARDOUTPATH		"StandardOutPath"
#define LAUNCH_JOBKEY_STANDARDERRORPATH		"StandardErrorPath"
#define LAUNCH_JOBKEY_DEBUG			"Debug"
#define LAUNCH_JOBKEY_WAITFORDEBUGGER		"WaitForDebugger"
#define LAUNCH_JOBKEY_QUEUEDIRECTORIES		"QueueDirectories"
#define LAUNCH_JOBKEY_WATCHPATHS		"WatchPaths"
#define LAUNCH_JOBKEY_STARTINTERVAL		"StartInterval"
#define LAUNCH_JOBKEY_STARTCALENDARINTERVAL	"StartCalendarInterval"
#define LAUNCH_JOBKEY_THROTTLEINTERVAL		"ThrottleInterval"
#define LAUNCH_JOBKEY_LAUNCHONLYONCE		"LaunchOnlyOnce"
#define LAUNCH_JOBKEY_ABANDONPROCESSGROUP	"AbandonProcessGroup"
#define LAUNCH_JOBKEY_IGNOREPROCESSGROUPATSHUTDOWN "IgnoreProcessGroupAtShutdown"
#define LAUNCH_JOBKEY_ENABLETRANSACTIONS	"EnableTransactions"
#define LAUNCH_JOBKEY_CFBUNDLEIDENTIFIER	"CFBundleIdentifier"
#define LAUNCH_JOBKEY_PROCESSTYPE		"ProcessType"
#define LAUNCH_JOBKEY_LAUNCHEVENTS		"LaunchEvents"
#define LAUNCH_JOBKEY_POLICIES			"Policies"

/* Keys launchd adds to the description of a job it returns. */
#define LAUNCH_JOBKEY_LASTEXITSTATUS		"LastExitStatus"
#define LAUNCH_JOBKEY_PID			"PID"

/* Keys of the Disabled dictionary: the job is disabled on a machine whose
 * hw.machine or hw.model is the value. */
#define LAUNCH_JOBKEY_DISABLED_MACHINETYPE	"MachineType"
#define LAUNCH_JOBKEY_DISABLED_MODELNAME	"ModelName"

/* Values of ProcessType. */
#define LAUNCH_KEY_PROCESSTYPE_APP		"App"
#define LAUNCH_KEY_PROCESSTYPE_STANDARD		"Standard"
#define LAUNCH_KEY_PROCESSTYPE_BACKGROUND	"Background"
#define LAUNCH_KEY_PROCESSTYPE_INTERACTIVE	"Interactive"
#define LAUNCH_KEY_PROCESSTYPE_ADAPTIVE		"Adaptive"

/* Keys of the Policies dictionary. */
#define LAUNCH_JOBPOLICY_DENYCREATINGOTHERJOBS	"DenyCreatingOtherJobs"

/* Keys of the inetdCompatibility dictionary. */
#define LAUNCH_JOBINETDCOMPATIBILITY_WAIT	"Wait"

/* Keys of the dictionary of one of the MachServices. */
#define LAUNCH_JOBKEY_MACH_RESETATCLOSE		"ResetAtClose"
#define LAUNCH_JOBKEY_MACH_HIDEUNTILCHECKIN	"HideUntilCheckIn"
#define LAUNCH_JOBKEY_MACH_DRAINMESSAGESONCRASH	"DrainMessagesOnCrash"

/* Keys of the KeepAlive dictionary. */
#define LAUNCH_JOBKEY_KEEPALIVE_SUCCESSFULEXIT	"SuccessfulExit"
#define LAUNCH_JOBKEY_KEEPALIVE_NETWORKSTATE	"NetworkState"
#define LAUNCH_JOBKEY_KEEPALIVE_PATHSTATE	"PathState"
#define LAUNCH_JOBKEY_KEEPALIVE_OTHERJOBACTIVE	"OtherJobActive"
#define LAUNCH_JOBKEY_KEEPALIVE_OTHERJOBENABLED	"OtherJobEnabled"
#define LAUNCH_JOBKEY_KEEPALIVE_AFTERINITIALDEMAND "AfterInitialDemand"
#define LAUNCH_JOBKEY_KEEPALIVE_CRASHED		"Crashed"

/* Keys of a StartCalendarInterval dictionary. */
#define LAUNCH_JOBKEY_CAL_MINUTE		"Minute"
#define LAUNCH_JOBKEY_CAL_HOUR			"Hour"
#define LAUNCH_JOBKEY_CAL_DAY			"Day"
#define LAUNCH_JOBKEY_CAL_WEEKDAY		"Weekday"
#define LAUNCH_JOBKEY_CAL_MONTH			"Month"

/* Keys of the SoftResourceLimits and HardResourceLimits dictionaries. */
#define LAUNCH_JOBKEY_RESOURCELIMIT_CORE	"Core"
#define LAUNCH_JOBKEY_RESOURCELIMIT_CPU		"CPU"
#define LAUNCH_JOBKEY_RESOURCELIMIT_DATA	"Data"
#define LAUNCH_JOBKEY_RESOURCELIMIT_FSIZE	"FileSize"
#define LAUNCH_JOBKEY_RESOURCELIMIT_MEMLOCK	"MemoryLock"
#define LAUNCH_JOBKEY_RESOURCELIMIT_NOFILE	"NumberOfFiles"
#define LAUNCH_JOBKEY_RESOURCELIMIT_NPROC	"NumberOfProcesses"
#define LAUNCH_JOBKEY_RESOURCELIMIT_RSS		"ResidentSetSize"
#define LAUNCH_JOBKEY_RESOURCELIMIT_STACK	"Stack"

/* Keys of the dictionary that describes one socket of Sockets. */
#define LAUNCH_JOBSOCKETKEY_TYPE		"SockType"
#define LAUNCH_JOBSOCKETKEY_PASSIVE		"SockPassive"
#define LAUNCH_JOBSOCKETKEY_BONJOUR		"Bonjour"
#define LAUNCH_JOBSOCKETKEY_SECUREWITHKEY	"SecureSocketWithKey"
#define LAUNCH_JOBSOCKETKEY_PATHNAME		"SockPathName"
#define LAUNCH_JOBSOCKETKEY_PATHMODE		"SockPathMode"
#define LAUNCH_JOBSOCKETKEY_NODENAME		"SockNodeName"
#define LAUNCH_JOBSOCKETKEY_SERVICENAME		"SockServiceName"
#define LAUNCH_JOBSOCKETKEY_FAMILY		"SockFamily"
#define LAUNCH_JOBSOCKETKEY_PROTOCOL		"SockProtocol"
#define LAUNCH_JOBSOCKETKEY_MULTICASTGROUP	"MulticastGroup"

/*
 * A launch_data_t is one value of a request or an answer. Its type is
 * carried between processes as a number, so these values are fixed.
 */
typedef struct _launch_data *launch_data_t;

typedef enum {
	LAUNCH_DATA_DICTIONARY = 1,
	LAUNCH_DATA_ARRAY = 2,
	LAUNCH_DATA_FD = 3,
	LAUNCH_DATA_INTEGER = 4,
	LAUNCH_DATA_REAL = 5,
	LAUNCH_DATA_BOOL = 6,
	LAUNCH_DATA_STRING = 7,
	LAUNCH_DATA_OPAQUE = 8,
	LAUNCH_DATA_ERRNO = 9,
	LAUNCH_DATA_MACHPORT = 10
} launch_data_type_t;

/* Creating, copying and freeing values; a container frees what it holds. */
launch_data_t launch_data_alloc(launch_data_type_t type);
launch_data_t launch_data_copy(launch_data_t value);
launch_data_type_t launch_data_get_type(launch_data_t value);
void launch_data_free(launch_data_t value);

/* Dictionaries: keys are strings, looked up without regard to case. */
bool launch_data_dict_insert(launch_data_t dict, launch_data_t value,
    const char *key);
launch_data_t launch_data_dict_lookup(launch_data_t dict, const char *key);
bool launch_data_dict_remove(launch_data_t dict, const char *key);
void launch_data_dict_iterate(launch_data_t dict,
    void (*callback)(launch_data_t value, const char *key, void *context),
    void *context);
size_t launch_data_dict_get_count(launch_data_t dict);

/* Arrays. */
bool launch_data_array_set_index(launch_data_t array, launch_data_t value,
    size_t index);
launch_data_t launch_data_array_get_index(launch_data_t array, size_t index);
size_t launch_data_array_get_count(launch_data_t array);

/* Scalars: new values. */
launch_data_t launch_data_new_fd(int fd);
launch_data_t launch_data_new_machport(mach_port_t port);
launch_data_t launch_data_new_integer(long long number);
launch_data_t launch_data_new_bool(bool value);
launch_data_t launch_data_new_real(double number);
launch_data_t launch_data_new_string(const char *string);
launch_data_t launch_data_new_opaque(const void *bytes, size_t size);

/* Scalars: changing a value of the same type. */
bool launch_data_set_fd(launch_data_t value, int fd);
bool launch_data_set_integer(launch_data_t value, long long number);
bool launch_data_set_bool(launch_data_t value, bool b);
bool launch_data_set_real(launch_data_t value, double number);
bool launch_data_set_string(launch_data_t value, const char *string);
bool launch_data_set_opaque(launch_data_t value, const void *bytes,
    size_t size);

/* Scalars: reading. */
int launch_data_get_fd(launch_data_t value);
mach_port_t launch_data_get_machport(launch_data_t value);
long long launch_data_get_integer(launch_data_t value);
bool launch_data_get_bool(launch_data_t value);
double launch_data_get_real(launch_data_t value);
const char *launch_data_get_string(launch_data_t value);
void *launch_data_get_opaque(launch_data_t value);
size_t launch_data_get_opaque_size(launch_data_t value);
int launch_data_get_errno(launch_data_t value);

/*
 * Sends a request to launchd and returns its answer, which the caller
 * frees, or NULL with errno set when there is no answer. An answer of type
 * LAUNCH_DATA_ERRNO carries the command's result (0 on success).
 */
launch_data_t launch_msg(launch_data_t request);

/*
 * Gives a job the file descriptors of the socket called name in the
 * Sockets dictionary of its property list. On success it returns 0 and
 * sets *fds to an array of *count descriptors, which the caller frees.
 * Otherwise it returns an errno value (ENOENT: no such socket; EALREADY:
 * already handed out; ESRCH: the caller is not a launchd job) and sets *fds
 * to NULL and *count to 0.
 */
int launch_activate_socket(const char *name, int **fds, size_t *count);

__END_DECLS

#endif /* _MINKAR_LAUNCH_H_ */
