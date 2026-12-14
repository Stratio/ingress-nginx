#!/usr/bin/env bash
# Builds the controller binaries (upstream build/build.sh, without build/run-in-docker.sh) and kube-webhook-certgen.
# Usage: stratio/build.sh <version>   (hose passes the full version, e.g. 1.15.20-0.1.0-SNAPSHOT)
set -euo pipefail

version="${1:?usage: $0 <version>}"
cd "$(dirname "$0")/.."

export PKG=k8s.io/ingress-nginx ARCH="${ARCH:-amd64}" TAG="v${version}" \
       COMMIT_SHA="git-$(git rev-parse --short HEAD 2>/dev/null || echo unknown)" \
       REPO_INFO=https://github.com/Stratio/ingress-nginx

# -> rootfs/bin/${ARCH}/{nginx-ingress-controller,dbg,wait-shutdown}, the build context of rootfs/Dockerfile.
# build.sh uses pipefail under a /bin/sh shebang, so run it with bash.
bash build/build.sh

# Upstream builds kube-webhook-certgen inside its Dockerfile, which hose cannot build (see
# stratio/kube-webhook-certgen.Dockerfile). bin/ is ignored by the root .gitignore.
echo "Building kube-webhook-certgen"
cd images/kube-webhook-certgen/rootfs
CGO_ENABLED=0 GOOS=linux GOARCH="${ARCH}" go build -trimpath -buildvcs=false -ldflags='-s -w' \
  -o bin/kube-webhook-certgen .
