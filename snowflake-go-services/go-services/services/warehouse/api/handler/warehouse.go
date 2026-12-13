package handler

import (
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	wh "github.com/snowflake/erp/services/warehouse/model"
	"gorm.io/gorm"
)

type WarehouseHandler struct {
	db *gorm.DB
}

func NewWarehouseHandler(db *gorm.DB) *WarehouseHandler {
	return &WarehouseHandler{db: db}
}

// RegisterRoutes 注册仓库服务全部路由
// 注意：gin 静态路由必须先于参数路由(:id)注册，否则会被参数路由吞掉
func (h *WarehouseHandler) RegisterRoutes(rg *gin.RouterGroup) {
	// ===== 仓库（对照 Java WarehouseController）=====
	rg.GET("/list", h.ListWarehouses) // 全量列表（兼容旧版）
	rg.GET("/tree", h.WarehouseTree)  // 树形结构
	rg.GET("/page", h.PageWarehouses) // 分页列表
	rg.POST("", h.CreateWarehouse)
	rg.PUT("/:id", h.UpdateWarehouse)
	rg.DELETE("/:id", h.DeleteWarehouse)
	rg.GET("/:id", h.GetWarehouse)

	// ===== 库存（对照 Java MaterialStockController）=====
	rg.GET("/inventory/stats", h.InventoryStats)
	rg.GET("/inventory/warning", h.InventoryWarning)
	rg.GET("/inventory/by-warehouse/:whId", h.InventoryByWarehouse)
	rg.GET("/inventory/by-material/:materialId", h.InventoryByMaterial)
	rg.GET("/inventory/check", h.CheckStock)
	rg.GET("/inventory/zero", h.ZeroInventory)
	rg.POST("/inventory/batch-available", h.BatchAvailable)
	rg.GET("/inventory", h.ListInventory)
	rg.GET("/inventory/:materialId", h.GetInventory)

	// ===== 出入库记录 =====
	rg.POST("/stock-in", h.StockIn)
	rg.POST("/stock-out", h.StockOut)
	rg.GET("/records", h.ListRecords)
	rg.GET("/records/stats", h.RecordsStats)

	// ===== 经营统计（采购/废料/消耗品/劳保 月度汇总） =====
	rg.GET("/stats/business", h.BusinessStats)

	// ===== 库存盘点（对照 Java StockCheckController，静态路由先注册）=====
	rg.GET("/check/list", h.ListChecks)
	rg.GET("/check/stats", h.CheckStats)
	rg.GET("/check/pending", h.PendingCheck)
	rg.POST("/check/generate", h.GenerateCheck)
	rg.POST("/check/complete", h.CompleteCheck)
	rg.POST("/check", h.CreateCheck)
	rg.GET("/check/logs/:id", h.CheckLogs)
	rg.GET("/check/:id", h.GetCheck)
	rg.PUT("/check/:id", h.UpdateCheck)
	rg.POST("/check/start/:id", h.StartCheck)
	rg.POST("/check/review/:id", h.ReviewCheck)
	rg.POST("/check/cancel/:id", h.CancelCheck)

	// ===== 出库单（对照 Java t_outbound_order）=====
	rg.GET("/outbound/list", h.ListOutbounds)
	rg.GET("/outbound/stats", h.OutboundStats)
	rg.GET("/outbound/pending", h.PendingOutbounds)
	rg.POST("/outbound", h.CreateOutbound)
	rg.GET("/outbound/logs/:id", h.OutboundLogs)
	rg.GET("/outbound/:id", h.GetOutbound)
	rg.PUT("/outbound/:id", h.UpdateOutbound)
	rg.DELETE("/outbound/:id", h.DeleteOutbound)
	rg.POST("/outbound/review/:id", h.ReviewOutbound)
	rg.POST("/outbound/confirm/:id", h.ConfirmOutbound)
	rg.POST("/outbound/cancel/:id", h.CancelOutbound)

	// ===== 领料单（对照 Java material_requisition）=====
	rg.GET("/requisition/list", h.ListRequisitions)
	rg.GET("/requisition/stats", h.RequisitionStats)
	rg.GET("/requisition/pending", h.PendingRequisitions)
	rg.POST("/requisition", h.CreateRequisition)
	rg.GET("/requisition/logs/:id", h.RequisitionLogs)
	rg.GET("/requisition/:id", h.GetRequisition)
	rg.PUT("/requisition/:id", h.UpdateRequisition)
	rg.DELETE("/requisition/:id", h.DeleteRequisition)
	rg.POST("/requisition/review/:id", h.ReviewRequisition)
	rg.POST("/requisition/confirm-pick/:id", h.ConfirmPick)
	rg.POST("/requisition/complete/:id", h.CompleteRequisition)
	rg.POST("/requisition/cancel/:id", h.CancelRequisition)

	// ===== 发货单（发货人员按构件登记车辆发货）=====
	rg.GET("/shipping/orders", h.ListShippingOrders)
	rg.GET("/shipping/components", h.ShippingComponents)
	rg.GET("/shipping/list", h.ListShippings)
	rg.GET("/shipping/stats", h.ShippingStats)
	// 注意静态路由必须先于 /:id
	rg.POST("/shipping", h.CreateShipping)
	rg.GET("/shipping/:id", h.GetShipping)
	rg.POST("/shipping/confirm/:id", h.ConfirmShipping)
	rg.POST("/shipping/cancel/:id", h.CancelShipping)

	// ===== 合同构件交付进度（以构件支数为主账、理论吨为派生，只读聚合）=====
	rg.GET("/contract-progress/list", h.ContractProgressList)
	rg.GET("/contract-progress/components", h.ContractProgressComponents)

	// ===== 入库单（对照 Java t_inbound_order / ocr inbound）=====
	rg.GET("/inbound/list", h.ListInbounds)
	rg.GET("/inbound/stats", h.InboundStats)
	rg.GET("/inbound/pending", h.PendingInbounds)
	rg.POST("/inbound", h.CreateInbound)
	rg.POST("/inbound/production", h.CreateProductionInbound)
	rg.POST("/inbound/manual", h.ManualInbound)
	rg.GET("/inbound/:id", h.GetInbound)
	rg.POST("/inbound/review/:id", h.ReviewInbound)
	rg.POST("/inbound/confirm/:id", h.ConfirmInbound)
	rg.POST("/inbound/cancel/:id", h.CancelInbound)

	// ===== 供应商送货单（对照 Java wechat submit）=====
	rg.GET("/submit/list", h.ListSubmits)
	rg.GET("/submit/stats", h.SubmitStats)
	rg.GET("/submit/pending/count", h.PendingSubmitCount)
	rg.GET("/submit/pending", h.PendingSubmits)
	rg.POST("/submit", h.CreateSubmit)
	rg.GET("/submit/logs/:id", h.SubmitLogs)
	rg.GET("/submit/:id", h.GetSubmit)
	rg.POST("/submit/confirm/:id", h.ConfirmSubmit)
	rg.POST("/submit/review/:id", h.ReviewSubmit)
	rg.POST("/submit/confirm-inbound/:id", h.ConfirmAndInbound)
	rg.POST("/submit/write-off/apply/:id", h.ApplyWriteOff)     // PC 代录核销申请（供应商无 APP 时）
	rg.POST("/submit/write-off/confirm/:id", h.ConfirmWriteOff) // 仓库确认差异核销（已申请）
}

