//go:build windows

package web

import (
	"os"
	"os/exec"
)

func prepareDetachedProcess(cmd *exec.Cmd) {}

func terminateProcess(process *os.Process) error {
	if process == nil {
		return nil
	}
	return process.Kill()
}
