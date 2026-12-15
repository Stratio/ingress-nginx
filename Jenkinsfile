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
        // nginx with Chainguard's CVE backports (NGINX_BASE upstream is frozen). Only the base of the
        // controller: built first and alone because doDockers builds in parallel, and not pushed to ECR.
        doDocker(conf: config, image: 'ingress-nginx-base',
                 context: 'images/nginx/rootfs', dockerfile: 'images/nginx/rootfs/Dockerfile')
        // The base is only in the registry hose has just pushed it to (staging in PRs, snapshots in branches),
        // which its pull registry does not serve: make package writes it as the FROM of target/controller.Dockerfile.
        def baseRegistry = doDockers.selectTargetContainerRegistry(true).url
        def baseImage = "${baseRegistry}/stratio/ingress-nginx-base:${config.INTERNAL_VERSION}"
        doPackage(conf: config, parameters: "GOCACHE=/tmp STRATIO_BASE_IMAGE=${baseImage}")
        doDockers(conf: config, dockerImages: [
            [conf: config, image: 'ingress-nginx-controller', context: 'rootfs',
             dockerfile: 'target/controller.Dockerfile', buildargs: ['TARGETARCH=amd64']],
            [conf: config, image: 'ingress-nginx-kube-webhook-certgen',
             context: 'images/kube-webhook-certgen/rootfs', dockerfile: 'stratio/kube-webhook-certgen.Dockerfile'],
        ])
        doHelmChart(conf: config, helmTarget: 'stratio-chart')
        // Without an image list it pushes the last doDockers: controller and certgen
        doPushDockerECR(conf: config, AWS_CREDENTIALS_ID: 'AWS_CREDENTIALS_ECR_TEST', AWS_REGION: 'us-east-1')
        doPushHelmECR(conf: config, AWS_CREDENTIALS_ID: 'AWS_CREDENTIALS_ECR_TEST', AWS_REGION: 'us-east-1')
    }
}
