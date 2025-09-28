# AWS SSM Stack 管理

AWS Systems Manager (SSM) を使用してEC2インスタンスにセキュアにアクセスできる環境を構築・管理するプロジェクトです。
3つの独立したCloudFormationスタック（VPC、EC2、NAT Gateway）で構成され、SSH鍵不要でセキュアな接続を実現します。
必要に応じて各スタックを個別に作成・削除でき、コスト効率的なインフラ管理が可能です。

## 前提条件

### 必須要件
- **AWS CLI**: バージョン 2.x 以上がインストールされていること
  - `aws --version` で確認
  - [AWS CLI インストールガイド](https://docs.aws.amazon.com/ja_jp/cli/latest/userguide/getting-started-install.html)
- **Session Manager Plugin**: AWS CLIのSession Manager プラグインがインストールされていること
  - `session-manager-plugin` で確認
  - [Session Manager Plugin インストールガイド](https://docs.aws.amazon.com/ja_jp/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)

### AWS設定
- **認証情報の設定**: AWS CLI が適切に設定されていること
  - `aws configure` または環境変数、IAMロールでの認証設定
  - `aws sts get-caller-identity` で認証状態を確認
- **必要なIAMアクセス権限**:
  - CloudFormation: スタックの作成・更新・削除
  - EC2: VPC、サブネット、セキュリティグループ、インスタンス、NAT Gateway の管理
  - IAM: EC2インスタンス用のロール・ポリシー作成
  - Systems Manager: SSM関連リソースの管理

### 環境
- **オペレーティングシステム**: macOS、Linux、Windows（WSL）
- **Shell**: bash または zsh
- **権限**: スクリプトの実行権限 (`chmod +x scripts/*.sh`)

### 推奨設定
- **AWS リージョン**: 使用するリージョンを `aws configure set region <region>` で設定
- **デフォルトVPC**: 本プロジェクトは独自VPCを作成するため、デフォルトVPCは不要

## 使い方

このプロジェクトでは3つの管理スクリプトを提供しており、それぞれ独立したCloudFormationスタックを管理します。

### 基本の流れ

1. **VPCスタックの作成** (必須)
2. **EC2スタックの作成** (必須)  
3. **NAT Gatewayスタックの作成** (オプション - インターネットアクセスが必要な場合)

### スクリプト実行前の準備

```bash
# スクリプトディレクトリに移動
cd scripts

# 実行権限を付与
chmod +x *.sh
```

### 1. VPCスタック管理

VPCスタックは最初に作成する必要があります。

```bash
# VPCスタックを作成
./manage-vpc-stack.sh create

# スタック状態を確認
./manage-vpc-stack.sh status

# スタックを更新
./manage-vpc-stack.sh update

# スタックを削除
./manage-vpc-stack.sh delete
```

**パラメータの入力例:**
```
Environment Name (default: Sample-SSM): MyProject
VPC CIDR (default: 10.0.0.0/16): [Enter]
Public Subnet CIDR (default: 10.0.0.0/20): [Enter]  
Private Subnet 1 CIDR (default: 10.0.128.0/20): [Enter]
Private Subnet 2 CIDR (default: 10.0.144.0/20): [Enter]
```

### 2. EC2スタック管理

EC2インスタンスとSSM関連のリソースを管理します。

```bash
# EC2スタックを作成
./manage-ec2-stack.sh create

# スタック状態を確認
./manage-ec2-stack.sh status

# EC2インスタンスにSSM経由で接続
./manage-ec2-stack.sh connect

# スタックを更新
./manage-ec2-stack.sh update

# スタックを削除
./manage-ec2-stack.sh delete
```

**パラメータの入力例:**
```
Instance Type (default: t3.micro): [Enter]
Key Pair Name (optional): [Enter] # SSH鍵不要のためスキップ可能
```

### 3. NAT Gatewayスタック管理（オプション）

プライベートサブネットからインターネットアクセスが必要な場合のみ作成します。

```bash
# NAT Gatewayスタックを作成
./manage-nat-gateway.sh create

# スタック状態を確認
./manage-nat-gateway.sh status

# スタックを削除
./manage-nat-gateway.sh delete
```

### 設定のカスタマイズ

デフォルト設定を変更したい場合は、`scripts/config.sh` を編集してください：

```bash
# config.shの編集例
vim scripts/config.sh
```

**主要な設定項目:**
- `ENVIRONMENT_NAME`: 環境名のプレフィックス
- `AWS_REGION`: AWSリージョン
- `VPC_STACK_NAME`: VPCスタック名
- `EC2_STACK_NAME`: EC2スタック名
- `NAT_STACK_NAME`: NAT Gatewayスタック名

### 全スタックの一括操作例

```bash
# 1. 全環境を構築
./manage-vpc-stack.sh create
./manage-ec2-stack.sh create
./manage-nat-gateway.sh create

# 2. 状態確認
./manage-vpc-stack.sh status
./manage-ec2-stack.sh status
./manage-nat-gateway.sh status

# 3. EC2に接続してテスト
./manage-ec2-stack.sh connect

# 4. 必要に応じて削除（逆順で削除）
./manage-nat-gateway.sh delete
./manage-ec2-stack.sh delete
./manage-vpc-stack.sh delete
```

### トラブルシューティング

#### よくある問題と解決方法

**1. AWS認証エラー**
```bash
# 認証状態を確認
aws sts get-caller-identity

# 必要に応じて再設定
aws configure
```

**2. Session Manager Pluginエラー**
```bash
# Session Manager Pluginの確認
session-manager-plugin

# macOSでのインストール
brew install --cask session-manager-plugin
```

**3. スタック作成に失敗する場合**
```bash
# CloudFormationコンソールでエラーの詳細を確認
# または、スクリプトで状態確認
./manage-vpc-stack.sh status
```

**4. IAM権限不足**
- CloudFormation、EC2、IAM、Systems Managerの権限が必要です
- AWS管理者にAdministratorAccess または必要な個別権限の付与を依頼してください

### コスト管理

- **NAT Gateway**: 時間課金のため、不要時は削除することを推奨
- **EC2インスタンス**: t3.microはAWS無料利用枠の対象（条件あり）
- **その他のリソース**: VPC関連リソース（サブネット、ルートテーブル等）は基本的に無料
