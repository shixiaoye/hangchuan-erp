package handler

import (
	"errors"
	"fmt"
	"math"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	cmnmodel "github.com/snowflake/erp/common/model"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	wh "github.com/snowflake/erp/services/warehouse/model"
	"gorm.io/gorm"
)

// ========== 供应商送货单（对照 Java supplier_outbound_submit / wechat submit） ==========
// 状态机：0待确认 → 1已到货 → 2已审核 → 3已入库；审核可驳回 → 9；实收有差异 → 4差异待处理
// （状态文案以 PC 端 warehouse/submits 的 SUBMIT_STATUS 为准，各端保持一致）
// 说明：Java 中送货单从采购服务发起，Go 侧提供仓库端确认/审核/入库闭环

// ListSubmits 送货单分页列表
// deliveryStatus：pending(待收货 0/1/2) / received(已收货 3) / discrepancy(有差异 4)
func (h *WarehouseHandler) ListSubmits(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	whID := c.Query("whId")
	status := c.Query("status")
	deliveryStatus := c.Query("deliveryStatus")
	supplierID := c.Query("supplierId")
	keyword := c.Query("keyword")

	var total int64
	var list []wh.WhSubmit
	query := h.db.Model(&wh.WhSubmit{}).Where("del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	if whID != "" {
		query = query.Where("warehouse_id = ?", whID)
	}
	if status != "" {
		query = query.Where("status = ?", status)
	} else if deliveryStatus == "pending" {
		query = query.Where("status IN ('0','1','2')")
	} else if deliveryStatus == "received" {
		query = query.Where("status = '3'")
	} else if deliveryStatus == "discrepancy" {
		// 有差异：含差异待处理(status=4)与已收货但有核查差异(status=3+check_status=2)
		query = query.Where("check_status = '2'")
	}
	if supplierID != "" {
		query = query.Where("supplier_id = ?", supplierID)
	}
	if keyword != "" {
		query = query.Where("submit_no LIKE ? OR supplier_name LIKE ? OR purchase_order_no LIKE ?",
			"%"+keyword+"%", "%"+keyword+"%", "%"+keyword+"%")
	}
	query.Count(&total)
	query.Order("create_time DESC").Offset((page - 1) * size).Limit(size).Find(&list)

	// 汇总明细金额/重量/数量 → totalAmount / totalWeight / totalQuantity
	// 主表只有 total_amount 列，数量和品种数没有落库列，只能从明细聚合出来
	vos := wh.SubmitVOs(list)
	if len(list) > 0 {
		ids := make([]int64, 0, len(list))
		for i := range list {
			ids = append(ids, list[i].ID)
		}
		var sums []struct {
			SubmitID    int64
			Total       float64
			TotalWeight float64
			TotalQty    float64
			Variety     int
		}
		h.db.Model(&wh.WhSubmitDetail{}).
			Select("submit_id, COALESCE(SUM(amount),0) AS total, COALESCE(SUM(total_weight),0) AS total_weight, COALESCE(SUM(quantity),0) AS total_qty, COUNT(DISTINCT material_id) AS variety").
			Where("submit_id IN ?", ids).Group("submit_id").Scan(&sums)
		sumMap := make(map[int64]float64, len(sums))
		weightMap := make(map[int64]float64, len(sums))
		qtyMap := make(map[int64]float64, len(sums))
		varietyMap := make(map[int64]int, len(sums))
		for _, s := range sums {
			sumMap[s.SubmitID] = s.Total
			weightMap[s.SubmitID] = s.TotalWeight
			qtyMap[s.SubmitID] = s.TotalQty
			varietyMap[s.SubmitID] = s.Variety
		}
		for i := range vos {
			vos[i].TotalAmount = sumMap[list[i].ID]
			vos[i].TotalWeight = math.Round(weightMap[list[i].ID]*10000) / 10000
			vos[i].TotalQuantity = qtyMap[list[i].ID]
			vos[i].TotalVariety = varietyMap[list[i].ID]
		}
	}
	response.SuccessPage(c, vos, total, page, size)
}

// GetSubmit 送货单详情（含明细与日志）
func (h *WarehouseHandler) GetSubmit(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var submit wh.WhSubmit
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&submit).Error; err != nil {
		response.Error(c, 500, "送货单不存在")
		return
	}
	if !tenant.TenantAccessible(c, submit.TenantID) {
		response.Forbidden(c, "无权操作该送货单")
		return
	}
	var details []wh.WhSubmitDetail
	h.db.Where("submit_id = ?", id).Find(&details)
	// 汇总明细总重/数量/品种数 → 送货单主表口径（这几项没有落库列）
	var submitTotalWeight, submitTotalQty float64
	materialSet := make(map[int64]struct{}, len(details))
	for i := range details {
		submitTotalWeight += details[i].TotalWeight
		submitTotalQty += details[i].Quantity
		materialSet[details[i].MaterialID] = struct{}{}
	}
	// 先转响应投影，再回填质检信息：qualified* 三个键在权威定义里没有对应的列，
	// 是仓库端从关联入库单明细拼出来的（按物料ID匹配）
	detailVOs := wh.DetailVOs(details)
	if submit.InboundReceiptID > 0 {
		var inboundDetails []wh.WhInboundDetail
		h.db.Where("inbound_order_id = ?", submit.InboundReceiptID).Find(&inboundDetails)
		byMat := make(map[int64]wh.WhInboundDetail, len(inboundDetails))
		for _, d := range inboundDetails {
			byMat[d.MaterialID] = d
		}
		for i := range details {
			if ib, ok := byMat[details[i].MaterialID]; ok {
				detailVOs[i].QualifiedQty = ib.QualifiedQty
				detailVOs[i].UnqualifiedQty = ib.UnqualifiedQty
				detailVOs[i].UnqualifiedReason = ib.UnqualifiedReason
			}
		}
	}
	var logs []wh.WhSubmitLog
	h.db.Where("submit_id = ?", id).Order("operation_time ASC").Find(&logs)
	vo := wh.SubmitToVO(submit)
	vo.DetailList = detailVOs
	vo.LogList = wh.LogVOs(logs)
	vo.TotalWeight = math.Round(submitTotalWeight*10000) / 10000
	vo.TotalQuantity = submitTotalQty
	vo.TotalVariety = len(materialSet)
	// 回填送货日期（submitDate 为兼容旧前端字段，数据源 delivery_date）
	if vo.DeliveryDate != nil {
		vo.SubmitDate = *vo.DeliveryDate
	}
	response.Success(c, vo)
}

