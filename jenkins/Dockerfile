FROM jenkins/jenkins:lts-jdk21

USER root

# Base tools
RUN apt-get update \
 && apt-get install -y --no-install-recommends curl unzip jq python3 python3-venv ca-certificates openssh-client \
 && rm -rf /var/lib/apt/lists/*

# Docker CLI only (no daemon): builds talk to the host's Docker through the mounted socket
RUN install -m 0755 -d /etc/apt/keyrings \
 && curl -fsSL --retry 5 --retry-all-errors --retry-delay 3 https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc \
 && echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo $VERSION_CODENAME) stable" \
      > /etc/apt/sources.list.d/docker.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends docker-ce-cli docker-buildx-plugin \
 && rm -rf /var/lib/apt/lists/*

# Terraform: pinned to the same version you use locally (set in jenkins/.env)
ARG TERRAFORM_VERSION
RUN test -n "$TERRAFORM_VERSION" \
 && curl -fsSL --retry 5 --retry-all-errors --retry-delay 3 -o /tmp/tf.zip "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
 && unzip /tmp/tf.zip -d /usr/local/bin \
 && rm /tmp/tf.zip

# tflint: copied from the official image (pinned version). Downloading from GitHub
# release assets is blocked on some networks (ADR 0006).
COPY --from=ghcr.io/terraform-linters/tflint:v0.66.0 /usr/local/bin/tflint /usr/local/bin/tflint

# Checkov: security/misconfiguration scanner, in its own virtualenv
RUN python3 -m venv /opt/checkov \
 && /opt/checkov/bin/pip install --no-cache-dir checkov \
 && ln -s /opt/checkov/bin/checkov /usr/local/bin/checkov

# Ansible: pinned to the version used locally (set in jenkins/.env)
ARG ANSIBLE_CORE_VERSION
RUN test -n "$ANSIBLE_CORE_VERSION" \
 && python3 -m venv /opt/ansible \
 && /opt/ansible/bin/pip install --no-cache-dir "ansible-core==${ANSIBLE_CORE_VERSION}" \
 && for f in /opt/ansible/bin/ansible*; do ln -s "$f" /usr/local/bin/; done

USER jenkins

# Plugins baked into the image, so every rebuild is identical
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli -f /usr/share/jenkins/ref/plugins.txt

# Skip the setup wizard: JCasC configures everything
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
