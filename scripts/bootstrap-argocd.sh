#!/usr/bin/env bash
# Bootstrap ArgoCD on a fresh cluster created by `terraform apply`.
# The one manual step in the GitOps loop: after this, everything in the
# cluster comes from pitstop-config.
set -euo pipefail

ARGOCD_CHART_VERSION="10.11.6"
INFRA_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_DIR="${CONFIG_DIR:-$INFRA_DIR/../pitstop-config}"
DEPLOY_KEY="${DEPLOY_KEY:-$HOME/.ssh/receipt-config-argocd-ro}"
REPO_URL="git@github.com:amanbragta/pitstop-config.git"

die() { echo "error: $*" >&2; exit 1; }

[ -f "$DEPLOY_KEY" ] || die "read-only deploy key not found at $DEPLOY_KEY"
[ -f "$CONFIG_DIR/argocd/bootstrap/root-app.yaml" ] || die "pitstop-config not found at $CONFIG_DIR"

cluster="$(terraform -chdir="$INFRA_DIR" output -raw cluster_name)"
[ -n "$cluster" ] || die "no cluster in Terraform state - run terraform apply first"

echo "==> kubeconfig for $cluster"
aws eks update-kubeconfig --name "$cluster" --region us-east-1 --profile receipt --alias receipt-eks

echo "==> ArgoCD chart $ARGOCD_CHART_VERSION"
helm upgrade --install argocd argo-cd \
  --repo https://argoproj.github.io/argo-helm \
  --version "$ARGOCD_CHART_VERSION" \
  --namespace argocd --create-namespace \
  --set dex.enabled=false \
  --wait --timeout 10m

echo "==> repository Secret (read-only deploy key)"
kubectl create secret generic receipt-config-repo -n argocd \
  --from-literal=type=git \
  --from-literal=url="$REPO_URL" \
  --from-file=sshPrivateKey="$DEPLOY_KEY" \
  --dry-run=client -o yaml \
  | kubectl apply --server-side -f -
kubectl label secret receipt-config-repo -n argocd \
  argocd.argoproj.io/secret-type=repository --overwrite

echo "==> root app"
kubectl apply -f "$CONFIG_DIR/argocd/bootstrap/root-app.yaml"
kubectl wait application/root -n argocd \
  --for=jsonpath='{.status.sync.status}'=Synced --timeout=5m

echo "==> done. Watch the cards: kubectl get applications -n argocd -w"
