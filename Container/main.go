// SPDX-License-Identifier: AGPL-3.0-only
package main

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"log"
	"math/big"
	"net"
	"net/http"
	"net/http/httputil"
	"net/url"
	"os"
	"strings"
	"time"
)

const source = "<https://github.com/M0Yi/LinkPort/tree/v1.2.0>; rel=\"source\""

type credentials struct {
	Cert, Key []byte
	Token     string
}

func must(e error) {
	if e != nil {
		log.Fatal(e)
	}
}
func loadCredentials() credentials {
	var c credentials
	data, e := os.ReadFile("control.json")
	if e == nil {
		must(json.Unmarshal(data, &c))
		if len(c.Token) != 64 || len(c.Cert) == 0 {
			log.Fatal("invalid pairing data")
		}
		return c
	}
	if !os.IsNotExist(e) {
		must(e)
	}
	k, e := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	must(e)
	c.Key, e = x509.MarshalECPrivateKey(k)
	must(e)
	serial, e := rand.Int(rand.Reader, new(big.Int).Lsh(big.NewInt(1), 128))
	must(e)
	template := &x509.Certificate{SerialNumber: serial, Subject: pkix.Name{CommonName: "LinkPort"}, NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().AddDate(10, 0, 0), KeyUsage: x509.KeyUsageDigitalSignature, ExtKeyUsage: []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth}, DNSNames: []string{"linkport.local"}}
	c.Cert, e = x509.CreateCertificate(rand.Reader, template, template, &k.PublicKey, k)
	must(e)
	b := make([]byte, 32)
	_, e = rand.Read(b)
	must(e)
	c.Token = hex.EncodeToString(b)
	data, e = json.Marshal(c)
	must(e)
	must(atomicWrite("control.json", data))
	return c
}

type row struct {
	ID, Name, Source, Size, Failure string
	Live                            bool
}
type state struct {
	Authorized, Running, Active, Busy bool
	Prompt, Message                   string
	Tasks                             []row
}

func (s *service) control(token string) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("Link", source)
		if r.URL.Path != "/v1/control" || r.Method != "POST" || r.Header.Get("Origin") != "" || subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+token)) != 1 {
			http.Error(w, "unauthorized", 401)
			return
		}
		var cmd command
		if json.NewDecoder(http.MaxBytesReader(w, r.Body, 8192)).Decode(&cmd) != nil {
			http.Error(w, "invalid command", 400)
			return
		}
		s.Lock()
		err := s.apply(cmd)
		st := state{s.Authorized, s.running, s.proc != nil, len(s.queue) > 0 || (s.proc != nil && !s.running && s.prompt == ""), s.prompt, s.message, []row{}}
		for _, v := range s.Tasks {
			st.Tasks = append(st.Tasks, row{v.ID, v.Name, v.Source, v.Size, v.Failure, v.Live})
		}
		s.Unlock()
		if err != nil {
			http.Error(w, err.Error(), 409)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(st)
	})
}
func (s *service) download(target *url.URL) http.Handler {
	proxy := &httputil.ReverseProxy{Rewrite: func(r *httputil.ProxyRequest) {
		r.SetURL(target)
		r.Out.Host = target.Host
		r.Out.Header = make(http.Header)
		for _, k := range []string{"Range", "If-Range"} {
			if v := r.In.Header.Get(k); v != "" {
				r.Out.Header.Set(k, v)
			}
		}
	}}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		id := strings.TrimPrefix(r.URL.Path, "/")
		if !validID.MatchString(id) || r.URL.RawQuery != "" || (r.Method != "GET" && r.Method != "HEAD") {
			http.NotFound(w, r)
			return
		}
		s.Lock()
		allow := false
		if s.running {
			for _, t := range s.Tasks {
				if t.ID == id && t.Live {
					allow = true
					break
				}
			}
		}
		s.Unlock()
		if !allow {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Cache-Control", "private, no-store")
		proxy.ServeHTTP(w, r)
	})
}
func main() {
	if len(os.Args) > 1 {
		switch os.Args[1] {
		case "pair":
			if _, e := os.Stat("control.json"); e != nil {
				log.Fatal("start LinkPort first")
			}
			c := loadCredentials()
			fmt.Printf("LP1:%x:%s\n", sha256.Sum256(c.Cert), c.Token)
		case "health":
			for _, addr := range []string{"127.0.0.1:18788", "127.0.0.1:18789"} {
				conn, e := net.DialTimeout("tcp", addr, 2*time.Second)
				must(e)
				conn.Close()
			}
		default:
			os.Exit(2)
		}
		return
	}
	c := loadCredentials()
	k, e := x509.ParseECPrivateKey(c.Key)
	must(e)
	s := &service{engine: "/engine", message: "请在 Mac 上授权 Telegram"}
	must(s.load())
	if s.Authorized {
		s.message = "中转未启动"
		if s.Enabled {
			s.Lock()
			s.start(false)
			s.Unlock()
		}
	}
	target, _ := url.Parse("http://127.0.0.1:18787")
	downloads := &http.Server{Addr: ":18789", Handler: s.download(target), ReadHeaderTimeout: 10 * time.Second, IdleTimeout: time.Minute}
	go func() { log.Fatal(downloads.ListenAndServe()) }()
	admin := &http.Server{Addr: ":18788", Handler: s.control(c.Token), ReadTimeout: 10 * time.Second, WriteTimeout: 20 * time.Second, IdleTimeout: 30 * time.Second, MaxHeaderBytes: 16384, TLSConfig: &tls.Config{MinVersion: tls.VersionTLS13, Certificates: []tls.Certificate{{Certificate: [][]byte{c.Cert}, PrivateKey: k}}}}
	log.Print("LinkPort ready. Run /linkport pair in the container. Source: https://github.com/M0Yi/LinkPort/tree/v1.2.0")
	log.Fatal(admin.ListenAndServeTLS("", ""))
}
