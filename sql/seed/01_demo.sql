-- ============================================================
-- 演示数据：租户 / 部门 / 角色 / 管理员
-- 仅用于本地或演示环境，部署到生产前必须修改密码。
-- 账号：admin    密码：Admin@123456
-- 依赖：先执行 sql/schema/01_core.sql、02_bff.sql
-- ============================================================

INSERT INTO `bff_tenant` (`id`, `name`, `description`, `status`)
VALUES (1, '演示租户', '开源演示数据', '0')
ON DUPLICATE KEY UPDATE `name` = VALUES(`name`), `description` = VALUES(`description`);

INSERT INTO `bff_dept` (`id`, `parent_id`, `name`, `sort`, `status`, `tenant_id`, `leader`, `phone`, `email`)
VALUES (1, 0, '演示部门', 1, '0', 1, '', '', '')
ON DUPLICATE KEY UPDATE `name` = VALUES(`name`);

INSERT INTO `bff_role` (`id`, `name`, `role_key`, `status`, `sort`, `tenant_id`, `menu_ids`, `data_scope`, `remark`)
VALUES (1, '超级管理员', 'admin', '0', 1, 1, '', '1', '演示角色')
ON DUPLICATE KEY UPDATE `name` = VALUES(`name`), `role_key` = VALUES(`role_key`);

-- 密码为 Admin@123456 的 BCrypt 值
INSERT INTO `bff_user`
  (`id`, `username`, `password`, `nick_name`, `email`, `phone`, `status`, `role_ids`, `roles`, `allowed_apps`, `dept_id`, `tenant_id`, `create_time`, `update_time`)
VALUES
  (1, 'admin', '$2a$10$AfKYSd/PZBoKnRQxpljIbeN2PNva9gVKVDWa3NktolgycLTkWIDLG', '超级管理员', '', '', '0', '1', '超级管理员',
   'admin,business,production,purchase,warehouse,supplier,shipping', 1, 1, NOW(), NOW())
ON DUPLICATE KEY UPDATE `password` = VALUES(`password`), `status` = VALUES(`status`), `role_ids` = VALUES(`role_ids`);

-- 兼容仍读取 sys_* 表的旧服务
INSERT INTO `sys_user`
  (`user_id`, `dept_id`, `user_name`, `nick_name`, `user_type`, `email`, `phonenumber`, `sex`, `avatar`, `password`,
   `status`, `del_flag`, `create_by`, `create_time`, `update_by`, `update_time`, `remark`)
VALUES
  (1, 1, 'admin', '超级管理员', '00', '', '', '0', '', '$2a$10$AfKYSd/PZBoKnRQxpljIbeN2PNva9gVKVDWa3NktolgycLTkWIDLG',
   '0', '0', 'system', NOW(), 'system', NOW(), '演示账号')
ON DUPLICATE KEY UPDATE `password` = VALUES(`password`), `status` = VALUES(`status`);

INSERT INTO `sys_role`
  (`role_id`, `role_name`, `role_key`, `role_sort`, `data_scope`, `menu_check_strictly`, `dept_check_strictly`,
   `status`, `del_flag`, `create_by`, `create_time`, `update_by`, `remark`)
VALUES
  (1, '超级管理员', 'admin', 1, '1', 1, 1, '0', '0', 'system', NOW(), 'system', '演示角色')
ON DUPLICATE KEY UPDATE `role_name` = VALUES(`role_name`);
