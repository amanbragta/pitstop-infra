#!/usr/bin/env bash
# End a session: remove what the cluster created in AWS, then terraform destroy.
# Order matters - the load balancer controller must still be running to
# delete the NLB it made. Terraform doesn't know the NLB exists.
set -euo pipefail

INFRA_DIR="$(cd "$(dirname "$0")/.." && pwd)"
export AWS_PROFILE=receipt AWS_REGION=us-east-1

die() { echo "error: $*" >&2; exit 1; }

vpc="$(terraform -chdir="$INFRA_DIR" output -raw vpc_id)"
[ -n "$vpc" ] || die "nothing in Terraform state - already torn down?"

context="$(kubectl config current-context)"
[ "$context" = receipt-eks ] || die "kubectl points at '$context', not receipt-eks"

pvcs="$(kubectl get pvc -A -o name)"
[ -z "$pvcs" ] || die "PVCs exist - this script doesn't clean up EBS volumes yet"

echo "==> stop ArgoCD from recreating the Gateway"
kubectl delete application root gateway -n argocd --ignore-not-found

echo "==> delete the Gateway (Envoy drops its Service, the controller drops the NLB)"
kubectl delete gateway public -n gateway --ignore-not-found

echo "==> waiting for the NLB to be gone"
for i in $(seq 30); do
  svcs="$(kubectl get svc -A -o jsonpath='{.items[?(@.spec.type=="LoadBalancer")].metadata.name}')"
  lbs="$(aws elbv2 describe-load-balancers --query "length(LoadBalancers[?VpcId=='$vpc'])" --output text)"
  if [ -z "$svcs" ] && [ "$lbs" = 0 ]; then break; fi
  if [ "$i" = 30 ]; then
    die "load balancer still there after 5 min - NOT running terraform destroy. Check: kubectl logs -n kube-system deploy/aws-load-balancer-controller"
  fi
  echo "    still there: services [$svcs] load balancers [$lbs]"
  sleep 10
done

echo "==> terraform destroy"
terraform -chdir="$INFRA_DIR" destroy
