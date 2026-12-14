# 桁川 ERP（Hangchuan ERP）

面向钢结构制造与供应链场景的开源 ERP，包含 PC 管理端、Go 微服务后端，以及 7 个独立的 Flutter App（经营、管理、生产、采购、仓库、供应商、发货），详见 [APPS.md](APPS.md)。

项目以 **Apache License 2.0** 发布。你可以在遵守许可证的前提下自由使用、修改和商用；商标与品牌标识不在授权范围内，详见 [NOTICE](NOTICE)。

需要私有化部署、行业定制或技术支持，可查看 [商业支持与合作](COMMERCIAL.md)。

## 界面预览

<table>
  <tr>
    <td width="62%"><img src="docs/images/screenshots/pc/pc-01-dashboard.png" alt="PC 管理端工作台" width="100%"><br><sub>PC 管理端 · 工作台</sub></td>
    <td width="38%"><img src="docs/images/screenshots/app/app-business-home.png" alt="经营端 App 工作台" width="220"><br><sub>经营端 App · 工作台</sub></td>
  </tr>
</table>

更多 PC 与移动端截图见 [SCREENSHOTS.md](SCREENSHOTS.md)。

## 技术栈

| 模块 | 技术 | 目录 |
| --- | --- | --- |
| PC 管理端 | Next.js 16 / React 19 / TypeScript / Tailwind CSS v4 / Zustand | `frontend/` |
| 后端 | Go 1.25 / Gin / GORM / MySQL 8 / Redis 7 / Nacos（可选） | `snowflake-go-services/go-services/` |
| 移动端 | Flutter 3 / Dart 3 / Dio / provider / go_router | `snowflake-flutter/` |
| 数据库 | MySQL 8.0（utf8mb4） | `sql/` |
| 对象存储 | 阿里云 OSS / MinIO / 火山 TOS（可插拔） | — |

## 移动端 App

除 PC 管理端外，仓库还包含 7 个可独立安装的 Flutter App。它们按角色拆分、包名彼此独立，可以同时装在同一台手机上：

| | App | 面向角色 | 源码目录 |
| --- | --- | --- | --- |
| <img src="docs/images/apps/business.png" width="44" alt="经营端"> | 经营端 | 业务员、销售 | `snowflake-flutter/snowflake-flutter/` |
| <img src="docs/images/apps/admin.png" width="44" alt="管理端"> | 管理端 | 管理者、管理员 | `snowflake-flutter/snowflake-flutter-admin/` |
| <img src="docs/images/apps/production.png" width="44" alt="生产端"> | 生产端 | 生产主管、车间 | `snowflake-flutter/snowflake-flutter-production/` |
| <img src="docs/images/apps/purchase.png" width="44" alt="采购端"> | 采购端 | 采购员 | `snowflake-flutter/snowflake-flutter-purchase/` |
| <img src="docs/images/apps/warehouse.png" width="44" alt="仓库端"> | 仓库端 | 仓管员 | `snowflake-flutter/snowflake-flutter-warehouse/` |
| <img src="docs/images/apps/shipping.png" width="44" alt="发货端"> | 发货端 | 发货员、司机 | `snowflake-flutter/snowflake-flutter-shipping/` |
| <img src="docs/images/apps/supplier.png" width="44" alt="供应商端"> | 供应商端 | 外部供应商 | `snowflake-flutter/snowflake-flutter-supplier/` |

各端功能清单、包名、APK/IPA 构建与签名说明见 **[APPS.md](APPS.md)**。也可以直接安装演示包体验：<http://182.92.135.39:9081/>。

## 架构

```
Flutter App ─┐
PC (Next.js) ─┼──> gateway :8080 ──> auth :8082
              │                     upms :8083
              │                     production :8084
              │                     material :8085
              │                     warehouse :8086
              │                     purchase :8087
              │                     business :8088
              │                     admin :8089
              │                     notification :8090
              │                     integration :8091
              │                     supplier :8092
              └──> MySQL / Redis / Nacos / 对象存储
```

网关按路径前缀转发，服务默认只监听回环地址，因此容器化部署时需要使用 host 网络（或自行改造服务发现）。

## 快速开始

### 1. 准备依赖

- Go 1.25+
- Node.js 20.13+（Next.js 16 不支持 Node 18）
- Flutter 3.x（Dart >= 3.0）
- MySQL 8.0、Redis 7（Nacos 可选）

### 2. 初始化数据库

> `01_core.sql` 由生产库结构导出，包含 `DROP TABLE IF EXISTS`，请勿对已有数据的库直接执行。

```bash
mysql -uroot -p -e "CREATE DATABASE snowflake_erp DEFAULT CHARSET utf8mb4 COLLATE utf8mb4_0900_ai_ci"
mysql -uroot -p snowflake_erp < sql/schema/01_core.sql
mysql -uroot -p snowflake_erp < sql/schema/02_bff.sql
mysql -uroot -p snowflake_erp < sql/seed/01_demo.sql
```

