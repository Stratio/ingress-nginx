# kube-webhook-certgen for the Stratio CI. Build context: images/kube-webhook-certgen/rootfs.
# Upstream's Dockerfile puts --platform=$BUILDPLATFORM before its base images, which breaks when hose prefixes
# them with its registry. So the binary is built by `make package` (stratio/build.sh) and this file only
# packages it, like upstream's final stage. (Comments here must not contain the uppercase keyword: hose's sed
# rewrites every line with it.)
FROM distroless/static:nonroot

LABEL org.opencontainers.image.source=https://github.com/Stratio/ingress-nginx

WORKDIR /
COPY bin/kube-webhook-certgen /kube-webhook-certgen
USER 65532:65532
ENTRYPOINT ["/kube-webhook-certgen"]
