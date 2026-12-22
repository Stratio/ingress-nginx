# Stratio build of ingress-nginx

`kubernetes/ingress-nginx` was archived on 2026-03-24. Until KEOS replaces it (PLT-4013), Stratio builds it from
[chainguard-forks/ingress-nginx](https://github.com/chainguard-forks/ingress-nginx), which keeps backporting CVE
fixes to the v1.15 line but publishes neither images nor charts.

`branch-1.15` is upstream's code plus **new files only**, so that merging upstream almost never conflicts:
`Jenkinsfile`, `VERSION`, `stratio/` and the first line of the `Makefile` (`-include stratio/stratio.mk`).
The one exception is upstream's `Changelog.md`, renamed to `CHANGELOG.md` because hose requires that name (both cannot
coexist on case-insensitive filesystems): the Stratio versions go on top, and upstream's old changelog stays under
`## Previous development`. The `branch-1.x` branches built from kubernetes/ingress-nginx are legacy.

The CI requires the name `branch-<X.Y of VERSION>`, so `branch-1.15` serves the whole v1.15 line. It is the
repository's default branch. `main` keeps the legacy fork, which is no longer built, and a bootstrap-only
`Jenkinsfile`: the Release job always runs `main`'s `Jenkinsfile` first, which loads hose, computes the release branch
from `NEXT_VERSION` and reloads that branch's `Jenkinsfile`. Keep it (with `@Library('libpipelines')` and
`VERSIONING_TYPE = 'semver'`), or no release starts.

## Artifacts

Built by Jenkins (hose) on every push and PR. All of them get the same version:

