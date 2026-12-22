// SPDX-License-Identifier: AGPL-3.0-only
// LinkPort contributors, 2026-12-21. Changes to iyear/tdl v0.20.4; see NOTICE.md.
package dl

import (
	"fmt"
	"io"
	"net"
	"net/http"
	"testing"
)

func TestRelay(t *testing.T) {
	for _, local := range []string{"0", "1"} {
		t.Setenv("LP_LOCAL", local)
		l, n, e := listenPort("0")
		if e != nil {
			t.Fatal(e)
		}
		defer l.Close()
		t.Log(l.Addr())
		if n.IP.IsLoopback() != (local == "1") || allowedClient(n, "203.0.113.2:80") {
			t.Fatal("scope")
		}
		_, testNet, _ := net.ParseCIDR("192.168.1.0/24")
		if !allowedClient(testNet, "192.168.1.50:9000") || allowedClient(testNet, "192.168.2.50:9000") {
			t.Fatal("subnet")
		}
		go http.Serve(l, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if allowedClient(n, r.RemoteAddr) {
				fmt.Fprint(w, "ok")
			}
		}))
		c := http.Client{Transport: &http.Transport{}}
		r, e := c.Get("http://" + l.Addr().String())
		if e != nil {
			t.Fatal(e)
		}
		b, _ := io.ReadAll(r.Body)
		r.Body.Close()
		if string(b) != "ok" {
			t.Fatal("relay")
		}
	}
}
