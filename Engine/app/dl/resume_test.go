// SPDX-License-Identifier: AGPL-3.0-only
// LinkPort contributors, 2026-12-21. Changes to iyear/tdl v0.20.4; see NOTICE.md.
package dl

import (
	"github.com/gotd/contrib/http_io"
	"io"
	"net"
	"net/http"
	"testing"
)

func TestRestartResume(t *testing.T) {
	t.Setenv("LP_LOCAL", "1")
	port := "0"
	var result string
	for _, span := range []string{"bytes=0-2", "bytes=3-"} {
		l, _, e := listenPort(port)
		if e != nil {
			t.Fatal(e)
		}
		_, port, _ = net.SplitHostPort(l.Addr().String())
		s := http.Server{Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			http_io.NewHandler(src{}, 6).ServeHTTP(&bounded{w, -1}, r)
		})}
		go s.Serve(l)
		req, _ := http.NewRequest("GET", "http://127.0.0.1:"+port+"/stable", nil)
		req.Header.Set("Range", span)
		res, e := http.DefaultClient.Do(req)
		if e != nil {
			t.Fatal(e)
		}
		data, e := io.ReadAll(res.Body)
		res.Body.Close()
		s.Close()
		if e != nil || res.StatusCode != 206 {
			t.Fatal(res.StatusCode, e)
		}
		result += string(data)
	}
	if result != "abcdef" {
		t.Fatal(result)
	}
}
