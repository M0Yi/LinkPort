// SPDX-License-Identifier: AGPL-3.0-only
// LinkPort contributors, 2026-12-21. Changes to iyear/tdl v0.20.4; see NOTICE.md.
package dl

import (
	"context"
	"io"
	"net/http"
	"strconv"
)

type bounded struct {
	http.ResponseWriter
	left int64
}

func (b *bounded) WriteHeader(code int) {
	b.left = -1
	if code == 206 {
		if n, e := strconv.ParseInt(b.Header().Get("Content-Length"), 10, 64); e == nil {
			b.left = n
		}
	}
	b.ResponseWriter.WriteHeader(code)
}
func (b *bounded) Write(p []byte) (int, error) {
	if b.left < 0 {
		return b.ResponseWriter.Write(p)
	}
	if b.left == 0 {
		return 0, context.Canceled
	}
	if int64(len(p)) > b.left {
		p = p[:b.left]
	}
	n, e := b.ResponseWriter.Write(p)
	b.left -= int64(n)
	if e == nil && b.left == 0 {
		e = context.Canceled
	}
	return n, e
}

var _ io.Writer = (*bounded)(nil)
