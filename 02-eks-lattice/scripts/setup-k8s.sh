#!/usr/bin/env bash
# terraform apply の後に実行する。
# Gateway API の CRD と AWS Gateway API Controller を入れ、サンプルアプリと HTTPRoute をデプロイする。
set -euo pipefail

# バージョンは導入前に公式リリースを確認して必要なら上書きする
#   https://github.com/aws/aws-application-networking-k8s/releases
#   https://github.com/kubernetes-sigs/gateway-api/releases
CHART_VERSION="${CHART_VERSION:-v1.1.6}"
GATEWAY_API_VERSION="${GATEWAY_API_VERSION:-v1.2.1}"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INFRA_DIR="${SCRIPT_DIR}/../infra"
K8S_DIR="${SCRIPT_DIR}/../k8s"

tf_out() { terraform -chdir="${INFRA_DIR}" output -raw "$1"; }

REGION="$(tf_out region)"
ACCOUNT_ID="$(tf_out account_id)"
CLUSTER_NAME="$(tf_out cluster_name)"
VPC_ID="$(tf_out provider_vpc_id)"
CTRL_NS="$(tf_out controller_namespace)"
CTRL_SA="$(tf_out controller_service_account)"

echo "==> kubeconfig を更新"
aws eks update-kubeconfig --region "${REGION}" --name "${CLUSTER_NAME}"

echo "==> Gateway API CRD (${GATEWAY_API_VERSION})"
kubectl apply -f "https://github.com/kubernetes-sigs/gateway-api/releases/download/${GATEWAY_API_VERSION}/standard-install.yaml"

echo "==> AWS Gateway API Controller (${CHART_VERSION})"
helm upgrade --install gateway-api-controller \
  oci://public.ecr.aws/aws-application-networking-k8s/aws-gateway-controller-chart \
  --version "${CHART_VERSION}" \
  --namespace "${CTRL_NS}" --create-namespace \
  --set serviceAccount.create=true \
  --set serviceAccount.name="${CTRL_SA}" \
  --set awsRegion="${REGION}" \
  --set awsAccountId="${ACCOUNT_ID}" \
  --set clusterVpcId="${VPC_ID}" \
  --set clusterName="${CLUSTER_NAME}" \
  --set log.level=info \
  --wait

echo "==> GatewayClass / Gateway / アプリ / HTTPRoute"
kubectl apply -f "${K8S_DIR}/gatewayclass.yaml"
kubectl apply -f "${K8S_DIR}/gateway.yaml"
kubectl apply -f "${K8S_DIR}/app.yaml"
kubectl apply -f "${K8S_DIR}/httproute.yaml"

echo "==> Lattice のドメイン名が付くのを待つ"
for _ in $(seq 1 30); do
  DNS="$(kubectl get httproute backend -n default \
    -o jsonpath='{.metadata.annotations.application-networking\.k8s\.aws/lattice-assigned-domain-name}' 2>/dev/null || true)"
  if [ -n "${DNS}" ]; then
    echo "Lattice service DNS: ${DNS}"
    echo
    echo "クラスター内から:  kubectl exec client -- curl -s -o /dev/null -w '%{http_code}\n' http://${DNS}"
    echo "利用側 VPC から:   $(tf_out client_session_command) で入って curl http://${DNS}"
    exit 0
  fi
  sleep 10
done

echo "ドメイン名が付きませんでした。コントローラーのログを確認してください:" >&2
echo "  kubectl logs -n ${CTRL_NS} deploy/gateway-api-controller-aws-gateway-controller-chart" >&2
exit 1
