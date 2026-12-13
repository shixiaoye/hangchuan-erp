-- MySQL dump 10.13  Distrib 9.7.1, for macos26.4 (arm64)
--
-- Snowflake ERP schema (data stripped)
-- ------------------------------------------------------
-- Server version	8.0.27

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!50503 SET NAMES utf8mb4 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;

--
-- Current Database: `snowflake_erp`
--

CREATE DATABASE /*!32312 IF NOT EXISTS*/ `snowflake_erp` /*!40100 DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci */ /*!80016 DEFAULT ENCRYPTION='N' */;

USE `snowflake_erp`;

--
-- Table structure for table `file_storage_config`
--

DROP TABLE IF EXISTS `file_storage_config`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `file_storage_config` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT '主键',
  `provider` varchar(32) NOT NULL DEFAULT '' COMMENT '存储厂商: aliyun-oss / huawei-obs',
  `endpoint` varchar(255) NOT NULL DEFAULT '' COMMENT '接入点/Endpoint',
  `bucket` varchar(128) NOT NULL DEFAULT '' COMMENT '桶名',
  `bucket_url` varchar(255) NOT NULL DEFAULT '' COMMENT '访问域名(返回给前端的URL前缀)',
  `access_key` varchar(255) NOT NULL DEFAULT '' COMMENT '访问密钥ID',
  `access_secret` varchar(255) NOT NULL DEFAULT '' COMMENT '访问密钥Secret',
  `region` varchar(64) NOT NULL DEFAULT '' COMMENT '地域/区域',
  `enabled` char(1) NOT NULL DEFAULT '0' COMMENT '启用状态: 0禁用 1启用',
  `remark` varchar(255) NOT NULL DEFAULT '' COMMENT '备注',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='文件存储配置(独立于若依,支持多厂商)';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `file_storage_config`
--

/*!40000 ALTER TABLE `file_storage_config` DISABLE KEYS */;
/*!40000 ALTER TABLE `file_storage_config` ENABLE KEYS */;

--
-- Table structure for table `gen_table`
--

DROP TABLE IF EXISTS `gen_table`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `gen_table` (
  `table_id` bigint NOT NULL AUTO_INCREMENT COMMENT '编号',
  `table_name` varchar(200) DEFAULT '' COMMENT '表名称',
  `table_comment` varchar(500) DEFAULT '' COMMENT '表描述',
  `sub_table_name` varchar(64) DEFAULT NULL COMMENT '关联子表的表名',
  `sub_table_fk_name` varchar(64) DEFAULT NULL COMMENT '子表关联的外键名',
  `class_name` varchar(100) DEFAULT '' COMMENT '实体类名称',
  `tpl_category` varchar(200) DEFAULT 'crud' COMMENT '使用的模板（crud单表操作 tree树表操作）',
  `tpl_web_type` varchar(30) DEFAULT '' COMMENT '前端模板类型（element-ui模版 element-plus模版）',
  `package_name` varchar(100) DEFAULT NULL COMMENT '生成包路径',
  `module_name` varchar(30) DEFAULT NULL COMMENT '生成模块名',
  `business_name` varchar(30) DEFAULT NULL COMMENT '生成业务名',
  `function_name` varchar(50) DEFAULT NULL COMMENT '生成功能名',
  `function_author` varchar(50) DEFAULT NULL COMMENT '生成功能作者',
  `gen_type` char(1) DEFAULT '0' COMMENT '生成代码方式（0zip压缩包 1自定义路径）',
  `gen_path` varchar(200) DEFAULT '/' COMMENT '生成路径（不填默认项目路径）',
  `options` varchar(1000) DEFAULT NULL COMMENT '其它生成选项',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`table_id`)
) ENGINE=InnoDB AUTO_INCREMENT=6 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='代码生成业务表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `gen_table`
--

/*!40000 ALTER TABLE `gen_table` DISABLE KEYS */;
/*!40000 ALTER TABLE `gen_table` ENABLE KEYS */;

--
-- Table structure for table `gen_table_column`
--

DROP TABLE IF EXISTS `gen_table_column`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `gen_table_column` (
  `column_id` bigint NOT NULL AUTO_INCREMENT COMMENT '编号',
  `table_id` bigint DEFAULT NULL COMMENT '归属表编号',
  `column_name` varchar(200) DEFAULT NULL COMMENT '列名称',
  `column_comment` varchar(500) DEFAULT NULL COMMENT '列描述',
  `column_type` varchar(100) DEFAULT NULL COMMENT '列类型',
  `java_type` varchar(500) DEFAULT NULL COMMENT 'JAVA类型',
  `java_field` varchar(200) DEFAULT NULL COMMENT 'JAVA字段名',
  `is_pk` char(1) DEFAULT NULL COMMENT '是否主键（1是）',
  `is_increment` char(1) DEFAULT NULL COMMENT '是否自增（1是）',
  `is_required` char(1) DEFAULT NULL COMMENT '是否必填（1是）',
  `is_insert` char(1) DEFAULT NULL COMMENT '是否为插入字段（1是）',
  `is_edit` char(1) DEFAULT NULL COMMENT '是否编辑字段（1是）',
  `is_list` char(1) DEFAULT NULL COMMENT '是否列表字段（1是）',
  `is_query` char(1) DEFAULT NULL COMMENT '是否查询字段（1是）',
  `query_type` varchar(200) DEFAULT 'EQ' COMMENT '查询方式（等于、不等于、大于、小于、范围）',
  `html_type` varchar(200) DEFAULT NULL COMMENT '显示类型（文本框、文本域、下拉框、复选框、单选框、日期控件）',
  `dict_type` varchar(200) DEFAULT '' COMMENT '字典类型',
  `sort` int DEFAULT NULL COMMENT '排序',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`column_id`)
) ENGINE=InnoDB AUTO_INCREMENT=68 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='代码生成业务表字段';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `gen_table_column`
--

/*!40000 ALTER TABLE `gen_table_column` DISABLE KEYS */;
/*!40000 ALTER TABLE `gen_table_column` ENABLE KEYS */;

--
-- Table structure for table `inbound_receipt`
--

DROP TABLE IF EXISTS `inbound_receipt`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `inbound_receipt` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '入库单ID',
  `receipt_no` varchar(50) NOT NULL COMMENT '入库单号',
  `warehouse_id` bigint DEFAULT NULL COMMENT '仓库ID',
  `warehouse_name` varchar(255) DEFAULT NULL COMMENT '仓库名称（冗余字段）',
  `supplier_id` bigint DEFAULT NULL COMMENT '供应商ID（关联t_supplier）',
  `supplier_name` varchar(255) DEFAULT NULL COMMENT '供应商名称（冗余字段）',
  `company_name` varchar(255) DEFAULT NULL COMMENT '供应商名称（已废弃，请使用supplier_name）',
  `ticket_number` varchar(100) DEFAULT NULL COMMENT '票号',
  `receipt_date` date DEFAULT NULL COMMENT '入库日期',
  `license_plate` varchar(20) DEFAULT NULL COMMENT '车牌号',
  `signatory` varchar(50) DEFAULT NULL COMMENT '签字人',
  `total_amount` decimal(15,2) DEFAULT NULL COMMENT '总金额',
  `phone` varchar(20) DEFAULT NULL COMMENT '电话',
  `driver_phone` varchar(20) DEFAULT NULL COMMENT '司机电话',
  `shipping_fee` decimal(15,2) DEFAULT '0.00' COMMENT '运费',
  `tax_included` tinyint(1) DEFAULT '0' COMMENT '是否含税 0-不含税 1-含税',
  `payment_method` varchar(50) DEFAULT NULL COMMENT '付款方式',
  `image_url` varchar(500) DEFAULT NULL COMMENT '出货单图片URL',
  `status` char(1) DEFAULT '0' COMMENT '状态（0-待审核 1-审核通过 2-审核驳回 9-已取消）',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核意见',
  `warehouse_keeper_id` bigint DEFAULT NULL COMMENT '入库员ID',
  `warehouse_keeper_name` varchar(100) DEFAULT NULL COMMENT '入库员姓名',
  `inbound_time` datetime DEFAULT NULL COMMENT '实际入库时间',
  `cancel_reason` varchar(500) DEFAULT NULL COMMENT '取消原因',
  `cancel_by` varchar(64) DEFAULT NULL COMMENT '取消人',
  `cancel_time` datetime DEFAULT NULL COMMENT '取消时间',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0存在 2删除）',
  `product_count` int DEFAULT NULL COMMENT '产品数量',
  `purchase_order_id` bigint DEFAULT NULL COMMENT '采购订单ID',
  `purchase_order_no` varchar(50) DEFAULT NULL COMMENT '采购订单号',
  PRIMARY KEY (`id`),
  UNIQUE KEY `idx_receipt_no` (`receipt_no`),
  KEY `idx_receipt_date` (`receipt_date`),
  KEY `idx_create_time` (`create_time`),
  KEY `idx_supplier_id` (`supplier_id`),
  KEY `idx_status` (`status`),
  KEY `idx_warehouse_id` (`warehouse_id`),
  KEY `idx_status_date` (`status`,`receipt_date`),
  KEY `idx_purchase_order_id` (`purchase_order_id`)
) ENGINE=InnoDB AUTO_INCREMENT=3010 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='入库单表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `inbound_receipt`
--

/*!40000 ALTER TABLE `inbound_receipt` DISABLE KEYS */;
/*!40000 ALTER TABLE `inbound_receipt` ENABLE KEYS */;

--
-- Table structure for table `inbound_receipt_detail`
--

DROP TABLE IF EXISTS `inbound_receipt_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `inbound_receipt_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '明细ID',
  `receipt_id` bigint NOT NULL COMMENT '入库单ID',
  `product_id` bigint DEFAULT NULL COMMENT '产品ID',
  `product_name` varchar(255) NOT NULL COMMENT '产品名称',
  `specification` varchar(255) DEFAULT NULL COMMENT '规格型号',
  `length` varchar(50) DEFAULT NULL COMMENT '长度',
  `material` varchar(50) DEFAULT NULL COMMENT '材质',
  `quantity` decimal(18,2) NOT NULL COMMENT '数量',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `unit_price` decimal(18,2) DEFAULT NULL COMMENT '单价',
  `batch_no` varchar(100) DEFAULT NULL COMMENT '批次号',
  `storage_location` varchar(200) DEFAULT NULL COMMENT '存放位置',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `amount` decimal(18,2) DEFAULT NULL COMMENT '金额',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `material_id` bigint DEFAULT NULL COMMENT '物料ID',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  PRIMARY KEY (`id`),
  KEY `idx_receipt_id` (`receipt_id`),
  KEY `idx_product_id` (`product_id`),
  KEY `idx_material_id` (`material_id`)
) ENGINE=InnoDB AUTO_INCREMENT=3097 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='入库单明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `inbound_receipt_detail`
--

/*!40000 ALTER TABLE `inbound_receipt_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `inbound_receipt_detail` ENABLE KEYS */;

--
-- Table structure for table `inbound_receipt_log`
--

DROP TABLE IF EXISTS `inbound_receipt_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `inbound_receipt_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `receipt_id` bigint NOT NULL COMMENT '入库单ID',
  `receipt_no` varchar(50) DEFAULT NULL COMMENT '入库单号',
  `operation_type` varchar(50) NOT NULL COMMENT '操作类型（创建、审核通过、审核驳回、取消等）',
  `operation_content` varchar(1000) DEFAULT NULL COMMENT '操作内容描述',
  `old_status` char(1) DEFAULT NULL COMMENT '原状态',
  `new_status` char(1) DEFAULT NULL COMMENT '新状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(64) DEFAULT NULL COMMENT '操作人姓名',
  `operation_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_receipt_id` (`receipt_id`),
  KEY `idx_operation_time` (`operation_time`)
) ENGINE=InnoDB AUTO_INCREMENT=12 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='入库单操作日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `inbound_receipt_log`
--

/*!40000 ALTER TABLE `inbound_receipt_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `inbound_receipt_log` ENABLE KEYS */;

--
-- Table structure for table `product`
--

DROP TABLE IF EXISTS `product`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `product` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '产品ID',
  `product_name` varchar(255) NOT NULL COMMENT '产品名称',
  `specification` varchar(255) DEFAULT NULL COMMENT '规格型号',
  `length` varchar(50) DEFAULT NULL COMMENT '长度',
  `material` varchar(50) DEFAULT NULL COMMENT '材质',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `status` char(1) DEFAULT '0' COMMENT '状态 0-正常 1-停用',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  UNIQUE KEY `idx_product_spec` (`product_name`,`specification`,`length`,`material`),
  KEY `idx_product_name` (`product_name`)
) ENGINE=InnoDB AUTO_INCREMENT=2009 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='产品表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `product`
--

/*!40000 ALTER TABLE `product` DISABLE KEYS */;
/*!40000 ALTER TABLE `product` ENABLE KEYS */;

--
-- Table structure for table `qrtz_blob_triggers`
--

