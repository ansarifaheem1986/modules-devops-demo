#!/usr/bin/env bash
set -euo pipefail

RUNNER_TOKEN="${1:?Pass a short-lived repository runner registration token as the first argument.}"
RUNNER_USER="githubrunner"
RUNNER_DIR="/home/${RUNNER_USER}/actions-runner"
REPOSITORY_URL="https://github.com/ansarifaheem1986/modules-devops-demo"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Run this script as root through Azure VM Run Command." >&2
  exit 1
fi

RUNNER_VERSION="$(curl --fail --silent --show-error --location \
  https://api.github.com/repos/actions/runner/releases/latest |
  jq -r '.tag_name | ltrimstr("v")')"
RUNNER_ARCH="$(uname -m)"
if [[ "$RUNNER_ARCH" != "x86_64" ]]; then
  echo "Unsupported runner VM architecture: $RUNNER_ARCH" >&2
  exit 1
fi

install -d -o "$RUNNER_USER" -g "$RUNNER_USER" "$RUNNER_DIR"
curl --fail --silent --show-error --location \
  "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz" \
  --output /tmp/actions-runner.tar.gz
tar -xzf /tmp/actions-runner.tar.gz -C "$RUNNER_DIR"
chown -R "$RUNNER_USER:$RUNNER_USER" "$RUNNER_DIR"
rm -f /tmp/actions-runner.tar.gz

runuser -u "$RUNNER_USER" -- "$RUNNER_DIR/config.sh" \
  --url "$REPOSITORY_URL" \
  --token "$RUNNER_TOKEN" \
  --name "projectc-aks-runner" \
  --labels "project-c-aks" \
  --work "_work" \
  --unattended \
  --replace
unset RUNNER_TOKEN

"$RUNNER_DIR/svc.sh" install "$RUNNER_USER"
"$RUNNER_DIR/svc.sh" start
