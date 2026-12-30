//go:build !linux && !darwin

package main

func platformInit()    {}
func protectOn() error { return nil }
func protectOff()      {}
