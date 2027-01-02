# 03-azure-interconnect: Azure との Interconnect で通信エラーを起こす

AWS Interconnect - multicloud（Azure 側の名前は Azure Multicloud Interconnect）で AWS の VPC と Azure の VNet をつなぎ、
AWS 側・Azure 側それぞれに障害を入れて、AWS Ops Agent for networking から何が見えるかを確かめます。

## 構成

```
AWS us-east-1                                  Azure East US
VPC 10.40.0.0/16                               VNet 192.168.0.0/20
 EC2 ─ VGW ─ DXGW ════ Interconnect ════ ExpressRoute ゲートウェイ ─ VM（Ubuntu 24.04）
```

| ディレクトリ | 内容 |
|---|---|
| `aws/` | VPC、EC2、VPC エンドポイント、VGW、DXGW、フローログ |
| `azure/` | VNet、VM、ExpressRoute ゲートウェイ |
| `interconnect/` | Interconnect の両端とゲートウェイへの接続。`aws/` と `azure/` の tfstate を読む |

- EC2 も VM もインターネットに出られません。EC2 には SSM Session Manager で入り、VM には EC2 から SSH で入ります。
- Ops Agent の Agent Space は東京に作り、Networking specialist の分析対象リージョンに us-east-1 を含める想定です。

## 障害パターン

### AWS 側（`aws/` で `-var fault=<値>`）

| fault | 何が起きるか | 想定する症状 |
|---|---|---|
| `none` | 正常 | |
| `vpc_route_missing` | VGW からの経路伝播を止め、VPC のルートテーブルから Azure 宛てのルートをなくす | 両方向とも届かない |
| `dxgw_allowed_prefix_wrong` | DXGW の許可プレフィックスを無関係な CIDR にする（Azure に VPC の経路が届かない） | 両方向とも届かない |
| `ec2_sg_blocks_azure` | EC2 の SG から Azure からの受信許可を外す | VM から EC2 だけ届かない |

### Azure 側（`azure/` で `-var fault=<値>`）

| fault | 何が起きるか | 想定する症状 |
|---|---|---|
| `none` | 正常 | |
| `azure_route_missing` | VM のサブネットでゲートウェイからの経路伝播を止め、AWS 宛てのルートをなくす | 両方向とも届かない |
| `azure_nsg_blocks` | VM の NSG から AWS からの受信許可を外す | EC2 から VM に届かない |

「EC2 から ping が返らない」という同じ症状でも、原因が AWS 側にあるときと Azure 側にあるときで、調査結果がどう変わるかを比べます。

Ops Agent には Azure のサブスクリプションも接続できます。接続しない状態で聞いたあと、接続してもう一度聞くと、Azure 側の障害の見え方を比べられます。

- https://docs.aws.amazon.com/devopsagent/latest/userguide/connecting-azure-connecting-azure-resources.html

## 手順

### 1. 事前準備

- **従量課金制の Azure サブスクリプション**が必要です。無料アカウントのクレジットは ExpressRoute に使えません。
- AWS CLI（Session Manager プラグインを含む）と Azure CLI を入れ、両方にサインインします。Terraform の中からも両方の CLI を呼びます。
- East US で VM を作れるかを確認します。`Restrictions` が `None` で、上限（最後の列）が 1 以上なら作れます。作れないときは `vm_size` を変えます。

```bash
export AWS_PROFILE=<プロファイル名>   # 以降のコマンドも同じターミナルで実行する
az login
az vm list-skus -l eastus --size Standard_D1pls_v7 -o table
az vm list-usage -l eastus -o table | grep -i dplsv7
```

### 2. AWS 側を作り、SSH の鍵を用意する

```bash
cd 03-azure-interconnect

terraform -chdir=aws init
terraform -chdir=aws apply
$(terraform -chdir=aws output -raw session_command)
```

EC2 に入れるようになってから apply が終わります。エンドポイントの作成直後は、つながるまで数分かかります。

EC2 の中で SSH の鍵を作り、公開鍵を控えます。秘密鍵は EC2 の外に出しません。

```bash
sudo su - ec2-user
ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub
```

### 3. Azure 側を作る

```bash
cp azure/terraform.tfvars.example azure/terraform.tfvars   # subscription_id と ssh_public_key を書く
terraform -chdir=azure init
terraform -chdir=azure apply   # ゲートウェイの作成に 25 分ほどかかる
```

