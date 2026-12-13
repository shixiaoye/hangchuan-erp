package handler

import (
	"fmt"
	"math"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	pm "github.com/snowflake/erp/services/production/model"
	"gorm.io/gorm"
)

// BomStockHandler BOM库存校验 + 采购申请（对齐微信小程序 /wechat/bomStock/* 接口）
type BomStockHandler struct {
	db *gorm.DB
}

func NewBomStockHandler(db *gorm.DB) *BomStockHandler {
	return &BomStockHandler{db: db}
}

func (h *BomStockHandler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/bomStock/validate/:bomId", h.ValidateStock)
	rg.POST("/bomStock/generate/purchase", h.GeneratePurchase)
	rg.POST("/bomStock/generate/purchase/batch", h.BatchGeneratePurchase)
}

// StockCheckItem 单条物料库存校验结果
type StockCheckItem struct {
	MaterialID      int64   `json:"materialId"`
	MaterialCode    string  `json:"materialCode"`
	MaterialName    string  `json:"materialName"`
	Specification   string  `json:"specification"`
	Unit            string  `json:"unit"`
	RequiredQty     float64 `json:"requiredQuantity"`
	CurrentStock    float64 `json:"currentStock"`
	ShortageQty     float64 `json:"shortageQuantity"`
	StockSufficient bool    `json:"stockSufficient"`
}

// stockMaterial 库存汇总行
type stockMaterial struct {
	MaterialID   int64
	MaterialCode string
	MaterialName string
	AvailableQty float64
}

// validateStock 核心校验：BOM明细 -> 关联物料 -> 汇总可用库存 -> 对比需求量
// 只统计原料行（detail_type='2'）；旧数据（detail_type 为空）视为物料级明细一并统计
func (h *BomStockHandler) validateStock(c *gin.Context, bomID int64) ([]StockCheckItem, error) {
	var details []pm.BomDetail
	if err := h.db.Where("bom_id = ? AND (detail_type IS NULL OR detail_type = '2')", bomID).
		Order("sort_order ASC, id ASC").Find(&details).Error; err != nil {
		return nil, err
	}
	items := make([]StockCheckItem, 0, len(details))
	for _, d := range details {
		item := StockCheckItem{
			MaterialID:    d.ProductID,
			MaterialCode:  d.MaterialCode,
			MaterialName:  d.ProductName,
			Specification: d.Specification,
			Unit:          d.Unit,
			RequiredQty:   d.RequiredQuantity,
		}
		// 按 material_code 精确关联，其次按 material_name 精确/模糊匹配
		available := d.CurrentStock // t_bom_detail 快照兜底
		if d.MaterialCode != "" {
			available = h.availableByCode(c, d.MaterialCode)
		} else if d.ProductName != "" {
			available = h.availableByName(c, d.ProductName)
		}
		if available > 0 {
			item.CurrentStock = available
		}
		// 库存为 0（无库存记录）同样视为缺料
		item.StockSufficient = available >= d.RequiredQuantity
		if !item.StockSufficient {
			item.ShortageQty = d.RequiredQuantity - available
		}
		items = append(items, item)
	}
	return items, nil
}

// availableByCode 按物料编码汇总所有仓库可用库存
func (h *BomStockHandler) availableByCode(c *gin.Context, code string) float64 {
	var sum float64
	q := h.db.Table("t_material_stock s").
		Joins("JOIN t_material m ON s.material_id = m.id").
		Where("m.material_code = ?", code)
	if tid, enforce := tenant.FromRequest(c); enforce {
		q = q.Where("s.tenant_id = ?", tid)
	}
	q.Select("COALESCE(SUM(s.available_quantity), 0)").Scan(&sum)
	return sum
}

// availableByName 按物料名称汇总所有仓库可用库存
func (h *BomStockHandler) availableByName(c *gin.Context, name string) float64 {
	var sum float64
	q := h.db.Table("t_material_stock s").
		Joins("JOIN t_material m ON s.material_id = m.id").
		Where("m.material_name = ?", name)
	if tid, enforce := tenant.FromRequest(c); enforce {
		q = q.Where("s.tenant_id = ?", tid)
	}
	q.Select("COALESCE(SUM(s.available_quantity), 0)").Scan(&sum)
	return sum
}

