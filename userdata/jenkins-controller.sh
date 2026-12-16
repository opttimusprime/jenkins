#!/bin/bash
set -euo pipefail

# ---------------------------------------------
# Update OS and install required packages
# ---------------------------------------------

dnf update -y

dnf install -y \
    java-21-amazon-corretto-devel \
    maven \
    nodejs22 \
    nodejs22-npm \
    git \
    wget \
    unzip \
    tar \
    gzip \
    docker \
    awscli \
    amazon-ssm-agent

# ---------------------------------------------
# Enable AWS Systems Manager
# ---------------------------------------------

systemctl enable --now amazon-ssm-agent

# ---------------------------------------------
# Install and enable Docker
# ---------------------------------------------

systemctl enable --now docker

# ---------------------------------------------
# Install Jenkins LTS
# ---------------------------------------------

wget -O /etc/yum.repos.d/jenkins.repo \
    https://pkg.jenkins.io/rpm-stable/jenkins.repo

rpm --import \
    https://pkg.jenkins.io/rpm-stable/jenkins.io-2023.key

dnf install -y jenkins

# ---------------------------------------------
# Allow Jenkins to execute Docker commands
# ---------------------------------------------

usermod -aG docker jenkins

# ---------------------------------------------
# Install kubectl for EKS
# ---------------------------------------------

ARCH=$(uname -m)

case "$ARCH" in
    x86_64) KUBECTL_ARCH="amd64" ;;
    aarch64) KUBECTL_ARCH="arm64" ;;
    *)
        echo "Unsupported architecture: $ARCH"
        exit 1
        ;;
esac

K8S_VERSION=$(curl -fsSL \
    https://dl.k8s.io/release/stable.txt)

curl -fsSL \
    "https://dl.k8s.io/release/$${K8S_VERSION}/bin/linux/$${KUBECTL_ARCH}/kubectl" \
    -o /usr/local/bin/kubectl

chmod 755 /usr/local/bin/kubectl

# ---------------------------------------------
# Install Helm
# ---------------------------------------------

curl -fsSL \
    https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 \
    -o /tmp/get-helm-3

chmod 700 /tmp/get-helm-3
/tmp/get-helm-3

# ---------------------------------------------
# Install Trivy
# ---------------------------------------------

if ! command -v trivy >/dev/null 2>&1; then

    cat > /etc/yum.repos.d/trivy.repo <<'EOF'
[trivy]
name=Trivy repository
baseurl=https://aquasecurity.github.io/trivy-repo/rpm/releases/$basearch/
gpgcheck=1
enabled=1
gpgkey=https://aquasecurity.github.io/trivy-repo/rpm/public.key
EOF

    dnf install -y trivy

fi

# ---------------------------------------------
# Configure disk-backed temporary storage
# for Trivy image scanning
# ---------------------------------------------

mkdir -p /var/lib/jenkins/trivy-tmp

chown jenkins:jenkins /var/lib/jenkins/trivy-tmp

chmod 700 /var/lib/jenkins/trivy-tmp

mkdir -p /etc/systemd/system/jenkins.service.d

cat > /etc/systemd/system/jenkins.service.d/trivy-tmp.conf <<'EOF'
[Service]
Environment="TMPDIR=/var/lib/jenkins/trivy-tmp"
EOF

systemctl daemon-reload

# ---------------------------------------------
# Prepare Jenkins workspace
# ---------------------------------------------

mkdir -p /var/lib/jenkins/workspace
chown -R jenkins:jenkins /var/lib/jenkins/workspace

# ---------------------------------------------
# Start Jenkins
# ---------------------------------------------

systemctl enable --now jenkins

# ---------------------------------------------
# Verify installed tools
# ---------------------------------------------

java -version
git --version
docker --version
aws --version
kubectl version --client
helm version --short
trivy --version

runuser -u jenkins -- bash -c 'cd /var/lib/jenkins && trivy --version'

# ---------------------------------------------
# Verify Jenkins temporary storage
# ---------------------------------------------

ls -ld /var/lib/jenkins/trivy-tmp

df -h /var/lib/jenkins/trivy-tmp

JENKINS_PID=$(systemctl show jenkins --property=MainPID --value)

tr '\0' '\n' < "/proc/$JENKINS_PID/environ" | \
    grep -Fx 'TMPDIR=/var/lib/jenkins/trivy-tmp'

echo "Jenkins controller installation completed."
