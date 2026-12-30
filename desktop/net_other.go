//go:build !darwin

package main

func defaultTunName() string { return "xraytun0" }
func refreshTunName()        {}