// ConfirmSubmit 确认送货单（0→1，仓库确认到货）
//
// 同时是收货仓库的认领时机：供应商提交时不再采集仓库（其无从知晓甲方有哪些仓库），
// 单据可能带着 warehouse_id=0 进来；谁收这批货，就在这里把仓库定下来，
// 后续审核→入库→库存全部读送货单上的 warehouse_id。
func (h *WarehouseHandler) ConfirmSubmit(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Operator string `json:"operator"`
		Remark   string `json:"remark"`
		// WhID 收货仓库ID：仅在送货单尚未指定仓库时生效（必填）
		WhID int64 `json:"whId"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhSubmit
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "送货单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该送货单")
		return
	}
	if !cmnmodel.CanTransit(exist.Status, cmnmodel.SubmitStatusConfirmed) {
		response.Error(c, 500, "只有待确认状态的送货单才能确认")
		return
	}

	// 收货仓库：已有则不改派（避免多仓库抢单），为空则必须本次指定
	warehouseID, warehouseName := exist.WarehouseID, exist.WarehouseName
	assigned := false
	if warehouseID <= 0 {
		whTID, name, msg := h.warehouseTenantOf(c, req.WhID)
		if msg != "" {
			response.Error(c, 500, msg)
			return
		}
		if whTID != exist.TenantID {
			response.Error(c, 500, "该仓库与送货单不属于同一租户，不能指定为收货仓库")
			return
		}
		warehouseID, warehouseName, assigned = req.WhID, name, true
	}

	now := time.Now()
	updates := map[string]interface{}{
		"status": cmnmodel.SubmitStatusConfirmed, "update_time": now,
	}
	if assigned {
		updates["warehouse_id"] = warehouseID
		updates["warehouse_name"] = warehouseName
	}
	content := "仓库确认送货单到货"
	if assigned {
		content = "仓库确认送货单到货，指定收货仓库：" + warehouseName
	}
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&wh.WhSubmit{}).Where("id = ?", id).Updates(updates).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhSubmitLog{
			SubmitID: id, SubmitNo: exist.SubmitNo,
			OperationType: "确认送货", OperationContent: content,
			OldStatus: exist.Status, NewStatus: cmnmodel.SubmitStatusConfirmed,
			OperatorName: req.Operator, OperationTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "确认失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// ReviewSubmit 审核送货单（1→2通过 / 1→9驳回）
func (h *WarehouseHandler) ReviewSubmit(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Pass     bool   `json:"pass"`
		Reviewer string `json:"reviewer"`
		Remark   string `json:"remark"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhSubmit
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "送货单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该送货单")
		return
	}
	if !cmnmodel.CanTransit(exist.Status, cmnmodel.SubmitStatusReviewed) {
		response.Error(c, 500, "只有已确认状态的送货单才能审核")
		return
	}

	newStatus := cmnmodel.SubmitStatusReviewed
	operateType := "审核通过"
	if !req.Pass {
		newStatus = cmnmodel.SubmitStatusRejected
		operateType = "审核驳回"
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		updates := map[string]interface{}{
			"status": newStatus, "review_remark": req.Remark, "update_time": now,
		}
		if err := tx.Model(&wh.WhSubmit{}).Where("id = ?", id).Updates(updates).Error; err != nil {
			return err
		}
		return tx.Create(&wh.WhSubmitLog{
			SubmitID: id, SubmitNo: exist.SubmitNo,
			OperationType: operateType, OperationContent: operateType,
			OldStatus: exist.Status, NewStatus: newStatus,
			OperatorName: req.Reviewer, OperationTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "审核失败: "+err.Error())
		return
	}
	response.Success(c, nil)
}

