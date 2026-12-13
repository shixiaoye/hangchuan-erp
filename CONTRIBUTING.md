# 贡献指南

## 开发流程

1. Fork 仓库并从默认分支创建分支：`feat/<topic>`、`fix/<topic>`。
2. 保持改动聚焦，一个提交只做一件事。
3. 提交前在本地完成构建或测试：

```bash
# Go
cd snowflake-go-services/go-services
go build ./...
go vet ./...
go test ./...

# PC
cd frontend
npm ci
npx tsc --noEmit
npm run lint
npm run build

# Flutter（改动涉及的端）
cd snowflake-flutter/<app>
flutter analyze
flutter test
```

4. 提交信息使用 `feat:`、`fix:`、`refactor:`、`docs:`、`chore:` 前缀，正文说明动机与影响。
5. 发起 Pull Request，描述复现步骤、改动点和验证方式。

## 代码约定

- Go：遵循 `gofmt`；模型字段与数据库列保持显式映射；跨租户查询必须带 `tenant_id` 条件。
- TypeScript：使用现有组件与主题变量，不要引入第二套 UI 体系。
- Flutter：沿用各端现有的 `AppToast`、页面骨架与 API 封装，不要新增同类库。
- 数据库：新增结构变更请放到 `sql/migrate/`，并保证可重复执行。

## 不要提交

- 证书、私钥、`.p12`、`.jks`、`.mobileprovision`
- `.env`、`.env.dev` 等包含真实凭证的文件
- 生产数据、客户信息、日志与构建产物
