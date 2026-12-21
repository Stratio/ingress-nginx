@Library('libpipelines') _

hose {
    EMAIL = 'platform@stratio.com'
    BUILDTOOL = 'make'
    BUILDTOOL_IMAGE = 'golang:1.26.12'        // = GOLANG_VERSION; stratio/sync-upstream.sh keeps it in sync
    BUILDTOOL_MEMORY_REQUEST = '1024Mi'
    BUILDTOOL_MEMORY_LIMIT = '4096Mi'
    DEVTIMEOUT = 60                            // ~18 min per build, most of it ingress-nginx-base compiling nginx
    VERSIONING_TYPE = 'semver'                 // VERSION = the chainguard-forks tag built, controller-v<VERSION>
    DEPLOYONPRS = true
    GRYPE_TEST = true                          // the controller also pulls its base from the grype registry (DEV)

    DEV = { config ->
        // nginx with Chainguard's CVE backports (NGINX_BASE upstream is frozen). Only the base of the
        // controller: built first and alone because doDockers builds in parallel, and not pushed to ECR.
        doDocker(conf: config, image: 'ingress-nginx-base',
                 context: 'images/nginx/rootfs', dockerfile: 'images/nginx/rootfs/Dockerfile')
        // With GRYPE_TEST, hose first pushes every image to its grype registry, then copies it to staging or
        // snapshots: none of them is behind its pull registry. make package writes the base image in the grype
        // registry as the FROM of target/controller.Dockerfile.
        def baseRegistry = config.ADMIN_VARS.ADMIN_DOCKER_REGISTRY_GRYPE.url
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
