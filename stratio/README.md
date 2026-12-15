# Stratio build of ingress-nginx

`kubernetes/ingress-nginx` was archived on 2026-03-24. Until KEOS replaces it (PLT-4013), Stratio builds it from
[chainguard-forks/ingress-nginx](https://github.com/chainguard-forks/ingress-nginx), which keeps backporting CVE
fixes to the v1.15 line but publishes neither images nor charts.

`branch-1.15-0.1` is upstream's code plus **new files only**, so that merging upstream never conflicts:
`Jenkinsfile`, `VERSION`, `stratio/` and the first line of the `Makefile` (`-include stratio/stratio.mk`).
The `branch-1.x` branches built from kubernetes/ingress-nginx are legacy.

The CI requires the name `branch-<upstream line>-<X.Y of VERSION>`: `1.15` must be a prefix of
`UPSTREAM_VERSION` and `0.1` the start of `VERSION`. That is why syncing with upstream (`1.15.20` → `1.15.21`) keeps
the branch, and bumping `VERSION` to `0.2.0` needs a new `branch-1.15-0.2`. The release job takes its branch from
`NEXT_VERSION` the same way: `1.15-0.1.0` releases `1.15.<upstream patch>-0.1.0` from `branch-1.15-0.1`.

## Artifacts

Built by Jenkins (hose) on every push and PR. All of them get the same version:

| Artifact | Source | Notes |
| --- | --- | --- |
| `stratio/ingress-nginx-base` | `images/nginx/rootfs` | nginx with Chainguard's patches. Upstream's `NGINX_BASE` (`registry.k8s.io/ingress-nginx/nginx:v2.2.8`) is frozen and lacks them. Only used as the controller's base: not pushed to ECR, not deployed. |
| `stratio/ingress-nginx-controller` | `rootfs/Dockerfile` | On top of the image above (`target/controller.Dockerfile`, see below). amd64, no chroot variant. |
| `stratio/ingress-nginx-kube-webhook-certgen` | `images/kube-webhook-certgen/rootfs` | Packaged by `stratio/kube-webhook-certgen.Dockerfile`: upstream's Dockerfile cannot be built by hose. |
| `ingress-nginx` chart | `charts/ingress-nginx` | Packaged by `stratio/chart.sh`, with the images above as defaults and no digests (set with `stratio/set-values.awk`: hose's helm container has no yq). The chart in the repo is not changed. |

## Version

`VERSIONING_TYPE = 'stratioVersion-3-3'`: `<UPSTREAM_VERSION>-<VERSION>`, e.g. `1.15.20-0.1.0`.
`UPSTREAM_VERSION` (Jenkinsfile) is the upstream tag `controller-v<UPSTREAM_VERSION>`. `VERSION` is the Stratio
part, managed by hose releases. Upstream's `TAG` file and the version in `Chart.yaml` are not updated by Chainguard,
so they are not used.

## Build locally

```bash
# Binaries (what doPackage runs), in the same image as the CI:
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -e GOMODCACHE=/tmp/gomod -v "$PWD:/src" -w /src \
  golang:"$(cat GOLANG_VERSION)" make package version=1.15.20-0.1.0-SNAPSHOT GOCACHE=/tmp
# Images, in this order: the controller is built on top of the base
docker build -t ingress-nginx-base:dev images/nginx/rootfs     # compiles nginx: slow
docker build -t ingress-nginx-controller:dev --build-arg BASE_IMAGE=ingress-nginx-base:dev \
  --build-arg TARGETARCH=amd64 -f rootfs/Dockerfile rootfs
sed 's|^FROM |FROM qa.int.stratio.com/|' stratio/kube-webhook-certgen.Dockerfile |   # as the CI does, see below
  docker build -t ingress-nginx-kube-webhook-certgen:dev -f - images/kube-webhook-certgen/rootfs
# Chart (needs helm), in target/:
make stratio-chart version=1.15.20-0.1.0-SNAPSHOT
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

1. From an up-to-date `branch-1.15-0.1`, create a branch: `git switch -c sync/upstream branch-1.15-0.1`.
2. Run `stratio/sync-upstream.sh`. It fetches the upstream tags (into `refs/upstream-tags/`, never pushed),
   merges the latest one of the line and commits the new `UPSTREAM_VERSION` and `BUILDTOOL_IMAGE`
   (from `GOLANG_VERSION`). If the branch is already up to date, it says so and changes nothing.
3. If it lists upstream changes in files that `stratio/` depends on, check them:
   - `build/build.sh`, `Makefile`: variables and outputs used by `stratio/build.sh`;
   - `rootfs/Dockerfile`: its `FROM ${BASE_IMAGE}` line, which `stratio/build.sh` replaces (it fails if it is gone),
     and the build arguments and context in the `Jenkinsfile`;
   - `images/nginx/rootfs/Dockerfile`: build arguments and context in the `Jenkinsfile`;
   - `images/kube-webhook-certgen/rootfs/Dockerfile`: mirror it in `stratio/kube-webhook-certgen.Dockerfile`;
   - `charts/ingress-nginx/values.yaml`: image keys set by `stratio/chart.sh` (it fails if a new default image appears);
   - `.github/workflows`: see below.
4. Push the branch to your fork and open a PR to `branch-1.15-0.1` titled
   `Sync chainguard-forks controller-v<version>`, **without a Jira key**: a merged PR with a key moves the
   Jira issue to QA.
5. When the PR build is green, merge it and release. Then bump the version in KEOS (see below).

**Conflicts.** Stratio only adds files, so a conflict can only come from the first line of the `Makefile`.
Keep upstream's version of every upstream file plus that line, then
`git add -A && git commit --no-edit && stratio/sync-upstream.sh`.

**Moving to another line** (e.g. v1.16): `LINE=1.16 stratio/sync-upstream.sh`, in a new `branch-1.16-<X.Y>`.

## GitHub Actions must stay disabled

Upstream's workflows come with every merge. If Actions were enabled in Stratio/ingress-nginx,
`controller-release.yml` would create its own tags and releases every Monday, and `ci.yaml` would run upstream's
e2e suite on every PR.

## KEOS

keos-installer (`ansible/inventory/group_vars/all/01-versions.yml`, `keos_versions.ingress_nginx.version`)
deploys this chart and both images with the same version, from the Stratio Helm repository and registry.
kubernetes-universe lists them in `charts-catalog/ingress-nginx/catalog.yaml` and `universe-images.lst`.
A new version means bumping those three places.