DROP TABLE IF EXISTS `qrtz_blob_triggers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_blob_triggers` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `trigger_name` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_name的外键',
  `trigger_group` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_group的外键',
  `blob_data` blob COMMENT '存放持久化Trigger对象',
  PRIMARY KEY (`sched_name`,`trigger_name`,`trigger_group`),
  CONSTRAINT `qrtz_blob_triggers_ibfk_1` FOREIGN KEY (`sched_name`, `trigger_name`, `trigger_group`) REFERENCES `qrtz_triggers` (`sched_name`, `trigger_name`, `trigger_group`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='Blob类型的触发器表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_blob_triggers`
--

/*!40000 ALTER TABLE `qrtz_blob_triggers` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_blob_triggers` ENABLE KEYS */;

--
-- Table structure for table `qrtz_calendars`
--

DROP TABLE IF EXISTS `qrtz_calendars`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_calendars` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `calendar_name` varchar(200) NOT NULL COMMENT '日历名称',
  `calendar` blob NOT NULL COMMENT '存放持久化calendar对象',
  PRIMARY KEY (`sched_name`,`calendar_name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='日历信息表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_calendars`
--

/*!40000 ALTER TABLE `qrtz_calendars` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_calendars` ENABLE KEYS */;

--
-- Table structure for table `qrtz_cron_triggers`
--

DROP TABLE IF EXISTS `qrtz_cron_triggers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_cron_triggers` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `trigger_name` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_name的外键',
  `trigger_group` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_group的外键',
  `cron_expression` varchar(200) NOT NULL COMMENT 'cron表达式',
  `time_zone_id` varchar(80) DEFAULT NULL COMMENT '时区',
  PRIMARY KEY (`sched_name`,`trigger_name`,`trigger_group`),
  CONSTRAINT `qrtz_cron_triggers_ibfk_1` FOREIGN KEY (`sched_name`, `trigger_name`, `trigger_group`) REFERENCES `qrtz_triggers` (`sched_name`, `trigger_name`, `trigger_group`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='Cron类型的触发器表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_cron_triggers`
--

/*!40000 ALTER TABLE `qrtz_cron_triggers` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_cron_triggers` ENABLE KEYS */;

--
-- Table structure for table `qrtz_fired_triggers`
--

DROP TABLE IF EXISTS `qrtz_fired_triggers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_fired_triggers` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `entry_id` varchar(95) NOT NULL COMMENT '调度器实例id',
  `trigger_name` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_name的外键',
  `trigger_group` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_group的外键',
  `instance_name` varchar(200) NOT NULL COMMENT '调度器实例名',
  `fired_time` bigint NOT NULL COMMENT '触发的时间',
  `sched_time` bigint NOT NULL COMMENT '定时器制定的时间',
  `priority` int NOT NULL COMMENT '优先级',
  `state` varchar(16) NOT NULL COMMENT '状态',
  `job_name` varchar(200) DEFAULT NULL COMMENT '任务名称',
  `job_group` varchar(200) DEFAULT NULL COMMENT '任务组名',
  `is_nonconcurrent` varchar(1) DEFAULT NULL COMMENT '是否并发',
  `requests_recovery` varchar(1) DEFAULT NULL COMMENT '是否接受恢复执行',
  PRIMARY KEY (`sched_name`,`entry_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='已触发的触发器表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_fired_triggers`
--

/*!40000 ALTER TABLE `qrtz_fired_triggers` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_fired_triggers` ENABLE KEYS */;

--
-- Table structure for table `qrtz_job_details`
--

DROP TABLE IF EXISTS `qrtz_job_details`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_job_details` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `job_name` varchar(200) NOT NULL COMMENT '任务名称',
  `job_group` varchar(200) NOT NULL COMMENT '任务组名',
  `description` varchar(250) DEFAULT NULL COMMENT '相关介绍',
  `job_class_name` varchar(250) NOT NULL COMMENT '执行任务类名称',
  `is_durable` varchar(1) NOT NULL COMMENT '是否持久化',
  `is_nonconcurrent` varchar(1) NOT NULL COMMENT '是否并发',
  `is_update_data` varchar(1) NOT NULL COMMENT '是否更新数据',
  `requests_recovery` varchar(1) NOT NULL COMMENT '是否接受恢复执行',
  `job_data` blob COMMENT '存放持久化job对象',
  PRIMARY KEY (`sched_name`,`job_name`,`job_group`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='任务详细信息表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_job_details`
--

/*!40000 ALTER TABLE `qrtz_job_details` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_job_details` ENABLE KEYS */;

--
-- Table structure for table `qrtz_locks`
--

DROP TABLE IF EXISTS `qrtz_locks`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_locks` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `lock_name` varchar(40) NOT NULL COMMENT '悲观锁名称',
  PRIMARY KEY (`sched_name`,`lock_name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='存储的悲观锁信息表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_locks`
--

/*!40000 ALTER TABLE `qrtz_locks` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_locks` ENABLE KEYS */;

--
-- Table structure for table `qrtz_paused_trigger_grps`
--

DROP TABLE IF EXISTS `qrtz_paused_trigger_grps`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_paused_trigger_grps` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `trigger_group` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_group的外键',
  PRIMARY KEY (`sched_name`,`trigger_group`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='暂停的触发器表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_paused_trigger_grps`
--

/*!40000 ALTER TABLE `qrtz_paused_trigger_grps` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_paused_trigger_grps` ENABLE KEYS */;

--
-- Table structure for table `qrtz_scheduler_state`
--

DROP TABLE IF EXISTS `qrtz_scheduler_state`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_scheduler_state` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `instance_name` varchar(200) NOT NULL COMMENT '实例名称',
  `last_checkin_time` bigint NOT NULL COMMENT '上次检查时间',
  `checkin_interval` bigint NOT NULL COMMENT '检查间隔时间',
  PRIMARY KEY (`sched_name`,`instance_name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='调度器状态表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_scheduler_state`
--

/*!40000 ALTER TABLE `qrtz_scheduler_state` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_scheduler_state` ENABLE KEYS */;

--
-- Table structure for table `qrtz_simple_triggers`
--

DROP TABLE IF EXISTS `qrtz_simple_triggers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_simple_triggers` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `trigger_name` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_name的外键',
  `trigger_group` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_group的外键',
  `repeat_count` bigint NOT NULL COMMENT '重复的次数统计',
  `repeat_interval` bigint NOT NULL COMMENT '重复的间隔时间',
  `times_triggered` bigint NOT NULL COMMENT '已经触发的次数',
  PRIMARY KEY (`sched_name`,`trigger_name`,`trigger_group`),
  CONSTRAINT `qrtz_simple_triggers_ibfk_1` FOREIGN KEY (`sched_name`, `trigger_name`, `trigger_group`) REFERENCES `qrtz_triggers` (`sched_name`, `trigger_name`, `trigger_group`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='简单触发器的信息表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_simple_triggers`
--

/*!40000 ALTER TABLE `qrtz_simple_triggers` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_simple_triggers` ENABLE KEYS */;

--
-- Table structure for table `qrtz_simprop_triggers`
--

DROP TABLE IF EXISTS `qrtz_simprop_triggers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_simprop_triggers` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `trigger_name` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_name的外键',
  `trigger_group` varchar(200) NOT NULL COMMENT 'qrtz_triggers表trigger_group的外键',
  `str_prop_1` varchar(512) DEFAULT NULL COMMENT 'String类型的trigger的第一个参数',
  `str_prop_2` varchar(512) DEFAULT NULL COMMENT 'String类型的trigger的第二个参数',
  `str_prop_3` varchar(512) DEFAULT NULL COMMENT 'String类型的trigger的第三个参数',
  `int_prop_1` int DEFAULT NULL COMMENT 'int类型的trigger的第一个参数',
  `int_prop_2` int DEFAULT NULL COMMENT 'int类型的trigger的第二个参数',
  `long_prop_1` bigint DEFAULT NULL COMMENT 'long类型的trigger的第一个参数',
  `long_prop_2` bigint DEFAULT NULL COMMENT 'long类型的trigger的第二个参数',
  `dec_prop_1` decimal(13,4) DEFAULT NULL COMMENT 'decimal类型的trigger的第一个参数',
  `dec_prop_2` decimal(13,4) DEFAULT NULL COMMENT 'decimal类型的trigger的第二个参数',
  `bool_prop_1` varchar(1) DEFAULT NULL COMMENT 'Boolean类型的trigger的第一个参数',
  `bool_prop_2` varchar(1) DEFAULT NULL COMMENT 'Boolean类型的trigger的第二个参数',
  PRIMARY KEY (`sched_name`,`trigger_name`,`trigger_group`),
  CONSTRAINT `qrtz_simprop_triggers_ibfk_1` FOREIGN KEY (`sched_name`, `trigger_name`, `trigger_group`) REFERENCES `qrtz_triggers` (`sched_name`, `trigger_name`, `trigger_group`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='同步机制的行锁表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_simprop_triggers`
--

/*!40000 ALTER TABLE `qrtz_simprop_triggers` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_simprop_triggers` ENABLE KEYS */;

--
-- Table structure for table `qrtz_triggers`
--

DROP TABLE IF EXISTS `qrtz_triggers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `qrtz_triggers` (
  `sched_name` varchar(120) NOT NULL COMMENT '调度名称',
  `trigger_name` varchar(200) NOT NULL COMMENT '触发器的名字',
  `trigger_group` varchar(200) NOT NULL COMMENT '触发器所属组的名字',
  `job_name` varchar(200) NOT NULL COMMENT 'qrtz_job_details表job_name的外键',
  `job_group` varchar(200) NOT NULL COMMENT 'qrtz_job_details表job_group的外键',
  `description` varchar(250) DEFAULT NULL COMMENT '相关介绍',
  `next_fire_time` bigint DEFAULT NULL COMMENT '上一次触发时间（毫秒）',
  `prev_fire_time` bigint DEFAULT NULL COMMENT '下一次触发时间（默认为-1表示不触发）',
  `priority` int DEFAULT NULL COMMENT '优先级',
  `trigger_state` varchar(16) NOT NULL COMMENT '触发器状态',
  `trigger_type` varchar(8) NOT NULL COMMENT '触发器的类型',
  `start_time` bigint NOT NULL COMMENT '开始时间',
  `end_time` bigint DEFAULT NULL COMMENT '结束时间',
  `calendar_name` varchar(200) DEFAULT NULL COMMENT '日程表名称',
  `misfire_instr` smallint DEFAULT NULL COMMENT '补偿执行的策略',
  `job_data` blob COMMENT '存放持久化job对象',
  PRIMARY KEY (`sched_name`,`trigger_name`,`trigger_group`),
  KEY `sched_name` (`sched_name`,`job_name`,`job_group`),
  CONSTRAINT `qrtz_triggers_ibfk_1` FOREIGN KEY (`sched_name`, `job_name`, `job_group`) REFERENCES `qrtz_job_details` (`sched_name`, `job_name`, `job_group`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='触发器详细信息表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `qrtz_triggers`
--

/*!40000 ALTER TABLE `qrtz_triggers` DISABLE KEYS */;
/*!40000 ALTER TABLE `qrtz_triggers` ENABLE KEYS */;

--
-- Table structure for table `stock`
--

DROP TABLE IF EXISTS `stock`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `stock` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '库存ID',
  `product_id` bigint NOT NULL COMMENT '产品ID',
  `warehouse_id` bigint DEFAULT NULL COMMENT '仓库ID',
  `quantity` decimal(10,2) DEFAULT '0.00' COMMENT '库存数量',
  `available_quantity` decimal(24,6) DEFAULT NULL COMMENT '可用库存数量',
  `locked_quantity` decimal(24,6) DEFAULT '0.000000' COMMENT '锁定数量（已分配未出库）',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `last_inbound_time` datetime DEFAULT NULL COMMENT '最后入库时间',
  `last_outbound_time` datetime DEFAULT NULL COMMENT '最后出库时间',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_warehouse_product` (`warehouse_id`,`product_id`),
  KEY `idx_warehouse_id` (`warehouse_id`)
) ENGINE=InnoDB AUTO_INCREMENT=3011 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='库存表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `stock`
--

/*!40000 ALTER TABLE `stock` DISABLE KEYS */;
/*!40000 ALTER TABLE `stock` ENABLE KEYS */;

--
-- Table structure for table `sys_config`
--

DROP TABLE IF EXISTS `sys_config`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_config` (
  `config_id` int NOT NULL AUTO_INCREMENT COMMENT '参数主键',
  `config_name` varchar(100) DEFAULT '' COMMENT '参数名称',
  `config_key` varchar(100) DEFAULT '' COMMENT '参数键名',
  `config_value` varchar(500) DEFAULT '' COMMENT '参数键值',
  `config_type` char(1) DEFAULT 'N' COMMENT '系统内置（Y是 N否）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`config_id`)
) ENGINE=InnoDB AUTO_INCREMENT=108 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='参数配置表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_config`
--

/*!40000 ALTER TABLE `sys_config` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_config` ENABLE KEYS */;

--
-- Table structure for table `sys_dept`
--

DROP TABLE IF EXISTS `sys_dept`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_dept` (
  `dept_id` bigint NOT NULL AUTO_INCREMENT COMMENT '部门id',
  `parent_id` bigint DEFAULT '0' COMMENT '父部门id',
  `ancestors` varchar(50) DEFAULT '' COMMENT '祖级列表',
  `dept_name` varchar(30) DEFAULT '' COMMENT '部门名称',
  `order_num` int DEFAULT '0' COMMENT '显示顺序',
  `leader` varchar(20) DEFAULT NULL COMMENT '负责人',
  `phone` varchar(11) DEFAULT NULL COMMENT '联系电话',
  `email` varchar(50) DEFAULT NULL COMMENT '邮箱',
  `status` char(1) DEFAULT '0' COMMENT '部门状态（0正常 1停用）',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0代表存在 2代表删除）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`dept_id`)
) ENGINE=InnoDB AUTO_INCREMENT=202 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='部门表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_dept`
--

/*!40000 ALTER TABLE `sys_dept` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_dept` ENABLE KEYS */;

--
-- Table structure for table `sys_dict_data`
--

DROP TABLE IF EXISTS `sys_dict_data`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_dict_data` (
  `dict_code` bigint NOT NULL AUTO_INCREMENT COMMENT '字典编码',
  `dict_sort` int DEFAULT '0' COMMENT '字典排序',
  `dict_label` varchar(100) DEFAULT '' COMMENT '字典标签',
  `dict_value` varchar(100) DEFAULT '' COMMENT '字典键值',
  `dict_type` varchar(100) DEFAULT '' COMMENT '字典类型',
  `css_class` varchar(100) DEFAULT NULL COMMENT '样式属性（其他样式扩展）',
  `list_class` varchar(100) DEFAULT NULL COMMENT '表格回显样式',
  `is_default` char(1) DEFAULT 'N' COMMENT '是否默认（Y是 N否）',
  `status` char(1) DEFAULT '0' COMMENT '状态（0正常 1停用）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`dict_code`)
) ENGINE=InnoDB AUTO_INCREMENT=245 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='字典数据表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_dict_data`
--

/*!40000 ALTER TABLE `sys_dict_data` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_dict_data` ENABLE KEYS */;

--
-- Table structure for table `sys_dict_type`
--

DROP TABLE IF EXISTS `sys_dict_type`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_dict_type` (
  `dict_id` bigint NOT NULL AUTO_INCREMENT COMMENT '字典主键',
  `dict_name` varchar(100) DEFAULT '' COMMENT '字典名称',
  `dict_type` varchar(100) DEFAULT '' COMMENT '字典类型',
  `status` char(1) DEFAULT '0' COMMENT '状态（0正常 1停用）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`dict_id`),
  UNIQUE KEY `dict_type` (`dict_type`)
) ENGINE=InnoDB AUTO_INCREMENT=206 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='字典类型表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_dict_type`
--

/*!40000 ALTER TABLE `sys_dict_type` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_dict_type` ENABLE KEYS */;

--
-- Table structure for table `sys_job`
--

DROP TABLE IF EXISTS `sys_job`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_job` (
  `job_id` bigint NOT NULL AUTO_INCREMENT COMMENT '任务ID',
  `job_name` varchar(64) NOT NULL DEFAULT '' COMMENT '任务名称',
  `job_group` varchar(64) NOT NULL DEFAULT 'DEFAULT' COMMENT '任务组名',
  `invoke_target` varchar(500) NOT NULL COMMENT '调用目标字符串',
  `cron_expression` varchar(255) DEFAULT '' COMMENT 'cron执行表达式',
  `misfire_policy` varchar(20) DEFAULT '3' COMMENT '计划执行错误策略（1立即执行 2执行一次 3放弃执行）',
  `concurrent` char(1) DEFAULT '1' COMMENT '是否并发执行（0允许 1禁止）',
  `status` char(1) DEFAULT '0' COMMENT '状态（0正常 1暂停）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `remark` varchar(500) DEFAULT '' COMMENT '备注信息',
  PRIMARY KEY (`job_id`,`job_name`,`job_group`)
) ENGINE=InnoDB AUTO_INCREMENT=100 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='定时任务调度表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_job`
--

/*!40000 ALTER TABLE `sys_job` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_job` ENABLE KEYS */;

--
-- Table structure for table `sys_job_log`
--

DROP TABLE IF EXISTS `sys_job_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_job_log` (
  `job_log_id` bigint NOT NULL AUTO_INCREMENT COMMENT '任务日志ID',
  `job_name` varchar(64) NOT NULL COMMENT '任务名称',
  `job_group` varchar(64) NOT NULL COMMENT '任务组名',
  `invoke_target` varchar(500) NOT NULL COMMENT '调用目标字符串',
  `job_message` varchar(500) DEFAULT NULL COMMENT '日志信息',
  `status` char(1) DEFAULT '0' COMMENT '执行状态（0正常 1失败）',
  `exception_info` varchar(2000) DEFAULT '' COMMENT '异常信息',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  PRIMARY KEY (`job_log_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='定时任务调度日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_job_log`
--

/*!40000 ALTER TABLE `sys_job_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_job_log` ENABLE KEYS */;

--
-- Table structure for table `sys_logininfor`
--

DROP TABLE IF EXISTS `sys_logininfor`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_logininfor` (
  `info_id` bigint NOT NULL AUTO_INCREMENT COMMENT '访问ID',
  `user_name` varchar(50) DEFAULT '' COMMENT '用户账号',
  `ipaddr` varchar(128) DEFAULT '' COMMENT '登录IP地址',
  `login_location` varchar(255) DEFAULT '' COMMENT '登录地点',
  `browser` varchar(50) DEFAULT '' COMMENT '浏览器类型',
  `os` varchar(50) DEFAULT '' COMMENT '操作系统',
  `status` char(1) DEFAULT '0' COMMENT '登录状态（0成功 1失败）',
  `msg` varchar(255) DEFAULT '' COMMENT '提示消息',
  `login_time` datetime DEFAULT NULL COMMENT '访问时间',
  PRIMARY KEY (`info_id`),
  KEY `idx_sys_logininfor_s` (`status`),
  KEY `idx_sys_logininfor_lt` (`login_time`)
) ENGINE=InnoDB AUTO_INCREMENT=871 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='系统访问记录';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_logininfor`
--

/*!40000 ALTER TABLE `sys_logininfor` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_logininfor` ENABLE KEYS */;

--
-- Table structure for table `sys_menu`
--

DROP TABLE IF EXISTS `sys_menu`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_menu` (
  `menu_id` bigint NOT NULL AUTO_INCREMENT COMMENT '菜单ID',
  `menu_name` varchar(50) NOT NULL COMMENT '菜单名称',
  `parent_id` bigint DEFAULT '0' COMMENT '父菜单ID',
  `order_num` int DEFAULT '0' COMMENT '显示顺序',
  `path` varchar(200) DEFAULT '' COMMENT '路由地址',
  `component` varchar(255) DEFAULT NULL COMMENT '组件路径',
  `query` varchar(255) DEFAULT NULL COMMENT '路由参数',
  `route_name` varchar(50) DEFAULT '' COMMENT '路由名称',
  `is_frame` int DEFAULT '1' COMMENT '是否为外链（0是 1否）',
  `is_cache` int DEFAULT '0' COMMENT '是否缓存（0缓存 1不缓存）',
  `menu_type` char(1) DEFAULT '' COMMENT '菜单类型（M目录 C菜单 F按钮）',
  `visible` char(1) DEFAULT '0' COMMENT '菜单状态（0显示 1隐藏）',
  `status` char(1) DEFAULT '0' COMMENT '菜单状态（0正常 1停用）',
  `perms` varchar(100) DEFAULT NULL COMMENT '权限标识',
  `icon` varchar(100) DEFAULT '#' COMMENT '菜单图标',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `remark` varchar(500) DEFAULT '' COMMENT '备注',
  PRIMARY KEY (`menu_id`)
) ENGINE=InnoDB AUTO_INCREMENT=7003 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='菜单权限表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_menu`
--

/*!40000 ALTER TABLE `sys_menu` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_menu` ENABLE KEYS */;

--
-- Table structure for table `sys_notice`
--

DROP TABLE IF EXISTS `sys_notice`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_notice` (
  `notice_id` int NOT NULL AUTO_INCREMENT COMMENT '公告ID',
  `notice_title` varchar(50) NOT NULL COMMENT '公告标题',
  `notice_type` char(1) NOT NULL COMMENT '公告类型（1通知 2公告）',
  `notice_content` longblob COMMENT '公告内容',
  `status` char(1) DEFAULT '0' COMMENT '公告状态（0正常 1关闭）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `remark` varchar(255) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`notice_id`)
) ENGINE=InnoDB AUTO_INCREMENT=10 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='通知公告表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_notice`
--

/*!40000 ALTER TABLE `sys_notice` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_notice` ENABLE KEYS */;

--
-- Table structure for table `sys_oper_log`
--

DROP TABLE IF EXISTS `sys_oper_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_oper_log` (
  `oper_id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志主键',
  `title` varchar(50) DEFAULT '' COMMENT '模块标题',
  `business_type` int DEFAULT '0' COMMENT '业务类型（0其它 1新增 2修改 3删除）',
  `method` varchar(100) DEFAULT '' COMMENT '方法名称',
  `request_method` varchar(10) DEFAULT '' COMMENT '请求方式',
  `operator_type` int DEFAULT '0' COMMENT '操作类别（0其它 1后台用户 2手机端用户）',
  `oper_name` varchar(50) DEFAULT '' COMMENT '操作人员',
  `dept_name` varchar(50) DEFAULT '' COMMENT '部门名称',
  `oper_url` varchar(255) DEFAULT '' COMMENT '请求URL',
  `oper_ip` varchar(128) DEFAULT '' COMMENT '主机地址',
  `oper_location` varchar(255) DEFAULT '' COMMENT '操作地点',
  `oper_param` varchar(2000) DEFAULT '' COMMENT '请求参数',
  `json_result` varchar(2000) DEFAULT '' COMMENT '返回参数',
  `status` int DEFAULT '0' COMMENT '操作状态（0正常 1异常）',
  `error_msg` varchar(2000) DEFAULT '' COMMENT '错误消息',
  `oper_time` datetime DEFAULT NULL COMMENT '操作时间',
  `cost_time` bigint DEFAULT '0' COMMENT '消耗时间',
  PRIMARY KEY (`oper_id`),
  KEY `idx_sys_oper_log_bt` (`business_type`),
  KEY `idx_sys_oper_log_s` (`status`),
  KEY `idx_sys_oper_log_ot` (`oper_time`)
) ENGINE=InnoDB AUTO_INCREMENT=555 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='操作日志记录';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_oper_log`
--

/*!40000 ALTER TABLE `sys_oper_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_oper_log` ENABLE KEYS */;

--
-- Table structure for table `sys_post`
--

DROP TABLE IF EXISTS `sys_post`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_post` (
  `post_id` bigint NOT NULL AUTO_INCREMENT COMMENT '岗位ID',
  `post_code` varchar(64) NOT NULL COMMENT '岗位编码',
  `post_name` varchar(50) NOT NULL COMMENT '岗位名称',
  `post_sort` int NOT NULL COMMENT '显示顺序',
  `status` char(1) NOT NULL COMMENT '状态（0正常 1停用）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`post_id`)
) ENGINE=InnoDB AUTO_INCREMENT=8 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='岗位信息表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_post`
--

/*!40000 ALTER TABLE `sys_post` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_post` ENABLE KEYS */;

--
-- Table structure for table `sys_role`
--

DROP TABLE IF EXISTS `sys_role`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_role` (
  `role_id` bigint NOT NULL AUTO_INCREMENT COMMENT '角色ID',
  `role_name` varchar(30) NOT NULL COMMENT '角色名称',
  `role_key` varchar(100) NOT NULL COMMENT '角色权限字符串',
  `role_sort` int NOT NULL COMMENT '显示顺序',
  `data_scope` char(1) DEFAULT '1' COMMENT '数据范围（1：全部数据权限 2：自定数据权限 3：本部门数据权限 4：本部门及以下数据权限）',
  `menu_check_strictly` tinyint(1) DEFAULT '1' COMMENT '菜单树选择项是否关联显示',
  `dept_check_strictly` tinyint(1) DEFAULT '1' COMMENT '部门树选择项是否关联显示',
  `status` char(1) NOT NULL COMMENT '角色状态（0正常 1停用）',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0代表存在 2代表删除）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `follow_scope` int DEFAULT '2' COMMENT '跟进数据范围（1： 全部数据  2：自定义数据）',
  `company_scope` int DEFAULT '0' COMMENT '公司数据权限（0:仅本人创建 1:全部公司）',
  PRIMARY KEY (`role_id`)
) ENGINE=InnoDB AUTO_INCREMENT=107 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='角色信息表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_role`
--

/*!40000 ALTER TABLE `sys_role` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_role` ENABLE KEYS */;

--
-- Table structure for table `sys_role_dept`
--

DROP TABLE IF EXISTS `sys_role_dept`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_role_dept` (
  `role_id` bigint NOT NULL COMMENT '角色ID',
  `dept_id` bigint NOT NULL COMMENT '部门ID',
  PRIMARY KEY (`role_id`,`dept_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='角色和部门关联表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_role_dept`
--

/*!40000 ALTER TABLE `sys_role_dept` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_role_dept` ENABLE KEYS */;

--
-- Table structure for table `sys_role_menu`
--

DROP TABLE IF EXISTS `sys_role_menu`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_role_menu` (
  `role_id` bigint NOT NULL COMMENT '角色ID',
  `menu_id` bigint NOT NULL COMMENT '菜单ID',
  PRIMARY KEY (`role_id`,`menu_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='角色和菜单关联表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_role_menu`
--

/*!40000 ALTER TABLE `sys_role_menu` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_role_menu` ENABLE KEYS */;

--
-- Table structure for table `sys_user`
--

DROP TABLE IF EXISTS `sys_user`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_user` (
  `user_id` bigint NOT NULL AUTO_INCREMENT COMMENT '用户ID',
  `dept_id` bigint DEFAULT NULL COMMENT '部门ID',
  `user_name` varchar(30) NOT NULL COMMENT '用户账号',
  `nick_name` varchar(30) NOT NULL COMMENT '用户昵称',
  `user_type` varchar(2) DEFAULT '00' COMMENT '用户类型（00系统用户）',
  `email` varchar(50) DEFAULT '' COMMENT '用户邮箱',
  `phonenumber` varchar(11) DEFAULT '' COMMENT '手机号码',
  `sex` char(1) DEFAULT '0' COMMENT '用户性别（0男 1女 2未知）',
  `avatar` varchar(100) DEFAULT '' COMMENT '头像地址',
  `password` varchar(100) DEFAULT '' COMMENT '密码',
  `status` char(1) DEFAULT '0' COMMENT '账号状态（0正常 1停用）',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0代表存在 2代表删除）',
  `login_ip` varchar(128) DEFAULT '' COMMENT '最后登录IP',
  `login_date` datetime DEFAULT NULL COMMENT '最后登录时间',
  `pwd_update_date` datetime DEFAULT NULL COMMENT '密码最后更新时间',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `open_id` varchar(60) DEFAULT NULL COMMENT '微信OPENID',
  `is_follow` tinyint DEFAULT '1' COMMENT '是否查看全部跟进数据  1 否  2是',
  PRIMARY KEY (`user_id`)
) ENGINE=InnoDB AUTO_INCREMENT=1006 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户信息表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_user`
--

/*!40000 ALTER TABLE `sys_user` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_user` ENABLE KEYS */;

--
-- Table structure for table `sys_user_post`
--

DROP TABLE IF EXISTS `sys_user_post`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_user_post` (
  `user_id` bigint NOT NULL COMMENT '用户ID',
  `post_id` bigint NOT NULL COMMENT '岗位ID',
  PRIMARY KEY (`user_id`,`post_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户与岗位关联表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_user_post`
--

/*!40000 ALTER TABLE `sys_user_post` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_user_post` ENABLE KEYS */;

--
-- Table structure for table `sys_user_role`
--

DROP TABLE IF EXISTS `sys_user_role`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_user_role` (
  `user_id` bigint NOT NULL COMMENT '用户ID',
  `role_id` bigint NOT NULL COMMENT '角色ID',
  PRIMARY KEY (`user_id`,`role_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户和角色关联表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `sys_user_role`
--

/*!40000 ALTER TABLE `sys_user_role` DISABLE KEYS */;
/*!40000 ALTER TABLE `sys_user_role` ENABLE KEYS */;

--
-- Table structure for table `t_bom_component_material`
--

DROP TABLE IF EXISTS `t_bom_component_material`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_bom_component_material` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT 'ID',
  `bom_id` bigint NOT NULL COMMENT 'BOM ID',
  `component_id` bigint NOT NULL COMMENT 'æž„ä»¶æ˜Žç»†ID(t_bom_detail)',
  `component_code` varchar(64) DEFAULT NULL COMMENT 'æž„ä»¶ç¼–å·',
  `material_id` bigint DEFAULT NULL COMMENT 'ç‰©æ–™ID(t_material)',
  `material_code` varchar(64) DEFAULT NULL COMMENT 'ç‰©æ–™ç¼–ç ',
  `specification` varchar(100) DEFAULT NULL COMMENT 'è§„æ ¼',
  `material_type` varchar(64) DEFAULT NULL COMMENT 'æè´¨',
  `unit` varchar(20) DEFAULT NULL COMMENT 'å•ä½',
  `quantity` decimal(12,2) DEFAULT NULL COMMENT 'ç”¨é‡',
  `create_time` datetime DEFAULT NULL COMMENT 'åˆ›å»ºæ—¶é—´',
  PRIMARY KEY (`id`),
  KEY `idx_bom_id` (`bom_id`),
  KEY `idx_component_id` (`component_id`),
  KEY `idx_material_id` (`material_id`)
) ENGINE=InnoDB AUTO_INCREMENT=79 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='BOMæž„ä»¶-åŽŸæ–™å…³è”è¡¨';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_bom_component_material`
--

/*!40000 ALTER TABLE `t_bom_component_material` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_bom_component_material` ENABLE KEYS */;

--
-- Table structure for table `t_bom_detail`
--

DROP TABLE IF EXISTS `t_bom_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_bom_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `bom_id` bigint NOT NULL COMMENT 'BOM清单ID',
  `detail_type` char(1) DEFAULT NULL COMMENT 'æ˜Žç»†ç±»åž‹ 1=æž„ä»¶ 2=åŽŸæ–™',
  `material_code` varchar(64) DEFAULT NULL COMMENT '构件编号（Excel 导入）',
  `product_id` bigint DEFAULT NULL COMMENT '物料ID',
  `product_name` varchar(200) DEFAULT NULL COMMENT '物料名称',
  `specification` varchar(100) DEFAULT NULL COMMENT '规格型号',
  `material_type` varchar(64) DEFAULT NULL COMMENT '材质（Q235/304...）',
  `length` varchar(64) DEFAULT NULL COMMENT '长度（mm 或 6m 等）',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `category` varchar(50) DEFAULT NULL COMMENT '物料类别',
  `required_quantity` decimal(10,2) NOT NULL COMMENT '需求数量',
  `safety_stock` decimal(10,2) DEFAULT '0.00' COMMENT '安全库存',
  `estimated_price` decimal(10,2) DEFAULT NULL COMMENT '预估单价',
  `estimated_amount` decimal(10,2) DEFAULT NULL COMMENT '预估金额',
  `current_stock` decimal(10,2) DEFAULT '0.00' COMMENT '当前库存',
  `stock_sufficient` char(1) DEFAULT '1' COMMENT '库存是否充足（0否1是）',
  `construction_status` varchar(32) DEFAULT 'PENDING' COMMENT '施工状态：PENDING/CUTTING/ASSEMBLING/WELDING/PAINTING/WAREHOUSED/SHIPPED/REWORK',
  `qr_code` varchar(128) DEFAULT NULL COMMENT '构件二维码内容（预留，M1 不生成）',
  `current_operator_id` bigint DEFAULT NULL COMMENT '当前责任人用户ID',
  `current_operator_name` varchar(64) DEFAULT NULL COMMENT '当前责任人姓名（冗余）',
  `last_progress_time` datetime DEFAULT NULL COMMENT '最近一次推进时间',
  `rework_count` int NOT NULL DEFAULT '0' COMMENT '返工次数',
  `is_critical` char(1) DEFAULT '0' COMMENT '是否关键物料（0否 1是）关键物料必须到位才能开始生产',
  `priority` int DEFAULT '5' COMMENT '物料优先级（1-10，数字越小优先级越高）',
  `usage_note` varchar(200) DEFAULT NULL COMMENT '物料用途说明',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注（用途说明）',
  `sort_order` int DEFAULT '0' COMMENT '排序',
  `unit_weight` decimal(10,4) DEFAULT NULL COMMENT '单重(kg)',
  `total_weight` decimal(10,4) DEFAULT NULL COMMENT '总重(kg)',
  PRIMARY KEY (`id`),
  KEY `idx_bom_id` (`bom_id`),
  KEY `idx_product_id` (`product_id`),
  KEY `idx_is_critical` (`is_critical`),
  KEY `idx_material_code` (`material_code`),
  KEY `idx_construction_status` (`construction_status`)
) ENGINE=InnoDB AUTO_INCREMENT=2537 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='BOM清单明细';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_bom_detail`
--

/*!40000 ALTER TABLE `t_bom_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_bom_detail` ENABLE KEYS */;

--
-- Table structure for table `t_bom_detail_progress`
--

DROP TABLE IF EXISTS `t_bom_detail_progress`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_bom_detail_progress` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键',
  `bom_detail_id` bigint NOT NULL COMMENT '关联 t_bom_detail.id',
  `from_status` varchar(32) DEFAULT NULL COMMENT '原状态',
  `to_status` varchar(32) NOT NULL COMMENT '新状态',
  `operator_id` bigint NOT NULL COMMENT '推进人用户ID',
  `operator_name` varchar(64) NOT NULL COMMENT '推进人姓名（冗余）',
  `operate_time` datetime NOT NULL COMMENT '推进时间',
  `remark` varchar(255) DEFAULT NULL COMMENT '备注（返工/异常说明）',
  PRIMARY KEY (`id`),
  KEY `idx_detail` (`bom_detail_id`),
  KEY `idx_to_time` (`to_status`,`operate_time`)
) ENGINE=InnoDB AUTO_INCREMENT=1292 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='构件施工状态流转审计';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_bom_detail_progress`
--

/*!40000 ALTER TABLE `t_bom_detail_progress` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_bom_detail_progress` ENABLE KEYS */;

--
-- Table structure for table `t_bom_list`
--

DROP TABLE IF EXISTS `t_bom_list`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_bom_list` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `bom_no` varchar(50) NOT NULL COMMENT 'BOM单号（BOM-YYYYMMDD-序号）',
  `production_order_id` bigint NOT NULL COMMENT '生产订单ID',
  `production_order_no` varchar(50) DEFAULT NULL COMMENT '生产订单号',
  `technician_id` bigint DEFAULT NULL COMMENT '技术员ID',
  `technician_name` varchar(50) DEFAULT NULL COMMENT '技术员姓名',
  `drawing_no` varchar(50) DEFAULT NULL COMMENT '图纸编号',
  `project_name` varchar(200) DEFAULT NULL COMMENT 'å·¥ç¨‹åç§°',
  `source_files` varchar(500) DEFAULT NULL COMMENT 'æ¥æºæ–‡ä»¶(æž„ä»¶æ¸…å•/ææ–™å•)',
  `drawing_url` varchar(500) DEFAULT NULL COMMENT '图纸文件URL',
  `template_id` bigint DEFAULT NULL COMMENT '使用的模板ID',
  `template_name` varchar(100) DEFAULT NULL COMMENT '模板名称',
  `copied_from_id` bigint DEFAULT NULL COMMENT '复制自哪个BOM',
  `total_items` int DEFAULT '0' COMMENT '物料种类数',
  `total_amount` decimal(10,2) DEFAULT '0.00' COMMENT '预估总金额',
  `status` char(1) DEFAULT '0' COMMENT '状态（0草稿 1待审核 2已审核 3已驳回）',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核意见',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(50) DEFAULT NULL COMMENT '创建人',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(50) DEFAULT NULL COMMENT '更新人',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0正常 1删除）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_bom_no` (`bom_no`),
  KEY `idx_production_order_id` (`production_order_id`),
  KEY `idx_status` (`status`),
  KEY `idx_create_time` (`create_time`)
) ENGINE=InnoDB AUTO_INCREMENT=123 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='BOM清单（物料需求）';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_bom_list`
--

/*!40000 ALTER TABLE `t_bom_list` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_bom_list` ENABLE KEYS */;

--
-- Table structure for table `t_bom_material`
--

DROP TABLE IF EXISTS `t_bom_material`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_bom_material` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `bom_no` varchar(50) NOT NULL COMMENT 'BOM编号（自动生成：BOM-YYYYMMDD-序号）',
  `production_order_id` bigint NOT NULL COMMENT '生产订单ID',
  `order_no` varchar(50) DEFAULT NULL COMMENT '生产订单号（冗余字段）',
  `cad_drawing_id` bigint DEFAULT NULL COMMENT 'CAD图纸ID',
  `drawing_no` varchar(50) DEFAULT NULL COMMENT 'CAD图纸编号（冗余字段）',
  `material_code` varchar(50) DEFAULT NULL COMMENT '物料编码',
  `material_name` varchar(200) NOT NULL COMMENT '物料名称',
  `material_spec` varchar(500) DEFAULT NULL COMMENT '物料规格/型号',
  `material_unit` varchar(20) DEFAULT NULL COMMENT '计量单位（个、米、kg等）',
  `material_quantity` decimal(10,2) DEFAULT NULL COMMENT '需求数量',
  `material_type` varchar(50) DEFAULT NULL COMMENT '物料类型（原材料、半成品、标准件等）',
  `parent_id` bigint DEFAULT '0' COMMENT '父级物料ID（用于多级BOM）',
  `level` int DEFAULT '1' COMMENT 'BOM层级（1一级、2二级、3三级等）',
  `sort_order` int DEFAULT '0' COMMENT '排序号',
  `status` tinyint DEFAULT '0' COMMENT '状态（0待审核、1已审核、2已驳回）',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核备注',
  `creator_id` bigint DEFAULT NULL COMMENT '创建人ID',
  `creator_name` varchar(50) DEFAULT NULL COMMENT '创建人姓名',
  `supplier` varchar(200) DEFAULT NULL COMMENT '建议供应商',
  `estimated_price` decimal(10,2) DEFAULT NULL COMMENT '预估单价',
  `estimated_amount` decimal(10,2) DEFAULT NULL COMMENT '预估金额',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `is_delete` tinyint DEFAULT '0' COMMENT '删除标志（0正常、1删除）',
  `delete_time` datetime DEFAULT NULL COMMENT '删除时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_bom_no` (`bom_no`),
  KEY `idx_production_order_id` (`production_order_id`),
  KEY `idx_cad_drawing_id` (`cad_drawing_id`),
  KEY `idx_order_no` (`order_no`),
  KEY `idx_material_code` (`material_code`),
  KEY `idx_parent_id` (`parent_id`),
  KEY `idx_status` (`status`),
  KEY `idx_create_time` (`create_time`)
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料BOM管理表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_bom_material`
--

/*!40000 ALTER TABLE `t_bom_material` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_bom_material` ENABLE KEYS */;

--
-- Table structure for table `t_cad_drawing`
--

DROP TABLE IF EXISTS `t_cad_drawing`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_cad_drawing` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `drawing_no` varchar(50) NOT NULL COMMENT '图纸编号（自动生成：DWG-YYYYMMDD-序号）',
  `production_order_id` bigint NOT NULL COMMENT '生产订单ID',
  `order_no` varchar(50) DEFAULT NULL COMMENT '生产订单号（冗余字段，便于查询）',
  `drawing_name` varchar(200) NOT NULL COMMENT '图纸名称',
  `drawing_type` varchar(50) DEFAULT NULL COMMENT '图纸类型（装配图、零件图、工艺图等）',
  `file_path` varchar(500) NOT NULL COMMENT '文件存储路径',
  `file_name` varchar(200) NOT NULL COMMENT '原始文件名',
  `file_size` bigint DEFAULT NULL COMMENT '文件大小（字节）',
  `file_extension` varchar(20) DEFAULT NULL COMMENT '文件扩展名（dwg、dxf、pdf等）',
  `version` int DEFAULT '1' COMMENT '版本号',
  `status` tinyint DEFAULT '0' COMMENT '状态（0待审核、1已审核、2已驳回）',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核备注',
  `uploader_id` bigint DEFAULT NULL COMMENT '上传人ID',
  `uploader_name` varchar(50) DEFAULT NULL COMMENT '上传人姓名',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `is_delete` tinyint DEFAULT '0' COMMENT '删除标志（0正常、1删除）',
  `delete_time` datetime DEFAULT NULL COMMENT '删除时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_drawing_no` (`drawing_no`),
  KEY `idx_production_order_id` (`production_order_id`),
  KEY `idx_order_no` (`order_no`),
  KEY `idx_status` (`status`),
  KEY `idx_create_time` (`create_time`)
) ENGINE=InnoDB AUTO_INCREMENT=10 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='CAD图纸管理表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_cad_drawing`
--

/*!40000 ALTER TABLE `t_cad_drawing` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_cad_drawing` ENABLE KEYS */;

--
-- Table structure for table `t_company`
--

DROP TABLE IF EXISTS `t_company`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_company` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT '主键',
  `company_name` varchar(120) NOT NULL COMMENT '公司名称',
  `company_address` varchar(255) NOT NULL COMMENT '公司地址',
  `company_contact` varchar(160) NOT NULL COMMENT '公司联系人',
  `contact_mobile` varchar(15) NOT NULL COMMENT '联系人手机号',
  `contact_birthday` varchar(18) DEFAULT NULL COMMENT '联系人生日',
  `contact_hobby` varchar(255) DEFAULT NULL COMMENT '联系人爱好',
  `company_email` varchar(120) DEFAULT NULL COMMENT '邮箱',
  `create_time` datetime NOT NULL COMMENT '创建时间',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `delete_time` datetime DEFAULT NULL COMMENT '删除时间',
  `is_delete` tinyint NOT NULL DEFAULT '0' COMMENT '是否删除  0未删除  1已删除',
  `company_type` int NOT NULL DEFAULT '1' COMMENT '企业类型',
  `invoice_company` varchar(100) DEFAULT NULL COMMENT '发票单位名称',
  `invoice_number` varchar(100) DEFAULT NULL COMMENT '开票税号',
  `invoice_bank` varchar(255) DEFAULT NULL COMMENT '开票开户银行',
  `invoice_bank_num` varchar(255) DEFAULT NULL COMMENT '银行账户',
  `invoice_mobile` varchar(255) DEFAULT NULL COMMENT '开票电话',
  `invoice_address` varchar(255) DEFAULT NULL COMMENT '开票地址',
  `receiving_person` varchar(255) DEFAULT NULL COMMENT '收货联系人',
  `receiving_mobile` varchar(255) DEFAULT NULL COMMENT '收货电话',
  `receiving_address` varchar(255) DEFAULT NULL COMMENT '收货地址',
  `financial_person` varchar(255) DEFAULT NULL COMMENT '财务联系人',
  `financial_mobile` varchar(255) DEFAULT NULL COMMENT '财务联系电话',
  `contact_tags` varchar(255) DEFAULT NULL COMMENT '联系人标签',
  `user_id` int DEFAULT NULL COMMENT '所属用户',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=114 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='企业表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_company`
--

/*!40000 ALTER TABLE `t_company` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_company` ENABLE KEYS */;

--
-- Table structure for table `t_company_reminder`
--

DROP TABLE IF EXISTS `t_company_reminder`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_company_reminder` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT '主键',
  `company_name` varchar(255) NOT NULL COMMENT '企业名称',
  `contact_person` varchar(255) NOT NULL COMMENT '联系人',
  `contact_phone` varchar(255) NOT NULL COMMENT '联系电话',
  `priority` tinyint NOT NULL DEFAULT '3' COMMENT '提醒优先级：1-紧急，2-重要，3-一般',
  `alert_content` varchar(255) NOT NULL COMMENT '提醒内容',
  `reminder_time` datetime NOT NULL COMMENT '提醒时间',
  `reminder_tags` varchar(255) DEFAULT NULL COMMENT '标签',
  `reminder_users` varchar(255) NOT NULL COMMENT '提醒人',
  `create_time` datetime NOT NULL COMMENT '创建时间',
  `update_time` datetime DEFAULT NULL COMMENT '修改时间',
  `is_over` tinyint DEFAULT '0' COMMENT '是否进行提现  0提醒  1不在提醒',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=15 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='重要企业提醒';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_company_reminder`
--

/*!40000 ALTER TABLE `t_company_reminder` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_company_reminder` ENABLE KEYS */;

--
-- Table structure for table `t_contract`
--

DROP TABLE IF EXISTS `t_contract`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_contract` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT '主键',
  `contract_no` varchar(50) DEFAULT NULL COMMENT '合同编号（HT-YYYYMMDD-序号）',
  `contract_amount` decimal(12,4) NOT NULL DEFAULT '0.0000' COMMENT '合同金额',
  `paid_amount` decimal(18,2) DEFAULT '0.00' COMMENT '已付金额',
  `unpaid_amount` decimal(18,2) DEFAULT NULL COMMENT '未付金额（自动计算：合同金额-已付金额）',
  `contract_date` datetime NOT NULL COMMENT '签约时间',
  `start_date` date DEFAULT NULL COMMENT '合同开始日期',
  `end_date` date DEFAULT NULL COMMENT '合同结束日期',
  `delivery_address` varchar(300) DEFAULT NULL COMMENT '交货地址',
  `delivery_date` date DEFAULT NULL COMMENT '预计交货日期',
  `follow_user_id` int DEFAULT NULL COMMENT '跟进员工ID',
  `follow_id` int DEFAULT '1' COMMENT '跟进ID',
  `create_time` datetime NOT NULL COMMENT '创建时间',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `delete_time` datetime DEFAULT NULL COMMENT '删除时间',
  `is_delete` tinyint DEFAULT '0' COMMENT '是否删除',
  `contract_path` varchar(255) DEFAULT NULL COMMENT '合同文件地址',
  `contact_name` varchar(50) DEFAULT NULL COMMENT '联系人',
  `contact_mobile` varchar(16) DEFAULT NULL COMMENT '联系人电话',
  `follow_title` varchar(255) DEFAULT NULL COMMENT '项目名称',
  `company_name` varchar(255) DEFAULT NULL COMMENT '客户公司名称',
  `status` int NOT NULL DEFAULT '0' COMMENT '合同状态：0待审核 1已生效 2已驳回 3失败签约',
  `review_remark` varchar(255) DEFAULT NULL COMMENT '审核意见/驳回原因',
  `remark` varchar(255) DEFAULT NULL COMMENT '备注',
  `contract_name` varchar(255) DEFAULT NULL COMMENT '合同名称',
  `customer_id` bigint DEFAULT NULL COMMENT '客户ID（关联客户表）',
  `customer_name` varchar(100) DEFAULT NULL COMMENT '客户名称（冗余字段，加速查询）',
  `is_locked` tinyint(1) DEFAULT '0' COMMENT '是否锁定（0=未锁定，1=已锁定）',
  `intent_id` bigint DEFAULT NULL COMMENT '关联意向单ID',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_contract_no` (`contract_no`),
  KEY `idx_customer_name` (`customer_name`),
  KEY `idx_customer_id` (`customer_id`),
  KEY `idx_end_date` (`end_date`)
) ENGINE=InnoDB AUTO_INCREMENT=122 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='合同表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_contract`
--

/*!40000 ALTER TABLE `t_contract` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_contract` ENABLE KEYS */;

--
-- Table structure for table `t_contract_file`
--

DROP TABLE IF EXISTS `t_contract_file`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_contract_file` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键',
  `file_path` varchar(255) NOT NULL COMMENT '文件路径',
  `file_name` varchar(255) NOT NULL COMMENT '文件名称',
  `contract_id` int NOT NULL COMMENT '合同ID',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=22 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_contract_file`
--

/*!40000 ALTER TABLE `t_contract_file` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_contract_file` ENABLE KEYS */;

--
-- Table structure for table `t_delivery_order`
--

DROP TABLE IF EXISTS `t_delivery_order`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_delivery_order` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '发货单ID',
  `delivery_no` varchar(32) NOT NULL COMMENT '发货单号（DO-YYYYMMDD-序号）',
  `contract_id` bigint DEFAULT NULL COMMENT '合同ID',
  `contract_no` varchar(64) DEFAULT NULL COMMENT '合同编号',
  `customer_id` bigint DEFAULT NULL COMMENT '客户ID',
  `customer_name` varchar(100) DEFAULT NULL COMMENT '客户名称',
  `warehouse_id` bigint NOT NULL COMMENT '发货仓库ID',
  `warehouse_name` varchar(100) DEFAULT NULL COMMENT '发货仓库名称',
  `delivery_type` char(1) DEFAULT '0' COMMENT '发货类型（0订单发货 1补货发货 2样品发货 3其他发货）',
  `delivery_date` date DEFAULT NULL COMMENT '计划发货日期',
  `actual_delivery_time` datetime DEFAULT NULL COMMENT '实际发货时间',
  `total_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '发货总数量',
  `total_variety` int DEFAULT '0' COMMENT '发货总种类数',
  `total_weight` decimal(12,3) DEFAULT NULL COMMENT '总重量（kg）',
  `total_volume` decimal(12,3) DEFAULT NULL COMMENT '总体积（m³）',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待审核 1审核通过 2待发货 3已发货 4运输中 5已签收 6部分签收 9已取消）',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(64) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核备注',
  `shipper_id` bigint DEFAULT NULL COMMENT '发货人ID',
  `shipper_name` varchar(64) DEFAULT NULL COMMENT '发货人姓名',
  `receiver_name` varchar(64) NOT NULL COMMENT '收货人姓名',
  `receiver_phone` varchar(20) NOT NULL COMMENT '收货人电话',
  `receiver_address` varchar(500) NOT NULL COMMENT '收货地址',
  `receiver_province` varchar(50) DEFAULT NULL COMMENT '省份',
  `receiver_city` varchar(50) DEFAULT NULL COMMENT '城市',
  `receiver_district` varchar(50) DEFAULT NULL COMMENT '区县',
  `logistics_company` varchar(100) DEFAULT NULL COMMENT '物流公司',
  `logistics_no` varchar(64) DEFAULT NULL COMMENT '物流单号',
  `logistics_cost` decimal(10,2) DEFAULT NULL COMMENT '物流费用',
  `expected_arrival_date` date DEFAULT NULL COMMENT '预计到货日期',
  `actual_arrival_time` datetime DEFAULT NULL COMMENT '实际到货时间',
  `sign_person_name` varchar(64) DEFAULT NULL COMMENT '签收人姓名',
  `sign_time` datetime DEFAULT NULL COMMENT '签收时间',
  `sign_remark` varchar(500) DEFAULT NULL COMMENT '签收备注',
  `cancel_reason` varchar(500) DEFAULT NULL COMMENT '取消原因',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0存在 2删除）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_delivery_no` (`delivery_no`),
  KEY `idx_contract_id` (`contract_id`),
  KEY `idx_customer_id` (`customer_id`),
  KEY `idx_warehouse_id` (`warehouse_id`),
  KEY `idx_status` (`status`),
  KEY `idx_delivery_date` (`delivery_date`),
  KEY `idx_logistics_no` (`logistics_no`)
) ENGINE=InnoDB AUTO_INCREMENT=1002 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='发货单主表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_delivery_order`
--

/*!40000 ALTER TABLE `t_delivery_order` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_delivery_order` ENABLE KEYS */;

--
-- Table structure for table `t_delivery_order_detail`
--

DROP TABLE IF EXISTS `t_delivery_order_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_delivery_order_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '明细ID',
  `delivery_order_id` bigint NOT NULL COMMENT '发货单ID',
  `delivery_no` varchar(32) DEFAULT NULL COMMENT '发货单号',
  `finished_goods_id` bigint DEFAULT NULL COMMENT '成品库存ID',
  `product_id` bigint DEFAULT NULL COMMENT '产品ID',
  `product_code` varchar(64) DEFAULT NULL COMMENT '产品编码',
  `product_name` varchar(200) NOT NULL COMMENT '产品名称',
  `specification` varchar(200) DEFAULT NULL COMMENT '规格型号',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `ordered_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '订单数量',
  `delivery_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '本次发货数量',
  `delivered_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '已发货数量',
  `remaining_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '剩余待发数量',
  `received_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '已签收数量',
  `batch_no` varchar(64) DEFAULT NULL COMMENT '批次号',
  `weight` decimal(10,3) DEFAULT NULL COMMENT '重量（kg）',
  `volume` decimal(10,3) DEFAULT NULL COMMENT '体积（m³）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_delivery_order_id` (`delivery_order_id`),
  KEY `idx_product_id` (`product_id`)
) ENGINE=InnoDB AUTO_INCREMENT=1002 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='发货单明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_delivery_order_detail`
--

/*!40000 ALTER TABLE `t_delivery_order_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_delivery_order_detail` ENABLE KEYS */;

--
-- Table structure for table `t_delivery_order_log`
--

DROP TABLE IF EXISTS `t_delivery_order_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_delivery_order_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `delivery_order_id` bigint NOT NULL COMMENT '发货单ID',
  `delivery_no` varchar(32) DEFAULT NULL COMMENT '发货单号',
  `operation_type` varchar(32) NOT NULL COMMENT '操作类型（CREATE/APPROVE/REJECT/SHIP/TRANSPORT/SIGN/CANCEL）',
  `operation_content` varchar(500) DEFAULT NULL COMMENT '操作内容',
  `old_status` char(1) DEFAULT NULL COMMENT '操作前状态',
  `new_status` char(1) DEFAULT NULL COMMENT '操作后状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(64) DEFAULT NULL COMMENT '操作人姓名',
  `operation_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_delivery_order_id` (`delivery_order_id`)
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='发货单操作日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_delivery_order_log`
--

/*!40000 ALTER TABLE `t_delivery_order_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_delivery_order_log` ENABLE KEYS */;

--
-- Table structure for table `t_finished_goods_inbound`
--

DROP TABLE IF EXISTS `t_finished_goods_inbound`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_finished_goods_inbound` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '成品入库单ID',
  `inbound_no` varchar(32) NOT NULL COMMENT '成品入库单号（FGI-YYYYMMDD-序号）',
  `production_order_id` bigint DEFAULT NULL COMMENT '生产订单ID',
  `production_order_no` varchar(32) DEFAULT NULL COMMENT '生产订单号',
  `contract_id` bigint DEFAULT NULL COMMENT '合同ID',
  `contract_no` varchar(64) DEFAULT NULL COMMENT '合同编号',
  `warehouse_id` bigint NOT NULL COMMENT '入库仓库ID（成品仓库）',
  `warehouse_name` varchar(100) DEFAULT NULL COMMENT '入库仓库名称',
  `customer_id` bigint DEFAULT NULL COMMENT '客户ID',
  `customer_name` varchar(100) DEFAULT NULL COMMENT '客户名称',
  `inbound_date` date DEFAULT NULL COMMENT '入库日期',
  `total_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '入库总数量',
  `total_variety` int DEFAULT '0' COMMENT '入库总种类数',
  `qualified_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '合格总数量',
  `unqualified_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '不合格总数量',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待质检 1质检中 2质检通过 3质检不通过 4已入库 9已取消）',
  `quality_inspector_id` bigint DEFAULT NULL COMMENT '质检员ID',
  `quality_inspector_name` varchar(64) DEFAULT NULL COMMENT '质检员姓名',
  `quality_check_time` datetime DEFAULT NULL COMMENT '质检时间',
  `quality_check_remark` varchar(500) DEFAULT NULL COMMENT '质检备注',
  `warehouse_keeper_id` bigint DEFAULT NULL COMMENT '入库员ID',
  `warehouse_keeper_name` varchar(64) DEFAULT NULL COMMENT '入库员姓名',
  `inbound_time` datetime DEFAULT NULL COMMENT '实际入库时间',
  `storage_location` varchar(100) DEFAULT NULL COMMENT '存放位置',
  `cancel_reason` varchar(500) DEFAULT NULL COMMENT '取消原因',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0存在 2删除）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_inbound_no` (`inbound_no`),
  KEY `idx_production_order_id` (`production_order_id`),
  KEY `idx_contract_id` (`contract_id`),
  KEY `idx_warehouse_id` (`warehouse_id`),
  KEY `idx_customer_id` (`customer_id`),
  KEY `idx_status` (`status`),
  KEY `idx_inbound_date` (`inbound_date`)
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='成品入库单主表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_finished_goods_inbound`
--

/*!40000 ALTER TABLE `t_finished_goods_inbound` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_finished_goods_inbound` ENABLE KEYS */;

--
-- Table structure for table `t_finished_goods_inbound_detail`
--

DROP TABLE IF EXISTS `t_finished_goods_inbound_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_finished_goods_inbound_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '明细ID',
  `inbound_id` bigint NOT NULL COMMENT '成品入库单ID',
  `inbound_no` varchar(32) DEFAULT NULL COMMENT '成品入库单号',
  `product_id` bigint DEFAULT NULL COMMENT '产品ID',
  `product_code` varchar(64) DEFAULT NULL COMMENT '产品编码',
  `product_name` varchar(200) NOT NULL COMMENT '产品名称',
  `specification` varchar(200) DEFAULT NULL COMMENT '规格型号',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `planned_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '计划入库数量',
  `actual_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '实际入库数量',
  `qualified_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '合格数量',
  `unqualified_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '不合格数量',
  `quality_status` char(1) DEFAULT '0' COMMENT '质检状态（0待质检 1合格 2不合格 3部分合格）',
  `quality_remark` varchar(500) DEFAULT NULL COMMENT '质检备注',
  `batch_no` varchar(64) DEFAULT NULL COMMENT '生产批次号',
  `storage_location` varchar(100) DEFAULT NULL COMMENT '存放位置',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_inbound_id` (`inbound_id`),
  KEY `idx_product_id` (`product_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='成品入库单明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_finished_goods_inbound_detail`
--

/*!40000 ALTER TABLE `t_finished_goods_inbound_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_finished_goods_inbound_detail` ENABLE KEYS */;

--
-- Table structure for table `t_finished_goods_inbound_log`
--

DROP TABLE IF EXISTS `t_finished_goods_inbound_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_finished_goods_inbound_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `inbound_id` bigint NOT NULL COMMENT '成品入库单ID',
  `inbound_no` varchar(32) DEFAULT NULL COMMENT '成品入库单号',
  `operation_type` varchar(32) NOT NULL COMMENT '操作类型（CREATE/QUALITY_CHECK/APPROVE/REJECT/INBOUND/CANCEL）',
  `operation_content` varchar(500) DEFAULT NULL COMMENT '操作内容',
  `old_status` char(1) DEFAULT NULL COMMENT '操作前状态',
  `new_status` char(1) DEFAULT NULL COMMENT '操作后状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(64) DEFAULT NULL COMMENT '操作人姓名',
  `operation_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_inbound_id` (`inbound_id`)
) ENGINE=InnoDB AUTO_INCREMENT=4 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='成品入库单操作日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_finished_goods_inbound_log`
--

/*!40000 ALTER TABLE `t_finished_goods_inbound_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_finished_goods_inbound_log` ENABLE KEYS */;

--
-- Table structure for table `t_finished_goods_stock`
--

DROP TABLE IF EXISTS `t_finished_goods_stock`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_finished_goods_stock` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '库存ID',
  `warehouse_id` bigint NOT NULL COMMENT '仓库ID',
  `product_id` bigint DEFAULT NULL COMMENT '产品ID',
  `product_code` varchar(64) DEFAULT NULL COMMENT '产品编码',
  `product_name` varchar(200) NOT NULL COMMENT '产品名称',
  `specification` varchar(200) DEFAULT NULL COMMENT '规格型号',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `quantity` decimal(12,2) DEFAULT '0.00' COMMENT '库存数量',
  `locked_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '锁定数量（已分配待发货）',
  `available_quantity` decimal(12,2) DEFAULT '0.00' COMMENT '可用数量',
  `last_inbound_time` datetime DEFAULT NULL COMMENT '最后入库时间',
  `last_outbound_time` datetime DEFAULT NULL COMMENT '最后出库时间',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_warehouse_product` (`warehouse_id`,`product_id`),
  KEY `idx_product_id` (`product_id`)
) ENGINE=InnoDB AUTO_INCREMENT=1003 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='成品库存表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_finished_goods_stock`
--

/*!40000 ALTER TABLE `t_finished_goods_stock` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_finished_goods_stock` ENABLE KEYS */;

--
-- Table structure for table `t_follow`
--

DROP TABLE IF EXISTS `t_follow`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_follow` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键',
  `company_id` int NOT NULL COMMENT '公司关联ID',
  `contact_name` varchar(30) NOT NULL COMMENT '联系人',
  `contact_mobile` varchar(18) NOT NULL COMMENT '联系电话',
  `follow_status` int NOT NULL COMMENT '跟进状态',
  `up_follow_time` datetime NOT NULL COMMENT '上次跟进时间',
  `user_id` int NOT NULL COMMENT '跟进员工',
  `create_time` datetime NOT NULL COMMENT '创建时间',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `delete_time` datetime DEFAULT NULL COMMENT '删除时间',
  `is_delete` tinyint DEFAULT '0' COMMENT '是否删除',
  `title` varchar(20) NOT NULL COMMENT '跟进标题',
  `contact_amount` decimal(10,2) DEFAULT NULL COMMENT '初步报价',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=122 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='跟进记录';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_follow`
--

/*!40000 ALTER TABLE `t_follow` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_follow` ENABLE KEYS */;

--
-- Table structure for table `t_follow_amount_history`
--

DROP TABLE IF EXISTS `t_follow_amount_history`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_follow_amount_history` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键',
  `follow_id` bigint NOT NULL COMMENT '跟进记录ID',
  `old_amount` decimal(10,2) DEFAULT NULL COMMENT '原报价',
  `new_amount` decimal(10,2) DEFAULT NULL COMMENT '新报价',
  `change_reason` varchar(255) DEFAULT NULL COMMENT '修改原因',
  `user_id` int NOT NULL COMMENT '修改人ID',
  `create_time` datetime NOT NULL COMMENT '修改时间',
  PRIMARY KEY (`id`),
  KEY `idx_follow_id` (`follow_id`)
) ENGINE=InnoDB AUTO_INCREMENT=11 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='跟进报价修改历史表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_follow_amount_history`
--

/*!40000 ALTER TABLE `t_follow_amount_history` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_follow_amount_history` ENABLE KEYS */;

--
-- Table structure for table `t_follow_content`
--

DROP TABLE IF EXISTS `t_follow_content`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_follow_content` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键',
  `follow_id` bigint NOT NULL COMMENT '跟进记录关联ID',
  `follow_desc` varchar(255) DEFAULT NULL COMMENT '跟进描述',
  `user_id` int NOT NULL COMMENT '跟进人',
  `create_time` datetime NOT NULL COMMENT '创建时间',
  `next_follow_time` datetime DEFAULT NULL COMMENT '下次跟进时间',
  `next_follow_desc` varchar(255) DEFAULT NULL COMMENT '下次跟进描述',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=132 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='跟进记录描述表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_follow_content`
--

/*!40000 ALTER TABLE `t_follow_content` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_follow_content` ENABLE KEYS */;

--
-- Table structure for table `t_follow_image`
--

DROP TABLE IF EXISTS `t_follow_image`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_follow_image` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键',
  `follow_content_id` bigint NOT NULL COMMENT '跟进记录描述关联ID',
  `image_path` varchar(255) NOT NULL COMMENT '图片地址',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=65 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='跟进记录描述图片表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_follow_image`
--

/*!40000 ALTER TABLE `t_follow_image` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_follow_image` ENABLE KEYS */;

--
-- Table structure for table `t_follow_reminder`
--

DROP TABLE IF EXISTS `t_follow_reminder`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_follow_reminder` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键',
  `follow_id` bigint NOT NULL COMMENT '跟进ID',
  `reminder_time` datetime DEFAULT NULL COMMENT '提醒时间',
  `reminder_desc` varchar(255) DEFAULT NULL COMMENT '提醒内容',
  `follow_user` bigint DEFAULT NULL COMMENT '跟进人',
  `follow_name` varchar(255) DEFAULT NULL COMMENT '跟进人姓名',
  `reminder_status` varchar(20) DEFAULT NULL COMMENT '跟进状态  pending  跟进  overdue 超时',
  `time_status` varchar(20) DEFAULT NULL COMMENT '时间紧急状态  normal 正常  upcoming 临近  overdue 超时  future 未来',
  `is_over` tinyint(1) DEFAULT '0' COMMENT '是否完成  0未完成  1已完成',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=16 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='跟进提醒任务';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_follow_reminder`
--

/*!40000 ALTER TABLE `t_follow_reminder` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_follow_reminder` ENABLE KEYS */;

--
-- Table structure for table `t_follow_status`
--

DROP TABLE IF EXISTS `t_follow_status`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_follow_status` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT '主键',
  `status_name` varchar(30) NOT NULL COMMENT '状态名称',
  `status_color` varchar(20) NOT NULL COMMENT '状态颜色',
  `status_bg` varchar(255) DEFAULT NULL COMMENT '背景颜色',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=10 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='跟进状态配置';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_follow_status`
--

/*!40000 ALTER TABLE `t_follow_status` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_follow_status` ENABLE KEYS */;

--
-- Table structure for table `t_follow_user`
--

DROP TABLE IF EXISTS `t_follow_user`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_follow_user` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键',
  `follow_id` bigint NOT NULL COMMENT '跟进ID',
  `user_id` bigint NOT NULL COMMENT '用户ID',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=47 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_follow_user`
--

/*!40000 ALTER TABLE `t_follow_user` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_follow_user` ENABLE KEYS */;

--
-- Table structure for table `t_follow_voice`
--

DROP TABLE IF EXISTS `t_follow_voice`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_follow_voice` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键',
  `follow_content_id` bigint NOT NULL COMMENT '跟进记录描述关联ID',
  `voice_path` varchar(255) NOT NULL COMMENT '语音地址',
  `voice_duration` int NOT NULL DEFAULT '0' COMMENT '语音时长',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=42 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='跟进记录语音表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_follow_voice`
--

/*!40000 ALTER TABLE `t_follow_voice` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_follow_voice` ENABLE KEYS */;

--
-- Table structure for table `t_inbound_order`
--

DROP TABLE IF EXISTS `t_inbound_order`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_inbound_order` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '入库单ID',
  `inbound_no` varchar(50) NOT NULL COMMENT '入库单号（格式：IB-YYYYMMDD-序号）',
  `pickup_order_id` bigint DEFAULT NULL COMMENT '取货单ID',
  `pickup_order_no` varchar(50) DEFAULT NULL COMMENT '取货单号',
  `purchase_order_id` bigint DEFAULT NULL COMMENT '采购订单ID',
  `purchase_order_no` varchar(50) DEFAULT NULL COMMENT '采购订单号',
  `supplier_id` bigint DEFAULT NULL COMMENT '供应商ID',
  `supplier_name` varchar(255) DEFAULT NULL COMMENT '供应商名称',
  `warehouse_id` bigint NOT NULL COMMENT '入库仓库ID',
  `warehouse_name` varchar(255) DEFAULT NULL COMMENT '入库仓库名称',
  `inbound_type` char(1) DEFAULT '0' COMMENT '入库类型（0采购入库 1退货入库 2调拨入库 3盘盈入库 4其他入库）',
  `inbound_date` date DEFAULT NULL COMMENT '入库日期',
  `total_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '入库总数量',
  `total_variety` int DEFAULT '0' COMMENT '入库总种类数',
  `qualified_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '合格总数量',
  `unqualified_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '不合格总数量',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待质检 1质检中 2质检完成 3部分入库 4全部入库 5已完成 9已取消）',
  `quality_inspector_id` bigint DEFAULT NULL COMMENT '质检员ID',
  `quality_inspector_name` varchar(100) DEFAULT NULL COMMENT '质检员姓名',
  `quality_check_time` datetime DEFAULT NULL COMMENT '质检时间',
  `quality_check_remark` varchar(500) DEFAULT NULL COMMENT '质检备注',
  `warehouse_keeper_id` bigint DEFAULT NULL COMMENT '入库员ID',
  `warehouse_keeper_name` varchar(100) DEFAULT NULL COMMENT '入库员姓名',
  `inbound_time` datetime DEFAULT NULL COMMENT '入库时间',
  `storage_location` varchar(200) DEFAULT NULL COMMENT '存放位置',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `cancel_reason` varchar(500) DEFAULT NULL COMMENT '取消原因',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0代表存在 2代表删除）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_inbound_no` (`inbound_no`),
  KEY `idx_pickup_order_id` (`pickup_order_id`),
  KEY `idx_warehouse_id` (`warehouse_id`),
  KEY `idx_status` (`status`),
  KEY `idx_inbound_date` (`inbound_date`)
) ENGINE=InnoDB AUTO_INCREMENT=8 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='入库单主表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_inbound_order`
--

/*!40000 ALTER TABLE `t_inbound_order` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_inbound_order` ENABLE KEYS */;

--
-- Table structure for table `t_inbound_order_detail`
--

DROP TABLE IF EXISTS `t_inbound_order_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_inbound_order_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '明细ID',
  `inbound_order_id` bigint NOT NULL COMMENT '入库单ID',
  `pickup_order_detail_id` bigint DEFAULT NULL COMMENT '取货单明细ID',
  `material_id` bigint DEFAULT NULL COMMENT '物料ID',
  `material_name` varchar(255) NOT NULL COMMENT '物料名称',
  `specification` varchar(255) DEFAULT NULL COMMENT '规格型号',
  `material_length` varchar(100) DEFAULT NULL COMMENT '长度',
  `material_type` varchar(100) DEFAULT NULL COMMENT '材质',
  `unit` varchar(50) DEFAULT NULL COMMENT '单位',
  `inbound_quantity` decimal(18,2) NOT NULL COMMENT '入库数量',
  `quality_status` char(1) DEFAULT '0' COMMENT '质检状态（0待检 1合格 2不合格）',
  `qualified_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '合格数量',
  `unqualified_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '不合格数量',
  `unqualified_reason` varchar(500) DEFAULT NULL COMMENT '不合格原因',
  `storage_location` varchar(200) DEFAULT NULL COMMENT '存放位置',
  `batch_no` varchar(100) DEFAULT NULL COMMENT '批次号',
  `production_date` date DEFAULT NULL COMMENT '生产日期',
  `expire_date` date DEFAULT NULL COMMENT '过期日期',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_inbound_order_id` (`inbound_order_id`),
  KEY `idx_material_id` (`material_id`)
) ENGINE=InnoDB AUTO_INCREMENT=42 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='入库单明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_inbound_order_detail`
--

/*!40000 ALTER TABLE `t_inbound_order_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_inbound_order_detail` ENABLE KEYS */;

--
-- Table structure for table `t_inbound_order_log`
--

DROP TABLE IF EXISTS `t_inbound_order_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_inbound_order_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `inbound_order_id` bigint NOT NULL COMMENT '入库单ID',
  `inbound_order_no` varchar(50) DEFAULT NULL COMMENT '入库单号',
  `operation_type` varchar(50) DEFAULT NULL COMMENT '操作类型',
  `operation_time` datetime DEFAULT NULL COMMENT '操作时间',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(100) DEFAULT NULL COMMENT '操作人姓名',
  `old_status` char(1) DEFAULT NULL COMMENT '原状态',
  `new_status` char(1) DEFAULT NULL COMMENT '新状态',
  `operation_remark` varchar(500) DEFAULT NULL COMMENT '操作备注',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  PRIMARY KEY (`id`),
  KEY `idx_inbound_order_id` (`inbound_order_id`)
) ENGINE=InnoDB AUTO_INCREMENT=5 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='入库单操作日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_inbound_order_log`
--

/*!40000 ALTER TABLE `t_inbound_order_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_inbound_order_log` ENABLE KEYS */;

--
-- Table structure for table `t_logistics_tracking`
--

DROP TABLE IF EXISTS `t_logistics_tracking`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_logistics_tracking` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '跟踪记录ID',
  `delivery_order_id` bigint NOT NULL COMMENT '发货单ID',
  `delivery_no` varchar(32) DEFAULT NULL COMMENT '发货单号',
  `logistics_no` varchar(64) DEFAULT NULL COMMENT '物流单号',
  `tracking_status` varchar(32) DEFAULT NULL COMMENT '物流状态',
  `tracking_location` varchar(200) DEFAULT NULL COMMENT '当前位置',
  `tracking_detail` varchar(500) DEFAULT NULL COMMENT '跟踪详情',
  `tracking_time` datetime DEFAULT NULL COMMENT '跟踪时间',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  PRIMARY KEY (`id`),
  KEY `idx_delivery_order_id` (`delivery_order_id`),
  KEY `idx_logistics_no` (`logistics_no`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物流跟踪表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_logistics_tracking`
--

/*!40000 ALTER TABLE `t_logistics_tracking` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_logistics_tracking` ENABLE KEYS */;

--
-- Table structure for table `t_material`
--

DROP TABLE IF EXISTS `t_material`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_material` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '物料ID',
  `material_code` varchar(100) NOT NULL COMMENT '物料编码（唯一）',
  `material_name` varchar(200) NOT NULL COMMENT '物料名称',
  `category_id` bigint DEFAULT NULL COMMENT '物料分类ID',
  `category_name` varchar(100) DEFAULT NULL COMMENT '分类名称（冗余字段）',
  `specification` varchar(255) DEFAULT NULL COMMENT '规格型号',
  `length` varchar(100) DEFAULT NULL COMMENT '长度（如：6m、12m、定尺、非定尺）',
  `material_type` varchar(100) DEFAULT NULL COMMENT '材质（如：Q235、304不锈钢）',
  `unit` varchar(20) DEFAULT NULL COMMENT '基本单位（吨、米、个、支等）',
  `barcode` varchar(100) DEFAULT NULL COMMENT '条形码',
  `alias` varchar(500) DEFAULT NULL COMMENT '别名（多个别名逗号分隔）',
  `min_stock` decimal(10,2) DEFAULT '0.00' COMMENT '最低库存预警值',
  `max_stock` decimal(10,2) DEFAULT '0.00' COMMENT '最高库存预警值',
  `status` char(1) DEFAULT '0' COMMENT '状态（0正常 1停用）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_material_code` (`material_code`),
  UNIQUE KEY `uk_material_unique` (`material_name`,`specification`,`length`,`material_type`),
  KEY `idx_category_id` (`category_id`),
  KEY `idx_material_name` (`material_name`),
  KEY `idx_status` (`status`)
) ENGINE=InnoDB AUTO_INCREMENT=1073 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料主数据表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_material`
--

/*!40000 ALTER TABLE `t_material` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_material` ENABLE KEYS */;

--
-- Table structure for table `t_material_category`
--

DROP TABLE IF EXISTS `t_material_category`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_material_category` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '分类ID',
  `category_code` varchar(50) NOT NULL COMMENT '分类编码',
  `category_name` varchar(100) NOT NULL COMMENT '分类名称',
  `parent_id` bigint DEFAULT '0' COMMENT '父级分类ID（0表示顶级）',
  `ancestors` varchar(500) DEFAULT '' COMMENT '祖级列表（逗号分隔的ID路径）',
  `sort_order` int DEFAULT '0' COMMENT '显示排序',
  `status` char(1) DEFAULT '0' COMMENT '状态（0正常 1停用）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_category_code` (`category_code`),
  KEY `idx_parent_id` (`parent_id`),
  KEY `idx_status` (`status`)
) ENGINE=InnoDB AUTO_INCREMENT=109 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料分类表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_material_category`
--

/*!40000 ALTER TABLE `t_material_category` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_material_category` ENABLE KEYS */;

--
-- Table structure for table `t_material_requisition`
--

DROP TABLE IF EXISTS `t_material_requisition`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_material_requisition` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '领料单ID',
  `requisition_no` varchar(50) NOT NULL COMMENT '领料单号（MR-YYYYMMDD-序号）',
  `production_order_id` bigint DEFAULT NULL COMMENT '生产订单ID',
  `production_order_no` varchar(50) DEFAULT NULL COMMENT '生产订单号（冗余字段）',
  `warehouse_id` bigint DEFAULT NULL COMMENT '仓库ID（申请时可空，审核时指定）',
  `warehouse_name` varchar(100) DEFAULT NULL COMMENT '仓库名称（冗余字段）',
  `bom_no` varchar(50) DEFAULT NULL COMMENT 'BOM编号（关联物料BOM）',
  `applicant_id` bigint DEFAULT NULL COMMENT '申请人ID',
  `applicant_name` varchar(50) DEFAULT NULL COMMENT '申请人姓名',
  `application_date` datetime DEFAULT NULL COMMENT '申请日期',
  `department` varchar(100) DEFAULT NULL COMMENT '申请部门',
  `purpose` varchar(500) DEFAULT NULL COMMENT '领料用途',
  `total_items` int DEFAULT '0' COMMENT '物料种类数',
  `total_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '总数量（累计）',
  `requisition_date` datetime DEFAULT NULL COMMENT '计划领料日期',
  `actual_requisition_date` datetime DEFAULT NULL COMMENT '实际领料日期',
  `status` char(1) DEFAULT '1' COMMENT '状态：1已审核可领料/2已领取/3已取消/5待采购到货/9已驳回（注意：取消"0待审核"语义后，新建单直接进 1 或 5）',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核备注',
  `picker_id` bigint DEFAULT NULL COMMENT '领料人ID',
  `picker_name` varchar(50) DEFAULT NULL COMMENT '领料人姓名',
  `pick_time` datetime DEFAULT NULL COMMENT '领料时间',
  `is_return` char(1) DEFAULT '0' COMMENT '是否退料（0否 1是）',
  `return_remark` varchar(500) DEFAULT NULL COMMENT '退料备注',
  `linked_purchase_request_id` bigint DEFAULT NULL COMMENT '关联采购申请单ID（审核时缺料自动生成）',
  `pending_material_count` int DEFAULT '0' COMMENT '待采购到货的物料行数',
  `source_bom_detail_ids` varchar(2048) DEFAULT NULL COMMENT '来源构件ID列表（,1,2,3, 格式）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0正常 1删除）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_requisition_no` (`requisition_no`),
  KEY `idx_production_order_id` (`production_order_id`),
  KEY `idx_warehouse_id` (`warehouse_id`),
  KEY `idx_status` (`status`),
  KEY `idx_application_date` (`application_date`),
  KEY `idx_create_time` (`create_time`),
  KEY `idx_linked_pr_id` (`linked_purchase_request_id`)
) ENGINE=InnoDB AUTO_INCREMENT=1021 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料领料单主表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_material_requisition`
--

/*!40000 ALTER TABLE `t_material_requisition` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_material_requisition` ENABLE KEYS */;

