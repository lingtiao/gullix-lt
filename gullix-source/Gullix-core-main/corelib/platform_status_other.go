//go:build !ios

package corelib

func platformStatus() PlatformStatus { return PlatformStatus{} }
