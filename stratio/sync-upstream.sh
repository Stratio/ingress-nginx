#!/usr/bin/env bash
# Merges the latest chainguard-forks/ingress-nginx tag of the current line (controller-v<major.minor>.*) and
# bumps UPSTREAM_VERSION and BUILDTOOL_IMAGE in the Jenkinsfile. Idempotent: run it again after resolving a
# conflict, or to check that the branch is up to date. Procedure: stratio/README.md, "Syncing with upstream".
#   stratio/sync-upstream.sh            # line taken from UPSTREAM_VERSION (1.15.20 -> controller-v1.15.*)
#   LINE=1.16 stratio/sync-upstream.sh  # move to another line
set -euo pipefail

UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/chainguard-forks/ingress-nginx.git}"
cd "$(git rev-parse --show-toplevel)"

if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  echo "The working tree has changes: commit or stash them first." >&2
  exit 1
fi

current=$(sed -nE "s/^[[:space:]]*UPSTREAM_VERSION = '([^']+)'.*/\1/p" Jenkinsfile)
line="${LINE:-${current%.*}}"

# Upstream tags go to their own namespace, so they never end up in Stratio/ingress-nginx.
git fetch --quiet --no-tags "${UPSTREAM_URL}" \
  "+refs/tags/controller-v${line}.*:refs/upstream-tags/controller-v${line}.*"
latest=$(git for-each-ref --sort=-v:refname --count=1 --format='%(refname:lstrip=2)' \
  "refs/upstream-tags/controller-v${line}.*")
if [[ -z "${latest}" ]]; then
  echo "No controller-v${line}.* tag in ${UPSTREAM_URL}" >&2
  exit 1
fi
new="${latest#controller-v}"

if [[ "${new}" == "${current}" ]]; then
  echo "Up to date with ${latest}."
  exit 0
fi

if ! git merge-base --is-ancestor "refs/upstream-tags/${latest}" HEAD; then
  if ! git merge --no-ff --no-edit -m "Merge ${latest} from chainguard-forks/ingress-nginx" \
       "refs/upstream-tags/${latest}"; then
    cat >&2 <<EOF

Conflict merging ${latest}. Stratio only adds files, plus the first line of the Makefile
(-include stratio/stratio.mk): keep upstream's version of everything else and that line. Then:
  git add -A && git commit --no-edit && stratio/sync-upstream.sh
EOF
    exit 1
  fi
fi

go_version=$(<GOLANG_VERSION)
sed -i -E \
  -e "s/^([[:space:]]*UPSTREAM_VERSION = ')[^']+'/\1${new}'/" \
  -e "s/^([[:space:]]*BUILDTOOL_IMAGE = 'golang:)[^']+'/\1${go_version}'/" \
  Jenkinsfile
git commit --quiet -m "Bump UPSTREAM_VERSION to ${new} (golang ${go_version})" Jenkinsfile

echo "Merged ${latest} and set UPSTREAM_VERSION = '${new}', BUILDTOOL_IMAGE = 'golang:${go_version}'."

# Upstream files that stratio/ depends on: review them in the PR.
previous="refs/upstream-tags/controller-v${current}"
if git rev-parse --quiet --verify "${previous}" >/dev/null; then
  changed=$(git diff --name-only "${previous}" "refs/upstream-tags/${latest}" -- \
    Makefile build/build.sh rootfs/Dockerfile images/nginx/rootfs/Dockerfile \
    images/kube-webhook-certgen/rootfs/Dockerfile charts/ingress-nginx/values.yaml .github/workflows)
  if [[ -n "${changed}" ]]; then
    printf '\nReview these upstream changes, stratio/ depends on them:\n%s\n' "${changed}"
  fi
fi