--
-- Table structure for table `t_material_requisition_detail`
--

DROP TABLE IF EXISTS `t_material_requisition_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_material_requisition_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '明细ID',
  `requisition_id` bigint NOT NULL COMMENT '领料单ID',
  `product_id` bigint DEFAULT NULL COMMENT '产品ID（关联产品主数据）',
  `product_name` varchar(200) DEFAULT NULL COMMENT '产品名称（冗余字段）',
  `specification` varchar(200) DEFAULT NULL COMMENT '规格型号',
  `length` varchar(100) DEFAULT NULL COMMENT '长度',
  `material` varchar(100) DEFAULT NULL COMMENT '材质',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `required_quantity` decimal(10,2) NOT NULL COMMENT '需求数量',
  `actual_quantity` decimal(10,2) DEFAULT NULL COMMENT '实际领料数量',
  `current_stock` decimal(10,2) DEFAULT NULL COMMENT '当前库存（快照）',
  `stock_sufficient` char(1) DEFAULT NULL COMMENT '库存是否充足（0否 1是）',
  `shortage_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '审核时缺口数量（需要采购补足）',
  `partial_deducted_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '审核通过时已扣减的库存数量',
  `bom_material_id` bigint DEFAULT NULL COMMENT '关联BOM物料ID',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `material_id` bigint DEFAULT NULL COMMENT '物料ID',
  `unit_weight` decimal(10,4) DEFAULT NULL COMMENT '单重(kg)',
  `total_weight` decimal(10,4) DEFAULT NULL COMMENT '总重(kg)',
  PRIMARY KEY (`id`),
  KEY `idx_requisition_id` (`requisition_id`),
  KEY `idx_product_id` (`product_id`),
  KEY `idx_material_id` (`material_id`)
) ENGINE=InnoDB AUTO_INCREMENT=1265 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料领料单明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_material_requisition_detail`
--

