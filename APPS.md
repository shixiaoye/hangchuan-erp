# 移动端 App

桁川 ERP 不只包含 PC 管理端，还包含 **7 个可独立安装的 Flutter App**。它们按角色拆分，共用同一套 Go 微服务后端，包名彼此独立，可以同时安装在同一台手机上。界面截图见 [SCREENSHOTS.md](SCREENSHOTS.md)。

| | App | 面向角色 | 主要能力 | 源码目录 |
| --- | --- | --- | --- | --- |
| <img src="docs/images/apps/business.png" width="48" alt="经营端"> | 经营端 | 业务员、销售 | 客户档案、销售意向、跟进记录、合同 | `snowflake-flutter/snowflake-flutter/` |
| <img src="docs/images/apps/admin.png" width="48" alt="管理端"> | 管理端 | 管理者、系统管理员 | 经营看板、合同/采购审核、生产进度、仓库总览、跟进管理 | `snowflake-flutter/snowflake-flutter-admin/` |
| <img src="docs/images/apps/production.png" width="48" alt="生产端"> | 生产端 | 生产主管、车间 | 生产订单、BOM 清单、构件管理、构件入库、领料申请 | `snowflake-flutter/snowflake-flutter-production/` |
| <img src="docs/images/apps/purchase.png" width="48" alt="采购端"> | 采购端 | 采购员 | 采购订单、采购申请、缺料管理、供应商 | `snowflake-flutter/snowflake-flutter-purchase/` |
| <img src="docs/images/apps/warehouse.png" width="48" alt="仓库端"> | 仓库端 | 仓管员 | 入库、出库、领料、物料库存 | `snowflake-flutter/snowflake-flutter-warehouse/` |
| <img src="docs/images/apps/shipping.png" width="48" alt="发货端"> | 发货端 | 发货员、司机 | 发货单新建、发货明细、发货记录 | `snowflake-flutter/snowflake-flutter-shipping/` |
| <img src="docs/images/apps/supplier.png" width="48" alt="供应商端"> | 供应商端 | 外部供应商 | 采购订单查看、物料维护、送货提交与历史、补货出库 | `snowflake-flutter/snowflake-flutter-supplier/` |

> 表中的 App 名称取自各端 `AndroidManifest.xml` 的 `android:label`。品牌名称与 Logo 不在 Apache-2.0 授权范围内，二次分发前请替换为自己的品牌，详见 [NOTICE](NOTICE)。

## 包名

| App | Android applicationId | iOS Bundle ID |
| --- | --- | --- |
| 经营端 | `com.snowflake.erp_app` | `com.snowflake.erpApp` |
| 管理端 | `com.snowflake.erp_admin_app` | `com.snowflake.erpAdminApp` |
| 生产端 | `com.snowflake.erp_production_app` | `com.snowflake.erpProductionApp` |
| 采购端 | `com.snowflake.erp_purchase_app` | `com.snowflake.erpPurchaseApp` |
| 仓库端 | `com.snowflake.erp_warehouse_app` | `com.snowflake.erpWarehouseApp` |
| 发货端 | `com.snowflake.erp_shipping_app` | `com.snowflake.shippingApp` |
| 供应商端 | `com.snowflake.erp_supplier_app` | `com.snowflake.erpSupplierApp` |

复制某个工程做二次开发时，必须同步修改 `applicationId` 和 iOS Bundle ID，否则新 App 会覆盖旧 App（历史踩坑）。

## 构建 Android APK

每个端都是独立工程，命令一致：

```bash
cd snowflake-flutter/snowflake-flutter-production   # 换成需要的端
flutter pub get
flutter build apk --release \
  --dart-define=API_BASE=https://your-erp.example.com
```

产物：`build/app/outputs/flutter-apk/app-release.apk`。

- `API_BASE` 必须是手机能访问到的地址，不能用 `127.0.0.1`。
- 需要推送时追加极光配置：
  ```bash
  flutter build apk --release \
    --dart-define=API_BASE=https://your-erp.example.com \
    --dart-define=JPUSH_APP_KEY=<你的极光 AppKey> \
    -PJPUSH_APPKEY=<你的极光 AppKey>
  ```
- 安装到已连接的设备：
  ```bash
  adb install -r build/app/outputs/flutter-apk/app-release.apk
  ```

## 构建 iOS

```bash
cd snowflake-flutter/snowflake-flutter-<端>
flutter pub get
cd ios && pod install && cd ..
flutter build ipa --release --dart-define=API_BASE=https://your-erp.example.com
```

需要先在 Xcode 中配置自己的 Team 与 Bundle ID；推送、证书与描述文件不包含在仓库中。

## 签名与分发

仓库中的 Android `release` 构建默认复用 debug 签名，仅适合本地调试。正式分发前请在 `android/app/build.gradle.kts` 中配置自己的 keystore，并妥善保管，不要提交到仓库。

## 体验安装包

演示环境提供了一个下载中心，包含 7 个端的测试 APK 与用户手册：

<http://182.92.135.39:9081/>

| App | 演示安装包（Android） |
| --- | --- |
| 经营端 | <http://182.92.135.39:9081/apk/erp-business.apk> |
| 管理端 | <http://182.92.135.39:9081/apk/erp-admin.apk> |
| 生产端 | <http://182.92.135.39:9081/apk/erp-production.apk> |
| 采购端 | <http://182.92.135.39:9081/apk/erp-purchase.apk> |
| 仓库端 | <http://182.92.135.39:9081/apk/erp-warehouse.apk> |
| 发货端 | <http://182.92.135.39:9081/apk/erp-shipping.apk> |
| 供应商端 | <http://182.92.135.39:9081/apk/erp-supplier.apk> |

该地址与安装包仅用于功能体验，可能随时调整；测试包使用 debug 签名并连接演示服务器，请勿用于生产环境。长期分发建议构建自己的签名包并放到自己的发布渠道。