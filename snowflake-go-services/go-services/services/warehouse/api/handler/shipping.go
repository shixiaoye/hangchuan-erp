package handler

import (
	"fmt"
	"math"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/bom"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	wh "github.com/snowflake/erp/services/warehouse/model"
	"gorm.io/gorm"
)

// ========== 发货单（发货人员按构件登记车辆发货） ==========
// 说明：一张发货单=一辆车（车牌/司机/电话），按构件单击累加发货数量；
//       预估重量(吨)=单重(kg)*数量/1000；同构件累加校验：已发+本次<=构件需求数量。
//       与出库单(t_outbound_order)并行独立。

// ListShippingOrders 可发货生产订单列表（发货人员按项目/合同/订单定位构件）
// 支持 keyword（订单号/产品名/客户）与 projectName 筛选
func (h *WarehouseHandler) ListShippingOrders(c *gin.Context) {
	keyword := c.Query("keyword")
	projectName := c.Query("projectName")
	status := c.Query("status")

	query := h.db.Table("t_production_order po").
		Select("po.id, po.order_no, po.contract_id, po.contract_no, po.customer_name, po.product_name, po.status, bl.project_name").
		// 只关联生效份：直接 JOIN status='2' 在订单有多份已审核 BOM 时会让订单列表出现重复行
		Joins("LEFT JOIN t_bom_list bl ON bl.id = " + bom.EffectiveIDSQL("po.id")).
		Where("po.del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("po.tenant_id = ?", tid)
	}
	if status != "" {
		query = query.Where("po.status IN ?", strings.Split(status, ","))
	}
	if keyword != "" {
		query = query.Where("(po.order_no LIKE ? OR po.product_name LIKE ? OR po.customer_name LIKE ?)", "%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	if projectName != "" {
		query = query.Where("bl.project_name LIKE ?", "%"+projectName+"%")
	}
	var orders []map[string]interface{}
	query.Group("po.id").Order("po.create_time DESC").Limit(500).Find(&orders)
	response.Success(c, orders)
}

// ShippingComponents 订单构件清单（含可发数量：需求-已累计发货）
func (h *WarehouseHandler) ShippingComponents(c *gin.Context) {
	orderID, _ := strconv.ParseInt(c.Query("orderId"), 10, 64)
	if orderID <= 0 {
		response.BadRequest(c, "缺少订单ID")
		return
	}
	var order struct {
		TenantID    int64  `gorm:"column:tenant_id"`
		ProductName string `gorm:"column:product_name"`
	}
	if err := h.db.Table("t_production_order").Where("id = ?", orderID).Take(&order).Error; err != nil {
		response.Error(c, 500, "订单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权访问该订单")
		return
	}

	var comps []struct {
		ID               int64   `gorm:"column:id"`
		MaterialCode     string  `gorm:"column:material_code"`
		ProductName      string  `gorm:"column:product_name"`
		Spec             string  `gorm:"column:specification"`
		Unit             string  `gorm:"column:unit"`
		UnitWeight       float64 `gorm:"column:unit_weight"`
		RequiredQuantity float64 `gorm:"column:required_quantity"`
	}
	query := h.db.Table("t_bom_detail d").
		Joins("JOIN t_bom_list b ON d.bom_id = b.id").
		Where("b.production_order_id = ? AND b.del_flag = 0", orderID).
		// 装车清单是报给甲方的依据，必须只取生效份，否则重复导入的 BOM 会让构件翻倍
		Where("b.id = "+bom.EffectiveIDSQL("?"), orderID).
		Where("(d.detail_type = '1')")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("b.tenant_id = ?", tid)
	}
	if err := query.Order("d.sort_order ASC, d.id ASC").Find(&comps).Error; err != nil {
		response.Error(c, 500, "构件清单查询失败: "+err.Error())
		return
	}

	// 已累计发货数量（status!=9 的发货单）
	shipped := make(map[int64]float64)
	var shippedRows []struct {
		BomDetailID int64   `gorm:"column:bom_detail_id"`
		Total       float64 `gorm:"column:total"`
	}
	h.db.Table("t_shipping_order_detail sd").
		Joins("JOIN t_shipping_order so ON sd.shipping_order_id = so.id").
		Where("so.production_order_id = ? AND so.status != '9' AND so.del_flag = '0'", orderID).
		Select("sd.bom_detail_id, SUM(sd.ship_qty) AS total").
		Group("sd.bom_detail_id").Scan(&shippedRows)
	for _, r := range shippedRows {
		shipped[r.BomDetailID] = r.Total
	}

	type compRow struct {
		BomDetailID      int64   `json:"bomDetailId"`
		ComponentCode    string  `json:"componentCode"`
		ProductName      string  `json:"productName"`
		Spec             string  `json:"spec"`
		Unit             string  `json:"unit"`
		UnitWeight       float64 `json:"unitWeight"`
		RequiredQuantity float64 `json:"requiredQuantity"`
		ShippedQty       float64 `json:"shippedQty"`
		AvailableQty     float64 `json:"availableQty"`
	}
	rows := make([]compRow, 0, len(comps))
	for _, c2 := range comps {
		s := shipped[c2.ID]
		avail := c2.RequiredQuantity - s
		if avail < 0 {
			avail = 0
		}
		rows = append(rows, compRow{
			BomDetailID:      c2.ID,
			ComponentCode:    c2.MaterialCode,
			ProductName:      c2.ProductName,
			Spec:             c2.Spec,
			Unit:             c2.Unit,
			UnitWeight:       c2.UnitWeight,
			RequiredQuantity: c2.RequiredQuantity,
			ShippedQty:       s,
			AvailableQty:     avail,
		})
	}
	response.Success(c, rows)
}

