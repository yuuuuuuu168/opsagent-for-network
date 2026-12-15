#!/usr/bin/env bash
# 片付け。コントローラーが作った Lattice サービスを先に消さないと、
# サービスネットワークが削除できず terraform destroy が失敗するため、この順番で消す。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INFRA_DIR="${SCRIPT_DIR}/../infra"
K8S_DIR="${SCRIPT_DIR}/../k8s"
CTRL_NS="$(terraform -chdir="${INFRA_DIR}" output -raw controller_namespace)"

echo "==> HTTPRoute / Gateway を削除（コントローラーが Lattice サービスを消す）"
kubectl delete -f "${K8S_DIR}/httproute.yaml" --ignore-not-found
kubectl delete -f "${K8S_DIR}/gateway.yaml" --ignore-not-found

echo "==> Lattice サービスの削除を待つ（60 秒）"
sleep 60

kubectl delete -f "${K8S_DIR}/app.yaml" --ignore-not-found
helm uninstall gateway-api-controller -n "${CTRL_NS}" || true

echo "==> terraform destroy"
terraform -chdir="${INFRA_DIR}" destroy
