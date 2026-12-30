//go:build darwin && cgo

package main

/*
#include <stdlib.h>
#include <string.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <sys/socket.h>

static int darwin_if_bytes(const char *ifname, unsigned long long *ibytes, unsigned long long *obytes) {
	struct ifaddrs *ifap = NULL;
	if (getifaddrs(&ifap) != 0 || !ifap) {
		return 0;
	}
	int found = 0;
	for (struct ifaddrs *ifa = ifap; ifa != NULL; ifa = ifa->ifa_next) {
		if (!ifa->ifa_name || !ifa->ifa_addr || !ifa->ifa_data) {
			continue;
		}
		if (ifa->ifa_addr->sa_family == AF_LINK && strcmp(ifa->ifa_name, ifname) == 0) {
			struct if_data *ifd = (struct if_data *)ifa->ifa_data;
			*ibytes = (unsigned long long)ifd->ifi_ibytes;
			*obytes = (unsigned long long)ifd->ifi_obytes;
			found = 1;
			break;
		}
	}
	freeifaddrs(ifap);
	return found;
}
*/
import "C"

import (
	"os/exec"
	"sync"
	"unsafe"
)

func hideWindow(*exec.Cmd) {}

var (
	tunStatMu      sync.Mutex
	tunStatName    string
	tunLastTxRaw   uint64
	tunLastRxRaw   uint64
	tunWrapTx      uint64
	tunWrapRx      uint64
)

// tunCounters returns the byte counters for the active Darwin/iOS utun using
// public iPhoneOS/macOS SDK headers (<ifaddrs.h> + <net/if.h>), tracking 32-bit
// if_data rollover so totals stay accurate past 4 GiB.
func tunCounters() (tx, rx uint64, ok bool) {
	cname := C.CString(tunName)
	defer C.free(unsafe.Pointer(cname))

	var ib, ob C.ulonglong
	if C.darwin_if_bytes(cname, &ib, &ob) == 0 {
		return 0, 0, false
	}
	rawTx, rawRx := uint64(ob), uint64(ib)

	tunStatMu.Lock()
	defer tunStatMu.Unlock()
	if tunStatName != tunName {
		tunStatName = tunName
		tunLastTxRaw, tunLastRxRaw = rawTx, rawRx
		tunWrapTx, tunWrapRx = 0, 0
	} else {
		if rawTx < tunLastTxRaw {
			tunWrapTx += 1 << 32
		}
		if rawRx < tunLastRxRaw {
			tunWrapRx += 1 << 32
		}
		tunLastTxRaw, tunLastRxRaw = rawTx, rawRx
	}
	// On the TUN side, outbound packets sent into utun are apps' transmit bytes.
	return tunWrapTx + rawTx, tunWrapRx + rawRx, true
}
