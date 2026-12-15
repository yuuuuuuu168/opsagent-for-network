# 01-ec2-ssm: EC2 に SSM でアクセスできない

インターネットへの出口を持たないプライベートサブネットの EC2 に、SSM の VPC エンドポイント経由でつなぐ構成です。
`fault` 変数で障害を1つずつ入れ、AWS Ops Agent for networking がどこまで原因を特定できるかを確かめます。

## 構成

```
VPC 10.10.0.0/16（IGW・NAT なし）
├─ app サブネット 10.10.1.0/24 ── EC2 (AL2023 arm64 / t4g.micro)  ※専用 NACL
└─ endpoint サブネット 10.10.10.0/24 ── VPC エンドポイント ssm / ssmmessages / ec2messages
VPC フローログ → CloudWatch Logs
```

エンドポイントを別サブネットに置いているのは、NACL の障害を再現するためです（同じサブネット内の通信には NACL が効かないため）。

## 障害パターン

| fault | 何が起きるか | 原因の層 |
|---|---|---|
| `none` | 正常 | - |
| `instance_sg_egress` | EC2 の SG から 443 の送信許可を外す | SG |
| `endpoint_sg_ingress` | エンドポイントの SG から 443 の受信許可を外す | SG |
| `ssmmessages_endpoint_missing` | ssmmessages だけ作らない。マネージドノードとしては見えるのにセッションが張れない | エンドポイント |
| `endpoint_private_dns_disabled` | プライベート DNS を無効にし、パブリックの名前解決に向かわせる | DNS |
| `nacl_deny` | EC2 サブネットの NACL で 443 の送信を拒否 | NACL |
| `iam_missing` | インスタンスプロファイルから SSM の権限を外す | IAM（ネットワーク以外の対照ケース） |

## 使い方

```bash
cd 01-ec2-ssm
terraform init
terraform apply                          # 正常状態で構築
$(terraform output -raw start_session_command)   # つながることを確認

terraform apply -var fault=instance_sg_egress    # 障害を入れる
# → Ops Agent に「i-xxxx に Session Manager でつながらない」と聞く

terraform apply -var fault=none          # 元に戻す
terraform destroy
```

## メモ

- PingStatus は障害を入れてもすぐには `ConnectionLost` にならないことがあります。`check_ping_status_command` の出力で状態を確かめてから Ops Agent に聞くと、結果がぶれにくくなります。
- `iam_missing` はインスタンスプロファイルの権限を変えても、エージェントが認証情報を取り直すまで反映に時間がかかります。すぐ確かめたいときは EC2 を再起動してください。また、アカウントで Systems Manager の Default Host Management Configuration を有効にしていると、インスタンスプロファイルの権限がなくてもつながってしまうので、無効の状態で試してください。
- AWS Ops Agent の Agent Space と Networking specialist の追加はコンソールで行う前提です（Terraform には含めていません）。
- 費用の大半は Ops Agent の利用時間です。検証が終わったら Agent Space の Evaluation（定期実行）を止め、`terraform destroy` してください。