/*!40000 ALTER TABLE `t_material_requisition_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_material_requisition_detail` ENABLE KEYS */;

--
-- Table structure for table `t_material_requisition_shortage`
--

DROP TABLE IF EXISTS `t_material_requisition_shortage`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_material_requisition_shortage` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `requisition_id` bigint NOT NULL COMMENT '提料单ID（t_material_requisition.id）',
  `requisition_no` varchar(64) DEFAULT NULL COMMENT '提料单号（冗余加速查询）',
  `requisition_detail_id` bigint NOT NULL COMMENT '提料单明细ID（t_material_requisition_detail.id）',
  `material_id` bigint DEFAULT NULL COMMENT '物料主数据ID',
  `material_name` varchar(200) DEFAULT NULL COMMENT '物料名称',
  `specification` varchar(200) DEFAULT NULL COMMENT '规格',
  `length` varchar(50) DEFAULT NULL COMMENT '长度',
  `material_type` varchar(100) DEFAULT NULL COMMENT '材质',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `warehouse_id` bigint DEFAULT NULL COMMENT '领料仓库ID',
  `warehouse_name` varchar(100) DEFAULT NULL COMMENT '领料仓库名称',
  `production_order_id` bigint DEFAULT NULL COMMENT '生产订单ID',
  `production_order_no` varchar(64) DEFAULT NULL COMMENT '生产订单号',
  `bom_no` varchar(64) DEFAULT NULL COMMENT 'BOM编号',
  `required_quantity` decimal(18,4) DEFAULT NULL COMMENT '需求数量',
  `current_stock` decimal(18,4) DEFAULT NULL COMMENT '缺料发生时可用库存',
  `shortage_quantity` decimal(18,4) NOT NULL COMMENT '缺口数量（正值）',
  `resolved_quantity` decimal(18,4) DEFAULT '0.0000' COMMENT '已通过采购到货回补的累计数量',
  `transfer_available_quantity` decimal(18,4) DEFAULT '0.0000' COMMENT '缺料发生时其他仓库可用库存总和（快照，含可调拨判断依据）',
  `transfer_detail` varchar(1000) DEFAULT NULL COMMENT '其他仓库库存明细 JSON，格式：[{"warehouseId":1,"warehouseName":"A仓","qty":15}]',
  `status` char(1) NOT NULL DEFAULT '0' COMMENT '缺料状态',
  `purchase_request_id` bigint DEFAULT NULL COMMENT '关联采购申请单ID（合并后回写）',
  `purchase_request_detail_id` bigint DEFAULT NULL COMMENT '关联采购申请明细ID',
  `purchase_order_id` bigint DEFAULT NULL COMMENT '关联采购订单ID（可选）',
  `hold_reason` varchar(500) DEFAULT NULL COMMENT '挂起/驳回原因（采购员填写）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0正常 2删除）',
  `create_by` varchar(64) DEFAULT NULL COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT NULL COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_requisition_id` (`requisition_id`),
  KEY `idx_requisition_detail_id` (`requisition_detail_id`),
  KEY `idx_material_id` (`material_id`),
  KEY `idx_warehouse_id` (`warehouse_id`),
  KEY `idx_status` (`status`),
  KEY `idx_purchase_request_id` (`purchase_request_id`),
  KEY `idx_purchase_request_detail_id` (`purchase_request_detail_id`)
) ENGINE=InnoDB AUTO_INCREMENT=163 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='提料单缺料池：一条=一次缺料事件，供采购员合并建单';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_material_requisition_shortage`
--

/*!40000 ALTER TABLE `t_material_requisition_shortage` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_material_requisition_shortage` ENABLE KEYS */;

