#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <dev|stage|prod>" >&2
  exit 2
fi

environment="$1"
case "$environment" in
  dev|stage|prod) ;;
  *)
    echo "Environment must be dev, stage, or prod." >&2
    exit 2
    ;;
esac

resource_group="IACC-ProjectC-${environment}-rg-01"
cluster_name="projectc-${environment}-aks-01"
script_dir="$(cd -- "$(dirname -- "$0")" && pwd)"

az account show --only-show-errors >/dev/null
az aks update \
  --resource-group "$resource_group" \
  --name "$cluster_name" \
  --enable-gateway-api \
  --enable-app-routing-istio \
  --only-show-errors

az aks get-credentials \
  --resource-group "$resource_group" \
  --name "$cluster_name" \
  --overwrite-existing
kubelogin convert-kubeconfig -l azurecli

kubectl wait \
  --for=condition=Established \
  --timeout=180s \
  crd/gatewayclasses.gateway.networking.k8s.io
for attempt in {1..60}; do
  if kubectl get gatewayclass approuting-istio >/dev/null 2>&1; then
    break
  fi
  sleep 10
done
kubectl get gatewayclass approuting-istio
kubectl apply -f "$script_dir/sample-app.yaml"
kubectl apply -f "$script_dir/gateway.yaml"

echo "Waiting for the managed public Gateway address..."
for attempt in {1..60}; do
  address="$(kubectl get gateway project-c-gateway \
    --namespace ingress-demo \
    -o jsonpath='{.status.addresses[0].value}')"
  if [[ -n "$address" ]]; then
    echo "Test endpoint: http://${address}/"
    exit 0
  fi
  sleep 10
done

echo "Gateway has no address yet. Check its status with:" >&2
echo "kubectl get gateway project-c-gateway -n ingress-demo -o yaml" >&2
exit 1
