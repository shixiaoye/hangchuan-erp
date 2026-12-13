package handler

import (
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	"gorm.io/gorm"
)

// RegisterMaterialSupplierRoutes 物料-供应商映射路由（拆单自动分配的数据基础）
func (h *PurchaseHandler) RegisterMaterialSupplierRoutes(rg *gin.RouterGroup) {
	rg.GET("/materialSuppliers", h.ListMaterialSuppliers)
	rg.GET("/materialSuppliers/historyMaterials", h.HistoryMaterialsBySupplier)
	rg.POST("/materialSuppliers", h.CreateMaterialSupplier)
	rg.POST("/materialSuppliers/batch", h.BatchCreateMaterialSupplier)
	rg.PUT("/materialSuppliers/:id", h.UpdateMaterialSupplier)
	rg.PUT("/materialSuppliers/:id/preferred", h.SetPreferredMaterialSupplier)
	rg.DELETE("/materialSuppliers/:id", h.DeleteMaterialSupplier)
}

// ListMaterialSuppliers 物料-供应商映射分页列表
func (h *PurchaseHandler) ListMaterialSuppliers(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	materialName := c.Query("materialName")
	supplierName := c.Query("supplierName")
	isPreferred := c.Query("isPreferred")

	query := h.db.Model(&MaterialSupplierRow{}).Where("t_material_supplier.del_flag = '0'")
	// 租户隔离：映射表无 tenant_id，经供应商主表归属（S 按 query tenantId，其他用户强制请求租户）
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Joins("JOIN t_supplier s ON s.id = t_material_supplier.supplier_id").
			Where("s.tenant_id = ?", tid)
	}
	if materialName != "" {
		query = query.Where("t_material_supplier.material_name LIKE ?", "%"+materialName+"%")
	}
	if supplierName != "" {
		query = query.Where("t_material_supplier.supplier_name LIKE ?", "%"+supplierName+"%")
	}
	if isPreferred != "" {
		query = query.Where("t_material_supplier.is_preferred = ?", isPreferred)
	}

	var total int64
	if err := query.Count(&total).Error; err != nil {
		response.ServerError(c, "查询失败: "+err.Error())
		return
	}
	var list []MaterialSupplierRow
	if err := query.Order("id DESC").Offset((page - 1) * size).Limit(size).Find(&list).Error; err != nil {
		response.ServerError(c, "查询失败: "+err.Error())
		return
	}
	response.SuccessPage(c, list, total, page, size)
}