--
-- Table structure for table `t_material_stock`
--

DROP TABLE IF EXISTS `t_material_stock`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_material_stock` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '库存ID',
  `warehouse_id` bigint NOT NULL COMMENT '仓库ID',
  `material_id` bigint NOT NULL COMMENT '物料ID',
  `quantity` decimal(10,2) DEFAULT '0.00' COMMENT '库存数量',
  `locked_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '锁定数量（已分配未出库）',
  `available_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '可用数量',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `last_inbound_time` datetime DEFAULT NULL COMMENT '最后入库时间',
  `last_outbound_time` datetime DEFAULT NULL COMMENT '最后出库时间',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_warehouse_material` (`warehouse_id`,`material_id`),
  KEY `idx_material_id` (`material_id`),
  KEY `idx_quantity` (`quantity`)
) ENGINE=InnoDB AUTO_INCREMENT=1068 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料库存表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_material_stock`
--

/*!40000 ALTER TABLE `t_material_stock` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_material_stock` ENABLE KEYS */;

--
-- Table structure for table `t_material_stock_log`
--

DROP TABLE IF EXISTS `t_material_stock_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_material_stock_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `warehouse_id` bigint NOT NULL COMMENT '仓库ID',
  `material_id` bigint NOT NULL COMMENT '物料ID',
  `change_type` varchar(20) NOT NULL COMMENT '变动类型：INBOUND入库/OUTBOUND出库/ADJUST调整',
  `change_qty` decimal(10,2) NOT NULL COMMENT '变动数量（正数增，负数减）',
  `before_qty` decimal(10,2) DEFAULT NULL COMMENT '变动前库存',
  `after_qty` decimal(10,2) DEFAULT NULL COMMENT '变动后库存',
  `ref_type` varchar(50) DEFAULT NULL COMMENT '业务来源类型：MATERIAL_REQUISITION/PURCHASE_ORDER/MANUAL_ADJUST',
  `ref_id` bigint DEFAULT NULL COMMENT '业务来源ID',
  `ref_no` varchar(50) DEFAULT NULL COMMENT '业务单号（冗余便于查询）',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(50) DEFAULT NULL COMMENT '操作人姓名',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  PRIMARY KEY (`id`),
  KEY `idx_warehouse_material` (`warehouse_id`,`material_id`),
  KEY `idx_ref` (`ref_type`,`ref_id`),
  KEY `idx_create_time` (`create_time`)
) ENGINE=InnoDB AUTO_INCREMENT=58 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料库存变动日志表（Task4）';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_material_stock_log`
--

/*!40000 ALTER TABLE `t_material_stock_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_material_stock_log` ENABLE KEYS */;

--
-- Table structure for table `t_material_supplier`
--

DROP TABLE IF EXISTS `t_material_supplier`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_material_supplier` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `material_id` bigint NOT NULL COMMENT '物料ID',
  `material_code` varchar(64) DEFAULT NULL COMMENT '物料编码（冗余）',
  `material_name` varchar(255) DEFAULT NULL COMMENT '物料名称（冗余）',
  `supplier_id` bigint NOT NULL COMMENT '供应商ID',
  `supplier_code` varchar(64) DEFAULT NULL COMMENT '供应商编码（冗余）',
  `supplier_name` varchar(255) DEFAULT NULL COMMENT '供应商名称（冗余）',
  `purchase_price` decimal(18,4) DEFAULT NULL COMMENT '采购单价',
  `min_purchase_qty` decimal(18,4) DEFAULT NULL COMMENT '最小采购量',
  `price_unit` varchar(32) DEFAULT NULL COMMENT '价格单位',
  `lead_time` int DEFAULT '7' COMMENT '交货周期(天)',
  `is_preferred` char(1) DEFAULT '0' COMMENT '是否首选供应商（0否 1是）',
  `priority_level` int DEFAULT '5' COMMENT '优先级（1-10，数字越小优先级越高）',
  `quality_score` decimal(5,2) DEFAULT NULL COMMENT '质量评分（1-100）',
  `service_score` decimal(5,2) DEFAULT NULL COMMENT '服务评分（1-100）',
  `price_score` decimal(5,2) DEFAULT NULL COMMENT '价格评分（1-100）',
  `comprehensive_score` decimal(5,2) DEFAULT NULL COMMENT '综合评分（加权计算）',
  `last_purchase_date` datetime DEFAULT NULL COMMENT '最近采购日期',
  `last_purchase_price` decimal(18,4) DEFAULT NULL COMMENT '最近采购单价',
  `total_purchase_amount` decimal(18,4) DEFAULT '0.0000' COMMENT '累计采购金额',
  `total_purchase_qty` decimal(18,4) DEFAULT '0.0000' COMMENT '累计采购数量',
  `effective_start_date` date DEFAULT NULL COMMENT '价格生效开始日期',
  `effective_end_date` date DEFAULT NULL COMMENT '价格生效结束日期',
  `status` char(1) DEFAULT '0' COMMENT '状态（0正常 1停用）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0存在 2删除）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_material_supplier` (`material_id`,`supplier_id`),
  KEY `idx_material_id` (`material_id`),
  KEY `idx_supplier_id` (`supplier_id`),
  KEY `idx_is_preferred` (`is_preferred`),
  KEY `idx_priority_level` (`priority_level`)
) ENGINE=InnoDB AUTO_INCREMENT=1048 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料-供应商关联表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_material_supplier`
--

/*!40000 ALTER TABLE `t_material_supplier` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_material_supplier` ENABLE KEYS */;

