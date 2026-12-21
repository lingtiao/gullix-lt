package tun

import (
	"errors"
	"io"
	"os"
	"sync"
)

// packetSocketDevice adapts one end of an AF_UNIX SOCK_DGRAM socketpair to the
// Device interface. Datagram boundaries are preserved; the bridge uses a
// 65535-byte read buffer, matching the maximum IP packet size.
type packetSocketDevice struct {
	file *os.File
	name string
	once sync.Once
}

func newPacketSocketDevice(file *os.File, name string) *packetSocketDevice {
	return &packetSocketDevice{file: file, name: name}
}

func (d *packetSocketDevice) Read(p []byte) (int, error) {
	if len(p) == 0 {
		return 0, errors.New("empty packet buffer")
	}
	n, err := d.file.Read(p)
	if err != nil {
		return n, err
	}
	return n, nil
}

func (d *packetSocketDevice) Write(p []byte) (int, error) {
	if len(p) == 0 {
		return 0, errors.New("empty packet")
	}
	n, err := d.file.Write(p)
	if err != nil {
		return n, err
	}
	if n != len(p) {
		return n, io.ErrShortWrite
	}
	return n, nil
}

func (d *packetSocketDevice) Close() error {
	var err error
	d.once.Do(func() {
		err = d.file.Close()
	})
	return err
}

func (d *packetSocketDevice) Name() string { return d.name }
