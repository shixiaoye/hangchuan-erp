-- =============================================================
-- Go warehouse 服务建表脚本（wh_* 表体系）
-- 适用数据库：snowflake_erp（MySQL 5.7+/8.0，utf8mb4）
-- 与 services/warehouse/model/*.go 字段一一对应
-- 说明：Go 服务使用独立 wh_* 表体系，Java 侧 t_* 表互不影响
-- =============================================================

-- 1. 仓库表
CREATE TABLE IF NOT EXISTS `wh_warehouse` (
  `id`          BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
  `pid`         BIGINT       DEFAULT 0 COMMENT '上级仓库ID(0=顶级)',
  `wh_name`     VARCHAR(100) NOT NULL COMMENT '仓库名称',
  `wh_code`     VARCHAR(64)  DEFAULT NULL COMMENT '仓库编码',
  `wh_abbr`     VARCHAR(64)  DEFAULT NULL COMMENT '仓库简称',
  `address`     VARCHAR(200) DEFAULT NULL COMMENT '地址',
  `manager`     VARCHAR(64)  DEFAULT NULL COMMENT '负责人',
  `phone`       VARCHAR(20)  DEFAULT NULL COMMENT '联系电话',
  `status`      CHAR(1)      DEFAULT '0' COMMENT '状态:0启用 1停用',
  `del_flag`    CHAR(1)      DEFAULT '0' COMMENT '删除标记:0正常 1删除',
  `remark`      VARCHAR(500) DEFAULT NULL COMMENT '备注',
  `create_time` DATETIME     DEFAULT NULL COMMENT '创建时间',
  `update_time` DATETIME     DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_wh_name` (`wh_name`),
  KEY `idx_wh_pid` (`pid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='仓库表';

-- 2. 库存表（对照 Java t_material_stock）
CREATE TABLE IF NOT EXISTS `wh_inventory` (
  `id`                  BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `material_id`         BIGINT        NOT NULL COMMENT '物料ID',
  `material_no`         VARCHAR(64)   DEFAULT NULL COMMENT '物料编码',
  `material_name`       VARCHAR(200)  DEFAULT NULL COMMENT '物料名称',
  `wh_id`               BIGINT        NOT NULL COMMENT '仓库ID',
  `wh_name`             VARCHAR(100)  DEFAULT NULL COMMENT '仓库名称',
  `quantity`            DECIMAL(18,2) DEFAULT 0 COMMENT '库存数量',
  `locked_quantity`     DECIMAL(18,2) DEFAULT 0 COMMENT '锁定数量',
  `available_quantity`  DECIMAL(18,2) DEFAULT 0 COMMENT '可用数量',
  `spec`                VARCHAR(200)  DEFAULT NULL COMMENT '规格型号',
  `unit`                VARCHAR(20)   DEFAULT NULL COMMENT '单位',
  `last_inbound_time`   DATETIME      DEFAULT NULL COMMENT '最近入库时间',
  `last_outbound_time`  DATETIME      DEFAULT NULL COMMENT '最近出库时间',
  `update_time`         DATETIME      DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_material_wh` (`material_id`, `wh_id`),
  KEY `idx_inv_wh` (`wh_id`),
  KEY `idx_inv_name` (`material_name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='库存表';

-- 3. 出入库记录表
CREATE TABLE IF NOT EXISTS `wh_stock_record` (
  `id`            BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `record_no`     VARCHAR(64)   NOT NULL COMMENT '流水单号',
  `record_type`   CHAR(1)       NOT NULL COMMENT '类型:1入库 2出库',
  `material_id`   BIGINT        DEFAULT NULL COMMENT '物料ID',
  `material_no`   VARCHAR(64)   DEFAULT NULL COMMENT '物料编码',
  `material_name` VARCHAR(200)  DEFAULT NULL COMMENT '物料名称',
  `spec`          VARCHAR(200)  DEFAULT NULL COMMENT '规格型号',
  `unit`          VARCHAR(20)   DEFAULT NULL COMMENT '单位',
  `wh_id`         BIGINT        DEFAULT NULL COMMENT '仓库ID',
  `wh_name`       VARCHAR(100)  DEFAULT NULL COMMENT '仓库名称',
  `quantity`      DECIMAL(18,2) DEFAULT NULL COMMENT '数量',
  `source_type`   CHAR(1)       DEFAULT '0' COMMENT '来源:0手动 1入库单 2出库单 3盘点 4领料 5送货单',
  `source_no`     VARCHAR(64)   DEFAULT NULL COMMENT '来源单号',
  `operator`      VARCHAR(64)   DEFAULT NULL COMMENT '操作人',
  `remark`        VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  `create_time`   DATETIME      DEFAULT NULL COMMENT '创建时间',
  PRIMARY KEY (`id`),
  KEY `idx_rec_no` (`record_no`),
  KEY `idx_rec_material` (`material_id`),
  KEY `idx_rec_wh` (`wh_id`),
  KEY `idx_rec_type` (`record_type`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='出入库记录表';

-- 4. 库存盘点主表（对照 Java t_stock_check，状态:0待盘点 1盘点中 2待审核 3已完成 9已取消）
CREATE TABLE IF NOT EXISTS `wh_check` (
  `id`               BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `check_no`         VARCHAR(64)   NOT NULL COMMENT '盘点单号 SC+yyyyMMdd+4位序号',
  `wh_id`            BIGINT        NOT NULL COMMENT '仓库ID',
  `wh_name`          VARCHAR(100)  DEFAULT NULL COMMENT '仓库名称',
  `check_type`       CHAR(1)       DEFAULT '0' COMMENT '类型:0全盘 1抽盘 2循环盘点',
  `check_date`       DATETIME      DEFAULT NULL COMMENT '盘点日期',
  `status`           CHAR(1)       DEFAULT '0' COMMENT '状态:0待盘点 1盘点中 2待审核 3已完成 9已取消',
  `material_types`   INT           DEFAULT 0 COMMENT '盘点物料种类数',
  `total_items`      INT           DEFAULT 0 COMMENT '盘点物料总数',
  `profit_items`     INT           DEFAULT 0 COMMENT '盘盈数量',
  `loss_items`       INT           DEFAULT 0 COMMENT '盘亏数量',
  `checker_id`       BIGINT        DEFAULT NULL COMMENT '盘点人ID',
  `checker_name`     VARCHAR(64)   DEFAULT NULL COMMENT '盘点人',
  `check_start_time` DATETIME      DEFAULT NULL COMMENT '开始盘点时间',
  `check_end_time`   DATETIME      DEFAULT NULL COMMENT '完成盘点时间',
  `reviewer_id`      BIGINT        DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name`    VARCHAR(64)   DEFAULT NULL COMMENT '审核人',
  `review_time`      DATETIME      DEFAULT NULL COMMENT '审核时间',
  `review_remark`    VARCHAR(500)  DEFAULT NULL COMMENT '审核备注',
  `remark`           VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  `del_flag`         CHAR(1)       DEFAULT '0' COMMENT '删除标记:0正常 1删除',
  `create_time`      DATETIME      DEFAULT NULL COMMENT '创建时间',
  `update_time`      DATETIME      DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_check_no` (`check_no`),
  KEY `idx_check_wh` (`wh_id`),
  KEY `idx_check_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='库存盘点主表';

-- 5. 盘点明细表
CREATE TABLE IF NOT EXISTS `wh_check_detail` (
  `id`             BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `check_id`       BIGINT        NOT NULL COMMENT '盘点单ID',
  `check_no`       VARCHAR(64)   DEFAULT NULL COMMENT '盘点单号',
  `material_id`    BIGINT        NOT NULL COMMENT '物料ID',
  `material_no`    VARCHAR(64)   DEFAULT NULL COMMENT '物料编码',
  `material_name`  VARCHAR(200)  DEFAULT NULL COMMENT '物料名称',
  `spec`           VARCHAR(100)  DEFAULT NULL COMMENT '规格型号',
  `unit`           VARCHAR(20)   DEFAULT NULL COMMENT '单位',
  `stock_location` VARCHAR(100)  DEFAULT NULL COMMENT '库位',
  `book_qty`       DECIMAL(18,2) DEFAULT 0 COMMENT '账面数量',
  `actual_qty`     DECIMAL(18,2) DEFAULT 0 COMMENT '实际数量',
  `diff_qty`       DECIMAL(18,2) DEFAULT 0 COMMENT '差异数量',
  `diff_type`      CHAR(1)       DEFAULT '0' COMMENT '差异类型:0无差异 1盘盈 2盘亏',
  `unit_price`     DECIMAL(18,4) DEFAULT 0 COMMENT '单价',
  `diff_amount`    DECIMAL(18,2) DEFAULT 0 COMMENT '差异金额',
  `diff_reason`    VARCHAR(500)  DEFAULT NULL COMMENT '差异原因',
  `remark`         VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_cd_check` (`check_id`),
  KEY `idx_cd_material` (`material_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='盘点明细表';

-- 6. 盘点操作日志表
CREATE TABLE IF NOT EXISTS `wh_check_log` (
  `id`              BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
  `check_id`        BIGINT       NOT NULL COMMENT '盘点单ID',
  `check_no`        VARCHAR(64)  DEFAULT NULL COMMENT '盘点单号',
  `operate_type`    VARCHAR(50)  DEFAULT NULL COMMENT '操作类型',
  `operate_content` VARCHAR(500) DEFAULT NULL COMMENT '操作内容',
  `old_status`      CHAR(1)      DEFAULT NULL COMMENT '原状态',
  `new_status`      CHAR(1)      DEFAULT NULL COMMENT '新状态',
  `operator_id`     BIGINT       DEFAULT NULL COMMENT '操作人ID',
  `operator_name`   VARCHAR(50)  DEFAULT NULL COMMENT '操作人',
  `operate_time`    DATETIME     DEFAULT NULL COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_cl_check` (`check_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='盘点操作日志表';

-- 7. 出库单主表（状态:0待审核 1审核通过 2已出库 9已取消）
CREATE TABLE IF NOT EXISTS `wh_outbound_order` (
  `id`                   BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `outbound_no`          VARCHAR(64)   NOT NULL COMMENT '出库单号 OB+yyyyMMdd+4位序号',
  `wh_id`                BIGINT        NOT NULL COMMENT '仓库ID',
  `wh_name`              VARCHAR(100)  DEFAULT NULL COMMENT '仓库名称',
  `outbound_type`        CHAR(1)       DEFAULT '0' COMMENT '类型:0领料出库 1销售出库 2调拨出库 3盘亏出库 4其他出库',
  `outbound_date`        DATETIME      DEFAULT NULL COMMENT '出库日期',
  `production_order_id`  BIGINT        DEFAULT NULL COMMENT '生产订单ID',
  `production_order_no`  VARCHAR(64)   DEFAULT NULL COMMENT '生产订单号',
  `total_quantity`       DECIMAL(18,2) DEFAULT 0 COMMENT '出库总数量',
  `total_variety`        INT           DEFAULT 0 COMMENT '物料种类数',
  `status`               CHAR(1)       DEFAULT '0' COMMENT '状态:0待审核 1审核通过 2已出库 9已取消',
  `applicant_id`         BIGINT        DEFAULT NULL COMMENT '申请人ID',
  `applicant_name`       VARCHAR(64)   DEFAULT NULL COMMENT '申请人',
  `reviewer_id`          BIGINT        DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name`        VARCHAR(64)   DEFAULT NULL COMMENT '审核人',
  `review_time`          DATETIME      DEFAULT NULL COMMENT '审核时间',
  `review_remark`        VARCHAR(500)  DEFAULT NULL COMMENT '审核备注',
  `outbound_person_id`   BIGINT        DEFAULT NULL COMMENT '出库人ID',
  `outbound_person_name` VARCHAR(64)   DEFAULT NULL COMMENT '出库人',
  `outbound_time`        DATETIME      DEFAULT NULL COMMENT '出库时间',
  `cancel_reason`        VARCHAR(500)  DEFAULT NULL COMMENT '取消原因',
  `remark`               VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  `del_flag`             CHAR(1)       DEFAULT '0' COMMENT '删除标记:0正常 1删除',
  `create_time`          DATETIME      DEFAULT NULL COMMENT '创建时间',
  `update_time`          DATETIME      DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_outbound_no` (`outbound_no`),
  KEY `idx_ob_wh` (`wh_id`),
  KEY `idx_ob_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='出库单主表';

-- 8. 出库单明细表
CREATE TABLE IF NOT EXISTS `wh_outbound_detail` (
  `id`            BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `outbound_id`   BIGINT        NOT NULL COMMENT '出库单ID',
  `outbound_no`   VARCHAR(64)   DEFAULT NULL COMMENT '出库单号',
  `material_id`   BIGINT        NOT NULL COMMENT '物料ID',
  `material_no`   VARCHAR(64)   DEFAULT NULL COMMENT '物料编码',
  `material_name` VARCHAR(200)  DEFAULT NULL COMMENT '物料名称',
  `spec`          VARCHAR(100)  DEFAULT NULL COMMENT '规格型号',
  `unit`          VARCHAR(20)   DEFAULT NULL COMMENT '单位',
  `required_qty`  DECIMAL(18,2) DEFAULT 0 COMMENT '申请数量',
  `actual_qty`    DECIMAL(18,2) DEFAULT 0 COMMENT '实际出库数量',
  `stock_location` VARCHAR(100) DEFAULT NULL COMMENT '库位',
  `remark`        VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_od_outbound` (`outbound_id`),
  KEY `idx_od_material` (`material_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='出库单明细表';

-- 9. 出库单操作日志表
CREATE TABLE IF NOT EXISTS `wh_outbound_log` (
  `id`              BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
  `outbound_id`     BIGINT       NOT NULL COMMENT '出库单ID',
  `outbound_no`     VARCHAR(64)  DEFAULT NULL COMMENT '出库单号',
  `operate_type`    VARCHAR(50)  DEFAULT NULL COMMENT '操作类型',
  `operate_content` VARCHAR(500) DEFAULT NULL COMMENT '操作内容',
  `old_status`      CHAR(1)      DEFAULT NULL COMMENT '原状态',
  `new_status`      CHAR(1)      DEFAULT NULL COMMENT '新状态',
  `operator_id`     BIGINT       DEFAULT NULL COMMENT '操作人ID',
  `operator_name`   VARCHAR(50)  DEFAULT NULL COMMENT '操作人',
  `operate_time`    DATETIME     DEFAULT NULL COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_ol_outbound` (`outbound_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='出库单操作日志表';

-- 10. 领料单主表（状态:0待审核 1已审核 2已驳回 3已领料 4已完成 9已取消）
CREATE TABLE IF NOT EXISTS `wh_requisition` (
  `id`                   BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `requisition_no`       VARCHAR(64)   NOT NULL COMMENT '领料单号 RQ+yyyyMMdd+4位序号',
  `wh_id`                BIGINT        DEFAULT NULL COMMENT '仓库ID',
  `wh_name`              VARCHAR(100)  DEFAULT NULL COMMENT '仓库名称',
  `production_order_id`  BIGINT        DEFAULT NULL COMMENT '生产订单ID',
  `production_order_no`  VARCHAR(64)   DEFAULT NULL COMMENT '生产订单号',
  `applicant_id`         BIGINT        DEFAULT NULL COMMENT '申请人ID',
  `applicant_name`       VARCHAR(64)   DEFAULT NULL COMMENT '申请人',
  `status`               CHAR(1)       DEFAULT '0' COMMENT '状态:0待审核 1已审核 2已驳回 3已领料 4已完成 9已取消',
  `total_quantity`       DECIMAL(18,2) DEFAULT 0 COMMENT '领料总数量',
  `total_variety`        INT           DEFAULT 0 COMMENT '物料种类数',
  `reviewer_id`          BIGINT        DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name`        VARCHAR(64)   DEFAULT NULL COMMENT '审核人',
  `review_time`          DATETIME      DEFAULT NULL COMMENT '审核时间',
  `review_remark`        VARCHAR(500)  DEFAULT NULL COMMENT '审核备注',
  `pick_person_id`       BIGINT        DEFAULT NULL COMMENT '领料人ID',
  `pick_person_name`     VARCHAR(64)   DEFAULT NULL COMMENT '领料人',
  `pick_time`            DATETIME      DEFAULT NULL COMMENT '领料时间',
  `complete_time`        DATETIME      DEFAULT NULL COMMENT '完成时间',
  `cancel_reason`        VARCHAR(500)  DEFAULT NULL COMMENT '取消原因',
  `remark`               VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  `del_flag`             CHAR(1)       DEFAULT '0' COMMENT '删除标记:0正常 1删除',
  `create_time`          DATETIME      DEFAULT NULL COMMENT '创建时间',
  `update_time`          DATETIME      DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_requisition_no` (`requisition_no`),
  KEY `idx_rq_wh` (`wh_id`),
  KEY `idx_rq_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='领料单主表';

-- 11. 领料单明细表
CREATE TABLE IF NOT EXISTS `wh_requisition_detail` (
  `id`               BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `requisition_id`   BIGINT        NOT NULL COMMENT '领料单ID',
  `requisition_no`   VARCHAR(64)   DEFAULT NULL COMMENT '领料单号',
  `material_id`      BIGINT        DEFAULT NULL COMMENT '物料ID',
  `material_no`      VARCHAR(64)   DEFAULT NULL COMMENT '物料编码',
  `material_name`    VARCHAR(200)  DEFAULT NULL COMMENT '物料名称',
  `spec`             VARCHAR(100)  DEFAULT NULL COMMENT '规格型号',
  `unit`             VARCHAR(20)   DEFAULT NULL COMMENT '单位',
  `required_qty`     DECIMAL(18,2) DEFAULT 0 COMMENT '申请数量',
  `actual_qty`       DECIMAL(18,2) DEFAULT 0 COMMENT '实领数量',
  `current_stock`    DECIMAL(18,2) DEFAULT 0 COMMENT '领料时实时库存',
  `stock_sufficient` CHAR(1)       DEFAULT '1' COMMENT '是否缺料:0缺料 1充足',
  `remark`           VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_rd_requisition` (`requisition_id`),
  KEY `idx_rd_material` (`material_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='领料单明细表';

-- 12. 领料单操作日志表
CREATE TABLE IF NOT EXISTS `wh_requisition_log` (
  `id`              BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
  `requisition_id`  BIGINT       NOT NULL COMMENT '领料单ID',
  `requisition_no`  VARCHAR(64)  DEFAULT NULL COMMENT '领料单号',
  `operate_type`    VARCHAR(50)  DEFAULT NULL COMMENT '操作类型',
  `operate_content` VARCHAR(500) DEFAULT NULL COMMENT '操作内容',
  `old_status`      CHAR(1)      DEFAULT NULL COMMENT '原状态',
  `new_status`      CHAR(1)      DEFAULT NULL COMMENT '新状态',
  `operator_id`     BIGINT       DEFAULT NULL COMMENT '操作人ID',
  `operator_name`   VARCHAR(50)  DEFAULT NULL COMMENT '操作人',
  `operate_time`    DATETIME     DEFAULT NULL COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_rl_requisition` (`requisition_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='领料单操作日志表';

-- 13. 入库单主表（状态:0待审核 1审核通过 2已入库 9已取消；类型:0采购 1退货 2调拨 3盘盈 4手动 5OCR/送货单）
CREATE TABLE IF NOT EXISTS `wh_inbound_order` (
  `id`                 BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `inbound_no`         VARCHAR(64)   NOT NULL COMMENT '入库单号 IB+yyyyMMdd+4位序号',
  `inbound_type`       CHAR(1)       DEFAULT '0' COMMENT '类型:0采购入库 1退货入库 2调拨入库 3盘盈入库 4手动入库 5OCR入库',
  `wh_id`              BIGINT        NOT NULL COMMENT '仓库ID',
  `wh_name`            VARCHAR(100)  DEFAULT NULL COMMENT '仓库名称',
  `supplier_id`        BIGINT        DEFAULT NULL COMMENT '供应商ID',
  `supplier_name`      VARCHAR(200)  DEFAULT NULL COMMENT '供应商名称',
  `purchase_order_id`  BIGINT        DEFAULT NULL COMMENT '采购订单ID',
  `purchase_order_no`  VARCHAR(64)   DEFAULT NULL COMMENT '采购订单号',
  `inbound_date`       DATETIME      DEFAULT NULL COMMENT '入库日期',
  `total_quantity`     DECIMAL(18,2) DEFAULT 0 COMMENT '入库总数量',
  `total_variety`      INT           DEFAULT 0 COMMENT '物料种类数',
  `status`             CHAR(1)       DEFAULT '0' COMMENT '状态:0待审核 1审核通过 2已入库 9已取消',
  `keeper_id`          BIGINT        DEFAULT NULL COMMENT '仓管员ID',
  `keeper_name`        VARCHAR(64)   DEFAULT NULL COMMENT '仓管员',
  `inbound_time`       DATETIME      DEFAULT NULL COMMENT '入库时间',
  `reviewer_id`        BIGINT        DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name`      VARCHAR(64)   DEFAULT NULL COMMENT '审核人',
  `review_time`        DATETIME      DEFAULT NULL COMMENT '审核时间',
  `review_remark`      VARCHAR(500)  DEFAULT NULL COMMENT '审核备注',
  `cancel_reason`      VARCHAR(500)  DEFAULT NULL COMMENT '取消原因',
  `remark`             VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  `del_flag`           CHAR(1)       DEFAULT '0' COMMENT '删除标记:0正常 1删除',
  `create_time`        DATETIME      DEFAULT NULL COMMENT '创建时间',
  `update_time`        DATETIME      DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_inbound_no` (`inbound_no`),
  KEY `idx_ib_wh` (`wh_id`),
  KEY `idx_ib_status` (`status`),
  KEY `idx_ib_type` (`inbound_type`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='入库单主表';

-- 14. 入库单明细表
CREATE TABLE IF NOT EXISTS `wh_inbound_detail` (
  `id`             BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `inbound_id`     BIGINT        NOT NULL COMMENT '入库单ID',
  `inbound_no`     VARCHAR(64)   DEFAULT NULL COMMENT '入库单号',
  `material_id`    BIGINT        NOT NULL COMMENT '物料ID',
  `material_no`    VARCHAR(64)   DEFAULT NULL COMMENT '物料编码',
  `material_name`  VARCHAR(200)  DEFAULT NULL COMMENT '物料名称',
  `spec`           VARCHAR(100)  DEFAULT NULL COMMENT '规格型号',
  `unit`           VARCHAR(20)   DEFAULT NULL COMMENT '单位',
  `quantity`       DECIMAL(18,2) DEFAULT 0 COMMENT '入库数量',
  `unit_price`     DECIMAL(18,4) DEFAULT 0 COMMENT '单价',
  `amount`         DECIMAL(18,2) DEFAULT 0 COMMENT '金额',
  `batch_no`       VARCHAR(50)   DEFAULT NULL COMMENT '批次号',
  `stock_location` VARCHAR(100)  DEFAULT NULL COMMENT '库位',
  `remark`         VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_id_inbound` (`inbound_id`),
  KEY `idx_id_material` (`material_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='入库单明细表';

-- 15. 供应商送货单主表（状态:0待确认 1已确认 2已审核 3已入库 4差异待处理 9已驳回/取消）
CREATE TABLE IF NOT EXISTS `wh_submit` (
  `id`                BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `submit_no`         VARCHAR(64)   NOT NULL COMMENT '送货单号 SD+yyyyMMdd+4位序号',
  `supplier_id`       BIGINT        DEFAULT NULL COMMENT '供应商ID',
  `supplier_name`     VARCHAR(200)  DEFAULT NULL COMMENT '供应商名称',
  `purchase_order_id` BIGINT        DEFAULT NULL COMMENT '采购订单ID',
  `purchase_order_no` VARCHAR(64)   DEFAULT NULL COMMENT '采购订单号',
  `submit_date`       DATETIME      DEFAULT NULL COMMENT '送货日期',
  `status`            CHAR(1)       DEFAULT '0' COMMENT '状态:0待确认 1已确认 2已审核 3已入库 4差异待处理 9已驳回/取消',
  `total_quantity`    DECIMAL(18,2) DEFAULT 0 COMMENT '送货总数量',
  `total_variety`     INT           DEFAULT 0 COMMENT '物料种类数',
  `wh_id`             BIGINT        DEFAULT NULL COMMENT '收货仓库ID',
  `wh_name`           VARCHAR(100)  DEFAULT NULL COMMENT '收货仓库名称',
  `review_remark`     VARCHAR(500)  DEFAULT NULL COMMENT '审核备注',
  `inbound_order_id`  BIGINT        DEFAULT NULL COMMENT '关联入库单ID',
  `remark`            VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  `del_flag`          CHAR(1)       DEFAULT '0' COMMENT '删除标记:0正常 1删除',
  `create_time`       DATETIME      DEFAULT NULL COMMENT '创建时间',
  `update_time`       DATETIME      DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_submit_no` (`submit_no`),
  KEY `idx_sub_supplier` (`supplier_id`),
  KEY `idx_sub_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='供应商送货单主表';

-- 16. 送货单明细表
CREATE TABLE IF NOT EXISTS `wh_submit_detail` (
  `id`            BIGINT        NOT NULL AUTO_INCREMENT COMMENT '主键',
  `submit_id`     BIGINT        NOT NULL COMMENT '送货单ID',
  `submit_no`     VARCHAR(64)   DEFAULT NULL COMMENT '送货单号',
  `material_id`   BIGINT        NOT NULL COMMENT '物料ID',
  `material_no`   VARCHAR(64)   DEFAULT NULL COMMENT '物料编码',
  `material_name` VARCHAR(200)  DEFAULT NULL COMMENT '物料名称',
  `spec`          VARCHAR(100)  DEFAULT NULL COMMENT '规格型号',
  `unit`          VARCHAR(20)   DEFAULT NULL COMMENT '单位',
  `submit_qty`    DECIMAL(18,2) DEFAULT 0 COMMENT '送货数量',
  `receipt_qty`   DECIMAL(18,2) DEFAULT 0 COMMENT '实收数量',
  `diff_qty`      DECIMAL(18,2) DEFAULT 0 COMMENT '差异数量',
  `unit_price`    DECIMAL(18,4) DEFAULT 0 COMMENT '单价',
  `amount`        DECIMAL(18,2) DEFAULT 0 COMMENT '金额',
  `remark`        VARCHAR(500)  DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_sd_submit` (`submit_id`),
  KEY `idx_sd_material` (`material_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='送货单明细表';

-- 17. 送货单操作日志表
CREATE TABLE IF NOT EXISTS `wh_submit_log` (
  `id`              BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
  `submit_id`       BIGINT       NOT NULL COMMENT '送货单ID',
  `submit_no`       VARCHAR(64)  DEFAULT NULL COMMENT '送货单号',
  `operate_type`    VARCHAR(50)  DEFAULT NULL COMMENT '操作类型',
  `operate_content` VARCHAR(500) DEFAULT NULL COMMENT '操作内容',
  `old_status`      CHAR(1)      DEFAULT NULL COMMENT '原状态',
  `new_status`      CHAR(1)      DEFAULT NULL COMMENT '新状态',
  `operator_id`     BIGINT       DEFAULT NULL COMMENT '操作人ID',
  `operator_name`   VARCHAR(50)  DEFAULT NULL COMMENT '操作人',
  `operate_time`    DATETIME     DEFAULT NULL COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_sl_submit` (`submit_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='送货单操作日志表';

-- =============================================================
-- 初始化示例数据：默认仓库
-- =============================================================
INSERT INTO `wh_warehouse` (`pid`, `wh_name`, `wh_code`, `wh_abbr`, `status`, `del_flag`, `create_time`)
SELECT 0, '总仓库', 'WH001', '总仓', '0', '0', NOW()
WHERE NOT EXISTS (SELECT 1 FROM `wh_warehouse` WHERE `wh_code` = 'WH001');
