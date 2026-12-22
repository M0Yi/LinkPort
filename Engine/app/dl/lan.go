// SPDX-License-Identifier: AGPL-3.0-only
// LinkPort contributors, 2026-12-21. Changes to iyear/tdl v0.20.4; see NOTICE.md.
package dl

import (
	"errors"
	"net"
	"os"
	"strings"
)

func relayListener() (net.Listener, *net.IPNet, error) {
	return listenPort("18787")
}

func listenPort(port string) (net.Listener, *net.IPNet, error) {
	if os.Getenv("LP_LOCAL") == "1" {
		l, e := net.Listen("tcp4", "127.0.0.1:"+port)
		return l, &net.IPNet{IP: net.IPv4(127, 0, 0, 1), Mask: net.CIDRMask(32, 32)}, e
	}
	interfaces, err := net.Interfaces()
	if err != nil {
		return nil, nil, err
	}
	for _, i := range interfaces {
		if i.Flags&net.FlagUp == 0 || !strings.HasPrefix(i.Name, "en") {
			continue
		}
		addrs, _ := i.Addrs()
		for _, a := range addrs {
			n, ok := a.(*net.IPNet)
			if !ok || n.IP.To4() == nil || !n.IP.IsPrivate() {
				continue
			}
			l, e := net.Listen("tcp4", n.IP.String()+":"+port)
			if e != nil {
				return nil, nil, e
			}
			return l, n, nil
		}
	}
	return nil, nil, errors.New("未找到可用的局域网 IPv4 地址，请连接 Wi-Fi、以太网或切换为仅本机")
}
func allowedClient(n *net.IPNet, remote string) bool {
	host, _, err := net.SplitHostPort(remote)
	ip := net.ParseIP(host)
	return err == nil && (ip.IsPrivate() || ip.IsLoopback()) && n.Contains(ip)
}
