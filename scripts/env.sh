# Usage: source scripts/env.sh   (from anywhere inside the repo)
# Sets up a work session: venv, Azure subscription, Ansible config, admin IP.
REPO_ROOT=$(git rev-parse --show-toplevel)

source ~/.venvs/infrapulse/bin/activate

export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
export TF_VAR_admin_cidrs=$(bash "$REPO_ROOT/scripts/detect-admin-cidrs.sh")

# /mnt/d is world-writable, so Ansible would ignore an ansible.cfg found in the
# current directory; pointing at it explicitly works
export ANSIBLE_CONFIG="$REPO_ROOT/ansible/ansible.cfg"

echo "subscription: $ARM_SUBSCRIPTION_ID"
echo "admin_cidrs:  $TF_VAR_admin_cidrs"
echo "ansible cfg:  $ANSIBLE_CONFIG"
export PYTHONWARNINGS="ignore:DSA is deprecated"
export TF_VAR_jenkins_sp_object_id=$(az ad sp list --display-name sp-infrapulse-jenkins --query "[0].id" -o tsv)
export ACR_LOGIN_SERVER=$(terraform -chdir="$REPO_ROOT/terraform/bootstrap" output -raw acr_login_server)
