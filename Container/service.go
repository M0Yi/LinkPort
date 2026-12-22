// SPDX-License-Identifier: AGPL-3.0-only
package main

import (
	"bufio"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"regexp"
	"strings"
	"sync"
	"time"
)

type task struct {
	ID, Source, Identity, Name, Size string
	Live                             bool   `json:"-"`
	Failure                          string `json:"-"`
}
type disk struct {
	Enabled, Authorized bool
	Tasks               []task
}
type service struct {
	sync.Mutex
	disk
	proc            *exec.Cmd
	input           io.WriteCloser
	running         bool
	prompt, message string
	queue           []task
	generation      int
	engine          string
}
type command struct{ Action, Value string }

var validLink = regexp.MustCompile(`^https://(t\.me|telegram\.me)/(c/[0-9]+|[A-Za-z0-9_]+)/(?:[0-9]+/)?[0-9]+(?:\?[^\s#]*)?$`)
var validID = regexp.MustCompile(`^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$`)

func randomID() string {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	b[6] = b[6]&15 | 64
	b[8] = b[8]&63 | 128
	return fmt.Sprintf("%X-%X-%X-%X-%X", b[:4], b[4:6], b[6:8], b[8:10], b[10:])
}
func atomicWrite(path string, b []byte) error {
	if err := os.WriteFile(path+".tmp", b, 0600); err != nil {
		return err
	}
	return os.Rename(path+".tmp", path)
}
func (s *service) save() {
	b, e := json.Marshal(s.disk)
	if e != nil || atomicWrite("tasks.json", b) != nil {
		s.message = "无法保存任务，请检查数据卷权限和空间"
	}
}
func (s *service) load() error {
	b, err := os.ReadFile("tasks.json")
	if os.IsNotExist(err) {
		return nil
	}
	if err != nil {
		return err
	}
	if err = json.Unmarshal(b, &s.disk); err != nil {
		return err
	}
	for _, t := range s.Tasks {
		if !validID.MatchString(t.ID) || !validLink.MatchString(t.Source) {
			return errors.New("invalid task record")
		}
	}
	return nil
}
func (s *service) clear() {
	s.proc = nil
	s.input = nil
	s.queue = nil
	s.running = false
	s.prompt = ""
	s.generation++
	for i := range s.Tasks {
		s.Tasks[i].Live = false
	}
}
func (s *service) stop() {
	if s.proc != nil {
		s.input.Close()
		s.proc.Process.Kill()
	}
	s.clear()
	s.Enabled = false
	s.message = "中转已停止，账号和任务已保留"
	s.save()
}
func (s *service) start(auth bool) {
	if s.proc != nil {
		return
	}
	args := []string{"dl", "--serve"}
	if auth {
		args = []string{"login", "-T", "code"}
	}
	args = append(args, "--reconnect-timeout", "25s")
	if proxy := os.Getenv("LINKPORT_PROXY"); proxy != "" {
		args = append(args, "--proxy", proxy)
	}
	p := exec.Command(s.engine, args...)
	p.Env = []string{"HOME=" + os.Getenv("HOME"), "PATH=/usr/bin:/bin", "NO_COLOR=1", "LP_LOCAL=1"}
	in, err := p.StdinPipe()
	if err != nil {
		s.message = "无法初始化引擎"
		return
	}
	out, err := p.StdoutPipe()
	if err != nil {
		in.Close()
		s.message = "无法初始化引擎"
		return
	}
	p.Stderr = p.Stdout
	if err = p.Start(); err != nil {
		in.Close()
		s.message = "无法启动引擎"
		return
	}
	s.proc = p
	s.input = in
	s.message = "正在连接 Telegram…"
	if !auth {
		s.Enabled = true
		s.save()
	}
	s.watch(90 * time.Second)
	go func() {
		invalid := false
		scan := bufio.NewScanner(out)
		for scan.Scan() {
			line := scan.Text()
			if strings.Contains(line, "not authorized") || strings.Contains(line, "AUTH_KEY_UNREGISTERED") || strings.Contains(line, "SESSION_REVOKED") {
				invalid = true
			}
			s.Lock()
			if s.proc == p {
				s.line(line, auth)
			}
			s.Unlock()
		}
		if scan.Err() != nil {
			p.Process.Kill()
		}
		err := p.Wait()
		in.Close()
		s.Lock()
		defer s.Unlock()
		if s.proc != p {
			return
		}
		s.clear()
		if auth && err == nil {
			s.Authorized = true
			s.start(false)
			return
		}
		if invalid {
			s.Authorized = false
			s.Enabled = false
			s.message = "授权已失效，请重新授权"
			s.save()
			return
		}
		if auth {
			s.message = "授权失败，请检查验证码、密码及网络后重试"
			return
		}
		s.message = "连接中断，请检查网络后重新启动中转"
	}()
}

