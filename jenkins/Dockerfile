FROM jenkins/jenkins:lts-jdk21

USER root

# Base tools
RUN apt-get update \
 && apt-get install -y --no-install-recommends curl unzip jq python3 python3-venv ca-certificates \
 && rm -rf /var/lib/apt/lists/*

# Terraform: pinned to the same version you use locally (set in jenkins/.env)
ARG TERRAFORM_VERSION
RUN test -n "$TERRAFORM_VERSION" \
 && curl -fsSL -o /tmp/tf.zip "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
 && unzip /tmp/tf.zip -d /usr/local/bin \
 && rm /tmp/tf.zip

# tflint: Terraform linter
RUN curl -fsSL -o /tmp/tflint.zip "https://github.com/terraform-linters/tflint/releases/latest/download/tflint_linux_amd64.zip" \
 && unzip /tmp/tflint.zip -d /usr/local/bin \
 && rm /tmp/tflint.zip

# Checkov: security/misconfiguration scanner, in its own virtualenv
RUN python3 -m venv /opt/checkov \
 && /opt/checkov/bin/pip install --no-cache-dir checkov \
 && ln -s /opt/checkov/bin/checkov /usr/local/bin/checkov

USER jenkins

# Plugins baked into the image, so every rebuild is identical
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli -f /usr/share/jenkins/ref/plugins.txt

# Skip the setup wizard: JCasC configures everything
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
