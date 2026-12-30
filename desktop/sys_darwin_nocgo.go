//go:build darwin && !cgo

package main

import (
	"os/exec"
	"strconv"
	"strings"
)

func hideWindow(*exec.Cmd) {}

// tunCounters falls back to netstat when built without cgo on macOS.
func tunCounters() (tx, rx uint64, ok bool) {
	out, err := exec.Command("netstat", "-I", tunName, "-b", "-n").Output()
	if err != nil {
		return 0, 0, false
	}
	for _, line := range strings.Split(string(out), "\n") {
		fields := strings.Fields(line)
		if len(fields) >= 10 && fields[0] == tunName && strings.HasPrefix(fields[2], "<Link#") {
			rx, _ = strconv.ParseUint(fields[6], 10, 64)
			tx, _ = strconv.ParseUint(fields[9], 10, 64)
			return tx, rx, true
		}
	}
	return 0, 0, false
}
