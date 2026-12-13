-- ============================================================
-- PC 端生产管理菜单（Next.js frontend + Go production 服务）
-- 执行库：cztsy BFF 数据库（与 bff_* 表一致）
-- 幂等：先删除后插入
-- ============================================================

-- 1. 生产管理菜单（目录 + 子菜单）
DELETE FROM `bff_menu` WHERE `id` IN (300, 301, 302, 303, 304, 305);
INSERT INTO `bff_menu` (`id`, `parent_id`, `title`, `path`, `icon`, `menu_type`, `perms`, `component`, `roles`, `sort`, `visible`, `status`, `is_frame`, `is_cache`) VALUES
  (300, 0, '生产管理', '', 'Factory', 'M', '', '', 'S,L', 3, '0', '0', 1, 0),
  (301, 300, '生产订单', '/production/orders', 'ClipboardList', 'C', 'production:order:list', '', 'S,L', 1, '0', '0', 1, 0),
  (302, 300, 'BOM清单', '/production/boms', 'BookOpen', 'C', 'production:bom:list', '', 'S,L', 2, '0', '0', 1, 0);

-- 2. 角色可用菜单（超级管理员 admin + 租户管理员 tenant_admin）
UPDATE `bff_role` SET `menu_ids` = CONCAT(IFNULL(menu_ids, ''), ',300,301,302')
WHERE `role_key` IN ('admin', 'tenant_admin') AND FIND_IN_SET('300', IFNULL(menu_ids, '')) = 0;

-- 3. 租户可用菜单
UPDATE `bff_tenant_menu` SET `menu_ids` = CONCAT(IFNULL(menu_ids, ''), ',300,301,302')
WHERE FIND_IN_SET('300', IFNULL(menu_ids, '')) = 0;
