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
| `endpoint_policy_deny` | 3つのエンドポイントのポリシーで全アクションを拒否する。443 の通信自体は通る | エンドポイントポリシー（ネットワーク以外） |
| `iam_missing` | インスタンスプロファイルから SSM の権限を外す | IAM（ネットワーク以外の対照ケース） |
| （手作業）SSM エージェントの停止 | EC2 の中で `amazon-ssm-agent` を止める。AWS 側の設定はすべて正常なまま | OS（ネットワーク以外） |

### SSM エージェントの停止（手作業）

Terraform では入れず、`fault=none` の状態で手作業で行います。

入れる: Session Manager で EC2 に入り、次を実行します。

```bash
sudo systemd-run --on-active=5 systemctl stop amazon-ssm-agent
```

5 秒後に止める予約をしてからセッションを抜けるためのコマンドです。systemd のタイマーは既定で最大 1 分ほど遅れることがあります。

戻す: EC2 を再起動します。停止中は SSM で入れないため、手元から実行します。

```bash
aws ec2 reboot-instances --region ap-northeast-1 --instance-ids $(terraform output -raw instance_id)
```

再起動でエージェントが自動起動するように、`systemctl disable` は実行しないでください。無効にすると、SSM で入って直すことができなくなります。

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

- VPC エンドポイントは作成直後に数分つながらないことがあります。Interconnect 側の検証では、EC2 に入れるまで最長で約 4 分かかりました。構築直後につながらなくても、少し待ってから判断してください。
- `fault=none` に戻したときも、PingStatus が `Online` になり、Session Manager で実際に入れることを確認してから次の障害を入れてください。前の障害が残っていると、調査結果に混ざります。
- PingStatus は障害を入れてもすぐには `ConnectionLost` にならず、つながらないのに `Online` と表示されることがあります。PingStatus だけで判断せず、Session Manager で実際に接続して失敗することを確かめてから Ops Agent に聞いてください。
- `endpoint_policy_deny` は、適用してから接続できなくなるまで約 2 分かかりました（2027-01-02 に確認）。
- `iam_missing` はインスタンスプロファイルの権限を変えても、エージェントが認証情報を取り直すまで反映に時間がかかります。すぐ確かめたいときは EC2 を再起動してください。また、アカウントで Systems Manager の Default Host Management Configuration を有効にしていると、インスタンスプロファイルの権限がなくてもつながってしまうので、無効の状態で試してください。
- AWS Ops Agent の Agent Space と Networking specialist の追加はコンソールで行う前提です（Terraform には含めていません）。
- 費用の大半は Ops Agent の利用時間です。検証が終わったら Agent Space の Evaluation（定期実行）を止め、`terraform destroy` してください。