// ListShippings 发货单分页列表
func (h *WarehouseHandler) ListShippings(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "20"))
	status := c.Query("status")
	keyword := c.Query("keyword")

	var total int64
	query := h.db.Where("del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if keyword != "" {
		query = query.Where("(shipping_no LIKE ? OR production_order_no LIKE ? OR license_plate LIKE ? OR customer_name LIKE ?)",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	query.Model(&wh.WhShippingOrder{}).Count(&total)
	var list []wh.WhShippingOrder
	// 同一生产订单的多张发货单必须相邻，前端才能把订单/项目列纵向合并
	query.Offset((page - 1) * size).Limit(size).Order("production_order_id DESC, create_time DESC").Find(&list)
	for i := range list {
		h.fillShippingDisplay(&list[i])
	}
	response.SuccessPage(c, list, total, page, size)
}

// ShippingStats 发货单统计（全部/待发货/已发货）
func (h *WarehouseHandler) ShippingStats(c *gin.Context) {
	// 每次独立构建查询，避免 GORM Where 条件在同一条 query 上累积导致误统计
	countByStatus := func(status string) int64 {
		var n int64
		q := h.db.Model(&wh.WhShippingOrder{}).Where("del_flag = '0'")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		if status != "" {
			q = q.Where("status = ?", status)
		}
		q.Count(&n)
		return n
	}
	total := countByStatus("")
	pending := countByStatus("0")
	done := countByStatus("1")
	// pending/done 为 APP 端沿用字段，pendingCount/doneCount 为 PC 端统计卡字段，双写避免两端口径不一致
	response.Success(c, gin.H{
		"total":        total,
		"pending":      pending,
		"done":         done,
		"pendingCount": pending,
		"doneCount":    done,
	})
}

// GetShipping 发货单详情（含明细）
func (h *WarehouseHandler) GetShipping(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var order wh.WhShippingOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&order).Error; err != nil {
		response.Error(c, 500, "发货单不存在")
		return
	}
	if !tenant.TenantAccessible(c, order.TenantID) {
		response.Forbidden(c, "无权访问该发货单")
		return
	}
	h.fillShippingDisplay(&order)
	var details []wh.WhShippingDetail
	h.db.Where("shipping_order_id = ?", id).Find(&details)
	order.DetailList = details
	response.Success(c, order)
}

