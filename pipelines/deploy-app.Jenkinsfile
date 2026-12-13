// Deploy an API image to the dev VMs with Ansible.
// IMAGE_TAG = git SHA pushed by infrapulse-build-app. An older tag = rollback.
pipeline {
  agent any

  // Parameters are defined in jenkins/casc.yaml (Job DSL), not here: Job DSL rewrites
  // job config on every Jenkins start and would erase them (ADR 0009)

  options {
    disableConcurrentBuilds()     // one deploy at a time
    timestamps()
    ansiColor('xterm')
    timeout(time: 30, unit: 'MINUTES')
    buildDiscarder(logRotator(numToKeepStr: '30'))
  }

  environment {
    TF_IN_AUTOMATION = 'true'
    TF_INPUT         = '0'
    ANSIBLE_CONFIG   = "${WORKSPACE}/ansible/ansible.cfg"
    ANSIBLE_FORCE_COLOR = 'true'
    ARM_CLIENT_ID       = credentials('arm-client-id')
    ARM_CLIENT_SECRET   = credentials('arm-client-secret')
    ARM_TENANT_ID       = credentials('arm-tenant-id')
    ARM_SUBSCRIPTION_ID = credentials('arm-subscription-id')
    // ACR_LOGIN_SERVER comes from JCasC globalNodeProperties
  }

  stages {
    stage('Check input') {
      steps {
        script {
          if (!(params.IMAGE_TAG ==~ /^[0-9a-f]{8}$/)) {
            error("IMAGE_TAG must be an 8-character git SHA, got: '${params.IMAGE_TAG}'")
          }
          currentBuild.description = "deploy ${params.IMAGE_TAG}"
        }
      }
    }

    stage('Test alert rules') {
      steps {
        // promtool runs in a container on the HOST's Docker; --volumes-from gives it
        // Jenkins' home volume, so the workspace exists at the same path (ADR 0010)
        sh '''
          PROM_IMAGE=$(awk '/^prometheus_image:/{print $2}' ansible/roles/monitoring/defaults/main.yml)
          docker run --rm --volumes-from infrapulse-jenkins \
            -w "$WORKSPACE/ansible/roles/monitoring/files/prometheus/tests" \
            --entrypoint promtool "$PROM_IMAGE" test rules alerts.test.yml
        '''
      }
    }

    stage('Inventory from Terraform') {
      steps {
        sh 'terraform -chdir=terraform/envs/dev init -backend-config=backend.hcl'
        sh './scripts/gen-inventory.sh'
      }
    }

    stage('Wait for SSH') {
      steps {
        withCredentials([sshUserPrivateKey(credentialsId: 'infrapulse-ssh', keyFileVariable: 'SSH_KEY')]) {
          // Fresh VMs can take a minute or two before SSH answers
          sh 'ansible all -m ansible.builtin.wait_for_connection -a "timeout=300" -e ansible_ssh_private_key_file="$SSH_KEY"'
        }
      }
    }

    stage('Base configuration') {
      steps {
        withCredentials([sshUserPrivateKey(credentialsId: 'infrapulse-ssh', keyFileVariable: 'SSH_KEY')]) {
          sh 'ansible-playbook ansible/playbooks/site.yml -e ansible_ssh_private_key_file="$SSH_KEY" -e grafana_admin_password_file=/run/secrets/grafana_admin_password -e discord_webhook_url_file=/run/secrets/discord_webhook_url'
        }
      }
    }

    stage('Deploy app') {
      steps {
        withCredentials([sshUserPrivateKey(credentialsId: 'infrapulse-ssh', keyFileVariable: 'SSH_KEY')]) {
          // The role ends with a /readyz check, so a broken image fails this stage
          sh 'ansible-playbook ansible/playbooks/deploy-app.yml -e app_image_tag="$IMAGE_TAG" -e ansible_ssh_private_key_file="$SSH_KEY"'
        }
      }
    }
  }

  post {
    always {
      cleanWs()
    }
  }
}
