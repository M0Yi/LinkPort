#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/.."
bash Scripts/prepare.sh
(
  cd .build/upstream/github.com/iyear/tdl@v0.20.4
  GOWORK=off go test -v app/dl/{resume_test,lan*,bounded*}.go
)
bash Tests/testPersistence.sh