// CreateShipping 创建发货单
// body: { productionOrderId, warehouseId, licensePlate, driverName, driverPhone,
//
//	deliveryDate, remark, details: [{bomDetailId, shipQty}] }
func (h *WarehouseHandler) CreateShipping(c *gin.Context) {
	// 用 DTO 接收（deliveryDate 为 YYYY-MM-DD 字符串，time.Time 无法直接解析），再映射
	var body struct {
		ProductionOrderID int64  `json:"productionOrderId"`
		WarehouseID       int64  `json:"warehouseId"`
		LicensePlate      string `json:"licensePlate"`
		DriverName        string `json:"driverName"`
		DriverPhone       string `json:"driverPhone"`
		DeliveryDate      string `json:"deliveryDate"`
		Remark            string `json:"remark"`
		DetailList        []struct {
			BomDetailID int64   `json:"bomDetailId"`
			ShipQty     float64 `json:"shipQty"`
		} `json:"detailList"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		response.BadRequest(c, "参数错误: "+err.Error())
		return
	}
	if body.ProductionOrderID <= 0 {
		response.BadRequest(c, "请选择生产订单")
		return
	}
	if len(body.DetailList) == 0 {
		response.BadRequest(c, "发货构件不能为空")
		return
	}
	var req wh.WhShippingOrder
	req.ProductionOrderID = body.ProductionOrderID
	req.WarehouseID = body.WarehouseID
	req.LicensePlate = body.LicensePlate
	req.DriverName = body.DriverName
	req.DriverPhone = body.DriverPhone
	req.Remark = body.Remark
	if body.DeliveryDate != "" {
		t, err := time.ParseInLocation("2006-01-02", body.DeliveryDate, time.Local)
		if err != nil {
			if t2, err2 := time.Parse(time.RFC3339, body.DeliveryDate); err2 == nil {
				req.DeliveryDate = &t2
			} else {
				response.BadRequest(c, "发货日期格式错误，应为 YYYY-MM-DD")
				return
			}
		} else {
			req.DeliveryDate = &t
		}
	}
	req.DetailList = make([]wh.WhShippingDetail, 0, len(body.DetailList))
	for _, d := range body.DetailList {
		req.DetailList = append(req.DetailList, wh.WhShippingDetail{
			BomDetailID: d.BomDetailID,
			ShipQty:     d.ShipQty,
		})
	}
	req.TenantID = tenant.BodyTenantID(c, req.TenantID)
	req.ShippingNo = h.generateShippingNo()
	req.Status = "0"
	req.CreateTime = time.Now()
	req.CreateBy = usernameFromContext(c)

	// 补全订单/合同/项目信息
	if err := h.enrichShippingOrder(c, &req); err != nil {
		response.BadRequest(c, err.Error())
		return
	}

	// 构件明细校验 + 合并同构件 + 预估重量 + 防超发
	if err := h.enrichShippingDetails(&req); err != nil {
		response.BadRequest(c, err.Error())
		return
	}
	h.fillShippingSummary(&req)

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&req).Error; err != nil {
			return err
		}
		for i := range req.DetailList {
			req.DetailList[i].ShippingOrderID = req.ID
			req.DetailList[i].ShippingNo = req.ShippingNo
		}
		return tx.Create(&req.DetailList).Error
	})
	if err != nil {
		response.Error(c, 500, "创建发货单失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "创建成功", gin.H{"id": req.ID, "shippingNo": req.ShippingNo})
}

// ConfirmShipping 确认发货（0→1），记录发货人与时间
func (h *WarehouseHandler) ConfirmShipping(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var exist wh.WhShippingOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "发货单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该发货单")
		return
	}
	if exist.Status != "0" {
		response.Error(c, 500, "只有待发货状态的发货单才能确认发货")
		return
	}
	// 发货前复查防超发（防止并发/重复创建后超发）
	var details []wh.WhShippingDetail
	h.db.Where("shipping_order_id = ?", id).Find(&details)
	if err := h.checkShippingShipLimit(&exist, details); err != nil {
		response.Error(c, 500, err.Error())
		return
	}
	now := time.Now()
	operatorID := userIDFromContext(c)
	operatorName := h.operatorDisplayName(operatorID, usernameFromContext(c))
	err := h.db.Model(&wh.WhShippingOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status":               "1",
		"outbound_person_id":   operatorID,
		"outbound_person_name": operatorName,
		"outbound_time":        now,
		"update_time":          now,
	}).Error
	if err != nil {
		response.Error(c, 500, "确认发货失败: "+err.Error())
		return
	}
	// 回写生产订单交付进度：部分发货也要体现在进度上；构件全部发出时自动完成
	h.syncOrderDeliveryProgress(exist.ProductionOrderID, operatorID, operatorName)
	response.Success(c, nil)
}

// syncOrderDeliveryProgress 确认发货后回写生产订单交付进度。
// 做两件事：
//  1. 部分发货：完成进度按「已确认发货单理论吨 ÷ 生效清单理论吨」回写（吨口径，与订单生产数量同单位），
//     只增不减，避免把生产入库或人工更新过的进度降回去；
//  2. 构件全部发出（支数账满）：把订单推进到「已完成」（status=5）。
//
// 为何必须回写：生产端工人只领任务、不报工也不点完成，若进度只在全部发完时一步跳到 100%，
// 中途在生产订单里完全看不到交付进展。
// 完成判定用支数不用吨：吨是理论派生量、与实际有 ±3% 浮动（已由交付进度告警），
// 「生效清单的构件支数全部发出」才是交付完成的事实。
// 已发只计已确认发货单（status='1'），草稿单（0）不计。
func (h *WarehouseHandler) syncOrderDeliveryProgress(orderID int64, operatorID int64, operatorName string) {
	if orderID <= 0 {
		return
	}
	var required float64
	h.db.Table("t_bom_detail d").
		Joins("JOIN t_bom_list b ON d.bom_id = b.id").
		Where("b.production_order_id = ? AND b.del_flag = '0' AND d.detail_type = '1'", orderID).
		Where("b.id = "+bom.EffectiveIDSQL("?"), orderID).
		Select("COALESCE(SUM(d.required_quantity), 0)").Row().Scan(&required)
	if required <= 0 {
		return // 尚未导入构件清单，无从判定
	}
	var shipped float64
	h.db.Table("t_shipping_order_detail sd").
		Joins("JOIN t_shipping_order so ON sd.shipping_order_id = so.id").
		Where("so.production_order_id = ? AND so.status = '1' AND so.del_flag = '0'", orderID).
		Select("COALESCE(SUM(sd.ship_qty), 0)").Row().Scan(&shipped)

	now := time.Now()
	var cur struct {
		Status            string  `gorm:"column:status"`
		OrderNo           string  `gorm:"column:order_no"`
		ProductQuantity   float64 `gorm:"column:product_quantity"`
		CompletionRate    float64 `gorm:"column:completion_rate"`
		CompletedQuantity float64 `gorm:"column:completed_quantity"`
	}
	if err := h.db.Table("t_production_order").
		Select("status, order_no, product_quantity, completion_rate, completed_quantity").
		Where("id = ? AND del_flag = '0'", orderID).Take(&cur).Error; err != nil {
		return
	}
	// 已完成、已取消的单不回写进度（取消单不能被发货重新点亮）
	if cur.Status != "5" && cur.Status != "9" {
		var shippedTon, totalTon float64
		h.db.Table("t_shipping_order").
			Where("production_order_id = ? AND status = '1' AND del_flag = '0'", orderID).
			Select("COALESCE(SUM(total_weight_ton), 0)").Scan(&shippedTon)
		h.db.Table("t_bom_detail d").
			Joins("JOIN t_bom_list b ON d.bom_id = b.id").
			Where("b.production_order_id = ? AND b.del_flag = '0' AND d.detail_type = '1'", orderID).
			Where("b.id = "+bom.EffectiveIDSQL("?"), orderID).
			Select("COALESCE(SUM(d.total_weight), 0) / 1000").Scan(&totalTon)
		if totalTon > 0 {
			shippedTon = math.Round(shippedTon*100) / 100
			rate := math.Round(shippedTon*10000/totalTon) / 100 // 列是 decimal(5,2)，先按两位小数落库
			if rate > 100 {
				rate = 100
			}
			updates := make(map[string]interface{}, 3)
			if rate > cur.CompletionRate {
				updates["completion_rate"] = rate
			}
			// 已发吨数只增不减：正常流程里生产入库累计吨 ≥ 发货吨，这里不会覆盖入库口径
			if shippedTon > cur.CompletedQuantity {
				updates["completed_quantity"] = shippedTon
			}
			if len(updates) > 0 {
				updates["update_time"] = now
				h.db.Table("t_production_order").Where("id = ?", orderID).Updates(updates)
			}
		}
	}
	if shipped+0.001 < required {
		return
	}
	// 只从待审核/已审核/生产中推进；已完成、已取消不动
	if cur.Status != "2" && cur.Status != "3" && cur.Status != "4" {
		return
	}
	res := h.db.Table("t_production_order").Where("id = ?", orderID).Updates(map[string]interface{}{
		"status":             "5",
		"completion_rate":    100,
		"completed_quantity": cur.ProductQuantity,
		"actual_end_date":    now,
		"update_time":        now,
	})
	if res.Error != nil || res.RowsAffected == 0 {
		return
	}
	// 走同一张流转日志表，口径与人工 CompleteOrder 一致，事后能分辨是谁推的
	h.db.Table("t_production_order_status_log").Create(map[string]interface{}{
		"production_order_id": orderID,
		"order_no":            cur.OrderNo,
		"old_status":          cur.Status,
		"new_status":          "5",
		"operator_id":         operatorID,
		"operator_name":       operatorName,
		"operation_time":      now,
		"operation_remark":    "构件已全部发出（" + strconv.FormatFloat(required, 'f', 0, 64) + " 支），系统自动标记生产完成",
	})
}

// CancelShipping 取消发货单（→9）
func (h *WarehouseHandler) CancelShipping(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var exist wh.WhShippingOrder
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "发货单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该发货单")
		return
	}
	if exist.Status == "1" {
		response.Error(c, 500, "已发货的发货单不能取消")
		return
	}
	if exist.Status == "9" {
		response.Error(c, 500, "发货单已取消")
		return
	}
	now := time.Now()
	err := h.db.Model(&wh.WhShippingOrder{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status": "9", "remark": exist.Remark, "update_time": now,
	}).Error
	if err != nil {
		response.Error(c, 500, "取消发货单失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// ========== 内部工具方法 ==========

// generateShippingNo 生成发货单号 SH+yyyyMMdd+4位序号
func (h *WarehouseHandler) generateShippingNo() string {
	dateStr := time.Now().Format("20060102")
	prefix := "SH" + dateStr
	var maxNo string
	h.db.Model(&wh.WhShippingOrder{}).Where("shipping_no LIKE ?", prefix+"%").
		Order("shipping_no DESC").Limit(1).Pluck("shipping_no", &maxNo)
	seq := 1
	if len(maxNo) > len(prefix) {
		if n, err := strconv.Atoi(maxNo[len(prefix):]); err == nil {
			seq = n + 1
		}
	}
	return fmt.Sprintf("%s%04d", prefix, seq)
}

// enrichShippingOrder 补全订单/合同/项目信息（产品、客户、收货地址、合同号、项目名）
func (h *WarehouseHandler) enrichShippingOrder(c *gin.Context, req *wh.WhShippingOrder) error {
	var prod struct {
		OrderNo      string `gorm:"column:order_no"`
		ContractID   int64  `gorm:"column:contract_id"`
		ContractNo   string `gorm:"column:contract_no"`
		ProductName  string `gorm:"column:product_name"`
		CustomerName string `gorm:"column:customer_name"`
		TenantID     int64  `gorm:"column:tenant_id"`
	}
	if err := h.db.Table("t_production_order").Where("id = ?", req.ProductionOrderID).Take(&prod).Error; err != nil {
		return fmt.Errorf("生产订单不存在")
	}
	// 越权防护放在覆写租户之前：否则非超管用户给别的租户的生产订单建单时会“成功”
	if !tenant.TenantAccessible(c, prod.TenantID) {
		return fmt.Errorf("无权对该生产订单发货")
	}
	req.ProductionOrderNo = prod.OrderNo
	req.ContractID = prod.ContractID
	req.ContractNo = prod.ContractNo
	req.ProductName = prod.ProductName
	req.CustomerName = prod.CustomerName
	// 租户归属一律以生产订单为准（不是请求租户）：发货单是生产订单的下游单据，
	// 若沿用请求租户，超管 PC 建单会被存成默认租户 1，随后按产品名查成品物料（tenant_id=4）查不到，
	// 报“成品物料不存在”；即使查得到也会形成跨租户孤儿数据，租户列表里再也看不到这张单。
	// 生产订单缺 tenant_id（脏数据）时才保留请求租户兑底。
	if prod.TenantID > 0 {
		req.TenantID = prod.TenantID
	}

	// 项目名（生效 BOM）与收货地址（合同/客户）在创建时落库，列表和详情直接可用
	h.fillShippingDisplay(req)
	return nil
}

// fillShippingDisplay 补全发货单展示字段（项目名、收货地址、发货人）。
// 历史单项目名为空：早期版本用 Pluck 取单列（GORM 只支持切片目标）会静默失败；
// 收货地址为空：合同未填交付地址；发货人可能存了英文登录名；
// 列表/详情读取时统一兜底，避免旧单一直显示空白。
func (h *WarehouseHandler) fillShippingDisplay(order *wh.WhShippingOrder) {
	if order == nil {
		return
	}
	if order.ProjectName == "" && order.ProductionOrderID > 0 {
		h.db.Table("t_bom_list").
			Where("production_order_id = ? AND del_flag = '0' AND project_name != ''", order.ProductionOrderID).
			Where("id = "+bom.EffectiveIDSQL("?"), order.ProductionOrderID).
			Select("project_name").Limit(1).Row().Scan(&order.ProjectName)
	}
	if order.DeliveryAddress == "" && order.ContractID > 0 {
		// 合同交付地址 → 客户收货地址 → 客户公司地址（合同页选客户时会默认带出客户地址，旧合同可能未落库）
		h.db.Table("t_contract c").
			Select("COALESCE(NULLIF(c.delivery_address, ''), NULLIF(comp.receiving_address, ''), comp.company_address, '')").
			Joins("LEFT JOIN t_company comp ON comp.id = c.customer_id").
			Where("c.id = ?", order.ContractID).
			Limit(1).Row().Scan(&order.DeliveryAddress)
	}
	if order.OutboundPersonID > 0 {
		order.OutboundPersonName = h.operatorDisplayName(order.OutboundPersonID, order.OutboundPersonName)
	}
}

// operatorDisplayName 取用户中文昵称。
// PC 端登录由 cztsy BFF 签发令牌，其中不含昵称，网关注入的 X-User-Nick 实际是登录名
// （如 hc_admin），确认发货时会存成英文；这里按用户 ID 回查昵称，查不到才用上下文名称兜底。
func (h *WarehouseHandler) operatorDisplayName(userID int64, fallback string) string {
	if userID > 0 {
		var nick string
		h.db.Table("bff_user").Where("id = ?", userID).Select("nick_name").Limit(1).Row().Scan(&nick)
		if strings.TrimSpace(nick) != "" {
			return nick
		}
	}
	return fallback
}

// enrichShippingDetails 构件明细校验：
// 校验构件属于该订单、未超发（已发+本次<=需求），带出编号/名称/规格/单重，
// material_id 回填为订单成品物料；预估重量吨=单重*数量/1000；合并同构件累加。
func (h *WarehouseHandler) enrichShippingDetails(req *wh.WhShippingOrder) error {
	// 合并同构件：同一 bomDetailId 累加数量
	merged := make(map[int64]*wh.WhShippingDetail)
	order := make([]int64, 0)
	for i := range req.DetailList {
		d := req.DetailList[i]
		if d.BomDetailID <= 0 {
			return fmt.Errorf("构件明细ID不能为空")
		}
		if d.ShipQty <= 0 {
			continue
		}
		if ex, ok := merged[d.BomDetailID]; ok {
			ex.ShipQty += d.ShipQty
		} else {
			cp := d
			merged[d.BomDetailID] = &cp
			order = append(order, d.BomDetailID)
		}
	}
	if len(order) == 0 {
		return fmt.Errorf("发货数量必须大于0")
	}

	// 成品物料（按产品名）：仅作明细关联参考，发货单不扣库存，查不到不能阻断建单。
	// 未做生产入库的订单还没有成品物料档案（成品物料由生产入库按同一规则自动建码），
	// 此前直接返回“成品物料不存在”，导致这类订单完全无法提交发货单。
	// 查到则回填 material_id 便于后续对账，查不到保持 0。
	matID, _ := h.findProductMaterialID(req.TenantID, req.ProductName)

	var details []wh.WhShippingDetail
	for _, bomID := range order {
		d := merged[bomID]
		var comp struct {
			MaterialCode string  `gorm:"column:material_code"`
			ProductName  string  `gorm:"column:product_name"`
			Spec         string  `gorm:"column:specification"`
			Unit         string  `gorm:"column:unit"`
			UnitWeight   float64 `gorm:"column:unit_weight"`
			RequiredQty  float64 `gorm:"column:required_quantity"`
		}
		err := h.db.Table("t_bom_detail d").
			Select("d.material_code, d.product_name, d.specification, d.unit, d.unit_weight, d.required_quantity").
			Joins("JOIN t_bom_list b ON d.bom_id = b.id").
			Where("d.id = ? AND b.production_order_id = ? AND d.detail_type = '1'", bomID, req.ProductionOrderID).
			Take(&comp).Error
		if err != nil {
			return fmt.Errorf("构件(id=%d)不存在或不属于该生产订单", bomID)
		}
		// 防超发：已发 + 本次 <= 需求（同构件累加）
		shipped := h.shippedQtyForComponent(bomID)
		if shipped+d.ShipQty > comp.RequiredQty {
			return fmt.Errorf("构件[%s]发货超限：已发 %.2f + 本次 %.2f 超过需求 %.2f", comp.MaterialCode, shipped, d.ShipQty, comp.RequiredQty)
		}
		unitW := comp.UnitWeight
		d.MaterialID = matID
		d.ComponentCode = comp.MaterialCode
		d.MaterialName = comp.ProductName
		d.Spec = comp.Spec
		d.Unit = comp.Unit
		d.UnitWeight = unitW
		d.WeightTon = unitW * d.ShipQty / 1000
		details = append(details, *d)
	}
	req.DetailList = details
	return nil
}

// shippedQtyForComponent 该构件已累计发货数量（status!=9 的发货单）
func (h *WarehouseHandler) shippedQtyForComponent(bomDetailID int64) float64 {
	var total float64
	h.db.Table("t_shipping_order_detail sd").
		Joins("JOIN t_shipping_order so ON sd.shipping_order_id = so.id").
		Where("sd.bom_detail_id = ? AND so.status != '9' AND so.del_flag = '0'", bomDetailID).
		Select("COALESCE(SUM(sd.ship_qty), 0)").Scan(&total)
	return total
}

// checkShippingShipLimit 发货前复查防超发（创建后、确认前二次校验）
func (h *WarehouseHandler) checkShippingShipLimit(exist *wh.WhShippingOrder, details []wh.WhShippingDetail) error {
	for _, d := range details {
		if d.BomDetailID <= 0 {
			continue
		}
		var reqQty float64
		h.db.Table("t_bom_detail").Where("id = ?", d.BomDetailID).Pluck("required_quantity", &reqQty)
		// 减去当前单自身数量再校验总已发
		shipped := h.shippedQtyForComponent(d.BomDetailID)
		if shipped > reqQty {
			return fmt.Errorf("构件[%s]发货超限：已发 %.2f 超过需求 %.2f", d.ComponentCode, shipped, reqQty)
		}
	}
	return nil
}

// fillShippingSummary 汇总发货单统计信息（件数/种数/预估重量吨）
func (h *WarehouseHandler) fillShippingSummary(order *wh.WhShippingOrder) {
	order.TotalVariety = len(order.DetailList)
	totalQty, totalTon := 0.0, 0.0
	for _, d := range order.DetailList {
		totalQty += d.ShipQty
		totalTon += d.WeightTon
	}
	order.TotalQuantity = totalQty
	order.TotalWeightTon = totalTon
}

// usernameFromContext 取当前操作人名。
// 优先网关注入的 X-User-Name 头：warehouse 服务未挂 auth middleware，只 c.Get("username")
// 永远为空，表现为 create_by / 发货人 / 自动完成的操作人全部空白（审计断链）。
// context 取值作为本地直调服务（不走网关）时的兼容兑底。
func usernameFromContext(c *gin.Context) string {
	if s := c.GetHeader("X-User-Nick"); s != "" {
		return s
	}
	if s := c.GetHeader("X-User-Name"); s != "" {
		return s
	}
	if v, ok := c.Get("nickName"); ok {
		if s, ok := v.(string); ok && s != "" {
			return s
		}
	}
	if v, ok := c.Get("username"); ok {
		if s, ok := v.(string); ok {
			return s
		}
	}
	return ""
}

// userIDFromContext 取当前操作人ID（同样优先从请求头取）
func userIDFromContext(c *gin.Context) int64 {
	if s := c.GetHeader("X-User-Id"); s != "" {
		if id, err := strconv.ParseInt(s, 10, 64); err == nil {
			return id
		}
	}
	if v, ok := c.Get("userId"); ok {
		if id, ok := v.(int64); ok {
			return id
		}
	}
	return 0
}