--
-- Table structure for table `t_material_supplier_price_history`
--

DROP TABLE IF EXISTS `t_material_supplier_price_history`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_material_supplier_price_history` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `material_supplier_id` bigint NOT NULL COMMENT '物料供应商关联ID',
  `material_id` bigint NOT NULL COMMENT '物料ID',
  `supplier_id` bigint NOT NULL COMMENT '供应商ID',
  `old_price` decimal(18,4) DEFAULT NULL COMMENT '原价格',
  `new_price` decimal(18,4) DEFAULT NULL COMMENT '新价格',
  `price_change_rate` decimal(10,4) DEFAULT NULL COMMENT '价格变动率（百分比）',
  `change_reason` varchar(500) DEFAULT NULL COMMENT '变动原因',
  `effective_date` date DEFAULT NULL COMMENT '生效日期',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  PRIMARY KEY (`id`),
  KEY `idx_material_supplier_id` (`material_supplier_id`),
  KEY `idx_material_id` (`material_id`),
  KEY `idx_supplier_id` (`supplier_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料-供应商价格历史表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_material_supplier_price_history`
--

/*!40000 ALTER TABLE `t_material_supplier_price_history` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_material_supplier_price_history` ENABLE KEYS */;

--
-- Table structure for table `t_material_type`
--

DROP TABLE IF EXISTS `t_material_type`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_material_type` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT '主键',
  `material_type_name` varchar(255) NOT NULL COMMENT '物料分类名称',
  `material_type_code` varchar(255) NOT NULL COMMENT '物料分类编码',
  `material_type_full_name` varchar(255) DEFAULT NULL COMMENT '物料分类全名',
  `is_enable` tinyint(1) NOT NULL DEFAULT '1' COMMENT '是否启用',
  `parentId` int DEFAULT '0' COMMENT '上级ID',
  `create_time` datetime NOT NULL COMMENT '创建时间',
  `create_by` bigint NOT NULL COMMENT '创建人',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `update_by` bigint DEFAULT NULL COMMENT '更新人',
  `is_delete` tinyint(1) DEFAULT '0' COMMENT '是否删除',
  `delete_time` datetime DEFAULT NULL COMMENT '删除时间',
  `delete_by` bigint DEFAULT NULL COMMENT '删除人',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料分类表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_material_type`
--

/*!40000 ALTER TABLE `t_material_type` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_material_type` ENABLE KEYS */;

--
-- Table structure for table `t_outbound_order`
--

DROP TABLE IF EXISTS `t_outbound_order`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_outbound_order` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '出库单ID',
  `outbound_no` varchar(50) NOT NULL COMMENT '出库单号（格式：OB-YYYYMMDD-序号）',
  `inbound_order_id` bigint DEFAULT NULL COMMENT '关联入库单ID（如果是退货出库）',
  `warehouse_id` bigint NOT NULL COMMENT '出库仓库ID',
  `warehouse_name` varchar(100) DEFAULT NULL COMMENT '出库仓库名称',
  `outbound_type` char(1) DEFAULT '0' COMMENT '出库类型（0销售出库 1生产领料 2调拨出库 3报损出库 4其他出库）',
  `customer_id` bigint DEFAULT NULL COMMENT '客户ID（销售出库时必填）',
  `customer_name` varchar(100) DEFAULT NULL COMMENT '客户名称',
  `production_order_id` bigint DEFAULT NULL COMMENT '生产订单ID（生产领料时必填）',
  `production_order_no` varchar(50) DEFAULT NULL COMMENT '生产订单号',
  `target_warehouse_id` bigint DEFAULT NULL COMMENT '目标仓库ID（调拨出库时必填）',
  `target_warehouse_name` varchar(100) DEFAULT NULL COMMENT '目标仓库名称',
  `outbound_date` date DEFAULT NULL COMMENT '出库日期',
  `expected_date` date DEFAULT NULL COMMENT '预计出库日期',
  `actual_outbound_time` datetime DEFAULT NULL COMMENT '实际出库时间',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待审核 1审核通过 2待出库 3部分出库 4已出库 5已完成 9已取消）',
  `material_types` int DEFAULT '0' COMMENT '物料种类数',
  `total_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '出库总数量',
  `outbound_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '已出库数量',
  `remaining_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '剩余待出库数量',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(100) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核备注',
  `outbound_person_id` bigint DEFAULT NULL COMMENT '出库人ID',
  `outbound_person_name` varchar(100) DEFAULT NULL COMMENT '出库人姓名',
  `receiver_name` varchar(100) DEFAULT NULL COMMENT '收货人姓名',
  `receiver_phone` varchar(20) DEFAULT NULL COMMENT '收货人电话',
  `receiver_address` varchar(500) DEFAULT NULL COMMENT '收货地址',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0存在 2删除）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_outbound_no` (`outbound_no`),
  KEY `idx_warehouse` (`warehouse_id`),
  KEY `idx_outbound_date` (`outbound_date`),
  KEY `idx_status` (`status`)
) ENGINE=InnoDB AUTO_INCREMENT=1006 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='出库单主表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_outbound_order`
--

/*!40000 ALTER TABLE `t_outbound_order` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_outbound_order` ENABLE KEYS */;

--
-- Table structure for table `t_outbound_order_detail`
--

DROP TABLE IF EXISTS `t_outbound_order_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_outbound_order_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '明细ID',
  `outbound_order_id` bigint NOT NULL COMMENT '出库单ID',
  `outbound_order_no` varchar(50) DEFAULT NULL COMMENT '出库单号',
  `material_id` bigint NOT NULL COMMENT '物料ID',
  `material_code` varchar(50) DEFAULT NULL COMMENT '物料编码',
  `material_name` varchar(200) DEFAULT NULL COMMENT '物料名称',
  `specification` varchar(200) DEFAULT NULL COMMENT '规格型号',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `unit_weight` decimal(10,4) DEFAULT NULL COMMENT 'å•é‡(kg)',
  `total_weight` decimal(10,4) DEFAULT NULL COMMENT 'æ€»é‡(kg)',
  `requested_quantity` decimal(18,2) NOT NULL COMMENT '申请出库数量',
  `actual_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '实际出库数量',
  `remaining_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '剩余待出库数量',
  `batch_no` varchar(100) DEFAULT NULL COMMENT '批次号',
  `stock_location` varchar(100) DEFAULT NULL COMMENT '库位',
  `unit_price` decimal(18,2) DEFAULT NULL COMMENT '单价',
  `total_price` decimal(18,2) DEFAULT NULL COMMENT '总金额',
  `is_critical` char(1) DEFAULT '0' COMMENT '是否关键物料（0否 1是）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_outbound_order` (`outbound_order_id`),
  KEY `idx_material` (`material_id`),
  KEY `idx_outbound_detail_critical` (`is_critical`)
) ENGINE=InnoDB AUTO_INCREMENT=1008 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='出库单明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_outbound_order_detail`
--

/*!40000 ALTER TABLE `t_outbound_order_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_outbound_order_detail` ENABLE KEYS */;

--
-- Table structure for table `t_outbound_order_log`
--

DROP TABLE IF EXISTS `t_outbound_order_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_outbound_order_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `outbound_order_id` bigint NOT NULL COMMENT '出库单ID',
  `outbound_order_no` varchar(50) DEFAULT NULL COMMENT '出库单号',
  `operate_type` varchar(50) NOT NULL COMMENT '操作类型（创建、审核、出库、取消等）',
  `operate_content` varchar(500) DEFAULT NULL COMMENT '操作内容',
  `old_status` char(1) DEFAULT NULL COMMENT '操作前状态',
  `new_status` char(1) DEFAULT NULL COMMENT '操作后状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(100) DEFAULT NULL COMMENT '操作人姓名',
  `operate_time` datetime DEFAULT NULL COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_outbound_order` (`outbound_order_id`),
  KEY `idx_operate_time` (`operate_time`)
) ENGINE=InnoDB AUTO_INCREMENT=18 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='出库单操作日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_outbound_order_log`
--

/*!40000 ALTER TABLE `t_outbound_order_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_outbound_order_log` ENABLE KEYS */;

--
-- Table structure for table `t_pickup_order`
--

DROP TABLE IF EXISTS `t_pickup_order`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_pickup_order` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '取货单ID',
  `pickup_no` varchar(50) NOT NULL COMMENT '取货单号（格式：PK-YYYYMMDD-序号）',
  `purchase_order_id` bigint DEFAULT NULL COMMENT '采购订单ID',
  `purchase_order_no` varchar(50) DEFAULT NULL COMMENT '采购订单号（冗余字段）',
  `supplier_id` bigint NOT NULL COMMENT '供应商ID',
  `supplier_name` varchar(255) DEFAULT NULL COMMENT '供应商名称（冗余字段）',
  `supplier_address` varchar(500) DEFAULT NULL COMMENT '供应商地址',
  `pickup_date` date DEFAULT NULL COMMENT '取货日期',
  `expected_arrival_date` date DEFAULT NULL COMMENT '预计到达日期',
  `actual_arrival_date` date DEFAULT NULL COMMENT '实际到达日期',
  `warehouse_id` bigint DEFAULT NULL COMMENT '目标仓库ID',
  `warehouse_name` varchar(255) DEFAULT NULL COMMENT '目标仓库名称（冗余字段）',
  `total_items` int DEFAULT '0' COMMENT '物料种类数',
  `total_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '总数量',
  `driver_name` varchar(100) DEFAULT NULL COMMENT '司机姓名',
  `driver_phone` varchar(50) DEFAULT NULL COMMENT '司机电话',
  `vehicle_no` varchar(50) DEFAULT NULL COMMENT '车牌号',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待取货 1已取货 2运输中 3已到达 4部分入库 5全部入库 6已完成 9已取消）',
  `picker_id` bigint DEFAULT NULL COMMENT '取货人ID',
  `picker_name` varchar(100) DEFAULT NULL COMMENT '取货人姓名',
  `pickup_time` datetime DEFAULT NULL COMMENT '取货时间',
  `receiver_id` bigint DEFAULT NULL COMMENT '收货人ID',
  `receiver_name` varchar(100) DEFAULT NULL COMMENT '收货人姓名',
  `receive_time` datetime DEFAULT NULL COMMENT '收货时间',
  `cancel_by` varchar(100) DEFAULT NULL COMMENT '取消人',
  `cancel_time` datetime DEFAULT NULL COMMENT '取消时间',
  `cancel_reason` varchar(500) DEFAULT NULL COMMENT '取消原因',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0存在 2删除）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_pickup_no` (`pickup_no`),
  KEY `idx_purchase_order_id` (`purchase_order_id`),
  KEY `idx_supplier_id` (`supplier_id`),
  KEY `idx_warehouse_id` (`warehouse_id`),
  KEY `idx_status` (`status`),
  KEY `idx_pickup_date` (`pickup_date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='取货单主表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_pickup_order`
--

/*!40000 ALTER TABLE `t_pickup_order` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_pickup_order` ENABLE KEYS */;

--
-- Table structure for table `t_pickup_order_detail`
--

DROP TABLE IF EXISTS `t_pickup_order_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_pickup_order_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '明细ID',
  `pickup_order_id` bigint NOT NULL COMMENT '取货单ID',
  `pickup_no` varchar(50) DEFAULT NULL COMMENT '取货单号（冗余字段）',
  `purchase_order_detail_id` bigint DEFAULT NULL COMMENT '采购订单明细ID',
  `material_id` bigint DEFAULT NULL COMMENT '物料ID',
  `material_code` varchar(100) DEFAULT NULL COMMENT '物料编码',
  `material_name` varchar(255) NOT NULL COMMENT '物料名称',
  `specification` varchar(255) DEFAULT NULL COMMENT '规格型号',
  `material_length` varchar(50) DEFAULT NULL COMMENT '长度',
  `material_type` varchar(100) DEFAULT NULL COMMENT '材质',
  `unit` varchar(50) DEFAULT NULL COMMENT '单位',
  `pickup_quantity` decimal(18,2) NOT NULL COMMENT '取货数量',
  `received_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '已入库数量',
  `pending_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '待入库数量',
  `quality_status` char(1) DEFAULT '0' COMMENT '质检状态（0待检 1合格 2不合格）',
  `qualified_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '合格数量',
  `unqualified_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '不合格数量',
  `location` varchar(100) DEFAULT NULL COMMENT '存放位置',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0存在 2删除）',
  PRIMARY KEY (`id`),
  KEY `idx_pickup_order_id` (`pickup_order_id`),
  KEY `idx_material_id` (`material_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='取货单明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_pickup_order_detail`
--

/*!40000 ALTER TABLE `t_pickup_order_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_pickup_order_detail` ENABLE KEYS */;

--
-- Table structure for table `t_pickup_order_log`
--

DROP TABLE IF EXISTS `t_pickup_order_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_pickup_order_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `pickup_order_id` bigint NOT NULL COMMENT '取货单ID',
  `pickup_no` varchar(50) DEFAULT NULL COMMENT '取货单号',
  `operation_type` varchar(50) DEFAULT NULL COMMENT '操作类型（创建、取货、运输、到达、入库、取消等）',
  `operation_content` varchar(500) DEFAULT NULL COMMENT '操作内容描述',
  `old_status` char(1) DEFAULT NULL COMMENT '原状态',
  `new_status` char(1) DEFAULT NULL COMMENT '新状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(100) DEFAULT NULL COMMENT '操作人姓名',
  `operation_time` datetime DEFAULT NULL COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_pickup_order_id` (`pickup_order_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='取货单操作日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_pickup_order_log`
--

/*!40000 ALTER TABLE `t_pickup_order_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_pickup_order_log` ENABLE KEYS */;

--
-- Table structure for table `t_product`
--

DROP TABLE IF EXISTS `t_product`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_product` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `product_no` varchar(50) NOT NULL COMMENT '物料编号',
  `product_name` varchar(200) NOT NULL COMMENT '物料名称',
  `specification` varchar(100) DEFAULT NULL COMMENT '规格型号',
  `category` varchar(50) DEFAULT NULL COMMENT '物料类别',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `standard_price` decimal(10,2) DEFAULT NULL COMMENT '标准单价',
  `safety_stock` decimal(10,2) DEFAULT '0.00' COMMENT '安全库存数量',
  `max_stock` decimal(10,2) DEFAULT NULL COMMENT '最大库存',
  `min_stock` decimal(10,2) DEFAULT NULL COMMENT '最小库存',
  `supplier_name` varchar(100) DEFAULT NULL COMMENT '主要供应商',
  `supplier_contact` varchar(50) DEFAULT NULL COMMENT '供应商联系方式',
  `status` char(1) DEFAULT '1' COMMENT '状态（0停用1启用）',
  `is_common` char(1) DEFAULT '0' COMMENT '是否常用（0否1是）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(50) DEFAULT NULL COMMENT '创建人',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(50) DEFAULT NULL COMMENT '更新人',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0正常 1删除）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_product_no` (`product_no`),
  KEY `idx_category` (`category`),
  KEY `idx_is_common` (`is_common`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料基础数据表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_product`
--

/*!40000 ALTER TABLE `t_product` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_product` ENABLE KEYS */;

--
-- Table structure for table `t_product_stock`
--

DROP TABLE IF EXISTS `t_product_stock`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_product_stock` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `warehouse_id` bigint NOT NULL COMMENT '仓库ID',
  `product_id` bigint NOT NULL COMMENT '物料ID',
  `quantity` decimal(10,2) DEFAULT '0.00' COMMENT '库存数量',
  `locked_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '锁定数量（已分配未出库）',
  `available_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '可用数量',
  `last_in_date` datetime DEFAULT NULL COMMENT '最近入库日期',
  `last_out_date` datetime DEFAULT NULL COMMENT '最近出库日期',
  `last_price` decimal(10,2) DEFAULT NULL COMMENT '最近单价',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_warehouse_product` (`warehouse_id`,`product_id`),
  KEY `idx_product_id` (`product_id`),
  KEY `idx_quantity` (`quantity`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='物料库存表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_product_stock`
--

/*!40000 ALTER TABLE `t_product_stock` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_product_stock` ENABLE KEYS */;

--
-- Table structure for table `t_production_order`
--

DROP TABLE IF EXISTS `t_production_order`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_production_order` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `order_no` varchar(50) NOT NULL COMMENT '生产订单号（PO-YYYYMMDDHHMM）',
  `contract_id` bigint DEFAULT NULL COMMENT '销售合同ID',
  `contract_no` varchar(50) DEFAULT NULL COMMENT '合同号',
  `intent_id` bigint DEFAULT NULL COMMENT '销售意向单ID（contract_id 与 intent_id 二选一必填）',
  `biz_flow_id` varchar(64) DEFAULT NULL COMMENT '业务流水号',
  `customer_name` varchar(100) DEFAULT NULL COMMENT '客户名称',
  `product_name` varchar(200) NOT NULL COMMENT '产品名称',
  `product_spec` varchar(500) DEFAULT NULL COMMENT '产品规格',
  `product_quantity` decimal(10,2) DEFAULT NULL COMMENT '生产数量',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `plan_start_date` date DEFAULT NULL COMMENT '计划开工日期',
  `plan_end_date` date DEFAULT NULL COMMENT '计划完工日期',
  `delivery_date` date DEFAULT NULL COMMENT '交货日期',
  `actual_start_date` date DEFAULT NULL COMMENT '实际开工日期',
  `actual_end_date` date DEFAULT NULL COMMENT '实际完工日期',
  `completion_rate` decimal(5,2) DEFAULT '0.00' COMMENT '完成进度（百分比）',
  `completed_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '已完成数量',
  `technician_id` bigint DEFAULT NULL COMMENT '技术员ID',
  `technician_name` varchar(50) DEFAULT NULL COMMENT '技术员姓名',
  `production_manager_id` bigint DEFAULT NULL COMMENT '生产负责人ID',
  `production_manager_name` varchar(50) DEFAULT NULL COMMENT '生产负责人姓名',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待设计 1设计中 2待审核 3已审核 4生产中 5已完成 9已取消）',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核备注',
  `drawing_count` int DEFAULT '0' COMMENT '图纸数量',
  `has_bom` char(1) DEFAULT '0' COMMENT '是否有BOM（0无1有）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(50) DEFAULT NULL COMMENT '创建人',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(50) DEFAULT NULL COMMENT '更新人',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0正常 1删除）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_order_no` (`order_no`),
  KEY `idx_contract_id` (`contract_id`),
  KEY `idx_status` (`status`),
  KEY `idx_create_time` (`create_time`),
  KEY `idx_intent_id` (`intent_id`),
  KEY `idx_biz_flow_id` (`biz_flow_id`)
) ENGINE=InnoDB AUTO_INCREMENT=117 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='生产订单表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_production_order`
--

/*!40000 ALTER TABLE `t_production_order` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_production_order` ENABLE KEYS */;

--
-- Table structure for table `t_production_order_status_log`
--

DROP TABLE IF EXISTS `t_production_order_status_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_production_order_status_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `production_order_id` bigint NOT NULL COMMENT '生产订单ID',
  `order_no` varchar(50) DEFAULT NULL COMMENT '生产订单号',
  `old_status` char(1) DEFAULT NULL COMMENT '原状态',
  `new_status` char(1) NOT NULL COMMENT '新状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(50) DEFAULT NULL COMMENT '操作人姓名',
  `operation_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  `operation_remark` varchar(500) DEFAULT NULL COMMENT '操作备注',
  PRIMARY KEY (`id`),
  KEY `idx_production_order_id` (`production_order_id`),
  KEY `idx_operation_time` (`operation_time`)
) ENGINE=InnoDB AUTO_INCREMENT=19 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='生产订单状态流转记录表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_production_order_status_log`
--

/*!40000 ALTER TABLE `t_production_order_status_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_production_order_status_log` ENABLE KEYS */;

--
-- Table structure for table `t_purchase_order`
--

DROP TABLE IF EXISTS `t_purchase_order`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_purchase_order` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '采购订单ID',
  `order_no` varchar(50) NOT NULL COMMENT '采购订单号',
  `order_type` char(1) NOT NULL DEFAULT '1' COMMENT 'è®¢å•ç±»åž‹ï¼š1æ­£å¸¸é‡‡è´­ 2ç´§æ€¥é‡‡è´­ 3è¡¥å……é‡‡è´­',
  `purchase_request_id` bigint DEFAULT NULL COMMENT '采购申请单ID',
  `supplier_id` bigint NOT NULL COMMENT '供应商ID',
  `supplier_name` varchar(255) DEFAULT NULL COMMENT '供应商名称（冗余字段）',
  `order_date` date NOT NULL COMMENT '订单日期',
  `expected_delivery_date` date DEFAULT NULL COMMENT '预计到货日期',
  `actual_delivery_date` date DEFAULT NULL COMMENT '实际到货日期',
  `total_amount` decimal(15,2) DEFAULT '0.00' COMMENT '订单总金额',
  `payment_method` varchar(50) DEFAULT NULL COMMENT '付款方式',
  `payment_terms` varchar(200) DEFAULT NULL COMMENT '付款条件',
  `delivery_address` varchar(500) DEFAULT NULL COMMENT '交付地址',
  `contact_person` varchar(100) DEFAULT NULL COMMENT '联系人',
  `contact_phone` varchar(20) DEFAULT NULL COMMENT '联系电话',
  `status` char(1) DEFAULT '0' COMMENT '订单状态 0-待审核 1-已审核 2-已驳回 3-执行中 4-部分到货 5-全部到货 6-已完成 9-已取消',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(64) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核备注',
  `cancel_reason` varchar(500) DEFAULT NULL COMMENT '取消原因',
  `cancel_by` varchar(64) DEFAULT NULL COMMENT '取消人',
  `cancel_time` datetime DEFAULT NULL COMMENT '取消时间',
  `attachment_urls` varchar(2000) DEFAULT NULL COMMENT '附件URL（多个用逗号分隔）',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志 0-存在 2-删除',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_order_no` (`order_no`),
  KEY `idx_purchase_request_id` (`purchase_request_id`),
  KEY `idx_supplier_id` (`supplier_id`),
  KEY `idx_status` (`status`),
  KEY `idx_order_date` (`order_date`),
  KEY `idx_create_time` (`create_time`)
) ENGINE=InnoDB AUTO_INCREMENT=1049 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='采购订单主表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_purchase_order`
--

