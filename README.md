# AWS SSM Stack 管理

このプロジェクトでは、AWS Systems Manager (SSM) 環境を構築し、NAT Gateway を別のCloudFormationスタックとして管理することで、必要に応じて追加・削除できるようにしています。

## ファイル構成

```
sample-aws-ssm-stack/
├── templates/
│   ├── vpc-ssm-template.yaml       # メインのSSM環境テンプレート（VPC、サブネット、エンドポイント等）
│   └── nat-gateway-template.yaml   # NAT Gateway専用テンプレート
├── scripts/
│   ├── config.sh                   # 共通設定ファイル
│   ├── manage-vpc-stack.sh         # VPCスタック管理用スクリプト
│   └── manage-nat-gateway.sh       # NAT Gateway管理用スクリプト
└── README.md                       # このファイル
```

## スタック管理のメリット

### 別スタック管理の利点
- **独立したライフサイクル**: 他のリソースに影響せずにNAT Gatewayを追加・削除可能
- **一元設定管理**: `config.sh`で全スタックの設定を統一管理
- **コスト管理**: NAT Gatewayのみの削除でコスト削減が簡単
- **運用の柔軟性**: 開発環境では削除、本番環境では常時稼働といった使い分けが可能

### 共通設定ファイルの利点
- **設定の統一**: スタック名、リージョン、テンプレートパスを一元管理
- **整合性の確保**: 複数のスクリプト間でのスタック名の不整合を防止
- **メンテナンス性向上**: 設定変更は一箇所で完結
- **デバッグ改善**: 統一されたエラーハンドリングとログ表示

### コスト削減効果
- NAT Gateway: 約$32.40/月の節約（削除時）
- データ処理料金も削除により発生しない

## セットアップ手順

### 1. 前提条件
- AWS CLI がインストール・設定済み
- 適切なIAM権限（CloudFormation、EC2、IAMの操作権限）
- メインのVPCスタックが既にデプロイ済み

### 2. 設定の確認・変更
共通設定ファイル `scripts/config.sh` で全スタックの設定を管理：

```bash
# 環境名（全スタックの接頭辞として使用）
ENVIRONMENT_NAME="sample-ssm"

# 各スタック名（自動生成）
VPC_STACK_NAME="${ENVIRONMENT_NAME}-vpc"    # sample-ssm-vpc
NAT_STACK_NAME="${ENVIRONMENT_NAME}-nat"    # sample-ssm-nat

# AWSリージョン
AWS_REGION="ap-northeast-1"
```

設定を変更する場合は、`config.sh`を編集するだけで全スクリプトに反映されます。

## 使用方法

### VPCスタックの管理

#### VPC環境の作成
```bash
cd scripts
./manage-vpc-stack.sh create
```

#### VPCスタックの更新
```bash
./manage-vpc-stack.sh update
```

#### VPCスタックの削除
```bash
./manage-vpc-stack.sh delete
```

#### ステータス確認
```bash
./manage-vpc-stack.sh status
```

### NAT Gateway の管理

### NAT Gateway の作成
```bash
cd scripts
./manage-nat-gateway.sh create
```

### NAT Gateway の削除
```bash
cd scripts
./manage-nat-gateway.sh delete
```

### ステータス確認
```bash
./manage-nat-gateway.sh status
```

### コスト見積もり表示
```bash
./manage-nat-gateway.sh cost
```

## 運用パターン例

### パターン1: 初回環境構築
```bash
# 1. VPC環境の作成
./manage-vpc-stack.sh create

# 2. NAT Gateway の作成（必要に応じて）
./manage-nat-gateway.sh create
```

### パターン2: 開発環境でのコスト削減
```bash
# 開発作業開始時
./manage-nat-gateway.sh create

# 作業終了時（コスト削減のため）
./manage-nat-gateway.sh delete
```

### パターン3: 開発環境でのコスト削減
```bash
# 平日の業務時間外や週末にNAT Gatewayを削除
# cron等で自動化も可能
./manage-nat-gateway.sh delete

# 翌営業日に再作成
./manage-nat-gateway.sh create
```

### パターン4: 環境別運用
- **本番環境**: NAT Gateway常時稼働
- **ステージング環境**: 必要時のみ作成
- **開発環境**: 開発作業時のみ作成

## 注意事項

### NAT Gateway削除時の影響
- プライベートサブネット内のEC2インスタンスからインターネットアクセス不可
- yum/apt等のパッケージ更新ができなくなる
- 外部APIへのアクセスができなくなる

### 削除前の確認事項
1. プライベートサブネットでインターネットアクセスを必要とするアプリケーションの停止
2. 実行中のバックアップやデータ同期処理の完了確認
3. 監視システムへの影響確認

### セキュリティ
- NAT Gatewayが削除されても、VPC Endpointsは継続利用可能
- SSM接続は VPC Endpoints経由で可能

## トラブルシューティング

### よくあるエラー

#### 1. 設定ファイルが見つからない
```
config.sh: No such file or directory
```
**対処法**: scriptsディレクトリから実行していることを確認

#### 2. VPCスタックが見つからない
```
[ERROR] VPC stack 'sample-ssm-vpc' does not exist.
```
**対処法**: VPCスタック名が正しいか確認、または先にVPCスタックをデプロイ

#### 3. NAT Gatewayスタックが既に存在
```
[WARNING] NAT Gateway stack already exists.
```
**対処法**: 既存スタックを削除してから再作成、または`status`コマンドで確認

#### 4. 権限不足
```
[ERROR] AWS CLI is not configured.
```
**対処法**: `aws configure`で認証情報を設定、適切なIAM権限を付与

### ログの確認
AWS CloudFormationのイベント履歴で詳細なエラー内容を確認できます：

```bash
aws cloudformation describe-stack-events --stack-name sample-ssm-nat
```

## コスト最適化のベストプラクティス

1. **監視の設定**: CloudWatch Alarms でNAT Gatewayの使用状況を監視
2. **定期レビュー**: 月次でNAT Gatewayの利用状況とコストをレビュー
3. **自動化**: 定期的な作成・削除をスケジュール実行
4. **タグ付け**: コスト管理のためのタグを適切に設定

## 参考情報

- [AWS NAT Gateway 料金](https://aws.amazon.com/jp/vpc/pricing/)
- [CloudFormation NAT Gateway リファレンス](https://docs.aws.amazon.com/ja_jp/AWSCloudFormation/latest/UserGuide/aws-resource-ec2-natgateway.html)
- [VPC Endpoints との使い分け](https://docs.aws.amazon.com/ja_jp/vpc/latest/userguide/vpc-endpoints.html)