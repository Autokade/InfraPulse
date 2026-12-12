// Terraform pipeline for the dev environment.
// ACTION=plan  -> lint, scan, plan (no changes made)
// ACTION=apply -> same, then wait for approval, then apply the exact saved plan
pipeline {
  agent any

  parameters {
    choice(name: 'ACTION', choices: ['plan', 'apply'],
           description: 'plan = preview only; apply = plan, wait for approval, then apply')
    booleanParam(name: 'VMS_ENABLED', defaultValue: false,
                 description: 'true = VMs should exist; false = VMs should be removed (network stays)')
  }

  options {
    disableConcurrentBuilds()            // never two Terraform runs against the same state
    timestamps()
    ansiColor('xterm')
    timeout(time: 45, unit: 'MINUTES')
    buildDiscarder(logRotator(numToKeepStr: '20'))
  }

  environment {
    TF_IN_AUTOMATION = 'true'            // shorter Terraform output, no "run terraform apply" hints
    TF_INPUT         = '0'               // never prompt; fail instead
    TF_DIR           = 'terraform/envs/dev'
    // Public key mounted read-only into the container (jenkins/docker-compose.yml)
    TF_VAR_ssh_public_key_path = '/var/jenkins_conf/infrapulse_ed25519.pub'
    // Secret text credentials from JCasC; Jenkins masks them in logs.
    // The azurerm provider and backend read these ARM_* names automatically.
    ARM_CLIENT_ID       = credentials('arm-client-id')
    ARM_CLIENT_SECRET   = credentials('arm-client-secret')
    ARM_TENANT_ID       = credentials('arm-tenant-id')
    ARM_SUBSCRIPTION_ID = credentials('arm-subscription-id')
  }

  stages {
    stage('Tool versions') {
      steps {
        sh 'terraform version && tflint --version && checkov --version'
      }
    }

    stage('Format') {
      steps {
        sh 'terraform fmt -check -recursive -diff terraform'
      }
    }

    stage('Init & validate') {
      steps {
        dir(env.TF_DIR) {
          sh 'terraform init -backend-config=backend.hcl'
          sh 'terraform validate'
        }
      }
    }

    stage('Lint') {
      steps {
        dir('terraform') {
          // Errors fail the build; warnings are reported (to be triaged)
          sh 'tflint --recursive --minimum-failure-severity=error'
        }
      }
    }

    stage('Security scan') {
      steps {
        // Hard gate: every finding must be fixed or skipped with a reason (docs/adr/0003)
        sh 'checkov -d terraform --framework terraform --compact --quiet > checkov.txt || { cat checkov.txt; exit 1; }; cat checkov.txt'
        archiveArtifacts artifacts: 'checkov.txt'
      }
    }

    stage('Detect admin IP') {
      steps {
        script {
          // Jenkins runs on your machine, so its public IP is your public IP
          env.ADMIN_IP = sh(script: 'curl -fsS https://api.ipify.org', returnStdout: true).trim()
        }
        echo "Admin IP for the SSH rule: ${env.ADMIN_IP}"
      }
    }

    stage('Plan') {
      steps {
        dir(env.TF_DIR) {
          script {
            // -detailed-exitcode: 0 = no changes, 1 = error, 2 = changes present
            def rc = sh(returnStatus: true, script: """
              terraform plan -detailed-exitcode -out=tfplan \
                -var vms_enabled=${params.VMS_ENABLED} \
                -var 'admin_cidrs=["${env.ADMIN_IP}/32"]'
            """)
            if (rc == 1) {
              error('terraform plan failed')
            }
            env.HAS_CHANGES = (rc == 2) ? 'true' : 'false'
            sh 'terraform show -no-color tfplan > plan.txt'
          }
        }
        archiveArtifacts artifacts: "${env.TF_DIR}/plan.txt"
        echo "Plan has changes: ${env.HAS_CHANGES}"
      }
    }

    stage('Approve') {
      when {
        allOf {
          expression { params.ACTION == 'apply' }
          environment name: 'HAS_CHANGES', value: 'true'
        }
      }
      steps {
        timeout(time: 30, unit: 'MINUTES') {
          input message: 'Apply this plan? Review plan.txt under Build Artifacts first.', ok: 'Apply'
        }
      }
    }

    stage('Apply') {
      when {
        allOf {
          expression { params.ACTION == 'apply' }
          environment name: 'HAS_CHANGES', value: 'true'
        }
      }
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
        currentBuild.description = "${params.ACTION} | vms=${params.VMS_ENABLED} | changes=${env.HAS_CHANGES ?: 'n/a'}"
      }
      cleanWs()   // the saved plan can contain secrets; never leave it on disk
    }
  }
}