// ConfirmAndInbound 确认收货并入库（2→3，对照 Java confirmAndInbound）
// 按实收数量入库；存在差异（送货数≠实收数）则状态置为 4差异待处理；
// 差异状态(4)再次确认则关闭差异回到已收货(3)；
// 质检：支持传入合格数量（qualifiedQty），库存仅按合格数量增加，不合格品不入库存
func (h *WarehouseHandler) ConfirmAndInbound(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		Keeper string `json:"keeper"`
		Remark string `json:"remark"`
		// 质检员（写入入库单主表 quality_inspector_name）
		QualityInspector string `json:"qualityInspector"`
		// 可选：实收数量覆盖（key=detailId, value=实收数量）；不传则默认全收
		ReceiptQty map[int64]float64 `json:"receiptQty"`
		// 可选：质检合格数量覆盖（key=detailId, value=合格数量）；不传默认实收数量全部合格；
		// 不合格数量 = 实收数量 − 合格数量，不合格品不增加库存
		QualifiedQty map[int64]float64 `json:"qualifiedQty"`
		// 可选：不合格原因（key=detailId, value=原因）
		UnqualifiedReasons map[int64]string `json:"unqualifiedReasons"`
		// 可选：明细差异类型（key=detailId, value=1缺少/2多余/3损坏/4规格不符）；
		// 有差异但未传时按差异方向推断（实收<提交→1缺少，实收>提交→2多余）
		DiscrepancyTypes map[int64]string `json:"discrepancyTypes"`
		// 可选：明细单重覆盖（key=detailId, value=单重kg）；不传则用送货单明细带出的理论单重
		UnitWeight map[int64]float64 `json:"unitWeight"`
		// 可选：明细总重覆盖（key=detailId, value=总重kg）；不传则按 单重×实收数量 计算
		TotalWeight map[int64]float64 `json:"totalWeight"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhSubmit
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "送货单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该送货单")
		return
	}
	if !cmnmodel.CanConfirmInbound(exist.Status) {
		response.Error(c, 500, "只有已审核或有差异的送货单才能确认收货入库")
		return
	}
	// 入库归属硬要求：库存、入库单、出入库记录都取送货单上的 warehouse_id，
	// 为 0 会把这批料写进不存在的仓库。正常链路在确认到货时已认领，这里只挡住越级操作。
	if exist.WarehouseID <= 0 {
		response.Error(c, 500, "送货单尚未指定收货仓库，请先确认到货并选择仓库")
		return
	}

	var details []wh.WhSubmitDetail
	h.db.Where("submit_id = ?", id).Find(&details)
	if len(details) == 0 {
		response.Error(c, 500, "送货单没有明细")
		return
	}

	now := time.Now()
	hasDiff := false
	diffDetailCount := 0
	inboundOrderID := exist.InboundReceiptID
	newStatus := cmnmodel.SubmitStatusInbound // 事务内外共用（响应需返回实际状态）
	// 补发单实收汇总（按物料ID），用于闭环回写原差异单已补发数量
	replenishedQty := map[int64]float64{}

	err := h.db.Transaction(func(tx *gorm.DB) error {
		// 生成入库单（关联送货单）
		if inboundOrderID == 0 {
			// 预计算实收汇总（含请求覆盖与质检扣减），回填入库单主表 total_quantity/total_variety
			var totalQty float64
			totalVariety := 0
			var totalQualified float64
			var totalUnqualified float64
			var totalWeight float64
			for _, d := range details {
				receiptQty := h.receiptQty(d, req.ReceiptQty)
				if receiptQty <= 0 {
					continue
				}
				qualifiedQty := h.qualityQty(d.ID, receiptQty, req.QualifiedQty)
				if qualifiedQty <= 0 {
					totalUnqualified += receiptQty
					continue
				}
				totalQty += qualifiedQty
				totalQualified += qualifiedQty
				totalUnqualified += receiptQty - qualifiedQty
				totalWeight += h.detailTotalWeight(d, qualifiedQty, req.UnitWeight, req.TotalWeight)
				totalVariety++
			}
			inbound := wh.WhInboundOrder{
				TenantID:        exist.TenantID,
				InboundNo:       h.generateInboundNo(),
				InboundType:     "5", // OCR/送货单入库
				WhID:            exist.WarehouseID,
				WhName:          exist.WarehouseName,
				SupplierID:      exist.SupplierID,
				SupplierName:    exist.SupplierName,
				PurchaseOrderID: exist.PurchaseOrderID,
				PurchaseOrderNo: exist.PurchaseOrderNo,
				InboundDate:     now,
				TotalQuantity:   totalQty,
				TotalVariety:    totalVariety,
				TotalWeight:     totalWeight,
				QualifiedQty:    totalQualified,
				UnqualifiedQty:  totalUnqualified,
				Status:          "2",
				KeeperName:      req.Keeper,
				ReviewerName:    req.QualityInspector, // 质检员
				ReviewTime:      &now,
				InboundTime:     &now,
				Remark:          "送货单确认收货入库",
				DelFlag:         "0",
				CreateTime:      now,
			}
			if err := tx.Create(&inbound).Error; err != nil {
				return err
			}
			inboundOrderID = inbound.ID

			// 明细入库 + 加库存（库存量=质检合格数量，不合格品不入库存）
			for _, d := range details {
				receiptQty := h.receiptQty(d, req.ReceiptQty)
				if receiptQty != d.Quantity {
					hasDiff = true
				}
				// 补发单实收汇总（用于闭环回写原差异单已补发数量）
				if exist.ParentSubmitID > 0 && receiptQty > 0 {
					replenishedQty[d.MaterialID] += receiptQty
				}
				// 更新明细实收与差异（并标注明细核查状态：有差异→2 无差异→1，对齐 Java 确认入库时 setCheckStatus）
				detailStatus := cmnmodel.SubmitCheckNoDiff
				discType := "0"
				if d.Quantity-receiptQty != 0 {
					detailStatus = cmnmodel.SubmitCheckHasDiff
					diffDetailCount++
					// 差异类型：优先用请求显式标注，未传按差异方向推断（实收<提交→1缺少，实收>提交→2多余）
					discType = req.DiscrepancyTypes[d.ID]
					if discType == "" {
						discType = "1"
						if receiptQty > d.Quantity {
							discType = "2"
						}
					}
				}
				if err := tx.Model(&wh.WhSubmitDetail{}).Where("id = ?", d.ID).Updates(map[string]interface{}{
					"actual_quantity":      receiptQty,
					"discrepancy_quantity": d.Quantity - receiptQty,
					"check_status":         detailStatus,
					"discrepancy_type":     discType,
					"unit_weight":          h.detailUnitWeight(d, req.UnitWeight),
					"total_weight":         h.detailTotalWeight(d, receiptQty, req.UnitWeight, req.TotalWeight),
				}).Error; err != nil {
					return err
				}
				if receiptQty <= 0 {
					continue
				}
				// 质检：默认实收全部合格，支持请求覆盖合格数量；不合格品不增加库存
				qualifiedQty := h.qualityQty(d.ID, receiptQty, req.QualifiedQty)
				unqualifiedQty := receiptQty - qualifiedQty
				qualityStatus := "1"
				if unqualifiedQty > 0 {
					qualityStatus = "2"
				}
				if qualifiedQty <= 0 {
					// 全部不合格：不入库不增加库存（不合格原因已由请求方记录）
					continue
				}
				// 入库明细
				inboundDetail := wh.WhInboundDetail{
					InboundID:         inbound.ID,
					InboundNo:         inbound.InboundNo,
					MaterialID:        d.MaterialID,
					MaterialNo:        d.MaterialCode,
					MaterialName:      d.MaterialName,
					Spec:              d.Specification,
					Unit:              d.Unit,
					UnitWeight:        h.detailUnitWeight(d, req.UnitWeight),
					Quantity:          qualifiedQty,
					TotalWeight:       h.detailTotalWeight(d, qualifiedQty, req.UnitWeight, req.TotalWeight),
					UnitPrice:         d.UnitPrice,
					Amount:            qualifiedQty * d.UnitPrice,
					QualityStatus:     qualityStatus,
					QualifiedQty:      qualifiedQty,
					UnqualifiedQty:    unqualifiedQty,
					UnqualifiedReason: req.UnqualifiedReasons[d.ID],
					Remark:            "送货单确认入库",
				}
				if err := tx.Create(&inboundDetail).Error; err != nil {
					return err
				}
				if err := h.addInventory(tx, inboundDetail, exist.WarehouseID, exist.WarehouseName, now, exist.TenantID); err != nil {
					return err
				}
				// 出入库记录（数量=质检合格数量）
				if err := tx.Create(&wh.WhStockRecord{
					RecordNo:     "SR" + now.Format("20060102150405"),
					RecordType:   "1",
					MaterialID:   d.MaterialID,
					MaterialNo:   d.MaterialCode,
					MaterialName: d.MaterialName,
					Spec:         d.Specification,
					Unit:         d.Unit,
					WhID:         exist.WarehouseID,
					WhName:       exist.WarehouseName,
					Quantity:     qualifiedQty,
					SourceType:   "5",
					SourceNo:     exist.SubmitNo,
					Operator:     req.Keeper,
					Remark:       "送货单确认入库",
					CreateTime:   now,
				}).Error; err != nil {
					return err
				}
				// 缺料池联动：采购入库自动结案（按采购订单→采购申请→缺料池行关联）
				if err := h.syncShortagePool(tx, exist.PurchaseOrderID, d.MaterialID, qualifiedQty, now); err != nil {
					return err
				}
				// 实际价回写：供应商发货价 → 采购订单明细 + 供应商物料映射最近成交价
				if err := h.backfillActualPrice(tx, exist, d, req.Keeper, now); err != nil {
					return err
				}
			}
		}

		// 更新送货单状态与入库单关联（并标注核查状态：有差异→2 无差异→1，对齐 Java 确认入库时 setCheckStatus）
		checkStatus := cmnmodel.SubmitCheckNoDiff
		if hasDiff {
			checkStatus = cmnmodel.SubmitCheckHasDiff
		}
		newStatus = cmnmodel.SubmitStatusInbound
		content := "确认收货并入库"
		if hasDiff {
			newStatus = cmnmodel.SubmitStatusDiscrepancy
			content = "确认收货入库，存在数量差异"
		}
		if exist.Status == cmnmodel.SubmitStatusDiscrepancy {
			content = "处理差异，确认收货入库"
		}
		if err := tx.Model(&wh.WhSubmit{}).Where("id = ?", id).Updates(map[string]interface{}{
			"status": newStatus, "inbound_receipt_id": inboundOrderID,
			"check_status": checkStatus, "check_time": now, "check_remark": content,
			"discrepancy_count": diffDetailCount,
			"update_time":       now,
		}).Error; err != nil {
			return err
		}
		if err := tx.Create(&wh.WhSubmitLog{
			SubmitID: id, SubmitNo: exist.SubmitNo,
			OperationType: "确认入库", OperationContent: content,
			OldStatus: exist.Status, NewStatus: newStatus,
			OperatorName: req.Keeper, OperationTime: now,
		}).Error; err != nil {
			return err
		}
		// 采购订单联动：回写已收数量并推进订单状态（4差异处理同样触发）
		if err := h.syncPurchaseOrderOnInbound(tx, &exist, now, req.Keeper); err != nil {
			return err
		}
		// 补发单闭环：补发单确认入库后，原差异单标记为已补发并回写已补发数量（对齐 Java closeReplenishLoop）
		return h.closeReplenishLoop(tx, &exist, replenishedQty, now)
	})
	if err != nil {
		response.Error(c, 500, "确认收货入库失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "确认收货成功", gin.H{"status": newStatus, "hasDiff": hasDiff})
}

// receiptQty 计算明细实收数量：请求覆盖优先，否则用明细记录实收，再否则按提交数量全收
func (h *WarehouseHandler) receiptQty(d wh.WhSubmitDetail, overrides map[int64]float64) float64 {
	receiptQty := d.ActualQuantity
	if q, ok := overrides[d.ID]; ok {
		receiptQty = q
	}
	if receiptQty == 0 {
		receiptQty = d.Quantity
	}
	return receiptQty
}

// qualityQty 计算明细质检合格数量：未传质检覆盖默认实收全部合格；传入则截断到 [0, 实收]
func (h *WarehouseHandler) qualityQty(detailID int64, receiptQty float64, qualified map[int64]float64) float64 {
	if q, ok := qualified[detailID]; ok {
		if q < 0 {
			return 0
		}
		if q > receiptQty {
			return receiptQty
		}
		return q
	}
	return receiptQty
}

// detailUnitWeight 明细单重：请求覆盖优先，否则用送货单明细理论单重，再否则按 明细总重÷送货数量 推导
func (h *WarehouseHandler) detailUnitWeight(d wh.WhSubmitDetail, overrides map[int64]float64) float64 {
	uw := d.UnitWeight
	if w, ok := overrides[d.ID]; ok && w > 0 {
		uw = w
	}
	if uw <= 0 && d.TotalWeight > 0 && d.Quantity > 0 {
		uw = d.TotalWeight / d.Quantity
	}
	return uw
}

// detailTotalWeight 明细总重：请求覆盖优先，否则按 单重×数量 计算（保留4位小数）
func (h *WarehouseHandler) detailTotalWeight(d wh.WhSubmitDetail, qty float64, unitOverrides, totalOverrides map[int64]float64) float64 {
	if w, ok := totalOverrides[d.ID]; ok && w > 0 {
		return w
	}
	return math.Round(h.detailUnitWeight(d, unitOverrides)*qty*10000) / 10000
}

// syncShortagePool 缺料池采购入库自动结案联动
// 入库明细按 采购订单→采购申请(purchase_request_id)→缺料池行 关联，累计已解决数量；
// 达标（已解决 ≥ 原缺口）后缺料池行状态置为 2已解决
func (h *WarehouseHandler) syncShortagePool(tx *gorm.DB, purchaseOrderID int64, materialID int64, qualifiedQty float64, now time.Time) error {
	if purchaseOrderID <= 0 || materialID <= 0 || qualifiedQty <= 0 {
		return nil
	}
	var po struct {
		PurchaseRequestID int64
	}
	if err := tx.Table("t_purchase_order").Select("purchase_request_id").Where("id = ?", purchaseOrderID).Scan(&po).Error; err != nil {
		return err
	}
	if po.PurchaseRequestID <= 0 {
		return nil
	}
	var rows []struct {
		ID               int64
		RequiredQuantity float64
		ShortageQuantity float64
		ResolvedQuantity float64
	}
	if err := tx.Table("t_material_requisition_shortage").
		Select("id, required_quantity, shortage_quantity, resolved_quantity").
		Where("purchase_request_id = ? AND material_id = ? AND status IN ('0','1') AND del_flag = '0'", po.PurchaseRequestID, materialID).
		Scan(&rows).Error; err != nil {
		return err
	}
	for _, r := range rows {
		outstanding := r.ShortageQuantity + r.ResolvedQuantity // 原缺口
		resolved := r.ResolvedQuantity + qualifiedQty
		updates := map[string]interface{}{
			"resolved_quantity": resolved,
			"update_time":       now,
		}
		if resolved >= outstanding {
			updates["status"] = "2"
			updates["shortage_quantity"] = 0
		}
		if err := tx.Table("t_material_requisition_shortage").Where("id = ?", r.ID).Updates(updates).Error; err != nil {
			return err
		}
	}
	return nil
}

// backfillActualPrice 入库后回写实际采购价（供应商发货价 > 0 时）：
// 1) 回写采购订单明细 unit_price/amount，使“最近采购单价”估算体现实际成交价（方案A）；
// 2) 更新供应商-物料映射 purchase_price/last_purchase_date 并记录价格历史，后续拆单直接用最近成交价（方案C）
func (h *WarehouseHandler) backfillActualPrice(tx *gorm.DB, exist wh.WhSubmit, d wh.WhSubmitDetail, operator string, now time.Time) error {
	if d.UnitPrice <= 0 {
		return nil
	}
	// 1. 回写采购订单明细（amount 按订单数量重算，保持订单金额语义）
	if exist.PurchaseOrderID > 0 {
		if err := tx.Exec("UPDATE t_purchase_order_detail SET unit_price = ?, amount = ? * order_quantity, update_time = ? WHERE order_id = ? AND material_id = ?",
			d.UnitPrice, d.UnitPrice, now, exist.PurchaseOrderID, d.MaterialID).Error; err != nil {
			return err
		}
	}
	// 2. 更新供应商-物料映射最近成交价（存在映射才更新；价格变化记录历史）
	if exist.SupplierID > 0 {
		var ms struct {
			ID            int64
			PurchasePrice float64
		}
		if err := tx.Table("t_material_supplier").Select("id, purchase_price").
			Where("supplier_id = ? AND material_id = ? AND del_flag = '0'", exist.SupplierID, d.MaterialID).
			Scan(&ms).Error; err != nil {
			return err
		}
		if ms.ID > 0 {
			if d.UnitPrice != ms.PurchasePrice {
				oldPrice := ms.PurchasePrice
				rate := 0.0
				if oldPrice > 0 {
					rate = (d.UnitPrice - oldPrice) / oldPrice
				}
				if err := tx.Exec("INSERT INTO t_material_supplier_price_history (material_supplier_id, material_id, supplier_id, old_price, new_price, price_change_rate, change_reason, effective_date, create_by, create_time) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
					ms.ID, d.MaterialID, exist.SupplierID, oldPrice, d.UnitPrice, rate,
					"采购入库实际价回写", now.Format("2006-01-02"), operator, now).Error; err != nil {
					return err
				}
			}
			if err := tx.Table("t_material_supplier").Where("id = ?", ms.ID).Updates(map[string]interface{}{
				"purchase_price":     d.UnitPrice,
				"last_purchase_date": now,
				"update_by":          operator,
				"update_time":        now,
			}).Error; err != nil {
				return err
			}
		}
	}
	return nil
}

// ApplyWriteOff PC 代录差异核销申请（免补发），与 ConfirmWriteOff 配成两步
//
// 为什么仓库域也要一个「申请」：原申请口在供应商域（/wechat/supplier 的 WriteOffApply），
// 依赖 currentSupplier 会话。供应商不装 APP 时，差异单会一直卡在 replenish_status=0，
// 仓库端的「确认核销」永远等不到可确认的申请。此处由采购/仓管代供应商登记免补发意见，
// 前置条件与状态流转（check_status=2 且 replenish_status 0→3）与供应商端完全一致，
// 不新增任何状态，也不越过「必须仓库再确认一次」这道闸。
// 入参：{writeOffType(1损坏 2规格不符 3已协商免补发), writeOffRemark, operator}
func (h *WarehouseHandler) ApplyWriteOff(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req struct {
		WriteOffType   string `json:"writeOffType"`
		WriteOffRemark string `json:"writeOffRemark"`
		Operator       string `json:"operator"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	writeOffTypeText := map[string]string{"1": "损坏", "2": "规格不符", "3": "已协商免补发"}
	if _, ok := writeOffTypeText[req.WriteOffType]; !ok {
		response.BadRequest(c, "请选择核销原因")
		return
	}

	var exist wh.WhSubmit
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "送货单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该送货单")
		return
	}
	if exist.CheckStatus != cmnmodel.SubmitCheckHasDiff {
		response.Error(c, 500, "只有核查为有差异的送货单才能申请核销")
		return
	}
	if exist.ReplenishStatus != cmnmodel.SubmitReplenishNone {
		response.Error(c, 500, "该差异单已发起过补发或核销，请勿重复操作")
		return
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&wh.WhSubmit{}).Where("id = ?", id).Updates(map[string]interface{}{
			"replenish_status": cmnmodel.SubmitReplenishWriteOff,
			"write_off_type":   req.WriteOffType,
			"write_off_remark": req.WriteOffRemark,
			"write_off_time":   now,
			"update_time":      now,
		}).Error; err != nil {
			return err
		}
		content := "代录核销申请（免补发），原因：" + writeOffTypeText[req.WriteOffType]
		if req.WriteOffRemark != "" {
			content += "，说明：" + req.WriteOffRemark
		}
		return tx.Create(&wh.WhSubmitLog{
			SubmitID: id, SubmitNo: exist.SubmitNo,
			OperationType: "核销申请", OperationContent: content,
			OldStatus: exist.Status, NewStatus: exist.Status,
			OperatorName: req.Operator, OperationTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "核销申请失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "核销申请已登记，等待确认核销", nil)
}

// ConfirmWriteOff 仓库确认差异核销（供应商已申请核销 replenish_status=3 → 4，差异单关闭 status 4→3）
// 入参：{operator, remark}；响应：{"code":200,"msg":"核销确认成功，差异已关闭"}
func (h *WarehouseHandler) ConfirmWriteOff(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	if id <= 0 {
		response.Error(c, 500, "送货单不存在")
		return
	}
	var req struct {
		Operator string `json:"operator"`
		Remark   string `json:"remark"`
	}
	_ = c.ShouldBindJSON(&req)

	var exist wh.WhSubmit
	if err := h.db.Where("id = ? AND del_flag = '0'", id).First(&exist).Error; err != nil {
		response.Error(c, 500, "送货单不存在")
		return
	}
	if !tenant.TenantAccessible(c, exist.TenantID) {
		response.Forbidden(c, "无权操作该送货单")
		return
	}
	if exist.ReplenishStatus != cmnmodel.SubmitReplenishWriteOff {
		response.Error(c, 500, "该送货单没有待确认的核销申请")
		return
	}

	now := time.Now()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		// 标记已核销并关闭差异状态（4→3，差异不再待处理）
		if err := tx.Model(&wh.WhSubmit{}).Where("id = ?", id).Updates(map[string]interface{}{
			"replenish_status": cmnmodel.SubmitReplenishWrittenOff,
			"status":           cmnmodel.SubmitStatusInbound,
			"update_time":      now,
		}).Error; err != nil {
			return err
		}
		content := "仓库确认核销申请，差异关闭（免补发）"
		if req.Remark != "" {
			content += "，意见：" + req.Remark
		}
		return tx.Create(&wh.WhSubmitLog{
			SubmitID: id, SubmitNo: exist.SubmitNo,
			OperationType: "确认核销", OperationContent: content,
			OldStatus: exist.Status, NewStatus: cmnmodel.SubmitStatusInbound,
			OperatorName: req.Operator, OperationTime: now,
		}).Error
	})
	if err != nil {
		response.Error(c, 500, "确认核销失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "核销确认成功，差异已关闭", nil)
}

// closeReplenishLoop 补发单确认入库后闭合差异闭环（对齐 Java closeReplenishLoop）
// 1. 原差异单 replenish_status → 2（已补发）；2. 按物料回写原单明细已补发数量
// closeReplenishLoop 补发闭环：确认入库后，按明细 parent_detail_id 回写原差异单已补发数量；
// 原单全部差异补完则 replenish_status 1→2 闭环，未补完保持 1（待补发）；兼容旧补发单（主表 parent_submit_id + 按物料回写）
func (h *WarehouseHandler) closeReplenishLoop(tx *gorm.DB, submit *wh.WhSubmit, replenishedQty map[int64]float64, now time.Time) error {
	// 1. 查询本次确认入库单的明细，收集补发来源（parent_detail_id → 实收数量）
	var details []wh.WhSubmitDetail
	if err := tx.Where("submit_id = ?", submit.ID).Find(&details).Error; err != nil {
		return nil
	}
	byDetail := map[int64]float64{}
	for _, d := range details {
		if d.ParentDetailID > 0 && d.ActualQuantity > 0 {
			byDetail[d.ParentDetailID] += d.ActualQuantity
		}
	}
	parentSet := map[int64]bool{} // 需要检查闭环的原差异单
	// 2. 明细级回写（捎带补发/新补发单均带 parent_detail_id）
	for pdID, qty := range byDetail {
		var pd wh.WhSubmitDetail
		if err := tx.First(&pd, pdID).Error; err != nil {
			continue
		}
		if err := tx.Model(&wh.WhSubmitDetail{}).Where("id = ?", pd.ID).
			Update("replenished_quantity", gorm.Expr("COALESCE(replenished_quantity,0) + ?", qty)).Error; err != nil {
			return err
		}
		parentSet[pd.SubmitID] = true
	}
	// 3. 旧补发单兼容：明细无 parent_detail_id 时按主表 parent_submit_id + 物料回写
	if len(byDetail) == 0 && submit.ParentSubmitID > 0 {
		parentSet[submit.ParentSubmitID] = true
		var parentDetails []wh.WhSubmitDetail
		if err := tx.Where("submit_id = ?", submit.ParentSubmitID).Find(&parentDetails).Error; err != nil {
			return nil
		}
		for _, pd := range parentDetails {
			inc, ok := replenishedQty[pd.MaterialID]
			if !ok || inc <= 0 {
				continue
			}
			if err := tx.Model(&wh.WhSubmitDetail{}).Where("id = ?", pd.ID).
				Update("replenished_quantity", gorm.Expr("COALESCE(replenished_quantity,0) + ?", inc)).Error; err != nil {
				return err
			}
		}
	}
	if len(parentSet) == 0 {
		return nil
	}
	// 4. 闭环检查：原单所有差异明细补完 → replenish_status 2（闭环）；否则保持 1（待补发）
	for parentID := range parentSet {
		var parent wh.WhSubmit
		if err := tx.First(&parent, parentID).Error; err != nil {
			continue
		}
		var parentDetails []wh.WhSubmitDetail
		if err := tx.Where("submit_id = ? AND check_status = '2'", parentID).Find(&parentDetails).Error; err != nil {
			continue
		}
		allDone := len(parentDetails) > 0
		for _, pd := range parentDetails {
			if pd.ReplenishedQuantity < pd.DiscrepancyQuantity {
				allDone = false
				break
			}
		}
		newRep := cmnmodel.SubmitReplenishPending
		operateContent := "补发单[" + submit.SubmitNo + "]已入库，差异尚未全部补完"
		if allDone {
			newRep = cmnmodel.SubmitReplenishDone
			operateContent = "补发单[" + submit.SubmitNo + "]已入库，差异闭环"
		}
		if err := tx.Model(&wh.WhSubmit{}).Where("id = ?", parentID).
			Updates(map[string]interface{}{"replenish_status": newRep, "update_time": now}).Error; err != nil {
			return err
		}
		if err := tx.Create(&wh.WhSubmitLog{
			SubmitID: parent.ID, SubmitNo: parent.SubmitNo,
			OperationType: "补发闭环", OperationContent: operateContent,
			OldStatus: parent.Status, NewStatus: parent.Status,
			OperatorName: "system", OperationTime: now,
		}).Error; err != nil {
			return err
		}
	}
	return nil
}

// SubmitLogs 送货单操作日志
func (h *WarehouseHandler) SubmitLogs(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var submit wh.WhSubmit
	if err := h.db.Select("tenant_id").First(&submit, id).Error; err != nil {
		response.Error(c, 500, "送货单不存在")
		return
	}
	if !tenant.TenantAccessible(c, submit.TenantID) {
		response.Forbidden(c, "无权查看该送货单")
		return
	}
	var logs []wh.WhSubmitLog
	h.db.Where("submit_id = ?", id).Order("operation_time ASC").Find(&logs)
	response.Success(c, wh.LogVOs(logs))
}

// SubmitStats 送货单统计
func (h *WarehouseHandler) SubmitStats(c *gin.Context) {
	var total, pendingConfirm, confirmed, reviewed, inbound, diff int64
	baseQuery := func() *gorm.DB {
		q := h.db.Model(&wh.WhSubmit{}).Where("del_flag = '0'")
		if tid, enforce := tenant.FromRequest(c); enforce {
			q = q.Where("tenant_id = ?", tid)
		}
		return q
	}
	baseQuery().Count(&total)
	baseQuery().Where("status = '0'").Count(&pendingConfirm)
	baseQuery().Where("status = '1'").Count(&confirmed)
	baseQuery().Where("status = '2'").Count(&reviewed)
	baseQuery().Where("status = '3'").Count(&inbound)
	baseQuery().Where("check_status = '2'").Count(&diff)

	response.Success(c, gin.H{
		"total":          total,
		"pendingConfirm": pendingConfirm,
		"confirmed":      confirmed,
		"reviewed":       reviewed,
		"inbound":        inbound,
		"diff":           diff,
	})
}

// PendingSubmitCount 待收货送货单数量（状态 0/1/2，供列表 tab badge）
func (h *WarehouseHandler) PendingSubmitCount(c *gin.Context) {
	var count int64
	query := h.db.Model(&wh.WhSubmit{}).Where("status IN ('0','1','2') AND del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Count(&count)
	response.Success(c, gin.H{"count": count})
}

// PendingSubmits 待确认送货单列表
func (h *WarehouseHandler) PendingSubmits(c *gin.Context) {
	var list []wh.WhSubmit
	query := h.db.Where("status IN ('0','1') AND del_flag = '0'")
	if tid, enforce := tenant.FromRequest(c); enforce {
		query = query.Where("tenant_id = ?", tid)
	}
	query.Order("create_time DESC").Find(&list)
	response.Success(c, wh.SubmitVOs(list))
}

// ========== 内部工具方法 ==========

// generateSubmitNo 生成送货单号 SD+yyyyMMdd+4位序号
func (h *WarehouseHandler) generateSubmitNo() string {
	dateStr := time.Now().Format("20060102")
	prefix := "SD" + dateStr
	var maxNo string
	h.db.Model(&wh.WhSubmit{}).Where("submit_no LIKE ?", prefix+"%").
		Order("submit_no DESC").Limit(1).Pluck("submit_no", &maxNo)
	seq := 1
	if len(maxNo) > len(prefix) {
		if n, err := strconv.Atoi(maxNo[len(prefix):]); err == nil {
			seq = n + 1
		}
	}
	return fmt.Sprintf("%s%04d", prefix, seq)
}

// CreateSubmit 创建送货单（供采购/供应商端调用）
//
// 入参按仓库端的键名接收（submitQty/whId/inboundOrderId...），落库前转成权威结构体。
// 不能直接绑权威类型：那会让旧键名全部解析为零值，静默写出一条数量为零的单据。
func (h *WarehouseHandler) CreateSubmit(c *gin.Context) {
	var req wh.WhSubmitVO
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	if len(req.DetailList) == 0 {
		response.BadRequest(c, "送货明细不能为空")
		return
	}

	// 送货单租户跟随收货仓库（跟手工入库同理：租户错了后续确认入库、按租户查库存全部对不上）
	tid, whName, msg := h.warehouseTenantOf(c, req.WhID)
	if msg != "" {
		response.BadRequest(c, msg)
		return
	}
	req.TenantID = tid
	if req.WhName == "" {
		req.WhName = whName
	}
	now := time.Now()
	req.SubmitNo = h.generateSubmitNo()
	if req.Status == "" {
		req.Status = cmnmodel.SubmitStatusPendingConfirm
	}
	req.CreateTime = now

	// 汇总（仓库端建单口径：未收货就把差异数量置为全部送货量）
	// 原代码在这里还给 gorm:"-" 的 submitDate/totalQuantity/totalVariety 赋值，
	// 既不落库也不出现在响应里，是无效行，本次不再保留。
	totalAmount := 0.0
	for i := range req.DetailList {
		req.DetailList[i].ReceiptQty = 0
		req.DetailList[i].DiffQty = req.DetailList[i].SubmitQty
		req.DetailList[i].Amount = req.DetailList[i].SubmitQty * req.DetailList[i].UnitPrice
		totalAmount += req.DetailList[i].Amount
	}
	// PC 代录不传 totalAmount（金额在列表、对账、入库单价上都要用），
	// 没给就按明细汇总兜底；显式传了则尊重调用方（供应商 APP 旧口径）。
	if req.TotalAmount == 0 {
		req.TotalAmount = totalAmount
	}

	submit := req.ToSubmit()
	err := h.db.Transaction(func(tx *gorm.DB) error {
		// 补发单（parent_submit_id 非空）：先把原差异单校完并标记「待补发」，
		// 否则供应商 APP 侧还能对同一张差异单重复申请补发/核销。
		// 正常送货单不传该字段，以下分支不会进入。
		if submit.ParentSubmitID > 0 {
			var parent wh.WhSubmit
			if err := tx.First(&parent, submit.ParentSubmitID).Error; err != nil {
				return errors.New("原差异送货单不存在")
			}
			if !tenant.TenantAccessible(c, parent.TenantID) {
				return errors.New("无权对该租户的差异单补发")
			}
			if parent.CheckStatus != cmnmodel.SubmitCheckHasDiff {
				return errors.New("原送货单未标注差异，无法补发")
			}
			if parent.ReplenishStatus != cmnmodel.SubmitReplenishNone && parent.ReplenishStatus != cmnmodel.SubmitReplenishPending {
				return errors.New("该差异单已补发完成或已核销，无需再补")
			}
			for i := range submit.DetailList {
				pdID := submit.DetailList[i].ParentDetailID
				if pdID <= 0 {
					continue
				}
				var pd wh.WhSubmitDetail
				if err := tx.First(&pd, pdID).Error; err != nil {
					return errors.New("捎带补发的差异明细不存在")
				}
				if pd.SubmitID != parent.ID {
					return errors.New("补发明细与原差异单不匹配")
				}
				if submit.DetailList[i].Quantity > pd.DiscrepancyQuantity {
					return errors.New("补发数量不能超过原差异数量：" + pd.MaterialName)
				}
			}
			if err := tx.Model(&wh.WhSubmit{}).Where("id = ?", parent.ID).
				Update("replenish_status", cmnmodel.SubmitReplenishPending).Error; err != nil {
				return err
			}
		}
		if err := tx.Create(&submit).Error; err != nil {
			return err
		}
		for i := range submit.DetailList {
			submit.DetailList[i].SubmitID = submit.ID
			// 明细表 create_time 非空且无默认值，不给时间会直接报
			// Incorrect datetime value: '0000-00-00'（整单回滚）
			submit.DetailList[i].CreateTime = now
			// 明细表没有 submit_no 列（旧结构体里它也是 gorm:"-"），不再回写
		}
		return tx.Create(&submit.DetailList).Error
	})
	if err != nil {
		response.Error(c, 500, "创建送货单失败: "+err.Error())
		return
	}
	response.SuccessMsg(c, "创建成功", gin.H{"id": submit.ID, "submitNo": submit.SubmitNo})
}
