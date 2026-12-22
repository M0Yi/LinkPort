// SPDX-License-Identifier: AGPL-3.0-only
// LinkPort contributors, 2026-12-21. Changes to iyear/tdl v0.20.4; see NOTICE.md.
package dl

import (
	"bufio"
	"context"
	_ "embed"
	"encoding/json"
	"fmt"
	"mime"
	"os"
	"regexp"

	"net/http"

	"sync"

	"github.com/go-faster/errors"

	"github.com/gotd/contrib/http_io"
	"github.com/gotd/contrib/partio"
	"github.com/gotd/contrib/tg_io"

	"github.com/gotd/td/tg"
	"github.com/spf13/viper"

	"github.com/iyear/tdl/core/dcpool"
	"github.com/iyear/tdl/core/logctx"
	"github.com/iyear/tdl/core/storage"
	"github.com/iyear/tdl/core/tmedia"
	"github.com/iyear/tdl/core/util/tutil"
	"github.com/iyear/tdl/pkg/consts"
	"github.com/iyear/tdl/pkg/tmessage"
)

type media struct {
	*tmedia.Media
	MIME string
}

//go:embed serve.go.tmpl
var tmpl string

func serve(ctx context.Context,
	kvd storage.Storage,
	pool dcpool.Pool,
	dialogs [][]*tmessage.Dialog,
	port int,
	takeout bool,
) error {

	ln, subnet, err := relayListener()
	if err != nil {
		return err
	}
	defer ln.Close()
	var files sync.Map
	router := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Link", "<https://github.com/M0Yi/LinkPort/tree/v1.1.0>; rel=\"source\"")
		v, ok := files.Load(r.URL.Path)
		if !allowedClient(subnet, r.RemoteAddr) || !ok || r.Host != ln.Addr().String() || (r.Method != "HEAD" && r.Method != "GET") {
			http.NotFound(w, r)
			return
		}
		item := v.(*media)
		w.Header().Set("Content-Disposition", mime.FormatMediaType("attachment", map[string]string{"filename": item.Name}))
		api := pool.Client(ctx, item.DC)
		if takeout {
			api = pool.Takeout(ctx, item.DC)
		}

		u := partio.NewStreamer(
			tg_io.NewDownloader(api).ChunkSource(item.Size, item.InputFileLoc),
			int64(viper.GetInt(consts.FlagPartSize)))

		http_io.NewHandler(u, item.Size).
			WithContentType(item.MIME).
			WithLog(logctx.From(ctx).Named("serve")).
			ServeHTTP(&bounded{w, -1}, r)

	})
	server := http.Server{Handler: router}
	defer server.Close()
	go server.Serve(ln)
	fmt.Println("\nLPREADY", ln.Addr())
	valid := regexp.MustCompile("^[A-F0-9-]{36}$")
	resolve := func(line string) error {
		var req []string
		if json.Unmarshal([]byte(line), &req) != nil || len(req) != 3 || !valid.MatchString(req[1]) {
			return errors.New("任务格式错误")
		}
		link := req[0]
		ds, e := tmessage.Parse(tmessage.FromURL(ctx, pool, kvd, []string{link}))
		if e != nil {
			return e
		}
		for _, d := range ds {
			for _, id := range d.Messages {
				msg, e := tutil.GetSingleMessage(ctx, pool.Default(ctx), d.Peer, id)
				if e != nil {
					return e
				}
				m, e := convItem(msg)
				if e != nil {
					return e
				}
				var identity string
				switch loc := m.InputFileLoc.(type) {
				case *tg.InputDocumentFileLocation:
					identity = fmt.Sprintf("doc-%d-%d", loc.ID, m.Size)
				case *tg.InputPhotoFileLocation:
					identity = fmt.Sprintf("photo-%d-%d", loc.ID, m.Size)
				default:
					return errors.New("不支持此文件类型")
				}
				if req[2] != "" && req[2] != identity {
					return errors.New("原消息文件已变更，请勿续传。请移除旧任务后重新提取")
				}
				path := "/" + req[1]
				files.Store(path, m)
				b, _ := json.Marshal([]string{m.Name, fmt.Sprint(m.Size), "http://" + ln.Addr().String() + path, identity})
				fmt.Println("\nLPFILE", string(b))
				return nil
			}
		}
		return errors.New("no media")
	}
	scan := bufio.NewScanner(os.Stdin)
	for scan.Scan() {
		if valid.MatchString(scan.Text()) {
			files.Delete("/" + scan.Text())
			continue
		}
		if e := resolve(scan.Text()); e != nil {
			fmt.Printf("\nLPERR %.240q\n", e.Error())
		}
	}
	return scan.Err()
}

func convItem(msg *tg.Message) (*media, error) {
	md, ok := tmedia.GetMedia(msg)
	if !ok {
		return nil, errors.New("message is not a media")
	}

	mime := ""
	switch m := msg.Media.(type) {
	case *tg.MessageMediaDocument:
		doc, ok := m.Document.AsNotEmpty()
		if !ok {
			return nil, errors.New("document is empty")
		}
		mime = doc.MimeType
	case *tg.MessageMediaPhoto:
		mime = "image/jpeg"
	}

	return &media{
		Media: md,
		MIME:  mime,
	}, nil
}