// ValidateStock 校验BOM库存
func (h *BomStockHandler) ValidateStock(c *gin.Context) {
	bomID, _ := strconv.ParseInt(c.Param("bomId"), 10, 64)
	var bom pm.BomList
	if err := h.db.First(&bom, bomID).Error; err != nil {
		response.Error(c, 500, "BOM清单不存在")
		return
	}
	if !tenant.TenantAccessible(c, bom.TenantID) {
		response.Forbidden(c, "无权访问该BOM清单")
		return
	}
	items, err := h.validateStock(c, bomID)
	if err != nil {
		response.ServerError(c, "库存校验失败")
		return
	}
	insufficient := 0
	for _, it := range items {
		if !it.StockSufficient {
			insufficient++
		}
	}
	response.Success(c, gin.H{
		"bomId":             bomID,
		"bomNo":             bom.BomNo,
		"totalItems":        len(items),
		"insufficientCount": insufficient,
		"sufficient":        insufficient == 0,
		"details":           items,
	})
}

// GeneratePurchase 生成采购申请单（已有则返回 existing）
func (h *BomStockHandler) GeneratePurchase(c *gin.Context) {
	uid, name := currentUser(c)
	var req struct {
		BomID        int64  `json:"bomId"`
		Priority     string `json:"priority"`
		RequiredDate string `json:"requiredDate"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.BomID <= 0 {
		response.BadRequest(c, "bomId参数不能为空")
		return
	}
	priority := req.Priority
	if priority == "" {
		priority = "2"
	}

	var bom pm.BomList
	if err := h.db.First(&bom, req.BomID).Error; err != nil {
		response.Error(c, 500, "BOM清单不存在")
		return
	}
	if !tenant.TenantAccessible(c, bom.TenantID) {
		response.Forbidden(c, "无权操作该BOM清单")
		return
	}

	// 已存在采购申请单则直接返回
	var existing pm.PurchaseRequest
	if err := h.db.Where("bom_id = ? AND del_flag = 0", req.BomID).Order("id DESC").First(&existing).Error; err == nil {
		response.SuccessMsg(c, "该BOM已存在采购申请单", gin.H{
			"requestId":  existing.ID,
			"requestNo":  existing.RequestNo,
			"status":     existing.Status,
			"createTime": existing.CreateTime,
			"isExisting": true,
		})
		return
	}

	// 校验库存，找出缺料明细
	items, err := h.validateStock(c, req.BomID)
	if err != nil {
		response.ServerError(c, "库存校验失败")
		return
	}
	var shortage []StockCheckItem
	for _, it := range items {
		if !it.StockSufficient && it.ShortageQty > 0 {
			shortage = append(shortage, it)
		}
	}
	if len(shortage) == 0 {
		response.SuccessMsg(c, "库存充足，无需生成采购申请单", gin.H{
			"requestId":  nil,
			"isExisting": false,
		})
		return
	}

	// 生成采购申请单
	now := time.Now()
	request := pm.PurchaseRequest{
		TenantID:          purchaseRequestTenant(c, bom),
		RequestNo:         h.genPurchaseRequestNo(),
		BomID:             &bom.ID,
		BomNo:             bom.BomNo,
		ProductionOrderID: &bom.ProductionOrderID,
		ProductionOrderNo: bom.ProductionOrderNo,
		RequestType:       "1",
		ApplicantID:       &uid,
		ApplicantName:     name,
		ApplicationDate:   &now,
		Priority:          priority,
		Status:            "0",
		TotalItems:        len(shortage),
		CreateTime:        now,
		UpdateTime:        now,
	}
	if req.RequiredDate != "" {
		if t, err := time.Parse("2006-01-02", req.RequiredDate); err == nil {
			request.RequiredDate = &t
		}
	}
	if err := h.db.Create(&request).Error; err != nil {
		response.ServerError(c, "生成采购申请单失败: "+err.Error())
		return
	}

	// 写入缺料明细：预估金额跟随 BOM 清单金额（t_bom_list.total_amount），
	// 按缺口数量占比分摊到各行，明细合计与主单「预估金额」保持一致。
	var totalQty float64
	for _, it := range shortage {
		totalQty += it.ShortageQty
	}
	allocations := allocateBomAmount(bom.TotalAmount, shortage)
	for i, it := range shortage {
		detail := map[string]interface{}{
			"request_id":        request.ID,
			"request_no":        request.RequestNo,
			"material_id":       it.MaterialID,
			"material_code":     it.MaterialCode,
			"material_name":     it.MaterialName,
			"specification":     it.Specification,
			"unit":              it.Unit,
			"required_quantity": it.RequiredQty,
			"current_stock":     it.CurrentStock,
			"shortage_quantity": it.ShortageQty,
			"estimated_price":   unitPriceOf(allocations[i], it.ShortageQty),
			"estimated_amount":  allocations[i],
			"status":            "0",
		}
		h.db.Table("t_purchase_request_detail").Create(detail)
	}
	h.db.Model(&pm.PurchaseRequest{}).Where("id = ?", request.ID).Updates(map[string]interface{}{
		"total_quantity":   totalQty,
		"estimated_amount": bom.TotalAmount,
	})
	response.SuccessMsg(c, "采购申请单生成成功", gin.H{
		"requestId":  request.ID,
		"requestNo":  request.RequestNo,
		"isExisting": false,
	})
}

// purchaseRequestTenant 采购申请的归属租户一律跟随 BOM。
// 超管在 PC 代录时 BodyTenantID(c, 0) 会落到默认租户 1，真实租户在「采购申请」列表
// 里看不到这张单，采购闭环断在这一环（与 requisition.go 里「提料单跟随生产订单」同一口径）。
// BOM 租户为 0 的脏数据才回退到请求租户。
func purchaseRequestTenant(c *gin.Context, bom pm.BomList) int64 {
	if bom.TenantID > 0 {
		return bom.TenantID
	}
	return tenant.BodyTenantID(c, 0)
}

// BatchGeneratePurchase 批量生成采购申请单
func (h *BomStockHandler) BatchGeneratePurchase(c *gin.Context) {
	var bomIds []int64
	if err := c.ShouldBindJSON(&bomIds); err != nil {
		// 与“没勾选”分开提示：两者合成一句“参数不能为空”时，调用方传了非法 body 也无从察觉自己写错了格式
		response.BadRequest(c, "bomIds 格式错误，应提交 JSON 数字数组，如 [1,2]")
		return
	}
	if len(bomIds) == 0 {
		response.BadRequest(c, "请先勾选至少一张BOM清单")
		return
	}
	// 逐张 validateStock 是串行多查，而 PC「BOM 清单」列表不分页，“全选”可能是一次几百张；
	// 上限卡住并给可读提示，比让请求跑到前端超时、而用户不知道到底生成到哪一步安全。
	const maxBatchBoms = 100
	if len(bomIds) > maxBatchBoms {
		response.BadRequest(c, fmt.Sprintf("单次最多生成 %d 张采购申请，当前选中 %d 张，请分批提交", maxBatchBoms, len(bomIds)))
		return
	}
	priority := c.DefaultQuery("priority", "2")
	requiredDate := c.Query("requiredDate")
	successCount := 0
	createdCount := 0
	existingCount := 0
	// 逐张跳过的原因也要回报：早期只回 successCount，用户在 PC 勾了十几张清单
	// 却看到「新增 0 张」，无从判断是库存充足、已存在申请，还是清单根本无权访问。
	sufficientCount := 0
	failedCount := 0
	for _, bomID := range bomIds {
		if bomID <= 0 {
			failedCount++
			continue
		}
		var bom pm.BomList
		if err := h.db.First(&bom, bomID).Error; err != nil {
			failedCount++
			continue
		}
		if !tenant.TenantAccessible(c, bom.TenantID) {
			failedCount++
			continue
		}
		var existing pm.PurchaseRequest
		if err := h.db.Where("bom_id = ? AND del_flag = 0", bomID).Order("id DESC").First(&existing).Error; err == nil {
			// 已有申请算“已处理”但不算“新建”：早期两者合用一个计数，前端“已生成 N 张”会谎报
			successCount++
			existingCount++
			continue
		}
		items, err := h.validateStock(c, bomID)
		if err != nil {
			failedCount++
			continue
		}
		var shortage []StockCheckItem
		for _, it := range items {
			if !it.StockSufficient && it.ShortageQty > 0 {
				shortage = append(shortage, it)
			}
		}
		if len(shortage) == 0 {
			sufficientCount++
			continue
		}
		// 逐条生成（单条逻辑抽取为独立方法）
		if h.createPurchaseRequest(c, bom, shortage, priority, requiredDate) {
			successCount++
			createdCount++
		} else {
			failedCount++
		}
	}
	response.SuccessMsg(c, "批量生成完成", gin.H{
		"successCount":    successCount,
		"createdCount":    createdCount,
		"existingCount":   existingCount,
		"sufficientCount": sufficientCount,
		"failedCount":     failedCount,
	})
}

// createPurchaseRequest 创建采购申请单（主单+明细），返回是否成功
// 写入口径必须与上面的 GeneratePurchase 一致：申请人取登录态（网关 X-User-Name），
// estimated_amount 与 total_quantity 同步落库 —— 批量路径早期只写了 total_quantity，
// PC「采购申请」列表的申请人与金额两列因此成批为空。
func (h *BomStockHandler) createPurchaseRequest(c *gin.Context, bom pm.BomList, shortage []StockCheckItem, priority, requiredDate string) bool {
	now := time.Now()
	uid, name := currentUser(c)
	request := pm.PurchaseRequest{
		TenantID:          purchaseRequestTenant(c, bom),
		RequestNo:         h.genPurchaseRequestNo(),
		BomID:             &bom.ID,
		BomNo:             bom.BomNo,
		ProductionOrderID: &bom.ProductionOrderID,
		ProductionOrderNo: bom.ProductionOrderNo,
		RequestType:       "1",
		ApplicantID:       &uid,
		ApplicantName:     name,
		ApplicationDate:   &now,
		Priority:          priority,
		Status:            "0",
		TotalItems:        len(shortage),
		CreateTime:        now,
		UpdateTime:        now,
	}
	if requiredDate != "" {
		if t, err := time.Parse("2006-01-02", requiredDate); err == nil {
			request.RequiredDate = &t
		}
	}
	if err := h.db.Create(&request).Error; err != nil {
		return false
	}
	var totalQty float64
	for _, it := range shortage {
		totalQty += it.ShortageQty
	}
	allocations := allocateBomAmount(bom.TotalAmount, shortage)
	for i, it := range shortage {
		h.db.Table("t_purchase_request_detail").Create(map[string]interface{}{
			"request_id":        request.ID,
			"request_no":        request.RequestNo,
			"material_id":       it.MaterialID,
			"material_code":     it.MaterialCode,
			"material_name":     it.MaterialName,
			"specification":     it.Specification,
			"unit":              it.Unit,
			"required_quantity": it.RequiredQty,
			"current_stock":     it.CurrentStock,
			"shortage_quantity": it.ShortageQty,
			"estimated_price":   unitPriceOf(allocations[i], it.ShortageQty),
			"estimated_amount":  allocations[i],
			"status":            "0",
		})
	}
	h.db.Model(&pm.PurchaseRequest{}).Where("id = ?", request.ID).Updates(map[string]interface{}{
		"total_quantity":   totalQty,
		"estimated_amount": bom.TotalAmount,
	})
	return true
}

// allocateBomAmount 把 BOM 清单金额按缺口数量占比分摊到缺料行。
// 采购申请只覆盖缺料部分，但金额口径要求跟随 BOM（t_bom_list.total_amount）；
// 明细合计必须等于主单「预估金额」，最后一行吃掉四舍五入差额。
func allocateBomAmount(total float64, shortage []StockCheckItem) []float64 {
	out := make([]float64, len(shortage))
	if total <= 0 || len(shortage) == 0 {
		return out
	}
	var sumQty float64
	for _, it := range shortage {
		sumQty += it.ShortageQty
	}
	if sumQty <= 0 {
		return out
	}
	var used float64
	for i, it := range shortage {
		if i == len(shortage)-1 {
			last := math.Round((total-used)*100) / 100
			if last < 0 {
				last = 0
			}
			out[i] = last
			continue
		}
		out[i] = math.Round(total*it.ShortageQty/sumQty*100) / 100
		used += out[i]
	}
	return out
}

// unitPriceOf 分摊金额反推预估单价（保留两位小数），数量为 0 时返回 0
func unitPriceOf(amount, qty float64) float64 {
	if qty <= 0 {
		return 0
	}
	return math.Round(amount/qty*100) / 100
}

// genPurchaseRequestNo 生成采购申请单号 PR-yyyyMMdd-0001
func (h *BomStockHandler) genPurchaseRequestNo() string {
	dateStr := time.Now().Format("20060102")
	prefix := "PR-" + dateStr + "-"
	var no string
	h.db.Model(&pm.PurchaseRequest{}).
		Where("request_no LIKE ?", prefix+"%").
		Select("MAX(request_no)").Scan(&no)
	maxSeq := 0
	if no != "" {
		if idx := strings.LastIndex(no, "-"); idx >= 0 {
			if n, err := strconv.Atoi(no[idx+1:]); err == nil {
				maxSeq = n
			}
		}
	}
	return prefix + strconv.Itoa(maxSeq+1)
}
