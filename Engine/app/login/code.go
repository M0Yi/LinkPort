// SPDX-License-Identifier: AGPL-3.0-only
// LinkPort contributors, 2026-12-21. Changes to iyear/tdl v0.20.4; see NOTICE.md.
package login

import (
	"context"
	"strings"

	"bufio"
	"fmt"
	"github.com/fatih/color"
	"github.com/go-faster/errors"
	"github.com/gotd/td/telegram/auth"
	"github.com/gotd/td/tg"
	"github.com/spf13/viper"
	"os"

	"github.com/iyear/tdl/pkg/consts"
	"github.com/iyear/tdl/pkg/key"
	"github.com/iyear/tdl/pkg/kv"
	"github.com/iyear/tdl/pkg/tclient"
)

func Code(ctx context.Context) error {
	kvd, err := kv.From(ctx).Open(viper.GetString(consts.FlagNamespace))
	if err != nil {
		return errors.Wrap(err, "open kv")
	}

	if err = kvd.Set(ctx, key.App(), []byte(tclient.AppDesktop)); err != nil {
		return errors.Wrap(err, "set app")
	}

	c, err := tclient.New(ctx, tclient.Options{
		KV:               kvd,
		Proxy:            viper.GetString(consts.FlagProxy),
		NTP:              viper.GetString(consts.FlagNTP),
		ReconnectTimeout: viper.GetDuration(consts.FlagReconnectTimeout),
		UpdateHandler:    nil,
	}, true)
	if err != nil {
		return err
	}

	return c.Run(ctx, func(ctx context.Context) error {
		if err = c.Ping(ctx); err != nil {
			return err
		}

		flow := auth.NewFlow(termAuth{}, auth.SendCodeOptions{})
		if err = c.Auth().IfNecessary(ctx, flow); err != nil {
			return err
		}

		user, err := c.Self(ctx)
		if err != nil {
			return err
		}

		color.Green("Login successfully! ID: %d, Username: %s", user.ID, user.Username)

		return nil
	})
}

// noSignUp can be embedded to prevent signing up.
type noSignUp struct{}

func (c noSignUp) SignUp(_ context.Context) (auth.UserInfo, error) {
	return auth.UserInfo{}, errors.New("don't support sign up Telegram account")
}

func (c noSignUp) AcceptTermsOfService(_ context.Context, tos tg.HelpTermsOfService) error {
	return &auth.SignUpRequired{TermsOfService: tos}
}

// termAuth implements authentication via terminal.
type termAuth struct {
	noSignUp
}

var inputReader = bufio.NewReader(os.Stdin)

func requestLine(key string) (string, error) {
	fmt.Println("\n" + key)
	v, e := inputReader.ReadString('\n')
	return strings.TrimSuffix(v, "\n"), e
}
func (a termAuth) Phone(_ context.Context) (string, error)    { return requestLine("LPPHONE") }
func (a termAuth) Password(_ context.Context) (string, error) { return requestLine("LPPASS") }
func (a termAuth) Code(_ context.Context, _ *tg.AuthSentCode) (string, error) {
	return requestLine("LPCODE")
}