### 3. 启动 Go 服务

```bash
cd snowflake-go-services/go-services
cp .env.dev.example .env.dev      # 按需修改数据库/Redis 连接
make build-all                    # 生成 bin/ 下 12 个服务
bash start-all.sh                 # 后台启动；stop / restart 同理
```

健康检查：`curl http://127.0.0.1:8080/api/health`

### 4. 启动 PC 管理端

```bash
cd frontend
npm ci
npm run dev
```

打开 <http://127.0.0.1:3000\>。后端地址优先级：运行时 `/api/client-config` > 构建时 `NEXT_PUBLIC_API_BASE` > `http://127.0.0.1:8080`。

### 5. 启动 Flutter App

```bash
cd snowflake-flutter/snowflake-flutter
flutter pub get
flutter run --dart-define=API_BASE=http://127.0.0.1:8080
```

各端默认地址在 `lib/common/config/app_env.dart`，也可用 `--dart-define=APP_ENV=dev|test|prod` 切换预设。其余 6 个端把目录换成对应工程即可，7 个端的角色、包名与构建说明见 [APPS.md](APPS.md)。推送需额外注入 AppKey：

```bash
flutter run --dart-define=JPUSH_APP_KEY=<你的极光 AppKey>
# Android 打包时同步传：-PJPUSH_APPKEY=<你的极光 AppKey>
```

### 演示账号

| 账号 | 密码 | 说明 |
| --- | --- | --- |
| `admin` | `Admin@123456` | 超级管理员，仅用于本地演示，部署后请立即修改 |

## 配置项

后端读取 `.env.dev`（本地）或进程环境变量，Nacos 可用时优先使用配置中心。

| 变量 | 说明 |
| --- | --- |
| `DB_HOST` / `DB_PORT` / `DB_USERNAME` / `DB_PASSWORD` / `DB_NAME` | MySQL 连接 |
| `REDIS_HOST` / `REDIS_PORT` / `REDIS_PASSWORD` | Redis 连接 |
| `NACOS_HOST` / `NACOS_PORT` / `NACOS_NAMESPACE` | Nacos（可选） |
| `JWT_SECRET` | JWT 签名密钥，生产必须替换 |
| `OSS_ENDPOINT` / `OSS_BUCKET` / `OSS_BUCKET_URL` / `OSS_ACCESS_KEY` / `OSS_ACCESS_SECRET` / `OSS_REGION` | 对象存储 |
| `WECHAT_APP_ID` / `WECHAT_APP_SECRET` | 微信小程序登录（供应商端） |
| `VOLCENGINE_API_KEY` | 火山引擎 OCR |
| `JPUSH_APP_KEY` / `JPUSH_MASTER_SECRET` | 极光推送 |
| `DEFAULT_USER_PASSWORD` | 新建用户的默认口令 |

前端使用 `NEXT_PUBLIC_API_BASE`；移动端使用 `--dart-define=API_BASE=...`。

## 目录结构

```
frontend/                         PC 管理端
snowflake-go-services/go-services/
  cmd/                            各服务入口
  common/                         配置、鉴权、模型、存储、推送等公共库
  services/                       12 个业务服务
  deploy/docker/                  Dockerfile 与 MinIO 初始化脚本
snowflake-flutter/                7 个 Flutter App
sql/schema/                       表结构（无业务数据）
sql/seed/                         演示租户与管理员
```

## 已知边界

- 仓库只包含表结构，不含生产业务数据；`bff_menu` 等菜单数据需要自行导入或通过系统管理界面维护。`frontend/sql/bff_menu_production.sql` 可作为菜单录入示例。
- Flutter 工程的签名证书、推送证书、`local.properties` 等本机配置未包含在仓库中。
- 生产部署请自行替换所有默认口令、JWT 密钥与第三方凭证。

## 商业支持与合作

开源版依据 Apache-2.0 可免费商用，无需另行购买授权。如果需要私有化部署实施、行业定制开发、数据迁移、培训运维或架构咨询，可以联系作者：

- 邮箱：<270029039@qq.com>
- QQ：270029039

服务范围与合作方式详见 [COMMERCIAL.md](COMMERCIAL.md)。

## 赞助支持

如果这个项目对你有帮助，欢迎赞助支持后续维护。赞助完全自愿，不影响开源版使用。

<table>
  <tr>
    <td align="center"><a href="docs/images/donate/wechat.png"><img src="docs/images/donate/wechat.png" width="220" alt="微信"></a><br><sub>微信</sub></td>
    <td align="center"><a href="docs/images/donate/alipay.png"><img src="docs/images/donate/alipay.png" width="220" alt="支付宝"></a><br><sub>支付宝</sub></td>
  </tr>
</table>

说明见 [SPONSOR.md](SPONSOR.md)。

## 参与贡献

请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。安全问题请按 [SECURITY.md](SECURITY.md) 私下报告。

## 许可证

[Apache License 2.0](LICENSE)。Copyright 2025-2026 Hangchuan ERP contributors.