// ========== 仓库 ==========

// ListWarehouses 仓库全量列表
func (h *WarehouseHandler) ListWarehouses(c *gin.Context) {
	var list []wh.WhWarehouse
	query := h.db.Where("is_delete = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("id ASC").Find(&list)
	response.Success(c, list)
}

// WarehouseTree 仓库树形结构
func (h *WarehouseHandler) WarehouseTree(c *gin.Context) {
	var list []wh.WhWarehouse
	query := h.db.Where("is_delete = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("id ASC").Find(&list)

	children := make(map[int64][]wh.WhWarehouse)
	var roots []wh.WhWarehouse
	for _, w := range list {
		if w.PID == 0 {
			roots = append(roots, w)
		} else {
			children[w.PID] = append(children[w.PID], w)
		}
	}
	var attach func(w *wh.WhWarehouse)
	attach = func(w *wh.WhWarehouse) {
		if subs, ok := children[w.ID]; ok {
			w.Children = subs
			for i := range w.Children {
				attach(&w.Children[i])
			}
		}
	}
	for i := range roots {
		attach(&roots[i])
	}
	response.Success(c, roots)
}

// PageWarehouses 仓库分页列表
func (h *WarehouseHandler) PageWarehouses(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	keyword := c.Query("keyword")
	status := c.Query("status")

	var total int64
	var list []wh.WhWarehouse
	query := h.db.Model(&wh.WhWarehouse{}).Where("is_delete = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if keyword != "" {
		query = query.Where("warehouse_name LIKE ? OR warehouse_code LIKE ? OR warehouse_abbr LIKE ?",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	if status != "" {
		query = query.Where("is_enable = ?", status)
	}
	query.Count(&total)
	query.Order("id ASC").Offset((page - 1) * size).Limit(size).Find(&list)
	response.SuccessPage(c, list, total, page, size)
}

// GetWarehouse 仓库详情（含子仓库）
func (h *WarehouseHandler) GetWarehouse(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var w wh.WhWarehouse
	if err := h.db.Where("id = ? AND is_delete = '0'", id).First(&w).Error; err != nil {
		response.Error(c, 500, "仓库不存在")
		return
	}
	if !tenant.TenantAccessible(c, w.TenantID) {
		response.Forbidden(c, "无权操作该仓库")
		return
	}
	var subs []wh.WhWarehouse
	h.db.Where("pid = ? AND is_delete = '0'", id).Find(&subs)
	w.Children = subs
	response.Success(c, w)
}

func (h *WarehouseHandler) CreateWarehouse(c *gin.Context) {
	var req wh.WhWarehouse
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.WhName == "" {
		response.BadRequest(c, "仓库名称不能为空")
		return
	}
	now := time.Now()
	req.CreateTime = now
	req.UpdateTime = &now
	if req.DelFlag == "" {
		req.DelFlag = "0"
	}
	if req.Status == "" {
		req.Status = "1"
	}
	req.TenantID = tenant.BodyTenantID(c, req.TenantID)
	if err := h.db.Create(&req).Error; err != nil {
		response.Error(c, 500, "创建仓库失败: "+err.Error())
		return
	}
	response.Success(c, req)
}

func (h *WarehouseHandler) UpdateWarehouse(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req wh.WhWarehouse
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	var cur wh.WhWarehouse
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "仓库不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该仓库")
		return
	}
	now := time.Now()
	if err := h.db.Model(&wh.WhWarehouse{}).Where("id = ?", id).
		Updates(map[string]interface{}{
			"pid": req.PID, "warehouse_name": req.WhName, "warehouse_code": req.WhCode,
			"warehouse_abbr": req.WhAbbr, "warehouse_admin": req.Manager,
			"warehouse_admin_mobile": req.Phone, "is_enable": req.Status,
			"update_time": now,
		}).Error; err != nil {
		response.Error(c, 500, "修改仓库失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// DeleteWarehouse 删除仓库（逻辑删除，对照 Java is_delete）
func (h *WarehouseHandler) DeleteWarehouse(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var cur wh.WhWarehouse
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "仓库不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该仓库")
		return
	}
	now := time.Now()
	if err := h.db.Model(&wh.WhWarehouse{}).Where("id = ?", id).
		Updates(map[string]interface{}{"is_delete": "1", "update_time": now}).Error; err != nil {
		response.Error(c, 500, "删除仓库失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// ========== 库存（对照 Java /materialStock/*） ==========

func (h *WarehouseHandler) ListInventory(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	whID := c.Query("whId")
	keyword := c.Query("keyword")

	var total int64
	var list []wh.WhInventory
	query := h.db.Model(&wh.WhInventory{})
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if whID != "" {
		query = query.Where("warehouse_id = ?", whID)
	}
	if keyword != "" {
		query = query.Where("material_id IN (SELECT id FROM t_material WHERE material_code LIKE ? OR material_name LIKE ?)",
			"%"+keyword+"%", "%"+keyword+"%")
	}
	query.Count(&total)
	query.Order("material_id ASC").Offset((page - 1) * size).Limit(size).Find(&list)
	h.fillInventoryInfo(list)
	response.SuccessPage(c, list, total, page, size)
}

// InventoryByMaterial 按物料查询所有仓库库存（对照 Java /materialStock/list → t_material_stock）
func (h *WarehouseHandler) InventoryByMaterial(c *gin.Context) {
	materialID, _ := strconv.ParseInt(c.Param("materialId"), 10, 64)
	type stockRow struct {
		ID                int64   `json:"id"`
		MaterialID        int64   `json:"materialId"`
		MaterialName      string  `json:"materialName"`
		WarehouseID       int64   `json:"warehouseId"`
		WarehouseName     string  `json:"warehouseName"`
		Quantity          float64 `json:"quantity"`
		AvailableQuantity float64 `json:"availableQuantity"`
		LockedQuantity    float64 `json:"lockedQuantity"`
		Unit              string  `json:"unit"`
	}
	var list []stockRow
	q := h.db.Table("t_material_stock s").
		Select("s.id, s.material_id, m.material_name, s.warehouse_id, w.warehouse_name, " +
			"s.quantity, s.available_quantity, s.locked_quantity, COALESCE(NULLIF(s.unit,''), m.unit) AS unit").
		Joins("LEFT JOIN t_material m ON m.id = s.material_id").
		Joins("LEFT JOIN t_warehouse w ON w.id = s.warehouse_id")
	if tid, enforce := tenant.FromRequest(c); enforce {
		q = q.Where("s.tenant_id = ?", tid)
	}
	q.Where("s.material_id = ?", materialID).
		Order("s.warehouse_id ASC").
		Scan(&list)
	response.Success(c, list)
}

func (h *WarehouseHandler) GetInventory(c *gin.Context) {
	materialID, _ := strconv.ParseInt(c.Param("materialId"), 10, 64)
	whID := c.Query("whId")
	var inv wh.WhInventory
	query := h.db.Where("material_id = ?", materialID)
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if whID != "" {
		query = query.Where("warehouse_id = ?", whID)
	}
	if err := query.First(&inv).Error; err != nil {
		response.Error(c, 500, "库存记录不存在")
		return
	}
	list := []wh.WhInventory{inv}
	h.fillInventoryInfo(list)
	inv = list[0]
	response.Success(c, inv)
}

// StockIn 手动入库（对照 Java 手动入库单确认）
func (h *WarehouseHandler) StockIn(c *gin.Context) {
	var req wh.WhStockRecord
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.MaterialID == 0 || req.WhID == 0 || req.Quantity <= 0 {
		response.BadRequest(c, "物料、仓库、数量不能为空")
		return
	}
	tid := tenant.BodyTenantID(c, 0)
	now := time.Now()
	req.RecordType = "1"
	req.RecordNo = "SR" + now.Format("20060102150405")
	req.SourceType = "0"
	req.CreateTime = now

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&req).Error; err != nil {
			return err
		}
		return h.updateInventory(tx, req.MaterialID, req.WhID, req.Quantity, "in", tid)
	})
	if err != nil {
		response.Error(c, 500, "入库失败: "+err.Error())
		return
	}
	response.Success(c, req)
}

// StockOut 手动出库（校验可用库存）
func (h *WarehouseHandler) StockOut(c *gin.Context) {
	var req wh.WhStockRecord
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.MaterialID == 0 || req.WhID == 0 || req.Quantity <= 0 {
		response.BadRequest(c, "物料、仓库、数量不能为空")
		return
	}

	// 校验可用库存
	var inv wh.WhInventory
	invQuery := h.db.Where("material_id = ? AND warehouse_id = ?", req.MaterialID, req.WhID)
	if tid, enforce := tenant.FromRequest(c); enforce {
		invQuery = invQuery.Where("tenant_id = ?", tid)
	}
	if err := invQuery.First(&inv).Error; err != nil {
		response.Error(c, 500, "库存记录不存在")
		return
	}
	if inv.AvailableQuantity < req.Quantity {
		response.Error(c, 500, "可用库存不足，当前可用: "+strconv.FormatFloat(inv.AvailableQuantity, 'f', 2, 64))
		return
	}

	tid := tenant.BodyTenantID(c, 0)
	now := time.Now()
	req.RecordType = "2"
	req.RecordNo = "SR" + now.Format("20060102150405")
	req.SourceType = "0"
	req.CreateTime = now

	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&req).Error; err != nil {
			return err
		}
		return h.updateInventory(tx, req.MaterialID, req.WhID, -req.Quantity, "out", tid)
	})
	if err != nil {
		response.Error(c, 500, "出库失败: "+err.Error())
		return
	}
	response.Success(c, req)
}