/*!40000 ALTER TABLE `t_purchase_order` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_purchase_order` ENABLE KEYS */;

--
-- Table structure for table `t_purchase_order_detail`
--

DROP TABLE IF EXISTS `t_purchase_order_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_purchase_order_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '明细ID',
  `order_id` bigint NOT NULL COMMENT '采购订单ID',
  `material_id` bigint NOT NULL COMMENT '物料ID',
  `material_name` varchar(255) NOT NULL COMMENT '物料名称',
  `specification` varchar(255) DEFAULT NULL COMMENT '规格型号',
  `material_length` varchar(50) DEFAULT NULL COMMENT '长度',
  `total_weight` decimal(10,2) DEFAULT NULL COMMENT 'æ€»é‡(kg)',
  `material_type` varchar(50) DEFAULT NULL COMMENT '材质',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `order_quantity` decimal(10,2) NOT NULL COMMENT '采购数量',
  `received_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '已到货数量',
  `pending_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '待到货数量',
  `unit_price` decimal(10,2) DEFAULT NULL COMMENT '单价',
  `amount` decimal(15,2) DEFAULT NULL COMMENT '金额',
  `delivery_status` char(1) DEFAULT '0' COMMENT '到货状态 0-未到货 1-部分到货 2-全部到货',
  `expected_delivery_date` date DEFAULT NULL COMMENT '预计到货日期',
  `actual_delivery_date` date DEFAULT NULL COMMENT '实际到货日期',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_order_id` (`order_id`),
  KEY `idx_material_id` (`material_id`),
  KEY `idx_delivery_status` (`delivery_status`)
) ENGINE=InnoDB AUTO_INCREMENT=10208 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='采购订单明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_purchase_order_detail`
--

/*!40000 ALTER TABLE `t_purchase_order_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_purchase_order_detail` ENABLE KEYS */;

--
-- Table structure for table `t_purchase_order_log`
--

DROP TABLE IF EXISTS `t_purchase_order_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_purchase_order_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `order_id` bigint NOT NULL COMMENT '采购订单ID',
  `order_no` varchar(50) DEFAULT NULL COMMENT '采购订单号',
  `operation_type` varchar(50) NOT NULL COMMENT '操作类型',
  `operation_content` varchar(1000) DEFAULT NULL COMMENT '操作内容',
  `old_status` char(1) DEFAULT NULL COMMENT '原状态',
  `new_status` char(1) DEFAULT NULL COMMENT '新状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(64) DEFAULT NULL COMMENT '操作人姓名',
  `operation_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_order_id` (`order_id`),
  KEY `idx_operation_time` (`operation_time`)
) ENGINE=InnoDB AUTO_INCREMENT=76 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='采购订单操作日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_purchase_order_log`
--

/*!40000 ALTER TABLE `t_purchase_order_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_purchase_order_log` ENABLE KEYS */;

--
-- Table structure for table `t_purchase_request`
--

DROP TABLE IF EXISTS `t_purchase_request`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_purchase_request` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `request_no` varchar(50) NOT NULL COMMENT '申请单号（格式：PR-YYYYMMDD-序号）',
  `bom_id` bigint DEFAULT NULL COMMENT 'BOM清单ID（关联t_bom_list）',
  `bom_no` varchar(50) DEFAULT NULL COMMENT 'BOM编号（冗余字段）',
  `production_order_id` bigint DEFAULT NULL COMMENT '生产订单ID',
  `production_order_no` varchar(50) DEFAULT NULL COMMENT '生产订单号（冗余字段）',
  `warehouse_id` bigint DEFAULT NULL COMMENT '目标入库仓库ID（提料单缺料生成时继承）',
  `request_type` char(1) DEFAULT '1' COMMENT '申请类型（1自动生成 2手动申请）',
  `applicant_id` bigint DEFAULT NULL COMMENT '申请人ID',
  `applicant_name` varchar(50) DEFAULT NULL COMMENT '申请人姓名',
  `application_date` datetime DEFAULT NULL COMMENT '申请日期',
  `department` varchar(100) DEFAULT NULL COMMENT '申请部门',
  `priority` char(1) DEFAULT '2' COMMENT '优先级（1紧急 2重要 3一般）',
  `required_date` date DEFAULT NULL COMMENT '需求日期',
  `total_items` int DEFAULT '0' COMMENT '采购物料种类数',
  `total_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '总数量',
  `estimated_amount` decimal(10,2) DEFAULT '0.00' COMMENT '预估总金额',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待审核 1已审核 2已驳回 3采购中 4部分到货 5已完成 9已取消）',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核意见',
  `buyer_id` bigint DEFAULT NULL COMMENT '采购员ID',
  `buyer_name` varchar(50) DEFAULT NULL COMMENT '采购员姓名',
  `purchase_contact` varchar(50) DEFAULT NULL COMMENT '采购联系人',
  `purchase_contact_phone` varchar(20) DEFAULT NULL COMMENT '采购联系电话',
  `purchase_start_time` datetime DEFAULT NULL COMMENT '采购开始时间',
  `purchase_complete_time` datetime DEFAULT NULL COMMENT '采购完成时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0正常 1删除）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_request_no` (`request_no`),
  KEY `idx_bom_id` (`bom_id`),
  KEY `idx_production_order_id` (`production_order_id`),
  KEY `idx_status` (`status`),
  KEY `idx_required_date` (`required_date`),
  KEY `idx_create_time` (`create_time`)
) ENGINE=InnoDB AUTO_INCREMENT=1017 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='采购申请单';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_purchase_request`
--

/*!40000 ALTER TABLE `t_purchase_request` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_purchase_request` ENABLE KEYS */;

--
-- Table structure for table `t_purchase_request_detail`
--

DROP TABLE IF EXISTS `t_purchase_request_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_purchase_request_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `request_id` bigint NOT NULL COMMENT '采购申请单ID',
  `request_no` varchar(50) DEFAULT NULL COMMENT '申请单号（冗余字段）',
  `material_id` bigint DEFAULT NULL COMMENT '物料ID（关联t_material）',
  `material_code` varchar(100) DEFAULT NULL COMMENT '物料编码（冗余字段）',
  `material_name` varchar(200) NOT NULL COMMENT '物料名称',
  `specification` varchar(255) DEFAULT NULL COMMENT '规格型号',
  `length` varchar(100) DEFAULT NULL COMMENT '长度（如：6m、12m）',
  `material_type` varchar(100) DEFAULT NULL COMMENT '材质（如：Q235、304不锈钢）',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `required_quantity` decimal(10,2) NOT NULL COMMENT '需求数量',
  `current_stock` decimal(10,2) DEFAULT '0.00' COMMENT '当前库存',
  `shortage_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '缺口数量',
  `estimated_price` decimal(10,2) DEFAULT NULL COMMENT '预估单价',
  `estimated_amount` decimal(10,2) DEFAULT NULL COMMENT '预估金额',
  `suggested_supplier` varchar(200) DEFAULT NULL COMMENT '建议供应商',
  `purchase_quantity` decimal(10,2) DEFAULT NULL COMMENT '实际采购数量',
  `actual_price` decimal(10,2) DEFAULT NULL COMMENT '实际采购单价',
  `actual_amount` decimal(10,2) DEFAULT NULL COMMENT '实际采购金额',
  `received_quantity` decimal(10,2) DEFAULT '0.00' COMMENT '已到货数量',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待采购 1采购中 2部分到货 3已到货）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `sort_order` int DEFAULT '0' COMMENT '排序',
  PRIMARY KEY (`id`),
  KEY `idx_request_id` (`request_id`),
  KEY `idx_material_id` (`material_id`),
  KEY `idx_material_code` (`material_code`)
) ENGINE=InnoDB AUTO_INCREMENT=1298 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='采购申请单明细';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_purchase_request_detail`
--

/*!40000 ALTER TABLE `t_purchase_request_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_purchase_request_detail` ENABLE KEYS */;

--
-- Table structure for table `t_purchase_request_log`
--

DROP TABLE IF EXISTS `t_purchase_request_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_purchase_request_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `request_id` bigint NOT NULL COMMENT '采购申请单ID',
  `request_no` varchar(50) DEFAULT NULL COMMENT '申请单号',
  `old_status` char(1) DEFAULT NULL COMMENT '原状态',
  `new_status` char(1) NOT NULL COMMENT '新状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(50) DEFAULT NULL COMMENT '操作人姓名',
  `operation_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  `operation_remark` varchar(500) DEFAULT NULL COMMENT '操作说明',
  PRIMARY KEY (`id`),
  KEY `idx_request_id` (`request_id`),
  KEY `idx_operation_time` (`operation_time`)
) ENGINE=InnoDB AUTO_INCREMENT=20 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='采购申请单状态流转记录';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_purchase_request_log`
--

/*!40000 ALTER TABLE `t_purchase_request_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_purchase_request_log` ENABLE KEYS */;

--
-- Table structure for table `t_requisition_status_log`
--

DROP TABLE IF EXISTS `t_requisition_status_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_requisition_status_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `requisition_id` bigint NOT NULL COMMENT '领料单ID',
  `old_status` char(1) DEFAULT NULL COMMENT '原状态',
  `new_status` char(1) NOT NULL COMMENT '新状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(50) DEFAULT NULL COMMENT '操作人姓名',
  `operate_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_requisition_id` (`requisition_id`),
  KEY `idx_operate_time` (`operate_time`)
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='领料单状态变更日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_requisition_status_log`
--

/*!40000 ALTER TABLE `t_requisition_status_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_requisition_status_log` ENABLE KEYS */;

--
-- Table structure for table `t_sales_intent`
--

DROP TABLE IF EXISTS `t_sales_intent`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_sales_intent` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '意向单ID',
  `intent_no` varchar(64) DEFAULT NULL COMMENT '意向单号（INT-YYYYMMDDHHMM-xxx）',
  `biz_flow_id` varchar(64) DEFAULT NULL COMMENT '业务流水号（贯穿合同/生产/采购/入库/出库，用于补合同回填）',
  `company_id` bigint DEFAULT NULL COMMENT '客户公司ID（关联 t_system_company）',
  `company_name` varchar(128) DEFAULT NULL COMMENT '客户公司名称（冗余展示）',
  `follow_id` bigint DEFAULT NULL COMMENT '跟进记录ID（关联 t_follow）',
  `product_name` varchar(128) DEFAULT NULL COMMENT '产品名称',
  `product_spec` varchar(128) DEFAULT NULL COMMENT '产品规格',
  `product_quantity` decimal(12,2) DEFAULT NULL COMMENT '产品数量',
  `unit` varchar(16) DEFAULT NULL COMMENT '单位',
  `expected_date` date DEFAULT NULL COMMENT '预计交付日期',
  `deadline` date DEFAULT NULL COMMENT '期望补合同截止日期（提醒用）',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `contract_id` bigint DEFAULT NULL COMMENT '转化后的合同ID',
  `status` char(1) DEFAULT '0' COMMENT '状态：0草稿(待转合同) 1已转合同 9已失效',
  `creator_id` bigint DEFAULT NULL COMMENT '创建人ID（业务员）',
  `creator_name` varchar(64) DEFAULT NULL COMMENT '创建人姓名',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0正常 1删除）',
  PRIMARY KEY (`id`),
  KEY `idx_biz_flow_id` (`biz_flow_id`),
  KEY `idx_status_creator` (`status`,`creator_id`),
  KEY `idx_company` (`company_id`)
) ENGINE=InnoDB AUTO_INCREMENT=11 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='销售意向单（合同前置占位）';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_sales_intent`
--

/*!40000 ALTER TABLE `t_sales_intent` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_sales_intent` ENABLE KEYS */;

--
-- Table structure for table `t_stock_check`
--

DROP TABLE IF EXISTS `t_stock_check`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_stock_check` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '盘点单ID',
  `check_no` varchar(50) NOT NULL COMMENT '盘点单号（格式：SC-YYYYMMDD-序号）',
  `warehouse_id` bigint NOT NULL COMMENT '盘点仓库ID',
  `warehouse_name` varchar(100) DEFAULT NULL COMMENT '盘点仓库名称',
  `check_type` char(1) DEFAULT '0' COMMENT '盘点类型（0全盘 1抽盘 2循环盘点）',
  `check_date` date DEFAULT NULL COMMENT '盘点日期',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待盘点 1盘点中 2待审核 3已完成 9已取消）',
  `material_types` int DEFAULT '0' COMMENT '盘点物料种类数',
  `total_items` int DEFAULT '0' COMMENT '盘点物料总数',
  `profit_items` int DEFAULT '0' COMMENT '盘盈数量',
  `loss_items` int DEFAULT '0' COMMENT '盘亏数量',
  `checker_id` bigint DEFAULT NULL COMMENT '盘点人ID',
  `checker_name` varchar(50) DEFAULT NULL COMMENT '盘点人姓名',
  `check_start_time` datetime DEFAULT NULL COMMENT '盘点开始时间',
  `check_end_time` datetime DEFAULT NULL COMMENT '盘点结束时间',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核备注',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0存在 2删除）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_check_no` (`check_no`),
  KEY `idx_warehouse_id` (`warehouse_id`),
  KEY `idx_check_date` (`check_date`),
  KEY `idx_status` (`status`)
) ENGINE=InnoDB AUTO_INCREMENT=11 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='库存盘点主表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_stock_check`
--

/*!40000 ALTER TABLE `t_stock_check` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_stock_check` ENABLE KEYS */;

--
-- Table structure for table `t_stock_check_detail`
--

DROP TABLE IF EXISTS `t_stock_check_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_stock_check_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '明细ID',
  `check_id` bigint NOT NULL COMMENT '盘点单ID',
  `check_no` varchar(50) DEFAULT NULL COMMENT '盘点单号',
  `material_id` bigint NOT NULL COMMENT '物料ID',
  `material_code` varchar(50) DEFAULT NULL COMMENT '物料编码',
  `material_name` varchar(200) DEFAULT NULL COMMENT '物料名称',
  `specification` varchar(100) DEFAULT NULL COMMENT '规格',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `batch_no` varchar(50) DEFAULT NULL COMMENT '批次号',
  `stock_location` varchar(100) DEFAULT NULL COMMENT '库位',
  `book_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '账面数量',
  `actual_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '实际数量',
  `diff_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '差异数量',
  `diff_type` char(1) DEFAULT '0' COMMENT '差异类型（0无差异 1盘盈 2盘亏）',
  `unit_price` decimal(18,4) DEFAULT '0.0000' COMMENT '单价',
  `diff_amount` decimal(18,2) DEFAULT '0.00' COMMENT '差异金额',
  `diff_reason` varchar(500) DEFAULT NULL COMMENT '差异原因',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_check_id` (`check_id`),
  KEY `idx_material_id` (`material_id`)
) ENGINE=InnoDB AUTO_INCREMENT=140 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='库存盘点明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_stock_check_detail`
--

/*!40000 ALTER TABLE `t_stock_check_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_stock_check_detail` ENABLE KEYS */;

--
-- Table structure for table `t_stock_check_log`
--

DROP TABLE IF EXISTS `t_stock_check_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_stock_check_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `check_id` bigint NOT NULL COMMENT '盘点单ID',
  `check_no` varchar(50) DEFAULT NULL COMMENT '盘点单号',
  `operate_type` varchar(50) DEFAULT NULL COMMENT '操作类型',
  `operate_content` varchar(500) DEFAULT NULL COMMENT '操作内容',
  `old_status` char(1) DEFAULT NULL COMMENT '操作前状态',
  `new_status` char(1) DEFAULT NULL COMMENT '操作后状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(50) DEFAULT NULL COMMENT '操作人姓名',
  `operate_time` datetime DEFAULT NULL COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_check_id` (`check_id`)
) ENGINE=InnoDB AUTO_INCREMENT=35 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='库存盘点日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_stock_check_log`
--

/*!40000 ALTER TABLE `t_stock_check_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_stock_check_log` ENABLE KEYS */;

--
-- Table structure for table `t_stock_transfer`
--

DROP TABLE IF EXISTS `t_stock_transfer`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_stock_transfer` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '调拨单ID',
  `transfer_no` varchar(50) NOT NULL COMMENT '调拨单号（格式：ST-YYYYMMDD-序号）',
  `source_warehouse_id` bigint NOT NULL COMMENT '调出仓库ID',
  `source_warehouse_name` varchar(100) DEFAULT NULL COMMENT '调出仓库名称',
  `target_warehouse_id` bigint NOT NULL COMMENT '调入仓库ID',
  `target_warehouse_name` varchar(100) DEFAULT NULL COMMENT '调入仓库名称',
  `transfer_date` date DEFAULT NULL COMMENT '调拨日期',
  `expected_date` date DEFAULT NULL COMMENT '预计到达日期',
  `actual_date` date DEFAULT NULL COMMENT '实际到达日期',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待审核 1审核通过 2待调出 3已调出 4待调入 5已完成 9已取消）',
  `material_types` int DEFAULT '0' COMMENT '调拨物料种类数',
  `total_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '调拨总数量',
  `transfered_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '已调出数量',
  `received_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '已调入数量',
  `applicant_id` bigint DEFAULT NULL COMMENT '申请人ID',
  `applicant_name` varchar(50) DEFAULT NULL COMMENT '申请人姓名',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核备注',
  `transfer_person_id` bigint DEFAULT NULL COMMENT '调出人ID',
  `transfer_person_name` varchar(50) DEFAULT NULL COMMENT '调出人姓名',
  `transfer_time` datetime DEFAULT NULL COMMENT '调出时间',
  `receive_person_id` bigint DEFAULT NULL COMMENT '调入人ID',
  `receive_person_name` varchar(50) DEFAULT NULL COMMENT '调入人姓名',
  `receive_time` datetime DEFAULT NULL COMMENT '调入时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0存在 2删除）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_transfer_no` (`transfer_no`),
  KEY `idx_source_warehouse` (`source_warehouse_id`),
  KEY `idx_target_warehouse` (`target_warehouse_id`),
  KEY `idx_status` (`status`)
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='库存调拨主表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_stock_transfer`
--

