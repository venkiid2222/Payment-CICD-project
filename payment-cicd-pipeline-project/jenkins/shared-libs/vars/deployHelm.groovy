#!/usr/bin/env groovy
// ============================================================
//  Shared Library: deployHelm.groovy
//  Reusable Helm deployment function across all environments
//  Author: Venkatesh Nagelli | HCL Technologies
// ============================================================

/**
 * Deploy a Helm chart to the target EKS namespace.
 *
 * @param config Map with keys:
 *   env        - target environment name (dev/qa/uat/prod)
 *   appName    - Helm release name
 *   imageTag   - Docker image tag to deploy
 *   chartPath  - path to Helm chart directory
 *   namespace  - Kubernetes namespace
 *   valuesFile - path to environment-specific values.yaml
 *   timeout    - helm upgrade timeout (default: 5m)
 */
def deploy(Map config) {
    def env        = config.env        ?: error("env is required")
    def appName    = config.appName    ?: error("appName is required")
    def imageTag   = config.imageTag   ?: error("imageTag is required")
    def chartPath  = config.chartPath  ?: error("chartPath is required")
    def namespace  = config.namespace  ?: "${appName}-${env}"
    def valuesFile = config.valuesFile ?: "helm/${appName}/values-${env}.yaml"
    def timeout    = config.timeout    ?: "5m"
    def ecrRegistry = "${env.AWS_ACCOUNT_ID}.dkr.ecr.us-east-1.amazonaws.com"

    echo "🚀 Deploying ${appName}:${imageTag} → ${env} (namespace: ${namespace})"

    container('helm') {
        sh """
            set -euo pipefail

            # Ensure namespace exists
            kubectl get namespace ${namespace} 2>/dev/null || \
              kubectl create namespace ${namespace}

            # Label namespace for network policies
            kubectl label namespace ${namespace} \
              environment=${env} \
              app.kubernetes.io/managed-by=helm \
              --overwrite

            # Pull AWS Secrets Manager values into a temp file
            aws secretsmanager get-secret-value \
              --secret-id payment/${env}/app-secrets \
              --query SecretString \
              --output text > /tmp/secrets-${env}.json

            # Helm upgrade / install
            helm upgrade --install ${appName} ${chartPath} \
              --namespace ${namespace} \
              --values ${valuesFile} \
              --set image.repository=${ecrRegistry}/${appName} \
              --set image.tag=${imageTag} \
              --set global.environment=${env} \
              --set global.buildNumber=${BUILD_NUMBER} \
              --set-json "secrets=\$(cat /tmp/secrets-${env}.json)" \
              --atomic \
              --cleanup-on-fail \
              --timeout ${timeout} \
              --wait \
              --history-max 10

            # Clean up temp secrets file
            rm -f /tmp/secrets-${env}.json

            echo "✅ Helm deploy complete: ${appName}:${imageTag} on ${env}"
        """
    }

    // Verify rollout
    container('kubectl') {
        sh """
            kubectl rollout status deployment/${appName} \
              --namespace ${namespace} \
              --timeout=120s
            
            echo "── Pod status after deploy ──"
            kubectl get pods \
              -n ${namespace} \
              -l app.kubernetes.io/name=${appName} \
              --sort-by='.status.startTime'
        """
    }
}

return this
