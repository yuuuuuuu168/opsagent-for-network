# opsagent-for-network

AWS Ops Agent for networking（プレビュー）の機能検証用の環境です。
障害パターンごとにディレクトリを分け、Terraform の変数で障害を1つずつ入れて、Ops Agent の調査結果を確かめます。

| ディレクトリ | 内容 | 難易度 |
|---|---|---|
| [01-ec2-ssm](./01-ec2-ssm) | プライベートな EC2 に SSM でアクセスできない | 入門 |
| [02-eks-lattice](./02-eks-lattice) | EKS のサービス間通信で VPC Lattice を使い、通信エラーを起こす | 中級 |
| [03-azure-interconnect](./03-azure-interconnect) | Azure との Interconnect で通信エラーを起こす（us-east-1） | 上級 |

## 共通の前提

- リージョンは既定で東京（`ap-northeast-1`）。03 だけは Interconnect の対応リージョンの都合で `us-east-1`（Azure 側は `eastus`）。Ops Agent for networking の対応リージョンに合わせて `region` 変数で変更できます。
- AWS Ops Agent の Agent Space 作成と Networking specialist の追加はコンソールで行います。
- 障害名はリソースのタグに入れていません。切り替えのたびに全リソースのタグが変わると、Ops Agent から見た「直近の変更」に本来の原因以外が混ざるためです。
- 検証が終わったら Agent Space の Evaluation（定期実行）を止め、環境を削除してください。
