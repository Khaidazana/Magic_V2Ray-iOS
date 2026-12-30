//go:build darwin

package main

import (
	"fmt"
	"net"
	"unsafe"

	"golang.org/x/sys/unix"
)

type darwinIfAliasReq4 struct {
	Name    [unix.IFNAMSIZ]byte
	Addr    unix.RawSockaddrInet4
	Dstaddr unix.RawSockaddrInet4
	Mask    unix.RawSockaddrInet4
}

// loopbackAliases are the 127.17.1.x endpoints Magic V2Ray's WebUI uses for
// socks-test-in (127.17.1.3) and Check HTTP / Check IP probe slots (10..17).
// Unlike Linux, Darwin/iOS lo0 only carries 127.0.0.1 until aliases are added.
var loopbackAliases = [][4]byte{
	{127, 17, 1, 3},
	{127, 17, 1, 10},
	{127, 17, 1, 11},
	{127, 17, 1, 12},
	{127, 17, 1, 13},
	{127, 17, 1, 14},
	{127, 17, 1, 15},
	{127, 17, 1, 16},
	{127, 17, 1, 17},
}

func platformInit() {
	_ = ensureLoopbackAliases()
}

func ensureLoopbackAliases() error {
	existing := map[[4]byte]bool{}
	if lo, err := net.InterfaceByName("lo0"); err == nil {
		if addrs, err := lo.Addrs(); err == nil {
			for _, a := range addrs {
				if ipn, ok := a.(*net.IPNet); ok {
					if v4 := ipn.IP.To4(); v4 != nil {
						existing[[4]byte(v4)] = true
					}
				}
			}
		}
	}
	fd, err := unix.Socket(unix.AF_INET, unix.SOCK_DGRAM, 0)
	if err != nil {
		return err
	}
	defer unix.Close(fd)

	var firstErr error
	for _, addr := range loopbackAliases {
		if existing[addr] {
			continue
		}
		req := darwinIfAliasReq4{
			Addr: unix.RawSockaddrInet4{
				Len:    unix.SizeofSockaddrInet4,
				Family: unix.AF_INET,
				Addr:   addr,
			},
			Mask: unix.RawSockaddrInet4{
				Len:    unix.SizeofSockaddrInet4,
				Family: unix.AF_INET,
				Addr:   [4]byte{255, 0, 0, 0},
			},
		}
		copy(req.Name[:], "lo0")
		_, _, errno := unix.Syscall(unix.SYS_IOCTL, uintptr(fd), uintptr(unix.SIOCAIFADDR), uintptr(unsafe.Pointer(&req)))
		if errno != 0 && errno != unix.EEXIST && firstErr == nil {
			firstErr = fmt.Errorf("lo0 alias %d.%d.%d.%d: %w", addr[0], addr[1], addr[2], addr[3], errno)
		}
	}
	return firstErr
}

func protectOn() error {
	_ = ensureLoopbackAliases()
	return nil
}

func protectOff() {}