/*!40000 ALTER TABLE `t_stock_transfer` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_stock_transfer` ENABLE KEYS */;

--
-- Table structure for table `t_stock_transfer_detail`
--

DROP TABLE IF EXISTS `t_stock_transfer_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_stock_transfer_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '明细ID',
  `transfer_id` bigint NOT NULL COMMENT '调拨单ID',
  `transfer_no` varchar(50) DEFAULT NULL COMMENT '调拨单号',
  `material_id` bigint NOT NULL COMMENT '物料ID',
  `material_code` varchar(50) DEFAULT NULL COMMENT '物料编码',
  `material_name` varchar(200) DEFAULT NULL COMMENT '物料名称',
  `specification` varchar(100) DEFAULT NULL COMMENT '规格',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `transfer_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '调拨数量',
  `actual_quantity` decimal(18,2) DEFAULT '0.00' COMMENT '实际调拨数量',
  `batch_no` varchar(50) DEFAULT NULL COMMENT '批次号',
  `source_location` varchar(100) DEFAULT NULL COMMENT '调出库位',
  `target_location` varchar(100) DEFAULT NULL COMMENT '调入库位',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  KEY `idx_transfer_id` (`transfer_id`),
  KEY `idx_material_id` (`material_id`)
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='库存调拨明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_stock_transfer_detail`
--

/*!40000 ALTER TABLE `t_stock_transfer_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_stock_transfer_detail` ENABLE KEYS */;

--
-- Table structure for table `t_stock_transfer_log`
--

DROP TABLE IF EXISTS `t_stock_transfer_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_stock_transfer_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '日志ID',
  `transfer_id` bigint NOT NULL COMMENT '调拨单ID',
  `transfer_no` varchar(50) DEFAULT NULL COMMENT '调拨单号',
  `operate_type` varchar(50) DEFAULT NULL COMMENT '操作类型',
  `operate_content` varchar(500) DEFAULT NULL COMMENT '操作内容',
  `old_status` char(1) DEFAULT NULL COMMENT '操作前状态',
  `new_status` char(1) DEFAULT NULL COMMENT '操作后状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(50) DEFAULT NULL COMMENT '操作人姓名',
  `operate_time` datetime DEFAULT NULL COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_transfer_id` (`transfer_id`)
) ENGINE=InnoDB AUTO_INCREMENT=3 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='库存调拨日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_stock_transfer_log`
--

/*!40000 ALTER TABLE `t_stock_transfer_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_stock_transfer_log` ENABLE KEYS */;

--
-- Table structure for table `t_supplier`
--

DROP TABLE IF EXISTS `t_supplier`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_supplier` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '供应商ID',
  `supplier_code` varchar(50) NOT NULL COMMENT '供应商编号',
  `supplier_name` varchar(255) NOT NULL COMMENT '供应商名称',
  `account` varchar(50) DEFAULT NULL COMMENT '登录账号',
  `password` varchar(200) DEFAULT NULL COMMENT '登录密码（加密）',
  `account_status` char(1) DEFAULT '0' COMMENT '账户状态（0正常 1停用 2锁定）',
  `last_login_time` datetime DEFAULT NULL COMMENT '最后登录时间',
  `last_login_ip` varchar(128) DEFAULT NULL COMMENT '最后登录IP',
  `pwd_update_date` datetime DEFAULT NULL COMMENT '密码最后更新时间',
  `login_fail_count` int DEFAULT '0' COMMENT '连续登录失败次数',
  `lock_time` datetime DEFAULT NULL COMMENT '账户锁定时间',
  `openid` varchar(64) DEFAULT NULL COMMENT '微信openid',
  `unionid` varchar(64) DEFAULT NULL COMMENT '微信unionid',
  `wechat_bound_status` char(1) DEFAULT '0' COMMENT '微信绑定状态（0未绑定 1已绑定）',
  `wechat_bound_time` datetime DEFAULT NULL COMMENT '微信绑定时间',
  `contact_person` varchar(100) DEFAULT NULL COMMENT '联系人',
  `contact_phone` varchar(20) DEFAULT NULL COMMENT '联系电话',
  `contact_mobile` varchar(20) DEFAULT NULL COMMENT '手机号码',
  `contact_email` varchar(100) DEFAULT NULL COMMENT '联系邮箱',
  `contact_address` varchar(500) DEFAULT NULL COMMENT '联系地址',
  `province` varchar(50) DEFAULT NULL COMMENT '省份',
  `city` varchar(50) DEFAULT NULL COMMENT '城市',
  `district` varchar(50) DEFAULT NULL COMMENT '区县',
  `bank_name` varchar(200) DEFAULT NULL COMMENT '开户银行',
  `bank_account` varchar(50) DEFAULT NULL COMMENT '银行账号',
  `bank_account_name` varchar(200) DEFAULT NULL COMMENT '开户名称',
  `tax_number` varchar(50) DEFAULT NULL COMMENT '纳税人识别号',
  `business_license` varchar(50) DEFAULT NULL COMMENT '营业执照号',
  `main_products` varchar(1000) DEFAULT NULL COMMENT '主营产品',
  `cooperation_status` char(1) DEFAULT '0' COMMENT '合作状态 0-正常 1-停用 2-黑名单',
  `credit_level` char(1) DEFAULT '3' COMMENT '信用等级 1-优秀 2-良好 3-一般 4-较差 5-差',
  `credit_score` decimal(5,2) DEFAULT '60.00' COMMENT '信用评分（0-100）',
  `payment_terms` varchar(200) DEFAULT NULL COMMENT '付款条件',
  `delivery_cycle` int DEFAULT NULL COMMENT '交货周期（天）',
  `settlement_method` varchar(50) DEFAULT NULL COMMENT '结算方式',
  `quality_level` char(1) DEFAULT '3' COMMENT '质量等级 1-优秀 2-良好 3-一般 4-较差 5-差',
  `service_level` char(1) DEFAULT '3' COMMENT '服务等级 1-优秀 2-良好 3-一般 4-较差 5-差',
  `cooperation_start_date` date DEFAULT NULL COMMENT '合作开始日期',
  `cooperation_end_date` date DEFAULT NULL COMMENT '合作结束日期',
  `attachment_urls` varchar(2000) DEFAULT NULL COMMENT '附件URL（多个用逗号分隔）',
  `sort_order` int DEFAULT '0' COMMENT '排序',
  `status` char(1) DEFAULT '0' COMMENT '状态 0-正常 1-停用',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志 0-存在 2-删除',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_supplier_code` (`supplier_code`),
  UNIQUE KEY `uk_supplier_name` (`supplier_name`),
  UNIQUE KEY `uk_account` (`account`),
  UNIQUE KEY `uk_openid` (`openid`),
  KEY `idx_contact_person` (`contact_person`),
  KEY `idx_contact_phone` (`contact_phone`),
  KEY `idx_cooperation_status` (`cooperation_status`),
  KEY `idx_credit_level` (`credit_level`),
  KEY `idx_status` (`status`),
  KEY `idx_create_time` (`create_time`),
  KEY `idx_unionid` (`unionid`)
) ENGINE=InnoDB AUTO_INCREMENT=1013 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='供应商管理表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_supplier`
--

/*!40000 ALTER TABLE `t_supplier` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_supplier` ENABLE KEYS */;

--
-- Table structure for table `t_supplier_login_log`
--

DROP TABLE IF EXISTS `t_supplier_login_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_supplier_login_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `supplier_id` bigint NOT NULL COMMENT '供应商ID',
  `supplier_name` varchar(100) DEFAULT NULL COMMENT '供应商名称',
  `account` varchar(50) DEFAULT NULL COMMENT '登录账号',
  `login_ip` varchar(128) DEFAULT NULL COMMENT '登录IP地址',
  `login_location` varchar(255) DEFAULT NULL COMMENT '登录地点',
  `login_time` datetime DEFAULT NULL COMMENT '登录时间',
  `login_status` char(1) DEFAULT '0' COMMENT '登录状态（0成功 1失败）',
  `login_msg` varchar(500) DEFAULT NULL COMMENT '登录消息',
  `browser` varchar(100) DEFAULT NULL COMMENT '浏览器类型',
  `os` varchar(100) DEFAULT NULL COMMENT '操作系统',
  PRIMARY KEY (`id`),
  KEY `idx_supplier_id` (`supplier_id`),
  KEY `idx_login_time` (`login_time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='供应商登录日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_supplier_login_log`
--

/*!40000 ALTER TABLE `t_supplier_login_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_supplier_login_log` ENABLE KEYS */;

--
-- Table structure for table `t_supplier_outbound_submit`
--

DROP TABLE IF EXISTS `t_supplier_outbound_submit`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_supplier_outbound_submit` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `submit_no` varchar(50) NOT NULL COMMENT '提交单号',
  `supplier_id` bigint NOT NULL COMMENT '供应商ID',
  `supplier_name` varchar(100) DEFAULT NULL COMMENT '供应商名称',
  `purchase_order_id` bigint DEFAULT NULL COMMENT '关联采购订单ID',
  `purchase_order_no` varchar(50) DEFAULT NULL COMMENT '关联采购订单号',
  `warehouse_id` bigint DEFAULT NULL COMMENT '目标仓库ID',
  `warehouse_name` varchar(100) DEFAULT NULL COMMENT '目标仓库名称',
  `delivery_note_no` varchar(50) DEFAULT NULL COMMENT '送货单号',
  `delivery_date` date DEFAULT NULL COMMENT '送货日期',
  `license_plate` varchar(20) DEFAULT NULL COMMENT '车牌号',
  `driver_name` varchar(50) DEFAULT NULL COMMENT '司机姓名',
  `driver_phone` varchar(20) DEFAULT NULL COMMENT '司机电话',
  `total_amount` decimal(18,2) DEFAULT NULL COMMENT '总金额',
  `image_url` varchar(500) DEFAULT NULL COMMENT '送货单图片URL',
  `status` char(1) DEFAULT '0' COMMENT '状态（0待审核 1审核通过 2审核驳回 9已取消）',
  `check_status` char(1) DEFAULT '0' COMMENT '盘点状态（0未盘点 1已盘点无差异 2已盘点有差异）',
  `check_time` datetime DEFAULT NULL COMMENT '盘点时间',
  `checker_id` bigint DEFAULT NULL COMMENT '盘点人ID',
  `checker_name` varchar(50) DEFAULT NULL COMMENT '盘点人姓名',
  `check_remark` varchar(500) DEFAULT NULL COMMENT '盘点备注',
  `discrepancy_count` int DEFAULT '0' COMMENT '差异物料数量',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核意见',
  `inbound_receipt_id` bigint DEFAULT NULL COMMENT '关联入库单ID（审核通过后生成）',
  `inbound_receipt_no` varchar(50) DEFAULT NULL COMMENT '关联入库单号',
  `parent_submit_id` bigint DEFAULT NULL COMMENT '关联原差异单ID（非空=补发单）',
  `replenish_status` varchar(1) DEFAULT '0' COMMENT '补发状态（0无需补发 1待补发 2已补发）',
  `write_off_type` varchar(1) DEFAULT NULL COMMENT '核销原因：1损坏 2规格不符 3已协商免补发',
  `write_off_remark` varchar(500) DEFAULT NULL COMMENT '核销说明',
  `write_off_time` datetime DEFAULT NULL COMMENT '核销申请时间',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0存在 2删除）',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `update_by` varchar(64) DEFAULT '' COMMENT '更新者',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_submit_no` (`submit_no`),
  KEY `idx_supplier_id` (`supplier_id`),
  KEY `idx_warehouse_id` (`warehouse_id`),
  KEY `idx_status` (`status`),
  KEY `idx_create_time` (`create_time`),
  KEY `idx_check_status` (`check_status`),
  KEY `idx_purchase_order_id` (`purchase_order_id`),
  KEY `idx_parent_submit_id` (`parent_submit_id`)
) ENGINE=InnoDB AUTO_INCREMENT=18 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='供应商出货单提交记录表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_supplier_outbound_submit`
--

/*!40000 ALTER TABLE `t_supplier_outbound_submit` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_supplier_outbound_submit` ENABLE KEYS */;

--
-- Table structure for table `t_supplier_outbound_submit_detail`
--

DROP TABLE IF EXISTS `t_supplier_outbound_submit_detail`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_supplier_outbound_submit_detail` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `submit_id` bigint NOT NULL COMMENT '提交记录ID',
  `parent_detail_id` bigint NOT NULL DEFAULT '0' COMMENT 'æŽå¸¦è¡¥å‘æ¥æºï¼šåŽŸå·®å¼‚å•æ˜Žç»†IDï¼ˆ0=æ­£å¸¸è¡Œï¼‰',
  `material_id` bigint DEFAULT NULL COMMENT '物料ID',
  `material_code` varchar(50) DEFAULT NULL COMMENT '物料编码',
  `material_name` varchar(100) DEFAULT NULL COMMENT '物料名称',
  `specification` varchar(200) DEFAULT NULL COMMENT '规格型号',
  `length` varchar(50) DEFAULT NULL COMMENT '长度',
  `material_type` varchar(50) DEFAULT NULL COMMENT '材质',
  `quantity` decimal(18,4) DEFAULT NULL COMMENT '数量',
  `actual_quantity` decimal(18,4) DEFAULT NULL COMMENT '实际收货数量',
  `discrepancy_quantity` decimal(18,4) DEFAULT NULL COMMENT '差异数量（实际-送货，负数表示缺少）',
  `discrepancy_type` char(1) DEFAULT '0' COMMENT '差异类型（0无差异 1缺少 2多余 3损坏 4规格不符）',
  `discrepancy_remark` varchar(500) DEFAULT NULL COMMENT '差异说明',
  `check_status` char(1) DEFAULT '0' COMMENT '核查状态（0未核查 1已核查无差异 2已核查有差异）',
  `replenish_quantity` decimal(20,2) DEFAULT NULL COMMENT '待补发数量',
  `replenished_quantity` decimal(20,2) DEFAULT NULL COMMENT '已补发数量',
  `unit` varchar(20) DEFAULT NULL COMMENT '单位',
  `unit_price` decimal(18,2) DEFAULT NULL COMMENT '单价',
  `amount` decimal(18,2) DEFAULT NULL COMMENT '金额',
  `category_id` bigint DEFAULT NULL COMMENT '物料分类ID',
  `category_name` varchar(100) DEFAULT NULL COMMENT '物料分类名称',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注',
  `create_by` varchar(64) DEFAULT '' COMMENT '创建者',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  PRIMARY KEY (`id`),
  KEY `idx_submit_id` (`submit_id`),
  KEY `idx_material_id` (`material_id`)
) ENGINE=InnoDB AUTO_INCREMENT=98 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='供应商出货单提交明细表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_supplier_outbound_submit_detail`
--

/*!40000 ALTER TABLE `t_supplier_outbound_submit_detail` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_supplier_outbound_submit_detail` ENABLE KEYS */;

--
-- Table structure for table `t_supplier_submit_log`
--

DROP TABLE IF EXISTS `t_supplier_submit_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_supplier_submit_log` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `submit_id` bigint NOT NULL COMMENT '提交记录ID',
  `submit_no` varchar(50) DEFAULT NULL COMMENT '提交单号',
  `operation_type` varchar(50) DEFAULT NULL COMMENT '操作类型',
  `operation_content` varchar(500) DEFAULT NULL COMMENT '操作内容',
  `old_status` char(1) DEFAULT NULL COMMENT '原状态',
  `new_status` char(1) DEFAULT NULL COMMENT '新状态',
  `operator_id` bigint DEFAULT NULL COMMENT '操作人ID',
  `operator_name` varchar(50) DEFAULT NULL COMMENT '操作人姓名',
  `operation_time` datetime DEFAULT NULL COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `idx_submit_id` (`submit_id`),
  KEY `idx_operation_time` (`operation_time`)
) ENGINE=InnoDB AUTO_INCREMENT=55 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='供应商提交操作日志表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_supplier_submit_log`
--

/*!40000 ALTER TABLE `t_supplier_submit_log` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_supplier_submit_log` ENABLE KEYS */;

--
-- Table structure for table `t_technical_drawing`
--

DROP TABLE IF EXISTS `t_technical_drawing`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_technical_drawing` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `drawing_no` varchar(50) NOT NULL COMMENT '图纸编号',
  `production_order_id` bigint NOT NULL COMMENT '生产订单ID',
  `production_order_no` varchar(50) DEFAULT NULL COMMENT '生产订单号',
  `drawing_name` varchar(200) DEFAULT NULL COMMENT '图纸名称',
  `drawing_type` varchar(50) DEFAULT NULL COMMENT '图纸类型（总图/详图/加工图）',
  `file_url` varchar(500) NOT NULL COMMENT '文件URL',
  `file_name` varchar(200) DEFAULT NULL COMMENT '文件名',
  `file_size` bigint DEFAULT NULL COMMENT '文件大小（字节）',
  `file_ext` varchar(10) DEFAULT NULL COMMENT '文件扩展名（.dwg/.pdf）',
  `version` varchar(20) DEFAULT 'V1.0' COMMENT '版本号',
  `is_latest` char(1) DEFAULT '1' COMMENT '是否最新版本（0否1是）',
  `prev_version_id` bigint DEFAULT NULL COMMENT '上一版本ID',
  `designer_id` bigint DEFAULT NULL COMMENT '设计人ID',
  `designer_name` varchar(50) DEFAULT NULL COMMENT '设计人姓名',
  `design_date` date DEFAULT NULL COMMENT '设计日期',
  `status` char(1) DEFAULT '0' COMMENT '状态（0草稿 1待审核 2已审核 3已驳回）',
  `reviewer_id` bigint DEFAULT NULL COMMENT '审核人ID',
  `reviewer_name` varchar(50) DEFAULT NULL COMMENT '审核人姓名',
  `review_time` datetime DEFAULT NULL COMMENT '审核时间',
  `review_remark` varchar(500) DEFAULT NULL COMMENT '审核意见',
  `remark` varchar(500) DEFAULT NULL COMMENT '图纸说明',
  `create_by` varchar(50) DEFAULT NULL COMMENT '创建人',
  `create_time` datetime DEFAULT NULL COMMENT '创建时间',
  `del_flag` char(1) DEFAULT '0' COMMENT '删除标志（0正常 1删除）',
  PRIMARY KEY (`id`),
  KEY `idx_production_order_id` (`production_order_id`),
  KEY `idx_drawing_no` (`drawing_no`),
  KEY `idx_create_time` (`create_time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='技术图纸表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_technical_drawing`
--

/*!40000 ALTER TABLE `t_technical_drawing` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_technical_drawing` ENABLE KEYS */;

--
-- Table structure for table `t_warehouse`
--

DROP TABLE IF EXISTS `t_warehouse`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `t_warehouse` (
  `id` int NOT NULL AUTO_INCREMENT COMMENT '主键',
  `pid` int NOT NULL DEFAULT '0' COMMENT '父ID',
  `warehouse_name` varchar(255) NOT NULL COMMENT '仓库名称',
  `warehouse_code` varchar(255) NOT NULL COMMENT '仓库编码',
  `warehouse_abbr` varchar(255) NOT NULL COMMENT '仓库名称缩写',
  `warehouse_admin` varchar(255) DEFAULT NULL COMMENT '仓库管理员',
  `warehouse_admin_mobile` varchar(20) DEFAULT NULL COMMENT '仓库管理员电话',
  `is_enable` tinyint(1) NOT NULL DEFAULT '1' COMMENT '是否启用',
  `is_delete` tinyint(1) NOT NULL DEFAULT '0' COMMENT '是否删除',
  `create_time` datetime NOT NULL COMMENT '创建时间',
  `create_by` bigint NOT NULL COMMENT '创建人',
  `update_time` datetime DEFAULT NULL COMMENT '更新时间',
  `update_by` bigint DEFAULT NULL COMMENT '更新人',
  `delete_time` datetime DEFAULT NULL COMMENT '删除时间',
  `delete_by` bigint DEFAULT NULL COMMENT '删除人',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=1004 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='仓库表';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `t_warehouse`
--

/*!40000 ALTER TABLE `t_warehouse` DISABLE KEYS */;
/*!40000 ALTER TABLE `t_warehouse` ENABLE KEYS */;

--
-- Dumping events for database 'snowflake_erp'
--

--
-- Dumping routines for database 'snowflake_erp'
--
--
-- WARNING: can't read the INFORMATION_SCHEMA.libraries table. It's most probably an old server 8.0.27.
--
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;

-- Dump completed on 2026-08-24 10:09:31
