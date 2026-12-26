// Package hid stands in for the real one in tests: it plays a Corsair Slipstream receiver
// with a Harpoon v2 on it, the same mouse on its cable, or a K70 Core, and writes down
// everything OpenLinkHub sends them. $FAKE_HID is a folder: "devices" lists what's plugged
// in, "sent" gets what was sent, and lines written to "press" are what the device reports.
package hid

import (
	"bufio"
	"encoding/hex"
	"errors"
	"fmt"
	"os"
	"strings"
	"sync"
	"time"
)

const ProductIDAny = 0

var ErrTimeout = errors.New("timeout")

type BusType int
type DeviceInfo struct {
	Path                string
	VendorID, ProductID uint16
	SerialNbr           string
	ReleaseNbr          uint16
	MfrStr, ProductStr  string
	UsagePage, Usage    uint16
	InterfaceNbr        int
	BusType             BusType
}
type EnumFunc func(info *DeviceInfo) error
type Device struct {
	info     DeviceInfo
	mu       sync.Mutex
	answers  chan []byte
	nonblock bool
}

var (
	dir   = os.Getenv("FAKE_HID")
	kinds = map[string][]DeviceInfo{
		"receiver": {{Path: "recv1", ProductID: 0x2b00, SerialNbr: "RECV0001", InterfaceNbr: 1}, {Path: "recv2", ProductID: 0x2b00, SerialNbr: "RECV0001", InterfaceNbr: 2}},
		"mouse":    {{Path: "mouse1", ProductID: 0x2b2e, SerialNbr: "MOUSE0001", InterfaceNbr: 1}, {Path: "mouse2", ProductID: 0x2b2e, SerialNbr: "MOUSE0001", InterfaceNbr: 2}},
		"keyboard": {{Path: "kb1", ProductID: 0x1bfd, SerialNbr: "KEYB0001", InterfaceNbr: 1}, {Path: "kb2", ProductID: 0x1bfd, SerialNbr: "KEYB0001", InterfaceNbr: 2}},
		// one Vertex must leave alone
		"headset": {{Path: "hs1", ProductID: 0x2a02, SerialNbr: "HEADSET01", InterfaceNbr: 3}},
	}
	press   = map[string]chan []byte{"recv2": make(chan []byte, 99), "mouse2": make(chan []byte, 99), "kb2": make(chan []byte, 99)}
	logMu   sync.Mutex
	started sync.Once
)

func Init() error {
	started.Do(func() {
		go func() {
			for {
				f, err := os.OpenFile(dir+"/press", os.O_RDWR, 0) // (so it never sees the end)
				if err != nil {
					time.Sleep(50 * time.Millisecond)
					continue
				}
				s := bufio.NewScanner(f)
				for s.Scan() {
					p := strings.Fields(s.Text())
					if len(p) == 2 && press[p[0]] != nil {
						b, _ := hex.DecodeString(p[1])
						press[p[0]] <- b
					}
				}
				f.Close()
			}
		}()
	})
	return nil
}
func Exit() error { return nil }

func plugged() (out []DeviceInfo) {
	b, _ := os.ReadFile(dir + "/devices")
	for _, k := range strings.Fields(string(b)) {
		for _, d := range kinds[k] {
			d.VendorID, d.MfrStr, d.ProductStr = 0x1b1c, "Corsair", k
			out = append(out, d)
		}
	}
	return
}
func Enumerate(vid, pid uint16, f EnumFunc) error {
	for _, d := range plugged() {
		d := d
		if d.VendorID == vid && (pid == 0 || pid == d.ProductID) {
			if err := f(&d); err != nil {
				return err
			}
		}
	}
	return nil
}
func note(s string) {
	logMu.Lock()
	defer logMu.Unlock()
	f, err := os.OpenFile(dir+"/sent", os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600)
	if err == nil {
		fmt.Fprintln(f, s)
		f.Close()
	}
}
func OpenPath(path string) (*Device, error) {
	for _, d := range plugged() {
		if d.Path == path {
			note("open " + path)
			return &Device{info: d, answers: make(chan []byte, 99)}, nil
		}
	}
	return nil, errors.New("no such device")
}
func Open(vid, pid uint16, serial string) (*Device, error) { return nil, errors.New("not in tests") }
func OpenFirst(vid, pid uint16) (*Device, error)           { return nil, errors.New("not in tests") }

func (d *Device) Write(p []byte) (int, error) {
	note(d.info.Path + " " + hex.EncodeToString(p))
	a := make([]byte, 64)
	c := p[1:]
	a[0], a[1] = c[0]&0x07, c[1]
	switch {
	case c[1] == 0x02 && c[2] == 0x13: // firmware 5.6.7
		a[3], a[4], a[5] = 5, 6, 7
	case c[1] == 0x02 && c[2] == 0x0f: // battery 87.0 %
		a[3], a[4] = 0x66, 0x03
	case d.info.Path == "recv1" && c[1] == 0x08 && c[2] == 0x00 && c[3] == 0x24: // one mouse on the receiver
		a[5] = 1
		copy(a[6:], []byte{0x1c, 0x1b, 0, 0, 0x2e, 0x2b, 1, 4, 'M', 'S', 'E', '1'})
	}
	d.answers <- a
	return len(p), nil
}
func (d *Device) ReadWithTimeout(p []byte, t time.Duration) (int, error) {
	from := d.answers
	if c := press[d.info.Path]; c != nil {
		from = c
	}
	select {
	case a := <-from:
		return copy(p, a), nil
	case <-time.After(t):
		return 0, ErrTimeout
	}
}
func (d *Device) Read(p []byte) (int, error) {
	if d.nonblock {
		return d.ReadWithTimeout(p, 0)
	}
	return d.ReadWithTimeout(p, 5*time.Second)
}
func (d *Device) SetNonblock(n bool) error                { d.nonblock = n; return nil }
func (d *Device) SendFeatureReport(p []byte) (int, error) { return len(p), nil }
func (d *Device) GetFeatureReport(p []byte) (int, error)  { return 0, nil }
func (d *Device) GetInputReport(p []byte) (int, error)    { return 0, nil }
func (d *Device) Close() error                            { note("close " + d.info.Path); return nil }
func (d *Device) GetMfrStr() (string, error)              { return "Corsair", nil }
func (d *Device) GetProductStr() (string, error)          { return d.info.ProductStr, nil }
func (d *Device) GetSerialNbr() (string, error)           { return d.info.SerialNbr, nil }
func (d *Device) GetDeviceInfo() (*DeviceInfo, error)     { return &d.info, nil }
