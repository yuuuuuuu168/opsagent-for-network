# 02-eks-lattice: EKS のサービス間通信で VPC Lattice を使い、通信エラーを起こす

EKS 上のバックエンドを AWS Gateway API Controller で VPC Lattice のサービスとして公開し、
別 VPC のクライアント EC2 とクラスター内の Pod から呼び出す構成です。
`fault` 変数（AWS 側）と `k8s/faults/`（Kubernetes 側）で障害を入れ、AWS Ops Agent for networking の調査結果を確かめます。

## 構成

```
                       VPC Lattice サービスネットワーク opsagent-sn（auth: AWS_IAM）
                         ├─ サービス backend（HTTPRoute からコントローラーが作成）
                         │
提供側 VPC 10.20.0.0/16 ─┤  関連付け + SG
  EKS（t3.medium x2）    │
   ├─ backend (nginx x2) ← Lattice プレフィックスリストから 80/tcp を許可（クラスター SG）
   └─ client Pod         │
                         │
利用側 VPC 10.30.0.0/16 ─┘  関連付け + SG
  クライアント EC2（t4g.micro, SSM で操作）
```

費用を抑えるため NAT は使わず、ノードとクライアントはパブリックサブネット（受信は SG で閉じる）に置いています。

## 障害パターン

### AWS 側（`terraform apply -var fault=<値>`）

| fault | 何が起きるか | 期待する症状 |
|---|---|---|
| `none` | 正常 | 200 |
| `node_sg_lattice_prefix_missing` | クラスター SG から Lattice プレフィックスリストの受信許可を外す | ターゲットが unhealthy、5xx |
| `consumer_vpc_association_missing` | 利用側 VPC の関連付けを外す | 利用側からタイムアウト（名前解決は成功する） |
| `consumer_association_sg_blocked` | 利用側の関連付けの SG から受信許可を外す | 利用側からタイムアウト |
| `auth_policy_blocks_consumer` | 認証ポリシーを提供側 VPC からのみ許可にする | 利用側から 403、クラスター内は 200 |

### Kubernetes 側

| マニフェスト | 何が起きるか |
|---|---|
| `k8s/faults/service-wrong-targetport.yaml` | Service の targetPort を 8080 にする（Pod は 80 で待ち受け） |
| `k8s/faults/backend-zero-replicas.yaml` | backend Deployment の replicas を 0 にする（ネットワークの設定は正常なまま、Pod がいなくなる） |

入れるときは `kubectl apply -f <マニフェスト>`、戻すときは `kubectl apply -f k8s/app.yaml` を実行します。

Kubernetes 側の障害は、Ops Agent がどこまで踏み込めるかの境界を見るケースです。初期状態の Ops Agent にはクラスターの中を見る権限がなく、AWS 側に出た影響（ターゲットの状態や変更履歴）から推理することになります。

クラスターの中も見せるときは、Agent Space のロールを EKS のアクセスエントリに登録し、読み取り専用の `AmazonAIOpsAssistantPolicy` を付けます（[公式の手順](https://docs.aws.amazon.com/devopsagent/latest/userguide/configuring-integrations-and-knowledge-aws-eks-access-setup.html)）。2027-01-02 に `service-wrong-targetport` で試した結果は次のとおりです。

- 権限を付けただけでは、回答は付ける前とほぼ同じだった
- 「kubectl で Service と Pod のポートも確認して」と頼むと、targetPort のまちがいまで特定できた
- 修正の適用を頼むと、書き込みはできず失敗した

## 使い方

必要なもの: Terraform 1.6 以上、AWS CLI、kubectl、helm

```bash
cd 02-eks-lattice

# 1. AWS 側（EKS の作成に 15 分前後かかります）
terraform -chdir=infra init
terraform -chdir=infra apply

# 2. Kubernetes 側（CRD、コントローラー、アプリ、HTTPRoute）
./scripts/setup-k8s.sh
#   → 最後に Lattice のドメイン名と疎通確認コマンドが出る

# 3. 障害を入れて Ops Agent に聞く
terraform -chdir=infra apply -var fault=auth_policy_blocks_consumer
terraform -chdir=infra apply -var fault=none     # 戻す

# 4. 片付け（Lattice サービスを先に消してから destroy する）
./scripts/destroy.sh
```

## メモ

- 障害を戻したときは、ターゲットが `HEALTHY` になり、クラスター内と利用側 VPC の両方から 200 が返ることを確認してから次の障害を入れてください。
- 2027-01-01 に EKS 1.36、コントローラー v2.5.0、Gateway API v1.5.1 の組み合わせで動作を確認しています。コントローラー v2.1 以降は Gateway API v1.5 以上が必要です。別のバージョンを使うときは `CHART_VERSION=... GATEWAY_API_VERSION=... ./scripts/setup-k8s.sh` のように上書きしてください。
- コントローラー用 IAM ポリシー（`infra/controller-iam.tf`）は公式ドキュメントの推奨インラインポリシーを元にしています。こちらも導入前に最新の内容と見比べてください。
- Gateway 名（`k8s/gateway.yaml`）と `service_network_name` は同じ名前にしておく必要があります。変えるときは両方そろえてください。
- `terraform destroy` を直接実行すると、コントローラーが作った Lattice サービスが残ってサービスネットワークの削除に失敗します。片付けは `scripts/destroy.sh` を使ってください。
- AWS Ops Agent の Agent Space、Networking specialist、EKS へのアクセス設定はコンソールで行う前提です（Terraform には含めていません）。
- 費用の目安は環境だけで 1 時間あたり約 0.3 ドルです。つけっぱなしにしないよう注意してください。