| Artifact | Source | Notes |
| --- | --- | --- |
| `stratio/ingress-nginx-base` | `images/nginx/rootfs` | nginx with Chainguard's patches. Upstream's `NGINX_BASE` (`registry.k8s.io/ingress-nginx/nginx:v2.2.8`) is frozen and lacks them. Only used as the controller's base: not pushed to ECR, not deployed. |
| `stratio/ingress-nginx-controller` | `rootfs/Dockerfile` | On top of the image above (`target/controller.Dockerfile`, see below). amd64, no chroot variant. |
| `stratio/ingress-nginx-kube-webhook-certgen` | `images/kube-webhook-certgen/rootfs` | Packaged by `stratio/kube-webhook-certgen.Dockerfile`: upstream's Dockerfile cannot be built by hose. |
| `ingress-nginx` chart | `charts/ingress-nginx` | Packaged by `stratio/chart.sh`, with the images above as defaults and no digests (set with `stratio/set-values.awk`: hose's helm container has no yq). The chart in the repo is not changed. |

## Version

The version is the upstream tag that is built: `VERSION` `1.15.20-SNAPSHOT` builds `controller-v1.15.20`, and its
release is `1.15.20` (`VERSIONING_TYPE = 'semver'`). Stratio releases no changes of its own: every release is an
upstream tag, set in `VERSION` by `stratio/sync-upstream.sh`. Upstream's `TAG` file and the version in `Chart.yaml`
are not updated by Chainguard, so they are not used.

**Release** from `branch-1.15`, right after a sync: first a prerelease, `NEXT_VERSION=1.15.20-BUILD`, then the final
release, `NEXT_VERSION=1.15.20`. hose only releases the version in `VERSION`, and a final release needs a
prerelease of it. Afterwards hose sets `VERSION` to the next patch (`1.15.21-SNAPSHOT`), which upstream may not have
tagged: do not release it until a sync has merged that tag. The next sync sets `VERSION` to the tag it merges.

hose also requires a `## <version> (upcoming)` section in `CHANGELOG.md` that lists at least one change (`* ...`);
otherwise the release fails. `stratio/sync-upstream.sh` adds it when it sets `VERSION`; add any Stratio note there.
Keep `## Previous development` below the Stratio versions: without it, hose rewrites the whole file on release.

## Build locally

```bash
# Binaries (what doPackage runs), in the same image as the CI:
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -e GOMODCACHE=/tmp/gomod -v "$PWD:/src" -w /src \
  golang:"$(cat GOLANG_VERSION)" make package version=1.15.20-SNAPSHOT GOCACHE=/tmp
# Images, in this order: the controller is built on top of the base
docker build -t ingress-nginx-base:dev images/nginx/rootfs     # compiles nginx: slow
docker build -t ingress-nginx-controller:dev --build-arg BASE_IMAGE=ingress-nginx-base:dev \
  --build-arg TARGETARCH=amd64 -f rootfs/Dockerfile rootfs
sed 's|^FROM |FROM qa.int.stratio.com/|' stratio/kube-webhook-certgen.Dockerfile |   # as the CI does, see below
  docker build -t ingress-nginx-kube-webhook-certgen:dev -f - images/kube-webhook-certgen/rootfs
# Chart (needs helm), in target/:
make stratio-chart version=1.15.20-SNAPSHOT
```

The CI prefixes every base image with its pull registry (`qa.int.stratio.com/`), except in `FROM` lines that
already name it. That is why `stratio/kube-webhook-certgen.Dockerfile` uses `distroless/static:nonroot`, which only
exists behind that registry (as in Stratio's oauth2-proxy). The base built by the pipeline is not behind it: with
`GRYPE_TEST`, hose pushes it to its grype registry and then copies it to staging (PRs) or snapshots (branches). So the
`Jenkinsfile` builds it first and passes its name in the grype registry to `make package` (`STRATIO_BASE_IMAGE`),
which writes `target/controller.Dockerfile`: `rootfs/Dockerfile` with that image in its `FROM`.

## Syncing with upstream

For now this is a **manual** process. Chainguard tags `controller-v1.15.*` on Mondays when there are changes.
Check for a new tag at least every week, and whenever a CVE affecting ingress-nginx is published.

1. From an up-to-date `branch-1.15`, create a branch: `git switch -c sync/upstream branch-1.15`.
2. Run `stratio/sync-upstream.sh`. It fetches the upstream tags (into `refs/upstream-tags/`, never pushed),
   merges the latest one of the line and commits `VERSION` set to that tag, `BUILDTOOL_IMAGE`
   (from `GOLANG_VERSION`) and the `CHANGELOG.md` section of that version. If the branch is already up to date, it
   says so and changes nothing.
3. If it lists upstream changes in files that `stratio/` depends on, check them:
   - `build/build.sh`, `Makefile`: variables and outputs used by `stratio/build.sh`;
   - `rootfs/Dockerfile`: its `FROM ${BASE_IMAGE}` line, which `stratio/build.sh` replaces (it fails if it is gone),
     and the build arguments and context in the `Jenkinsfile`;
   - `images/nginx/rootfs/Dockerfile`: build arguments and context in the `Jenkinsfile`;
   - `images/kube-webhook-certgen/rootfs/Dockerfile`: mirror it in `stratio/kube-webhook-certgen.Dockerfile`;
   - `charts/ingress-nginx/values.yaml`: image keys set by `stratio/chart.sh` (it fails if a new default image appears);
   - `.github/workflows`: see below.
4. Push the branch to your fork and open a PR to `branch-1.15` titled
   `Sync chainguard-forks controller-v<version>`, **without a Jira key**: a merged PR with a key moves the
   Jira issue to QA.
5. When the PR build is green, merge it and release that version (see "Version"). Then bump the version in KEOS
   (see below).

**Conflicts.** Stratio only adds files, so a conflict can only come from the first line of the `Makefile` (git
applies upstream changes to `Changelog.md` to the renamed `CHANGELOG.md`). Keep upstream's version of every upstream
file plus that line, then `git add -A && git commit --no-edit && stratio/sync-upstream.sh`. If upstream ever adds a
new `Changelog.md`, merge it into `CHANGELOG.md` and delete it.

**Moving to another line** (e.g. v1.16): `LINE=1.16 stratio/sync-upstream.sh`, in a new `branch-1.16`.

## GitHub Actions must stay disabled

It is disabled in the repository settings. Upstream's workflows come with every merge. If Actions were enabled in
Stratio/ingress-nginx,
`controller-release.yml` would create its own tags and releases every Monday, and `ci.yaml` would run upstream's
e2e suite on every PR.

## KEOS

keos-installer (`ansible/inventory/group_vars/all/01-versions.yml`, `keos_versions.ingress_nginx.version`)
deploys this chart and both images with the same version, from the Stratio Helm repository and registry.
kubernetes-universe lists them in `charts-catalog/ingress-nginx/catalog.yaml` and `universe-images.lst`.
A new version means bumping those three places.
