// Package bom 提供跨服务复用的 BOM「生效份」判定口径。
//
// 为什么需要：技术员重新拆图/重复导入会让同一生产订单挂多份 BOM（t_bom_list 无版本字段，
// 实测订单 115 存在 2 份），而需求侧口径全部按 SUM(t_bom_detail) 聚合——装车清单、构件理论
// 总重、入库进度分母、库存预检需求量、构件状态同步——多份不去重会导致构件数与理论吨翻倍
// （真实 112 支 → 显示 224 支），进而报给甲方的吨位翻倍、采购超量。
//
// 口径（与 warehouse/contract_progress.go 合同级生效份选取保持一致）：
// 已审核(status='2')中 id 最大者为生效份；无已审核份时退化为 id 最大者，
// 退化分支保证 BOM 尚在草稿/待审核阶段时，PC 订单详情与工人接单仍能看到构件清单。
//
// 用法（orderIDExpr 不能含用户输入，只能是 "?" 或外层列名）：
//
//	.Where("b.id = "+bom.EffectiveIDSQL("?"), orderID)        // 已知订单 ID
//	Joins("LEFT JOIN t_bom_list bl ON bl.id = "+bom.EffectiveIDSQL("po.id")) // 相关子查询
package bom

// EffectiveIDSQL 返回「订单唯一生效 BOM」的标量子查询 SQL 片段。
// production_order_id 全局唯一、其下 BOM 同属一个租户，故子查询内不另加 tenant 条件。
func EffectiveIDSQL(orderIDExpr string) string {
	return "(SELECT id FROM t_bom_list WHERE production_order_id = " + orderIDExpr +
		" AND del_flag = '0' ORDER BY (status = '2') DESC, id DESC LIMIT 1)"
}