// CreateMaterialSupplier 新增物料-供应商映射（含采购价/交期/首选标记）
func (h *PurchaseHandler) CreateMaterialSupplier(c *gin.Context) {
	var req struct {
		MaterialID     int64   `json:"materialId"`
		SupplierID     int64   `json:"supplierId"`
		PurchasePrice  float64 `json:"purchasePrice"`
		MinPurchaseQty float64 `json:"minPurchaseQty"`
		PriceUnit      string  `json:"priceUnit"`
		LeadTime       int     `json:"leadTime"`
		IsPreferred    string  `json:"isPreferred"`
		PriorityLevel  int     `json:"priorityLevel"`
		Remark         string  `json:"remark"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.MaterialID <= 0 || req.SupplierID <= 0 {
		response.BadRequest(c, "物料与供应商不能为空")
		return
	}
	if req.IsPreferred == "" {
		req.IsPreferred = "0"
	}

	// 查物料与供应商名称（按租户隔离）
	var material struct {
		MaterialCode string `gorm:"column:material_code" json:"materialCode"`
		MaterialName string `gorm:"column:material_name" json:"materialName"`
	}
	mQ := h.db.Table("t_material").Where("id = ?", req.MaterialID)
	if tid, enforce := tenant.FromRequest(c); enforce {
		mQ = mQ.Where("tenant_id = ?", tid)
	}
	if err := mQ.First(&material).Error; err != nil {
		response.Error(c, 500, "物料不存在")
		return
	}
	var supplier struct {
		SupplierName string `gorm:"column:supplier_name" json:"supplierName"`
	}
	sQ := h.db.Table("t_supplier").Where("id = ? AND del_flag = '0'", req.SupplierID)
	if tid, enforce := tenant.FromRequest(c); enforce {
		sQ = sQ.Where("tenant_id = ?", tid)
	}
	if err := sQ.First(&supplier).Error; err != nil {
		response.Error(c, 500, "供应商不存在")
		return
	}
	// 重复关系检查
	var count int64
	h.db.Model(&MaterialSupplierRow{}).Where("material_id = ? AND supplier_id = ? AND del_flag = '0'", req.MaterialID, req.SupplierID).Count(&count)
	if count > 0 {
		response.Error(c, 500, "该物料与供应商的关系已存在")
		return
	}

	_, uname := currentUser(c)
	now := time.Now()
	ms := MaterialSupplierRow{
		MaterialID: req.MaterialID, MaterialCode: material.MaterialCode, MaterialName: material.MaterialName,
		SupplierID: req.SupplierID, SupplierName: supplier.SupplierName,
		PurchasePrice: req.PurchasePrice, MinPurchaseQty: req.MinPurchaseQty, PriceUnit: req.PriceUnit,
		LeadTime: req.LeadTime, IsPreferred: req.IsPreferred, PriorityLevel: req.PriorityLevel,
		Status: "0", DelFlag: "0", Remark: req.Remark,
		CreateBy: uname, CreateTime: now, UpdateBy: uname, UpdateTime: now,
	}
	// 设为首选时先清空该物料其他首选
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if ms.IsPreferred == "1" {
			if err := tx.Model(&MaterialSupplierRow{}).
				Where("material_id = ? AND del_flag = '0'", req.MaterialID).
				Update("is_preferred", "0").Error; err != nil {
				return err
			}
		}
		return tx.Create(&ms).Error
	})
	if err != nil {
		response.Error(c, 500, "创建失败: "+err.Error())
		return
	}
	response.Success(c, ms)
}

// BatchCreateMaterialSupplier 批量新增物料-供应商映射（勾选多个物料一次性绑定同一供应商）
// 已存在同物料同供应商启用映射的自动跳过；设为首选时清空各物料其他首选
func (h *PurchaseHandler) BatchCreateMaterialSupplier(c *gin.Context) {
	var req struct {
		SupplierID     int64   `json:"supplierId"`
		MaterialIDs    []int64 `json:"materialIds"`
		PurchasePrice  float64 `json:"purchasePrice"`
		MinPurchaseQty float64 `json:"minPurchaseQty"`
		PriceUnit      string  `json:"priceUnit"`
		LeadTime       int     `json:"leadTime"`
		IsPreferred    string  `json:"isPreferred"`
		PriorityLevel  int     `json:"priorityLevel"`
		Remark         string  `json:"remark"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if req.SupplierID <= 0 || len(req.MaterialIDs) == 0 {
		response.BadRequest(c, "供应商与物料不能为空")
		return
	}
	if req.IsPreferred == "" {
		req.IsPreferred = "0"
	}
	if req.PriorityLevel <= 0 {
		req.PriorityLevel = 5
	}
	var supplier struct {
		SupplierName string `gorm:"column:supplier_name" json:"supplierName"`
	}
	sQ := h.db.Table("t_supplier").Where("id = ? AND del_flag = '0'", req.SupplierID)
	if tid, enforce := tenant.FromRequest(c); enforce {
		sQ = sQ.Where("tenant_id = ?", tid)
	}
	if err := sQ.First(&supplier).Error; err != nil {
		response.Error(c, 500, "供应商不存在")
		return
	}
	_, uname := currentUser(c)
	now := time.Now()
	created := 0
	skipped := 0
	err := h.db.Transaction(func(tx *gorm.DB) error {
		for _, mid := range req.MaterialIDs {
			if mid <= 0 {
				continue
			}
			var material struct {
				MaterialCode string `gorm:"column:material_code" json:"materialCode"`
				MaterialName string `gorm:"column:material_name" json:"materialName"`
			}
			mQ := tx.Table("t_material").Where("id = ?", mid)
			if tid, enforce := tenant.FromRequest(c); enforce {
				mQ = mQ.Where("tenant_id = ?", tid)
			}
			if err := mQ.First(&material).Error; err != nil {
				skipped++
				continue
			}
			var count int64
			tx.Model(&MaterialSupplierRow{}).Where("material_id = ? AND supplier_id = ? AND del_flag = '0'", mid, req.SupplierID).Count(&count)
			if count > 0 {
				skipped++
				continue
			}
			if req.IsPreferred == "1" {
				if err := tx.Model(&MaterialSupplierRow{}).
					Where("material_id = ? AND del_flag = '0'", mid).
					Update("is_preferred", "0").Error; err != nil {
					return err
				}
			}
			ms := MaterialSupplierRow{
				MaterialID: mid, MaterialCode: material.MaterialCode, MaterialName: material.MaterialName,
				SupplierID: req.SupplierID, SupplierName: supplier.SupplierName,
				PurchasePrice: req.PurchasePrice, MinPurchaseQty: req.MinPurchaseQty, PriceUnit: req.PriceUnit,
				LeadTime: req.LeadTime, IsPreferred: req.IsPreferred, PriorityLevel: req.PriorityLevel,
				Status: "0", DelFlag: "0", Remark: req.Remark,
				CreateBy: uname, CreateTime: now, UpdateBy: uname, UpdateTime: now,
			}
			if err := tx.Create(&ms).Error; err != nil {
				return err
			}
			created++
		}
		return nil
	})
	if err != nil {
		response.ServerError(c, "批量创建失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "批量创建完成", gin.H{
		"createdCount": created, "skippedCount": skipped,
	})
}

// HistoryMaterialsBySupplier 该供应商历史采购过的物料（批量映射时一键带出，未映射的排在前面）
func (h *PurchaseHandler) HistoryMaterialsBySupplier(c *gin.Context) {
	supplierID, _ := strconv.ParseInt(c.Query("supplierId"), 10, 64)
	if supplierID <= 0 {
		response.BadRequest(c, "supplierId不能为空")
		return
	}
	type row struct {
		MaterialID    int64   `json:"materialId"`
		MaterialCode  string  `json:"materialCode"`
		MaterialName  string  `json:"materialName"`
		Specification string  `json:"specification"`
		Unit          string  `json:"unit"`
		LastPrice     float64 `json:"lastPrice"`
		Mapped        int     `json:"mapped"`
	}
	rows := make([]row, 0)
	query := `SELECT oi.material_id,
			MAX(m.material_code) AS material_code, MAX(m.material_name) AS material_name,
			MAX(m.specification) AS specification, MAX(m.unit) AS unit,
			MAX(oi.unit_price) AS last_price,
			MAX(CASE WHEN ms.id IS NOT NULL THEN 1 ELSE 0 END) AS mapped
		FROM t_purchase_order_detail oi
		JOIN t_purchase_order o ON o.id = oi.order_id AND o.del_flag = '0'
		LEFT JOIN t_material m ON m.id = oi.material_id
		LEFT JOIN t_material_supplier ms ON ms.material_id = oi.material_id AND ms.supplier_id = ? AND ms.del_flag = '0'
		WHERE o.supplier_id = ? AND oi.material_id IS NOT NULL AND oi.material_id > 0`
	if tid, enforce := tenant.FromRequest(c); enforce {
		query += " AND o.tenant_id = " + strconv.FormatInt(tid, 10)
	}
	query += `
		GROUP BY oi.material_id
		ORDER BY mapped ASC, MAX(o.order_date) DESC`
	h.db.Raw(query, supplierID, supplierID).Scan(&rows)
	response.Success(c, rows)
}

// UpdateMaterialSupplier 更新映射（价格/交期/优先级/首选标记等）
func (h *PurchaseHandler) UpdateMaterialSupplier(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		PurchasePrice  float64 `json:"purchasePrice"`
		MinPurchaseQty float64 `json:"minPurchaseQty"`
		PriceUnit      string  `json:"priceUnit"`
		LeadTime       int     `json:"leadTime"`
		IsPreferred    string  `json:"isPreferred"`
		PriorityLevel  int     `json:"priorityLevel"`
		Status         string  `json:"status"`
		Remark         string  `json:"remark"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	_, uname := currentUser(c)
	now := time.Now()

	var ms MaterialSupplierRow
	if err := h.db.Where("del_flag = '0'").First(&ms, id).Error; err != nil {
		response.Error(c, 500, "映射不存在")
		return
	}
	updates := map[string]interface{}{
		"purchase_price": req.PurchasePrice, "min_purchase_qty": req.MinPurchaseQty,
		"price_unit": req.PriceUnit, "lead_time": req.LeadTime,
		"priority_level": req.PriorityLevel, "status": req.Status, "remark": req.Remark,
		"update_by": uname, "update_time": now,
	}
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if req.IsPreferred == "1" && ms.IsPreferred != "1" {
			if err := tx.Model(&MaterialSupplierRow{}).
				Where("material_id = ? AND del_flag = '0' AND id <> ?", ms.MaterialID, id).
				Update("is_preferred", "0").Error; err != nil {
				return err
			}
			updates["is_preferred"] = "1"
		}
		// 价格变动记录历史
		if req.PurchasePrice > 0 && req.PurchasePrice != ms.PurchasePrice {
			var oldPrice float64
			if ms.PurchasePrice > 0 {
				oldPrice = ms.PurchasePrice
			}
			rate := 0.0
			if oldPrice > 0 {
				rate = (req.PurchasePrice - oldPrice) / oldPrice
			}
			if err := tx.Exec("INSERT INTO t_material_supplier_price_history (material_supplier_id, material_id, supplier_id, old_price, new_price, price_change_rate, change_reason, effective_date, create_by, create_time) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
				id, ms.MaterialID, ms.SupplierID, oldPrice, req.PurchasePrice, rate,
				"PC 端价格调整", now.Format("2006-01-02"), uname, now).Error; err != nil {
				return err
			}
		}
		return tx.Model(&MaterialSupplierRow{}).Where("id = ?", id).Updates(updates).Error
	})
	if err != nil {
		response.Error(c, 500, "更新失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// SetPreferredMaterialSupplier 设置/取消首选供应商
func (h *PurchaseHandler) SetPreferredMaterialSupplier(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		IsPreferred string `json:"isPreferred"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	_, uname := currentUser(c)
	now := time.Now()

	var ms MaterialSupplierRow
	if err := h.db.Where("del_flag = '0'").First(&ms, id).Error; err != nil {
		response.Error(c, 500, "映射不存在")
		return
	}
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if req.IsPreferred == "1" {
			if err := tx.Model(&MaterialSupplierRow{}).
				Where("material_id = ? AND del_flag = '0' AND id <> ?", ms.MaterialID, id).
				Update("is_preferred", "0").Error; err != nil {
				return err
			}
		}
		return tx.Model(&MaterialSupplierRow{}).Where("id = ?", id).Updates(map[string]interface{}{
			"is_preferred": req.IsPreferred, "update_by": uname, "update_time": now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "操作失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// DeleteMaterialSupplier 删除映射（逻辑删除）
func (h *PurchaseHandler) DeleteMaterialSupplier(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	_, uname := currentUser(c)
	result := h.db.Model(&MaterialSupplierRow{}).Where("id = ? AND del_flag = '0'", id).Updates(map[string]interface{}{
		"del_flag": "1", "update_by": uname, "update_time": time.Now(),
	})
	if result.RowsAffected == 0 {
		response.Error(c, 500, "映射不存在")
		return
	}
	response.Success(c, nil)
}
