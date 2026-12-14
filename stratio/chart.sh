#!/usr/bin/env bash
# Packages charts/ingress-nginx with the Stratio images as defaults, without changing the chart in the repo.
# Usage: stratio/chart.sh <version>   -> target/ingress-nginx-<version>.tgz (hose's default chartTgzLocations)
# Needs helm and yq v4 (mikefarah). STRATIO_REGISTRY and STRATIO_REPOSITORY override the image location.
set -euo pipefail

export V="${1:?usage: $0 <version>}" R="${STRATIO_REGISTRY:-qa.int.stratio.com}" P="${STRATIO_REPOSITORY:-stratio}"
cd "$(dirname "$0")/.."

yq --version 2>/dev/null | grep -q mikefarah || { echo "stratio/chart.sh needs yq v4 (mikefarah/yq)" >&2; exit 1; }

rm -rf target/ingress-nginx
mkdir -p target
cp -R charts/ingress-nginx target/

# Same version for the chart and every image. The digests must be emptied: upstream's values pin
# upstream digests, which would not match the Stratio images.
yq -i '
  .global.image.registry = strenv(R) |
  .controller.image.image = strenv(P) + "/ingress-nginx-controller" |
  .controller.image.tag = strenv(V) |
  .controller.image.digest = "" |
  .controller.image.digestChroot = "" |
  .controller.admissionWebhooks.patch.image.image = strenv(P) + "/ingress-nginx-kube-webhook-certgen" |
  .controller.admissionWebhooks.patch.image.tag = strenv(V) |
  .controller.admissionWebhooks.patch.image.digest = ""
' target/ingress-nginx/values.yaml

helm package target/ingress-nginx --version "${V}" --app-version "${V}" --destination target

# Fail if an image enabled by default is not a Stratio one (e.g. a new image brought by an upstream sync).
images=$(helm template ingress-nginx "target/ingress-nginx-${V}.tgz" |
  sed -nE 's/^[[:space:]]+image:[[:space:]]*"?([^"]+)"?[[:space:]]*$/\1/p' | sort -u)
others=""
while read -r image; do
  [[ "${image}" == "${R}/${P}/ingress-nginx-"*":${V}" ]] || others+="${image}"$'\n'
done <<<"${images}"
if [[ -n "${others}" ]]; then
  printf 'Images that are not built by Stratio:\n%s' "${others}" >&2
  exit 1
fi
printf 'target/ingress-nginx-%s.tgz, images:\n%s\n' "${V}" "${images}"
