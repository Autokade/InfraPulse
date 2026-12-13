// Build -> scan -> push the API image. Tag = git commit SHA (never 'latest').
pipeline {
  agent any

  parameters {
    booleanParam(name: 'DEPLOY', defaultValue: true,
                 description: 'After pushing, deploy this image to the dev VMs (untick if the VMs are off)')
  }

  options {
    disableConcurrentBuilds()
    timestamps()
    ansiColor('xterm')
    timeout(time: 30, unit: 'MINUTES')
    buildDiscarder(logRotator(numToKeepStr: '20'))
  }

  environment {
    IMAGE_REPO    = 'infrapulse-api'
    ARM_CLIENT_ID     = credentials('arm-client-id')
    ARM_CLIENT_SECRET = credentials('arm-client-secret')
    // ACR_LOGIN_SERVER comes from JCasC globalNodeProperties
  }

  stages {
    stage('Tag') {
      steps {
        script {
          env.IMAGE_TAG = sh(script: 'git rev-parse --short=8 HEAD', returnStdout: true).trim()
          env.IMAGE = "${env.ACR_LOGIN_SERVER}/${env.IMAGE_REPO}:${env.IMAGE_TAG}"
        }
        echo "Image: ${env.IMAGE}"
      }
    }

    stage('Build') {
      steps {
        sh 'docker build --pull -t "$IMAGE" app'
      }
    }

    stage('Scan (Trivy)') {
      steps {
        // Fail on HIGH/CRITICAL vulnerabilities that have a fix available.
        // Trivy runs as a container via the host socket; its DB is cached in a volume.
        sh '''
          docker run --rm \
            -v /var/run/docker.sock:/var/run/docker.sock \
            -v infrapulse-trivy-cache:/root/.cache/ \
            aquasec/trivy:0.77.0 image \
              --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed --no-progress \
              "$IMAGE"
        '''
      }
    }

    stage('Push') {
      steps {
        // Credentials go to a per-build folder that cleanWs() deletes afterwards
        sh '''
          export DOCKER_CONFIG="$WORKSPACE/.docker"
          echo "$ARM_CLIENT_SECRET" | docker login "$ACR_LOGIN_SERVER" -u "$ARM_CLIENT_ID" --password-stdin
          docker push "$IMAGE"
          docker logout "$ACR_LOGIN_SERVER"
        '''
      }
    }

    stage('Trigger deploy') {
      when { expression { params.DEPLOY } }
      steps {
        build job: 'infrapulse-deploy-app', wait: false,
              parameters: [string(name: 'IMAGE_TAG', value: env.IMAGE_TAG)]
      }
    }
  }

  post {
    always {
      script {
        currentBuild.description = env.IMAGE_TAG ?: 'no tag'
      }
      sh 'docker image rm "$IMAGE" >/dev/null 2>&1 || true'   // free disk space on the host
      cleanWs()
    }
  }
}
