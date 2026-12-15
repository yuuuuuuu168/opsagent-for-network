# 03-oci-interconnect: OCI との Interconnect で通信エラーを起こす

AWS Interconnect - multicloud（OCI 側の名前は Oracle Interconnect for AWS）で AWS の VPC と OCI の VCN をつなぎ、
AWS 側・OCI 側それぞれに障害を入れて、AWS Ops Agent for networking から何が見えるかを確かめます。

周りの環境は Terraform で作り、**Interconnect の作成と承認だけはコンソールで手作業**にしています。
接続手順そのものを「Interconnect をやってみた」記事の題材にするためです。

## 構成

```
AWS us-east-1                                                  OCI us-ashburn-1
VPC 10.40.0.0/16                                               VCN 192.168.0.0/16
 └ EC2 (nginx, SSM) ─ TGW ─ DXGW ══ Interconnect（手作業）══ DRG ─ プライベートサブネット
                                                                  └ インスタンス（Oracle Linux 9）
```

- `aws/` と `oci/` は別々の Terraform ルートです（それぞれ単独で apply / destroy できます）。
- Ops Agent の Agent Space は東京に作り、Networking specialist の分析対象リージョンに us-east-1 を含める想定です。

## 障害パターン

### AWS 側（`aws/` で `-var fault=<値>`）

| fault | 何が起きるか |
|---|---|
| `none` | 正常 |
| `vpc_route_missing` | VPC のルートテーブルから OCI 宛てのルートを消す |
| `dxgw_allowed_prefix_wrong` | DXGW の許可プレフィックスを無関係な CIDR にする（OCI に VPC の経路が届かない） |
| `ec2_sg_blocks_oci` | EC2 の SG から OCI からの受信許可を外す |

### OCI 側（`oci/` で `-var fault=<値>`）

| fault | 何が起きるか |
|---|---|
| `none` | 正常 |
| `oci_route_missing` | サブネットのルート表から AWS 宛てのルートを消す |
| `oci_security_list_blocks` | セキュリティ・リストから AWS からの受信許可を外す |

OCI 側の障害は Ops Agent から直接は見えない想定です。症状は同じ「AWS から ping が返らない」でも、原因が AWS 側にあるときと OCI 側にあるときで調査結果がどう変わるかを比べます。

## 手順

### 1. 事前準備

- OCI は**従量課金（Pay As You Go）以上のテナンシー**が必要です。Always Free だけのテナンシーでは Interconnect の仮想回線を作れません。
- OCI で Ashburn リージョンをサブスクライブしておきます。ホームリージョンが Ashburn 以外の場合、Ashburn のコンピュートは Always Free の対象外で課金されます。
- `~/.oci/config` に API キーのプロファイルを用意します。

### 2. 周りの環境を作る

```bash
cd 03-oci-interconnect

terraform -chdir=aws init
terraform -chdir=aws apply

cp oci/terraform.tfvars.example oci/terraform.tfvars   # OCID を入れる
terraform -chdir=oci init
terraform -chdir=oci apply
```

`aws` の出力 `dx_gateway_id` と、`oci` の出力 `drg_id` を控えておきます。

### 3. Interconnect をつなぐ（コンソールで手作業）

1. AWS の Direct Connect コンソールで「AWS Interconnect」を開き、multicloud Interconnect を新しく作る。接続先は OCI、Direct Connect gateway は控えた `dx_gateway_id` を指定する。無料枠の 500 Mbps を選ぶ。
2. 発行されたアクティベーションキーで、OCI 側の FastConnect（Interconnect）の仮想回線を作る。DRG は控えた `drg_id` を指定する。
3. 両方が有効になったら、AWS の EC2 から OCI のインスタンスに ping して疎通を確かめる。

```bash
$(terraform -chdir=aws output -raw session_command)
ping <oci の instance_private_ip>
```

画面の項目名や順番は変わることがあるので、作業時は公式の手順と見比べてください。

- AWS: https://docs.aws.amazon.com/interconnect/latest/userguide/getting-started-multicloud.html
- OCI: https://docs.oracle.com/iaas/Content/multicloud/interconnect-aws.htm

### 4. 障害を入れて Ops Agent に聞く

```bash
terraform -chdir=aws apply -var fault=dxgw_allowed_prefix_wrong
# → Ops Agent に「EC2 から OCI の 192.168.1.x に届かない」と聞く
terraform -chdir=aws apply -var fault=none

terraform -chdir=oci apply -var fault=oci_security_list_blocks
terraform -chdir=oci apply -var fault=none
```

### 5. 片付け（順番に注意）

1. **OCI 側の仮想回線と AWS 側の Interconnect をコンソールで削除する**（残したままだと DXGW や DRG を削除できず、課金も続きます）
2. `terraform -chdir=oci destroy`
3. `terraform -chdir=aws destroy`

## 費用のメモ

- AWS 側の Interconnect は 1 時間単位の切り上げで、作成から削除まで課金されます（無料枠の対象なら 0 ドル）。
- TGW はアタッチメントごとの時間課金があります。
- OCI 側は FastConnect のポート時間の料金がかかり、AWS のクレジットでは払えません。
- 接続の検証と障害の検証は同じ時間帯に続けて行い、終わったらすぐ片付けるのが一番安く済みます。
