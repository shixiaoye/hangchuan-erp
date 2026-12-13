package handler

import (
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
)

// ========== 经营统计（采购/废料/消耗品/劳保 月度汇总） ==========

// BusinessStatsResult 经营统计结果
type BusinessStatsResult struct {
	Purchase   PurchaseStats `json:"purchase"`   // 采购统计
	Scrap      ScrapStats    `json:"scrap"`      // 废料统计（报损出库）
	Consumable ConsumeStats  `json:"consumable"` // 消耗品（分类107）
	Safety     ConsumeStats  `json:"safety"`     // 劳保用品（分类108）
	Trend      []TrendPoint  `json:"trend"`      // 近12月趋势
}

// PurchaseStats 采购统计
type PurchaseStats struct {
	Quantity float64 `json:"quantity"` // 采购数量
	Tonnage  float64 `json:"tonnage"`  // 吨数
	Amount   float64 `json:"amount"`   // 金额
}

// ScrapStats 废料统计
type ScrapStats struct {
	Quantity float64 `json:"quantity"` // 废料数量
	Tonnage  float64 `json:"tonnage"`  // 吨数
	Amount   float64 `json:"amount"`   // 金额
}

// ConsumeStats 消耗品/劳保补充与消耗
type ConsumeStats struct {
	SupplyQty     float64 `json:"supplyQty"`     // 补充数量（入库）
	SupplyAmount  float64 `json:"supplyAmount"`  // 补充金额（当月采购）
	ConsumeQty    float64 `json:"consumeQty"`    // 消耗数量（领料+出库）
	ConsumeAmount float64 `json:"consumeAmount"` // 消耗金额
}

// TrendPoint 月度趋势点
type TrendPoint struct {
	Month          string  `json:"month"`          // YYYY-MM
	PurchaseAmount float64 `json:"purchaseAmount"` // 采购金额
	ScrapAmount    float64 `json:"scrapAmount"`    // 废料金额
	ConsumeAmount  float64 `json:"consumeAmount"`  // 消耗金额（消耗品+劳保）
}

// BusinessStats 经营统计（按月，可指定 year/month，默认当月）
func (h *WarehouseHandler) BusinessStats(c *gin.Context) {
	year := c.DefaultQuery("year", strconv.Itoa(time.Now().Year()))
	month := c.DefaultQuery("month", strconv.Itoa(int(time.Now().Month())))
	if len(month) == 1 {
		month = "0" + month
	}
	monthPrefix := year + "-" + month

	res := BusinessStatsResult{}
	h.statsPurchase(c, monthPrefix, &res.Purchase)
	h.statsScrap(c, monthPrefix, &res.Scrap)
	h.statsConsume(c, monthPrefix, 107, &res.Consumable)
	h.statsConsume(c, monthPrefix, 108, &res.Safety)
	res.Trend = h.statsTrend(c, 12)
	response.Success(c, res)
}

// statsPurchase 采购统计：数量/吨数/金额（状态=已审核/部分收货/已完成）
func (h *WarehouseHandler) statsPurchase(c *gin.Context, monthPrefix string, out *PurchaseStats) {
	cond, targs := h.tenantCondSQL(c, "o")
	// 数量与金额（全部有效明细）
	var row struct {
		Qty    float64
		Amount float64
	}
	h.db.Raw(`SELECT IFNULL(SUM(d.order_quantity),0) Qty, IFNULL(SUM(d.amount),0) Amount
		FROM t_purchase_order_detail d
		JOIN t_purchase_order o ON d.order_id = o.id
		WHERE o.del_flag = 0 AND o.status IN ('1','4','5','6')`+cond+`
		AND DATE_FORMAT(o.order_date, '%Y-%m') = ?`, append(targs, monthPrefix)...).Scan(&row)
	out.Quantity = row.Qty
	out.Amount = row.Amount

	// 吨数：优先 total_weight(kg)，未登记时按单位 kg/t 折算
	var ton struct {
		W float64
	}
	h.db.Raw(`SELECT IFNULL(SUM(
			IFNULL(d.total_weight, CASE
				WHEN d.unit IN ('kg','KG','千克','公斤') THEN d.order_quantity
				WHEN d.unit IN ('t','T','吨') THEN d.order_quantity * 1000
				ELSE 0 END
			)),0)/1000 W
		FROM t_purchase_order_detail d
		JOIN t_purchase_order o ON d.order_id = o.id
		WHERE o.del_flag = 0 AND o.status IN ('1','4','5','6')`+cond+`
		AND DATE_FORMAT(o.order_date, '%Y-%m') = ?`, append(targs, monthPrefix)...).Scan(&ton)
	out.Tonnage = round2(ton.W)
}

