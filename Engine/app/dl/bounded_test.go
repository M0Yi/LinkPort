// SPDX-License-Identifier: AGPL-3.0-only
// LinkPort contributors, 2026-12-21. Changes to iyear/tdl v0.20.4; see NOTICE.md.
package dl

import (
	"context"
	"github.com/gotd/contrib/http_io"
	"io"
	"net/http/httptest"
	"testing"
)

type src struct{}

func (src) StreamAt(ctx context.Context, n int64, w io.Writer) error {
	_, e := io.WriteString(w, "abcdef"[n:])
	return e
}
func TestRange(t *testing.T) {
	for _, m := range []string{"GET", "HEAD"} {
		r := httptest.NewRequest(m, "http://localhost/test", nil)
		r.Header.Set("Range", "bytes=2-4")
		w := httptest.NewRecorder()
		http_io.NewHandler(src{}, 6).ServeHTTP(&bounded{w, -1}, r)
		t.Log(m, w.Code, w.Body.String())
		if w.Code != 206 || (m == "GET" && w.Body.String() != "cde") || (m == "HEAD" && w.Body.Len() != 0) {
			t.Fail()
		}
	}
}