// A stale timer cannot stop a later engine or a completed command.
func (s *service) watch(d time.Duration) {
	s.generation++
	g := s.generation
	time.AfterFunc(d, func() {
		s.Lock()
		defer s.Unlock()
		if s.proc != nil && s.generation == g {
			s.stop()
			s.message = "操作超时，请重新连接"
		}
	})
}
func (s *service) send(line string) {
	if _, err := io.WriteString(s.input, line+"\n"); err != nil {
		s.stop()
		s.message = "引擎连接已关闭"
		return
	}
	s.watch(90 * time.Second)
}
func (s *service) next() {
	s.generation++
	if len(s.queue) == 0 {
		return
	}
	t := s.queue[0]
	b, _ := json.Marshal([]string{t.Source, t.ID, t.Identity})
	s.message = fmt.Sprintf("正在解析，剩余 %d 项", len(s.queue))
	s.send(string(b))
}
func (s *service) line(line string, auth bool) {
	if auth {
		switch line {
		case "LPPHONE", "LPCODE", "LPPASS":
			s.prompt = line
			s.message = "等待 Telegram 授权"
			s.watch(5 * time.Minute)
		}
		return
	}
	if strings.HasPrefix(line, "LPREADY ") && !s.running {
		s.running = true
		s.Authorized = true
		s.message = "中转已启动"
		s.save()
		s.queue = append([]task(nil), s.Tasks...)
		s.next()
		return
	}
	if len(s.queue) == 0 {
		return
	}
	t := s.queue[0]
	switch {
	case strings.HasPrefix(line, "LPFILE "):
		var a []string
		if json.Unmarshal([]byte(line[7:]), &a) != nil || len(a) != 4 || !strings.HasSuffix(a[2], "/"+t.ID) || a[3] == "" {
			s.stop()
			s.message = "引擎响应异常"
			return
		}
		t.Name = a[0]
		t.Size = a[1]
		t.Identity = a[3]
		t.Live = true
		t.Failure = ""
		s.message = "解析完成"
	case strings.HasPrefix(line, "LPERR "):
		t.Failure = "无法访问媒体或文件已变化"
		s.message = t.Failure
	default:
		return
	}
	found := false
	for i, v := range s.Tasks {
		if v.ID == t.ID {
			s.Tasks[i] = t
			found = true
		}
	}
	if !found && t.Live {
		s.Tasks = append([]task{t}, s.Tasks...)
	}
	s.queue = s.queue[1:]
	s.save()
	s.next()
}
func (s *service) apply(c command) error {
	if c.Action == "status" {
		return nil
	}
	if c.Action == "stop" {
		s.stop()
		return nil
	}
	if strings.ContainsAny(c.Value, "\r\n\x00") {
		return errors.New("输入格式错误")
	}
	if c.Action == "answer" && s.prompt != "" && c.Value != "" {
		s.prompt = ""
		s.message = "正在验证…"
		s.send(c.Value)
		return nil
	}
	if len(s.queue) != 0 || (s.proc != nil && !s.running) {
		return errors.New("引擎正在处理其他操作")
	}
	switch c.Action {
	case "login":
		if s.proc == nil && !s.Authorized {
			s.start(true)
			return nil
		}
	case "start":
		if s.proc == nil && s.Authorized {
			s.start(false)
			return nil
		}
	case "add":
		if !s.running || !validLink.MatchString(c.Value) {
			return errors.New("请先启动中转并输入有效的 Telegram 消息链接")
		}
		t := task{ID: randomID(), Source: c.Value}
		for _, v := range s.Tasks {
			if v.Source == c.Value {
				t = v
				break
			}
		}
		s.queue = []task{t}
		s.next()
		return nil
	case "remove":
		for i, v := range s.Tasks {
			if v.ID == c.Value {
				s.Tasks = append(s.Tasks[:i], s.Tasks[i+1:]...)
				if s.running {
					if _, e := io.WriteString(s.input, v.ID+"\n"); e != nil {
						s.stop()
					}
				}
				s.message = "任务已移除"
				s.save()
				return nil
			}
		}
	}
	return errors.New("当前状态不支持此操作，请刷新")
}
