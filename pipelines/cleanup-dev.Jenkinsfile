// Nightly safety net: makes sure the dev VMs are destroyed (replaces the
// DevTestLab auto-shutdown that indiasouthcentral lacks, see docs/adr/0002).
// Auto-applies WITHOUT approval, so it refuses any plan that creates or replaces resources.
pipeline {
  agent any

  triggers {
    // Around 23:00 India time every night ('H' spreads the minute)
    cron('TZ=Asia/Kolkata\nH 23 * * *')
  }

  options {
    disableConcurrentBuilds()
    timestamps()
    ansiColor('xterm')
    timeout(time: 20, unit: 'MINUTES')
    buildDiscarder(logRotator(numToKeepStr: '30'))
  }

  environment {
    TF_IN_AUTOMATION = 'true'
    TF_INPUT         = '0'
    TF_DIR           = 'terraform/envs/dev'
    TF_VAR_ssh_public_key_path = '/var/jenkins_conf/infrapulse_ed25519.pub'
    ARM_CLIENT_ID       = credentials('arm-client-id')
    ARM_CLIENT_SECRET   = credentials('arm-client-secret')
    ARM_TENANT_ID       = credentials('arm-tenant-id')
    ARM_SUBSCRIPTION_ID = credentials('arm-subscription-id')
  }

  stages {
    stage('Init') {
      steps {
        dir(env.TF_DIR) {
          sh 'terraform init -backend-config=backend.hcl'
        }
      }
    }

    stage('Detect admin IP') {
      steps {
        script {
          env.ADMIN_CIDRS = sh(script: 'bash scripts/detect-admin-cidrs.sh', returnStdout: true).trim()
        }
      }
    }

    stage('Plan (VMs off)') {
      steps {
        dir(env.TF_DIR) {
          script {
            def rc = sh(returnStatus: true, script: """
              terraform plan -detailed-exitcode -out=tfplan \
                -var vms_enabled=false \
                -var 'admin_cidrs=${env.ADMIN_CIDRS}'
            """)
            if (rc == 1) {
              error('terraform plan failed')
            }
            env.HAS_CHANGES = (rc == 2) ? 'true' : 'false'
          }
        }
        echo "Plan has changes: ${env.HAS_CHANGES}"
      }
    }

    stage('Safety check') {
      when { environment name: 'HAS_CHANGES', value: 'true' }
      steps {
        dir(env.TF_DIR) {
          // Fails (jq -e exits non-zero) if any resource would be created or replaced
          sh '''
            terraform show -json tfplan \
              | jq -e '[.resource_changes[] | select(.change.actions | index("create"))] | length == 0' \
              || { echo "REFUSING: cleanup plan would create or replace resources"; exit 1; }
          '''
        }
      }
    }

    stage('Apply cleanup') {
      when { environment name: 'HAS_CHANGES', value: 'true' }
      steps {
        dir(env.TF_DIR) {
          sh 'terraform apply tfplan'
        }
      }
    }
  }

  post {
    always {
      script {
        currentBuild.description = (env.HAS_CHANGES == 'true') ? 'cleaned up' : 'nothing to clean'
      }
      cleanWs()
    }
  }
}
