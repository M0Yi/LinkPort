// SPDX-License-Identifier: AGPL-3.0-only
package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"strings"
	"testing"
	"time"
)

func testState(t *testing.T, h http.Handler, c command) state {
	t.Helper()
	b, _ := json.Marshal(c)
	r := httptest.NewRequest("POST", "/v1/control", strings.NewReader(string(b)))
	r.Header.Set("Authorization", "Bearer test")
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	var v state
	if w.Code != 200 || json.Unmarshal(w.Body.Bytes(), &v) != nil {
		t.Fatal(w.Code, w.Body.String())
	}
	return v
}
func TestRemote(t *testing.T) {
	dir := t.TempDir()
	t.Chdir(dir)
	t.Setenv("HOME", dir)
	path := dir + "/fake"
	err := os.WriteFile(path, []byte(`#!/bin/sh
if [ "$1" = login ]; then
 for p in LPPHONE LPCODE LPPASS; do echo "$p";read answer || exit 1;done
 exit 0
fi
echo LPREADY ready
while read line; do
 id=$(echo "$line"|/usr/bin/cut -d '"' -f4)
 if [ -n "$id" ]; then echo "LPFILE [\"demo\",\"9\",\"http://127.0.0.1:18787/$id\",\"doc-1-9\"]"; fi
done`), 0700)
	if err != nil {
		t.Fatal(err)
	}
	s := &service{engine: path}
	defer func() { s.Lock(); s.stop(); s.Unlock() }()
	h := s.control("test")
	bad := httptest.NewRecorder()
	h.ServeHTTP(bad, httptest.NewRequest("POST", "/v1/control", nil))
	if bad.Code != 401 {
		t.Fatal("no authentication")
	}
	run := func(cmd, val string) state {
		st := testState(t, h, command{cmd, val})
		for i := 0; i < 300 && st.Busy; i++ {
			time.Sleep(10 * time.Millisecond)
			st = testState(t, h, command{"status", ""})
		}
		if st.Busy {
			t.Fatal("timeout", cmd)
		}
		return st
	}
	st := run("login", "")
	for _, p := range []string{"LPPHONE", "LPCODE", "LPPASS"} {
		if st.Prompt != p {
			t.Fatal(st)
		}
		st = run("answer", "sample")
	}
	if !st.Running || !st.Authorized {
		t.Fatal(st)
	}
	st = run("add", "https://t.me/test/123")
	if len(st.Tasks) != 1 || !st.Tasks[0].Live {
		t.Fatal(st)
	}
	id := st.Tasks[0].ID
	backend := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "" || r.Header.Get("Range") != "bytes=3-5" {
			t.Error("bad headers")
		}
		w.WriteHeader(206)
		w.Write([]byte("456"))
	}))
	defer backend.Close()
	u, _ := url.Parse(backend.URL)
	check := func(path string, want int) {
		r := httptest.NewRequest("GET", "/"+path, nil)
		r.Header.Set("Range", "bytes=3-5")
		r.Header.Set("Authorization", "Bearer test")
		w := httptest.NewRecorder()
		s.download(u).ServeHTTP(w, r)
		if w.Code != want || (want == 206 && w.Body.String() != "456") {
			t.Fatal(w.Code)
		}
	}
	check(randomID(), 404)
	check(id, 206)
	persisted := service{}
	if persisted.load() != nil || !persisted.Enabled || persisted.Tasks[0].ID != id {
		t.Fatal("lost task")
	}
	run("stop", "")
	check(id, 404)
	st = run("start", "")
	if !st.Running || !st.Authorized || st.Tasks[0].ID != id {
		t.Fatal(st)
	}
	check(id, 206)
	run("remove", id)
	check(id, 404)
}
