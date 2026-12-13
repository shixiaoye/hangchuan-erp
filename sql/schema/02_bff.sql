CREATE TABLE `bff_config` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `name` varchar(200) DEFAULT '' COMMENT '参数名称',
  `config_key` varchar(200) DEFAULT '' COMMENT '参数键名',
  `config_value` varchar(500) DEFAULT '' COMMENT '参数键值',
  `config_type` varchar(2) DEFAULT 'N' COMMENT '系统内置 Y=是 N=否',
  `status` varchar(2) DEFAULT '0' COMMENT '状态 0=正常 1=停用',
  `remark` varchar(500) DEFAULT '' COMMENT '备注',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='参数配置表';

CREATE TABLE `bff_dept` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `parent_id` bigint DEFAULT '0' COMMENT '父部门ID（0=根）',
  `name` varchar(100) NOT NULL DEFAULT '' COMMENT '部门名称',
  `sort` int DEFAULT '0' COMMENT '显示顺序',
  `status` varchar(2) DEFAULT '0' COMMENT '状态 0=正常 1=停用',
  `tenant_id` bigint DEFAULT '0' COMMENT '租户ID（0=平台级）',
  `leader` varchar(100) DEFAULT '' COMMENT '负责人',
  `phone` varchar(50) DEFAULT '' COMMENT '联系电话',
  `email` varchar(100) DEFAULT '' COMMENT '邮箱',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='部门表';

CREATE TABLE `bff_menu` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `parent_id` bigint DEFAULT '0' COMMENT '父菜单ID（0=根）',
  `title` varchar(100) NOT NULL DEFAULT '' COMMENT '菜单名称',
  `path` varchar(200) DEFAULT '' COMMENT '路由地址',
  `icon` varchar(100) DEFAULT '' COMMENT '图标',
  `menu_type` varchar(2) DEFAULT '' COMMENT '类型 M=目录 C=菜单 F=按钮',
  `perms` varchar(200) DEFAULT '' COMMENT '权限标识',
  `component` varchar(200) DEFAULT '' COMMENT '组件路径',
  `roles` varchar(500) DEFAULT '' COMMENT '可见身份（逗号分隔 S/L/M/O）',
  `sort` int DEFAULT '0' COMMENT '显示顺序',
  `visible` varchar(2) DEFAULT '0' COMMENT '是否可见 0=显示 1=隐藏',
  `status` varchar(2) DEFAULT '0' COMMENT '状态 0=正常 1=停用',
  `is_frame` int DEFAULT '1' COMMENT '是否外链 0=是 1=否',
  `is_cache` int DEFAULT '0' COMMENT '是否缓存 0=缓存 1=不缓存',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='菜单表';

CREATE TABLE `bff_post` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `name` varchar(100) NOT NULL DEFAULT '' COMMENT '岗位名称',
  `code` varchar(100) NOT NULL DEFAULT '' COMMENT '岗位编码',
  `sort` int DEFAULT '0' COMMENT '显示顺序',
  `status` varchar(2) DEFAULT '0' COMMENT '状态 0=正常 1=停用',
  `tenant_id` bigint DEFAULT '0' COMMENT '租户ID（0=平台级）',
  `remark` varchar(500) DEFAULT '' COMMENT '备注',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='岗位表';

CREATE TABLE `bff_role` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `name` varchar(100) NOT NULL DEFAULT '' COMMENT '角色名称',
  `role_key` varchar(100) NOT NULL DEFAULT '' COMMENT '角色标识',
  `status` varchar(2) DEFAULT '0' COMMENT '状态 0=正常 1=停用',
  `sort` int DEFAULT '0' COMMENT '显示顺序',
  `tenant_id` bigint DEFAULT '0' COMMENT '租户ID（0=平台级）',
  `menu_ids` varchar(500) DEFAULT '' COMMENT '菜单ID（逗号分隔）',
  `data_scope` varchar(10) DEFAULT '1' COMMENT '数据范围 1=全部 3=本租户',
  `remark` varchar(500) DEFAULT '' COMMENT '备注',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_role_key` (`role_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='角色表';

CREATE TABLE `bff_tenant` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `name` varchar(200) NOT NULL DEFAULT '' COMMENT '租户名称',
  `description` varchar(500) DEFAULT '' COMMENT '租户描述',
  `status` varchar(2) DEFAULT '0' COMMENT '状态 0=正常 1=停用',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP,
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='SaaS 租户表';

CREATE TABLE `bff_tenant_menu` (
  `tenant_id` bigint NOT NULL COMMENT '租户ID',
  `menu_ids` varchar(1000) DEFAULT '' COMMENT '可用菜单ID（逗号分隔）',
  PRIMARY KEY (`tenant_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='租户可用菜单表';

CREATE TABLE `bff_user` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `username` varchar(100) NOT NULL DEFAULT '' COMMENT '用户名',
  `password` varchar(200) DEFAULT '' COMMENT '密码',
  `nick_name` varchar(200) DEFAULT '' COMMENT '昵称',
  `email` varchar(200) DEFAULT '' COMMENT '邮箱',
  `phone` varchar(50) DEFAULT '' COMMENT '手机号',
  `status` varchar(2) DEFAULT '0' COMMENT '状态 0=正常 1=停用',
  `role_ids` varchar(500) DEFAULT '' COMMENT '角色ID（逗号分隔）',
  `roles` varchar(500) DEFAULT '' COMMENT '角色名称（逗号分隔，冗余）',
  `allowed_apps` varchar(100) DEFAULT NULL COMMENT '允许登录的APP，逗号分隔：business,production,purchase,warehouse,supplier；NULL=不允许登录APP',
  `dept_id` bigint DEFAULT '0' COMMENT '部门ID',
  `tenant_id` bigint DEFAULT '0' COMMENT '租户ID（0=平台级）',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP,
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_username` (`username`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='SaaS 用户表';

CREATE TABLE `ntf_send_task` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `title` varchar(200) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '消息标题',
  `content` varchar(2000) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '消息内容',
  `scope` varchar(16) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'users' COMMENT '范围 all=全部人员 app=按可登录APP users=按APP选人',
  `app` varchar(32) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT '端标识 business/production/purchase/warehouse/admin/supplier',
  `receiver_ids` varchar(4000) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT '指定用户时逗号分隔的接收者ID',
  `send_time` datetime DEFAULT NULL COMMENT '定时发送时间（NULL=创建即发送）',
  `status` varchar(1) COLLATE utf8mb4_unicode_ci DEFAULT '0' COMMENT '状态 0=待发送 1=已发送 2=已取消',
  `sent_count` int DEFAULT '0' COMMENT '实际发送接收人数',
  `store_status` varchar(1) COLLATE utf8mb4_unicode_ci DEFAULT '1' COMMENT '通知落库状态 1=成功 0=失败',
  `push_status` varchar(1) COLLATE utf8mb4_unicode_ci DEFAULT '1' COMMENT '极光推送状态 1=成功 0=失败',
  `fail_msg` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT '失败原因（部分/全部失败时记录）',
  `create_by` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT '' COMMENT '创建人',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `sent_time` datetime DEFAULT NULL COMMENT '实际发送时间',
  PRIMARY KEY (`id`),
  KEY `idx_status_time` (`status`,`send_time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='系统消息发送任务';