// statsScrap 废料统计：报损出库单（outbound_type=3，已出库 status=2）
func (h *WarehouseHandler) statsScrap(c *gin.Context, monthPrefix string, out *ScrapStats) {
	cond, targs := h.tenantCondSQL(c, "o")
	var row struct {
		Qty    float64
		W      float64
		Amount float64
	}
	h.db.Raw(`SELECT IFNULL(SUM(d.actual_quantity),0) Qty,
			IFNULL(SUM(IFNULL(d.total_weight, CASE
				WHEN d.unit IN ('kg','KG','千克','公斤') THEN d.actual_quantity
				WHEN d.unit IN ('t','T','吨') THEN d.actual_quantity * 1000
				ELSE 0 END)),0)/1000 W,
			IFNULL(SUM(d.total_price),0) Amount
		FROM t_outbound_order_detail d
		JOIN t_outbound_order o ON d.outbound_order_id = o.id
		WHERE o.del_flag = '0' AND o.outbound_type = '3' AND o.status IN ('2','4')`+cond+`
		AND DATE_FORMAT(o.actual_outbound_time, '%Y-%m') = ?`, append(targs, monthPrefix)...).Scan(&row)
	out.Quantity = round2(row.Qty)
	out.Tonnage = round2(row.W)
	out.Amount = round2(row.Amount)
}

// statsConsume 消耗品/劳保统计（按物料分类）
// 补充=入库数量（入库金额入库单无字段，用当月采购金额近似）；
// 消耗=领料实际数量+出库实际数量，金额=出库金额+领料按最近采购单价估算
func (h *WarehouseHandler) statsConsume(c *gin.Context, monthPrefix string, categoryID int64, out *ConsumeStats) {
	cond, targs := h.tenantCondSQL(c, "o")
	// 补充数量：入库明细（入库已完成 status=2）
	var supplyQty float64
	h.db.Raw(`SELECT IFNULL(SUM(d.inbound_quantity),0) FROM t_inbound_order_detail d
		JOIN t_inbound_order o ON d.inbound_order_id = o.id
		JOIN t_material m ON d.material_id = m.id
		WHERE o.del_flag = '0' AND o.status IN ('2','4') AND m.category_id = ?`+cond+`
		AND DATE_FORMAT(o.inbound_date, '%Y-%m') = ?`, append(append([]interface{}{categoryID}, targs...), monthPrefix)...).Scan(&supplyQty)
	out.SupplyQty = round2(supplyQty)

	// 补充金额：当月该分类物料采购明细金额
	var supplyAmount float64
	h.db.Raw(`SELECT IFNULL(SUM(d.amount),0) FROM t_purchase_order_detail d
		JOIN t_purchase_order o ON d.order_id = o.id
		JOIN t_material m ON d.material_id = m.id
		WHERE o.del_flag = 0 AND o.status IN ('1','4','5','6') AND m.category_id = ?`+cond+`
		AND DATE_FORMAT(o.order_date, '%Y-%m') = ?`, append(append([]interface{}{categoryID}, targs...), monthPrefix)...).Scan(&supplyAmount)
	out.SupplyAmount = round2(supplyAmount)

	// 消耗数量与金额（出库单，含报损）
	var consume struct {
		Qty    float64
		Amount float64
	}
	h.db.Raw(`SELECT IFNULL(SUM(d.actual_quantity),0) Qty, IFNULL(SUM(d.total_price),0) Amount
		FROM t_outbound_order_detail d
		JOIN t_outbound_order o ON d.outbound_order_id = o.id
		JOIN t_material m ON d.material_id = m.id
		WHERE o.del_flag = '0' AND o.status IN ('2','4') AND m.category_id = ?`+cond+`
		AND DATE_FORMAT(o.actual_outbound_time, '%Y-%m') = ?`, append(append([]interface{}{categoryID}, targs...), monthPrefix)...).Scan(&consume)

	// 领料实际数量 + 金额估算（按物料最近采购单价）
	// 已领料(3)在确认领料时就已扣库存，只是没有完成日期，所以按 pick_time 兜底归月；
	// 只看 actual_requisition_date 会把“已领料未点完成”的单据整月漏掉。
	var reqs []struct {
		Qty   float64
		MatID int64
	}
	condR, targsR := h.tenantCondSQL(c, "r")
	h.db.Raw(`SELECT IFNULL(SUM(d.actual_quantity),0) Qty, d.material_id MatID
		FROM t_material_requisition_detail d
		JOIN t_material_requisition r ON d.requisition_id = r.id
		JOIN t_material m ON d.material_id = m.id
		WHERE r.del_flag = '0' AND r.status IN ('3','4') AND m.category_id = ?`+condR+`
		AND DATE_FORMAT(COALESCE(r.actual_requisition_date, r.pick_time), '%Y-%m') = ?
		GROUP BY d.material_id`, append(append([]interface{}{categoryID}, targsR...), monthPrefix)...).Scan(&reqs)

	reqQty := 0.0
	reqAmount := 0.0
	for _, r := range reqs {
		reqQty += r.Qty
		// 最近采购单价
		var price float64
		condP, targsP := h.tenantCondSQL(c, "o")
		h.db.Raw(`SELECT d.unit_price FROM t_purchase_order_detail d
			JOIN t_purchase_order o ON d.order_id = o.id
			WHERE d.material_id = ? AND o.del_flag = 0 AND o.status IN ('1','4','5','6') AND d.unit_price > 0`+condP+`
			ORDER BY o.order_date DESC, o.id DESC LIMIT 1`, append([]interface{}{r.MatID}, targsP...)...).Scan(&price)
		reqAmount += r.Qty * price
	}
	out.ConsumeQty = round2(consume.Qty + reqQty)
	out.ConsumeAmount = round2(consume.Amount + reqAmount)
}

