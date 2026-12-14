@Library('libpipelines') _

hose {
    EMAIL = 'platform@stratio.com'
    BUILDTOOL = 'make'
    BUILDTOOL_IMAGE = 'golang:1.26.12'        // = GOLANG_VERSION; stratio/sync-upstream.sh keeps it in sync
    BUILDTOOL_MEMORY_REQUEST = '1024Mi'
    BUILDTOOL_MEMORY_LIMIT = '4096Mi'
    DEVTIMEOUT = 120                           // ingress-nginx-base compiles nginx and its modules
    VERSIONING_TYPE = 'stratioVersion-3-3'     // <UPSTREAM_VERSION>-<VERSION>, e.g. 1.15.20-0.1.0
    UPSTREAM_VERSION = '1.15.20'               // chainguard-forks tag controller-v<UPSTREAM_VERSION>
    DEPLOYONPRS = true
    GRYPE_TEST = true

    DEV = { config ->
        doPackage(conf: config, parameters: 'GOCACHE=/tmp')
        // nginx with Chainguard's CVE backports (NGINX_BASE upstream is frozen). Only the base of the
        // controller: built alone because doDockers builds in parallel, and not pushed to ECR.
        doDocker(conf: config, image: 'ingress-nginx-base',
                 context: 'images/nginx/rootfs', dockerfile: 'images/nginx/rootfs/Dockerfile')
        doDockers(conf: config, dockerImages: [
            [conf: config, image: 'ingress-nginx-controller', context: 'rootfs', dockerfile: 'rootfs/Dockerfile',
             // without registry: hose prefixes every FROM with its pull registry
             buildargs: ["BASE_IMAGE=stratio/ingress-nginx-base:${config.INTERNAL_VERSION}", 'TARGETARCH=amd64']],
            [conf: config, image: 'ingress-nginx-kube-webhook-certgen',
             context: 'images/kube-webhook-certgen/rootfs', dockerfile: 'stratio/kube-webhook-certgen.Dockerfile'],
        ])
        doHelmChart(conf: config, helmTarget: 'stratio-chart')
        // Without an image list it pushes the last doDockers: controller and certgen
        doPushDockerECR(conf: config, AWS_CREDENTIALS_ID: 'AWS_CREDENTIALS_ECR_TEST', AWS_REGION: 'us-east-1')
        doPushHelmECR(conf: config, AWS_CREDENTIALS_ID: 'AWS_CREDENTIALS_ECR_TEST', AWS_REGION: 'us-east-1')
    }
}
