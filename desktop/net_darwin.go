//go:build darwin

package main

import (
	"fmt"
	"net"
)

func defaultTunName() string { return "utun9" }

// refreshTunName picks the first free utunN in [utun9..utun31] so we never
// collide with iOS/macOS system utun interfaces (utun0..utun8).
func refreshTunName() {
	used := map[string]bool{}
	if list, err := net.Interfaces(); err == nil {
		for _, iface := range list {
			used[iface.Name] = true
		}
	}
	for idx := 9; idx <= 31; idx++ {
		name := fmt.Sprintf("utun%d", idx)
		if !used[name] {
			tunName = name
			return
		}
	}
	tunName = "utun9"
}