// statsTrend 近N月趋势（采购金额/废料金额/消耗金额）
// 消耗金额 = 出库单金额 + 领料按最近采购单价估算的金额，和经营统计卡口径保持一致。
func (h *WarehouseHandler) statsTrend(c *gin.Context, months int) []TrendPoint {
	cond, targs := h.tenantCondSQL(c, "o")
	condR, targsR := h.tenantCondSQL(c, "r")
	points := make([]TrendPoint, 0, months)
	now := time.Now()
	for i := months - 1; i >= 0; i-- {
		m := now.AddDate(0, -i, 0)
		prefix := m.Format("2006-01")
		p := TrendPoint{Month: prefix}

		var purchase float64
		h.db.Raw(`SELECT IFNULL(SUM(d.amount),0) FROM t_purchase_order_detail d
			JOIN t_purchase_order o ON d.order_id = o.id
			WHERE o.del_flag = 0 AND o.status IN ('1','4','5','6')`+cond+`
			AND DATE_FORMAT(o.order_date, '%Y-%m') = ?`, append(targs, prefix)...).Scan(&purchase)
		p.PurchaseAmount = round2(purchase)

		var scrap float64
		h.db.Raw(`SELECT IFNULL(SUM(d.total_price),0) FROM t_outbound_order_detail d
			JOIN t_outbound_order o ON d.outbound_order_id = o.id
			WHERE o.del_flag = '0' AND o.outbound_type = '3' AND o.status IN ('2','4')`+cond+`
			AND DATE_FORMAT(o.actual_outbound_time, '%Y-%m') = ?`, append(targs, prefix)...).Scan(&scrap)
		p.ScrapAmount = round2(scrap)

		// 出库与领料合并成一条 UNION，领料单价取该物料最近一次有效采购单价
		var consume float64
		// 占位符顺序：出库租户参数 → 出库月份 → 领料租户参数 → 领料月份
		consumeArgs := make([]interface{}, 0, len(targs)+len(targsR)+2)
		consumeArgs = append(consumeArgs, targs...)
		consumeArgs = append(consumeArgs, prefix)
		consumeArgs = append(consumeArgs, targsR...)
		consumeArgs = append(consumeArgs, prefix)
		h.db.Raw(`SELECT IFNULL(SUM(x.amount),0) FROM (
			SELECT d.total_price amount
			FROM t_outbound_order_detail d
			JOIN t_outbound_order o ON d.outbound_order_id = o.id
			JOIN t_material m ON d.material_id = m.id
			WHERE o.del_flag = '0' AND o.status IN ('2','4') AND m.category_id IN (107,108)`+cond+`
				AND DATE_FORMAT(o.actual_outbound_time, '%Y-%m') = ?
			UNION ALL
			SELECT d.actual_quantity * IFNULL((
				SELECT pod.unit_price FROM t_purchase_order_detail pod
				JOIN t_purchase_order po ON pod.order_id = po.id
				WHERE pod.material_id = d.material_id AND po.del_flag = 0
					AND po.status IN ('1','4','5','6') AND pod.unit_price > 0
				ORDER BY po.order_date DESC, po.id DESC LIMIT 1), 0) amount
			FROM t_material_requisition_detail d
			JOIN t_material_requisition r ON d.requisition_id = r.id
			JOIN t_material m ON d.material_id = m.id
			WHERE r.del_flag = '0' AND r.status IN ('3','4') AND m.category_id IN (107,108)`+condR+`
				AND DATE_FORMAT(COALESCE(r.actual_requisition_date, r.pick_time), '%Y-%m') = ?
		) x`, consumeArgs...).Scan(&consume)
		p.ConsumeAmount = round2(consume)

		points = append(points, p)
	}
	return points
}

// tenantCondSQL 返回租户过滤 SQL 片段与参数（非管理员强制租户；管理员看全部返回空）
func (h *WarehouseHandler) tenantCondSQL(c *gin.Context, alias string) (string, []interface{}) {
	if tid, enforce := tenant.FromRequest(c); enforce {
		return " AND " + alias + ".tenant_id = ?", []interface{}{tid}
	}
	return "", nil
}

func round2(v float64) float64 {
	return float64(int(v*100+0.5)) / 100
}
