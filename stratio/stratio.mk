# Targets for the Stratio CI (hose, @Library('libpipelines')); see stratio/README.md.
# Loaded by the first line of the root Makefile: `-include stratio/stratio.mk`.

# Must be set before the root Makefile computes ARCH from `go env GOARCH`: hose's helm container has
# no Go, and the root Makefile aborts when ARCH is empty. Stratio only builds amd64.
ARCH ?= amd64

.PHONY: change-version package stratio-chart

# hose runs `make change-version version=<x.y.z>` (the Stratio part of the version) before building.
change-version:
	test -z "$(version)" || echo "$(version)" > VERSION

# hose doPackage: controller and kube-webhook-certgen binaries, and the controller's Dockerfile on top of
# STRATIO_BASE_IMAGE (set by the Jenkinsfile).
package:
	stratio/build.sh "$(version)" "$(STRATIO_BASE_IMAGE)"

# hose doHelmChart(helmTarget: 'stratio-chart'): chart with Stratio images in target/.
stratio-chart:
	stratio/chart.sh "$(version)"