### 4. Interconnect をつなぐ

```bash
terraform -chdir=interconnect init
terraform -chdir=interconnect apply   # 回線の開通を待つため 20 分ほどかかる
```

回線のアクティベーションキーは認証情報で、`interconnect/` の tfstate に平文で残ります。tfstate は共有しないでください。

<details>
<summary>コンソールでつなぐ場合</summary>

`interconnect/` は使わず、次の順に操作します。画面の項目名は変わることがあります。

1. AWS の Direct Connect コンソール（us-east-1）で「AWS Interconnect - multicloud - Free Tier」を選ぶ
2. Microsoft Azure、us-east-1 / eastus、500 Mbps を選び、DXGW と Azure のサブスクリプション ID を指定して作成し、アクティベーションキーをコピーする
3. Azure ポータルで「Azure Multicloud Interconnect」の回線を作る。リソースグループは `opsagent-azure-rg`、プロバイダー・リージョン・帯域は 2 と同じ値にし、「Redeem Activation Key」にキーを入れる
4. Azure の回線が Provisioned、AWS 側が available になるまで待つ
5. ゲートウェイ `opsagent-azure-ergw` に接続を追加する。接続の種類は「マルチクラウド相互接続」を選び（ExpressRoute では回線を選べない）、「接続モニターを有効にする」はオフにする

</details>

### 5. 疎通を確かめる

EC2 の `ec2-user` から VM に ping し、SSH で VM に入って EC2 に ping します。

```bash
ping -c 5 <azure の vm_private_ip>
ssh azureuser@<azure の vm_private_ip>
ping -c 5 <aws の instance_private_ip>   # VM の中で実行する
```

### 6. 障害を入れて Ops Agent に聞く

```bash
terraform -chdir=aws apply -var fault=dxgw_allowed_prefix_wrong
# → Ops Agent に「EC2 から Azure の VM 192.168.1.x に ping が届かない」と聞く
terraform -chdir=aws apply -var fault=none

terraform -chdir=azure apply -var fault=azure_nsg_blocks
terraform -chdir=azure apply -var fault=none
```

- 経路の変更は反映まで時間がかかることがあります。戻したあとは、手順 5 で正常に戻ったことを確かめてから次の障害を入れます。
- NSG や SG の変更は、すでに張られている接続には効かないことがあります。SSH や ping は新しく始めて確かめます。
- `ec2_sg_blocks_azure` は EC2 から VM への通信には影響しません。EC2 から VM に SSH で入り、そこから EC2 に ping して確かめます。

### 7. 片付け（順番に注意）

```bash
terraform -chdir=interconnect destroy
terraform -chdir=azure destroy
terraform -chdir=aws destroy
```

- 回線の削除が `ConflictError` で失敗したら、数分待ってからもう一度 destroy します。
- コンソールでつないだ場合は、先に Azure のゲートウェイの接続、AWS の Interconnect、Azure の回線（DeProvisioned になってから）の順に手作業で削除します。
- 最後に、リソースグループ `opsagent-azure-rg` が消えたことを Azure ポータルで確認します。

## 費用のメモ（2027-01-01 時点の公開価格）

| 項目 | 単価 |
|---|---|
| Azure ExpressRoute ゲートウェイ（Standard） | 約 31 円/時 |
| Azure VM（D1pls v7） | 約 7 円/時 |
| Azure Multicloud Interconnect 500 Mbps | 無料（90 日後に切断される場合あり） |
| AWS Interconnect 500 Mbps | 無料枠あり（1 リージョン・1 クラウドにつき 1 本） |
| AWS VGW、DXGW | 時間課金なし |
| AWS VPC エンドポイント 2 個 | 0.02 ドル/時 |
| AWS t4g.nano | 1 円/時 未満 |

ほかにディスクとフローログの料金が少額かかります。費用の大半は ExpressRoute ゲートウェイなので、検証が終わったらすぐ片付けます。

## 参考

- https://docs.aws.amazon.com/interconnect/latest/userguide/getting-started-multicloud.html
- https://learn.microsoft.com/en-us/azure/multicloud-interconnect/redeem-activation-key
- https://learn.microsoft.com/en-us/azure/multicloud-interconnect/create-interconnect
