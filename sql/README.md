# 数据库脚本

| 文件 | 用途 |
| --- | --- |
| `schema/01_core.sql` | 业务与系统表结构（106 张表，已剥离全部数据） |
| `schema/02_bff.sql` | BFF 用户/角色/菜单/租户等表结构（9 张表） |
| `seed/01_demo.sql` | 演示租户、部门、角色与 `admin` 账号 |

执行顺序：

```bash
mysql -uroot -p snowflake_erp < schema/01_core.sql
mysql -uroot -p snowflake_erp < schema/02_bff.sql
mysql -uroot -p snowflake_erp < seed/01_demo.sql
```

注意：

- `01_core.sql` 含 `DROP TABLE IF EXISTS`，只用于初始化空库。
- 演示账号密码为 `Admin@123456`，仅用于本地环境。
- 菜单数据未包含在仓库中，可通过系统管理界面录入；`frontend/sql/bff_menu_production.sql` 提供了生产管理菜单的写法示例。
