@Library('libpipelines') _

// main is not built: the active line is branch-<X.Y>, the default branch (branch-1.15 today, see its
// stratio/README.md). The Release job reads this Jenkinsfile first, so it only has to load hose and compute the
// release branch with the same versioning type: hose then reloads the Jenkinsfile of that branch
// (NEXT_VERSION 1.15.20-BUILD -> branch-1.15).
hose {
    EMAIL = 'platform@stratio.com'
    BUILDTOOL = 'make'
    VERSIONING_TYPE = 'semver'

    DEV = { config -> }
}