// updateInventory 增减库存（delta为正增加，为负减少），同步可用数量与出入库时间
func (h *WarehouseHandler) updateInventory(tx *gorm.DB, materialID, whID int64, delta float64, inOut string, tid int64) error {
	if materialID == 0 || whID == 0 || delta == 0 {
		return nil
	}
	now := time.Now()
	var inv wh.WhInventory
	result := tx.Where("material_id = ? AND warehouse_id = ? AND tenant_id = ?", materialID, whID, tid).First(&inv)
	if result.Error != nil {
		return tx.Create(&wh.WhInventory{
			TenantID: tid, MaterialID: materialID, WhID: whID,
			Quantity: delta, AvailableQuantity: delta,
			UpdateTime: now,
		}).Error
	}
	updates := map[string]interface{}{
		"quantity":           gorm.Expr("quantity + ?", delta),
		"available_quantity": gorm.Expr("available_quantity + ?", delta),
		"update_time":        now,
	}
	if inOut == "in" {
		updates["last_inbound_time"] = now
	} else if inOut == "out" {
		updates["last_outbound_time"] = now
	}
	return tx.Model(&inv).Updates(updates).Error
}

// InventoryStats 库存统计（物料种类、总数量、预警数）
func (h *WarehouseHandler) InventoryStats(c *gin.Context) {
	var totalMaterials int64
	var totalQuantity float64
	var warningCount int64

	baseQuery := func() *gorm.DB {
		q := h.db.Model(&wh.WhInventory{})
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	baseQuery().Count(&totalMaterials)
	baseQuery().Select("COALESCE(SUM(quantity), 0)").Scan(&totalQuantity)
	threshold := 10
	baseQuery().Where("available_quantity <= ?", threshold).Count(&warningCount)

	response.Success(c, gin.H{
		// materialTypeCount 与 Java 端/小程序端字段名对齐，totalMaterials 保留向后兼容
		"materialTypeCount": totalMaterials,
		"totalMaterials":    totalMaterials,
		"totalQuantity":     totalQuantity,
		"warningCount":      warningCount,
	})
}

// InventoryWarning 库存预警列表（按可用量）
func (h *WarehouseHandler) InventoryWarning(c *gin.Context) {
	threshold, _ := strconv.Atoi(c.DefaultQuery("threshold", "10"))
	var list []wh.WhInventory
	query := h.db.Where("available_quantity <= ?", threshold)
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("available_quantity ASC").Find(&list)
	h.fillInventoryInfo(list)
	response.Success(c, list)
}

// InventoryByWarehouse 按仓库查库存
func (h *WarehouseHandler) InventoryByWarehouse(c *gin.Context) {
	whID, _ := strconv.ParseInt(c.Param("whId"), 10, 64)
	var list []wh.WhInventory
	query := h.db.Where("warehouse_id = ?", whID)
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("material_id ASC").Find(&list)
	h.fillInventoryInfo(list)
	response.Success(c, list)
}

// CheckStock 库存校验（对照 Java materialStock/check）
// GET /inventory/check?materialId=&whId=&quantity=
func (h *WarehouseHandler) CheckStock(c *gin.Context) {
	materialID, _ := strconv.ParseInt(c.Query("materialId"), 10, 64)
	whID, _ := strconv.ParseInt(c.Query("whId"), 10, 64)
	quantity, _ := strconv.ParseFloat(c.Query("quantity"), 64)

	var inv wh.WhInventory
	query := h.db.Where("material_id = ? AND warehouse_id = ?", materialID, whID)
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if err := query.First(&inv).Error; err != nil {
		response.Success(c, gin.H{"sufficient": false, "available": 0})
		return
	}
	response.Success(c, gin.H{
		"sufficient": inv.AvailableQuantity >= quantity,
		"available":  inv.AvailableQuantity,
	})
}

// ZeroInventory 零库存/负库存列表（对照 Java materialStock/zero）
func (h *WarehouseHandler) ZeroInventory(c *gin.Context) {
	var list []wh.WhInventory
	query := h.db.Where("quantity <= 0 OR available_quantity <= 0")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("quantity ASC").Find(&list)
	h.fillInventoryInfo(list)
	response.Success(c, list)
}

// BatchAvailable 批量查询可用库存（对照 Java materialStock/batchAvailable）
// POST /inventory/batch-available {"items":[{"materialId":1,"whId":2}]}
func (h *WarehouseHandler) BatchAvailable(c *gin.Context) {
	var req struct {
		Items []struct {
			MaterialID int64 `json:"materialId"`
			WhID       int64 `json:"whId"`
		} `json:"items"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	result := make([]gin.H, 0, len(req.Items))
	for _, it := range req.Items {
		var inv wh.WhInventory
		q := h.db.Where("material_id = ? AND warehouse_id = ?", it.MaterialID, it.WhID)
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		err := q.First(&inv).Error
		if err != nil {
			result = append(result, gin.H{
				"materialId": it.MaterialID, "whId": it.WhID,
				"quantity": 0, "lockedQuantity": 0, "availableQuantity": 0,
			})
			continue
		}
		result = append(result, gin.H{
			"materialId":        it.MaterialID,
			"whId":              it.WhID,
			"quantity":          inv.Quantity,
			"lockedQuantity":    inv.LockedQuantity,
			"availableQuantity": inv.AvailableQuantity,
		})
	}
	response.Success(c, result)
}

// ========== 出入库记录 ==========

// ListRecords 出入库记录列表（由入库单/出库单 UNION 提供真实数据）
// recordType：1=入库 2=出库 空=全部
func (h *WarehouseHandler) ListRecords(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	recordType := c.Query("recordType")
	keyword := c.Query("keyword")

	inTenantSQL := ""
	outTenantSQL := ""
	args := make([]interface{}, 0)
	if tid, enforce := tenant.FromRequest(c); enforce {
		inTenantSQL = " AND i.tenant_id = ?"
		outTenantSQL = " AND o.tenant_id = ?"
		args = append(args, tid, tid)
	}
	baseSQL := `SELECT record_no, record_type, material_name, quantity, wh_name, create_time FROM (
  SELECT i.inbound_no AS record_no, '1' AS record_type,
    (SELECT d.material_name FROM t_inbound_order_detail d WHERE d.inbound_order_id = i.id ORDER BY d.id LIMIT 1) AS material_name,
    IFNULL((SELECT SUM(d.inbound_quantity) FROM t_inbound_order_detail d WHERE d.inbound_order_id = i.id), 0) AS quantity,
    i.warehouse_name AS wh_name, i.create_time
  FROM t_inbound_order i WHERE i.del_flag = '0'` + inTenantSQL + `
  UNION ALL
  SELECT o.outbound_no, '2',
    (SELECT d.material_name FROM t_outbound_order_detail d WHERE d.outbound_order_id = o.id ORDER BY d.id LIMIT 1),
    IFNULL((SELECT SUM(d.actual_quantity) FROM t_outbound_order_detail d WHERE d.outbound_order_id = o.id), 0),
    o.warehouse_name, o.create_time
  FROM t_outbound_order o WHERE o.del_flag = '0'` + outTenantSQL + `
) t`
	where := ""
	if recordType != "" {
		where += " WHERE record_type = ?"
		args = append(args, recordType)
	}
	if keyword != "" {
		if where == "" {
			where += " WHERE"
		} else {
			where += " AND"
		}
		where += " (record_no LIKE ? OR material_name LIKE ?)"
		args = append(args, "%"+keyword+"%", "%"+keyword+"%")
	}

	var total int64
	h.db.Raw("SELECT COUNT(*) FROM ("+baseSQL+") t"+where, args...).Scan(&total)

	type recordRow struct {
		RecordNo     string  `json:"recordNo"`
		RecordType   string  `json:"recordType"`
		MaterialName string  `json:"materialName"`
		Quantity     float64 `json:"quantity"`
		WhName       string  `json:"whName"`
		CreateTime   string  `json:"createTime"`
	}
	var list []recordRow
	offset := (page - 1) * size
	h.db.Raw(baseSQL+where+" ORDER BY create_time DESC LIMIT ? OFFSET ?", append(args, size, offset)...).Scan(&list)
	response.SuccessPage(c, list, total, page, size)
}

// RecordsStats 出入库统计（按单据表统计）
func (h *WarehouseHandler) RecordsStats(c *gin.Context) {
	var inCount, outCount int64
	inQuery := h.db.Table("t_inbound_order").Where("del_flag = '0'")
	outQuery := h.db.Table("t_outbound_order").Where("del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		inQuery = inQuery.Where("tenant_id = ?", tid)
		outQuery = outQuery.Where("tenant_id = ?", tid)
	}
	inQuery.Count(&inCount)
	outQuery.Count(&outCount)

	response.Success(c, gin.H{
		"total":    inCount + outCount,
		"inCount":  inCount,
		"outCount": outCount,
	})
}

// fillInventoryInfo 补充库存记录的物料编码/名称/规格与仓库名称
// t_material_stock 不含 material_no/material_name/spec/warehouse_name 列，需从 t_material/t_warehouse 关联填充
func (h *WarehouseHandler) fillInventoryInfo(list []wh.WhInventory) {
	if len(list) == 0 {
		return
	}
	materialIDs := make([]int64, 0, len(list))
	warehouseIDs := make([]int64, 0, len(list))
	for _, inv := range list {
		materialIDs = append(materialIDs, inv.MaterialID)
		warehouseIDs = append(warehouseIDs, inv.WhID)
	}

	type materialRow struct {
		ID            int64
		MaterialCode  string
		MaterialName  string
		Specification string
	}
	materialMap := make(map[int64]materialRow)
	var mats []materialRow
	h.db.Table("t_material").Select("id, material_code, material_name, specification").
		Where("id IN ?", materialIDs).Scan(&mats)
	for _, m := range mats {
		materialMap[m.ID] = m
	}

	warehouseMap := make(map[int64]string)
	var whs []struct {
		ID            int64
		WarehouseName string
	}
	h.db.Table("t_warehouse").Select("id, warehouse_name").
		Where("id IN ?", warehouseIDs).Scan(&whs)
	for _, w := range whs {
		warehouseMap[w.ID] = w.WarehouseName
	}

	for i := range list {
		if m, ok := materialMap[list[i].MaterialID]; ok {
			list[i].MaterialNo = m.MaterialCode
			list[i].MaterialName = m.MaterialName
			list[i].Spec = m.Specification
			list[i].Specification = m.Specification // 兼容 Flutter 页面字段
		}
		if w, ok := warehouseMap[list[i].WhID]; ok {
			list[i].WhName = w
			list[i].WarehouseName = w // 兼容 Flutter 页面字段
		}
	}
}
