package handler

import (
	"errors"
	"fmt"
	"log"
	"math"
	"strconv"
	"strings"
	"sync/atomic"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"github.com/snowflake/erp/services/supplier/model"
)

// SubmitQuery 出货单列表查询参数（对应 Java SupplierOutboundSubmit 查询对象）
type SubmitQuery struct {
	PageNum         int    `form:"pageNum"`
	PageSize        int    `form:"pageSize"`
	WarehouseID     int64  `form:"warehouseId"`
	Status          string `form:"status"`
	StatusList      string `form:"statusList"` // 逗号分隔多状态（如 0,1,2），优先级高于 status
	CheckStatus     string `form:"checkStatus"`
	ReplenishStatus string `form:"replenishStatus"`
	SupplierName    string `form:"supplierName"`
	DeliveryNoteNo  string `form:"deliveryNoteNo"`
	PurchaseOrderID int64  `form:"purchaseOrderId"`
}

// bindErrorHint 将 JSON 绑定错误转换为中文提示，说明具体是哪个参数、为什么错
// 错误示例: json: cannot unmarshal string into Go struct field SubmitOutboundDTO.purchaseOrderId of type int64
func bindErrorHint(err error) string {
	msg := err.Error()
	field := ""
	typ := ""
	if i := strings.Index(msg, "Go struct field "); i >= 0 {
		rest := msg[i+len("Go struct field "):]
		if j := strings.Index(rest, " of type "); j >= 0 {
			field = rest[:j]
			typ = rest[j+len(" of type "):]
			// 取最后一个点后的字段名（如 SubmitOutboundDTO.materials.materialId -> materialId）
			if k := strings.LastIndex(field, "."); k >= 0 {
				field = field[k+1:]
			}
		}
	}
	if field == "" {
		return "请求参数错误"
	}
	fieldNames := map[string]string{
		"purchaseOrderId": "采购订单ID", "purchaseOrderNo": "采购订单号",
		"parentSubmitId": "原送货单ID", "warehouseId": "仓库ID",
		"deliveryNoteNo": "送货单号", "deliveryDate": "送货日期",
		"licensePlate": "车牌号", "driverName": "司机姓名", "driverPhone": "司机电话",
		"totalAmount": "总金额", "imageUrl": "送货单图片", "remark": "备注",
		"materials": "物料明细", "materialId": "物料ID", "materialCode": "物料编码",
		"name": "物料名称", "spec": "规格", "length": "长度", "material": "材质",
		"quantity": "数量", "unit": "单位", "unitPrice": "单价", "amount": "金额",
		"categoryId": "物料分类ID", "categoryName": "物料分类名称",
	}
	name := field
	if cn, ok := fieldNames[field]; ok {
		name = cn
	}
	switch typ {
	case "int64", "int", "float64":
		return fmt.Sprintf("参数[%s]必须为数字", name)
	case "string":
		return fmt.Sprintf("参数[%s]必须为文本", name)
	default:
		return fmt.Sprintf("参数[%s]格式不正确", name)
	}
}

// SubmitOutbound 供应商提交出货单（对应 Java submitOutbound）
// 响应：{"code":200,"msg":"提交成功","data":{"id":xxx}}
func (h *SupplierHandler) SubmitOutbound(c *gin.Context) {
	var dto model.SubmitOutboundDTO
	if err := c.ShouldBindJSON(&dto); err != nil {
		// 记录绑定错误便于排查（如客户端字段类型不匹配，materialId 字符串等）
		log.Printf("[Supplier] 提交出货单 绑定失败: %v", err)
		ajaxError(c, "提交失败: "+bindErrorHint(err))
		return
	}
	id, err := h.doSubmitOutbound(c, &dto)
	if err != nil {
		ajaxError(c, "提交失败: "+err.Error())
		return
	}
	ajaxData(c, gin.H{"id": id})
}

// doSubmitOutbound 提交出货单核心逻辑
func (h *SupplierHandler) doSubmitOutbound(c *gin.Context, dto *model.SubmitOutboundDTO) (int64, error) {
	// 1. 获取当前供应商（对应 Java getCurrentSupplier）
	supplier, err := h.currentSupplier(c)
	if err != nil {
		return 0, err
	}
	username := supplier.Account

	var submitID int64
	err = h.db.Transaction(func(tx *gorm.DB) error {
		// 2. 收货仓库为可选项：供应商无从知晓甲方有哪些仓库，采集它只会把提交挡死
		//    （前端早已不传该字段，旧的强校验会让送货单永远提交不了）。
		//    留 0/空串 = 「待仓库端指定」，由仓库管理员确认到货时认领并回写。
		var warehouseID int64
		var warehouseName string
		if dto.WarehouseID > 0 {
			var wh model.WarehouseView
			if err := tx.First(&wh, dto.WarehouseID).Error; err != nil {
				return errors.New("仓库不存在")
			}
			warehouseID, warehouseName = wh.ID, wh.WhName
		}

		// 2.1 校验采购订单归属与状态（对应 Java 防越权校验）
		purchaseOrderNo := dto.PurchaseOrderNo
		if dto.PurchaseOrderID > 0 {
			var po model.PurchaseOrder
			if err := tx.First(&po, dto.PurchaseOrderID).Error; err != nil {
				return errors.New("关联采购订单不存在")
			}
			if po.SupplierID != supplier.ID {
				return errors.New("无权为非本供应商的采购订单发货")
			}
			if po.Status != "1" && po.Status != "3" && po.Status != "4" {
				return errors.New("该采购订单当前状态不允许发货")
			}
			purchaseOrderNo = po.OrderNo
		}

		// 3. 创建提交记录
		now := time.Now()
		// 送货单号：客户端不再填写，为空时系统自动生成（DH + 年月日时分秒）
		deliveryNoteNo := dto.DeliveryNoteNo
		if deliveryNoteNo == "" {
			deliveryNoteNo = now.Format("DH20060102150405")
		}
		submit := model.SupplierOutboundSubmit{
			SubmitNo:        generateNo("SO"),
			TenantID:        supplier.TenantID,
			SupplierID:      supplier.ID,
			SupplierName:    supplier.SupplierName,
			PurchaseOrderID: dto.PurchaseOrderID,
			PurchaseOrderNo: purchaseOrderNo,
			WarehouseID:     warehouseID,
			WarehouseName:   warehouseName,
			DeliveryNoteNo:  deliveryNoteNo,
			LicensePlate:    dto.LicensePlate,
			DriverName:      dto.DriverName,
			DriverPhone:     dto.DriverPhone,
			TotalAmount:     dto.TotalAmount,
			ImageURL:        dto.ImageURL,
			Remark:          dto.Remark,
			Status:          "0", // 待确认（Go 状态机：0待确认→1已到货→2已审核→3已入库，对齐仓库端）
			DelFlag:         "0",
			CreateBy:        username,
			CreateTime:      now,
		}
		// 解析送货日期（对应 Java 解析失败用当前时间）
		if dt, ok := parseDate(dto.DeliveryDate); ok {
			submit.DeliveryDate = dt
		} else {
			submit.DeliveryDate = &now
		}
		if err := tx.Create(&submit).Error; err != nil {
			return err
		}

		// 记录操作日志（对应 Java saveSubmitLog("CREATE", ...)）
		if err := h.saveSubmitLog(tx, c, submit.ID, submit.SubmitNo, "CREATE", "供应商提交出货单", "", "0"); err != nil {
			return err
		}

		// 4. 处理物料明细
		var details []model.SupplierOutboundSubmitDetail
		carriedParent := map[int64]bool{} // 本次已标记待补发的原差异单（避免重复标记）
		for _, item := range dto.Materials {
			material, err := h.findOrCreateMaterial(tx, &item, username, supplier.TenantID)
			if err != nil {
				return err
			}
			// 自动带出理论重量：按采购订单明细单重（多行按订单数量加权），总重=单重×发货数量
			uw := h.orderUnitWeight(tx, dto.PurchaseOrderID, material.ID)
			remark := item.Remark
			if item.ParentDetailID > 0 {
				// 捎带补发：校验原差异明细，并标记原差异单 replenish_status 0→1（待补发入库）
				var pd model.SupplierOutboundSubmitDetail
				if err := tx.First(&pd, item.ParentDetailID).Error; err != nil {
					return errors.New("捎带补发的差异明细不存在")
				}
				var parent model.SupplierOutboundSubmit
				if err := tx.First(&parent, pd.SubmitID).Error; err != nil {
					return errors.New("原差异单不存在")
				}
				if parent.SupplierID != supplier.ID {
					return errors.New("无权捎带其他供应商的差异明细")
				}
				if parent.CheckStatus != "2" {
					return errors.New("原送货单未标注差异，无法捎带补发")
				}
				if parent.ReplenishStatus != "0" {
					return errors.New("该差异单已发起过补发或核销，请勿重复操作")
				}
				if item.Quantity > pd.DiscrepancyQuantity {
					return errors.New("捎带补发数量不能超过差异数量")
				}
				if !carriedParent[pd.SubmitID] {
					if err := tx.Model(&model.SupplierOutboundSubmit{}).Where("id = ?", pd.SubmitID).
						Update("replenish_status", "1").Error; err != nil {
						return err
					}
					carriedParent[pd.SubmitID] = true
				}
				if remark == "" {
					remark = "捎带补发：原送货单[" + parent.SubmitNo + "]差异物料"
				}
			}
			details = append(details, model.SupplierOutboundSubmitDetail{
				SubmitID:       submit.ID,
				MaterialID:     material.ID,
				MaterialCode:   material.MaterialCode,
				MaterialName:   item.Name,
				Specification:  item.Spec,
				Length:         item.Length,
				MaterialType:   item.Material,
				Quantity:       item.Quantity,
				UnitWeight:     uw,
				TotalWeight:    math.Round(uw*item.Quantity*10000) / 10000,
				Unit:           item.Unit,
				UnitPrice:      item.UnitPrice,
				Amount:         item.Amount,
				CategoryID:     item.CategoryID,
				CategoryName:   item.CategoryName,
				Remark:         remark,
				ParentDetailID: item.ParentDetailID,
				CreateBy:       username,
				CreateTime:     now,
			})
		}
		if len(details) > 0 {
			if err := tx.Create(&details).Error; err != nil {
				return err
			}
		}

		// 5. 联动更新采购订单待到货数量（发货即扣减，防止重复发货）
		if err := h.syncPurchaseOrderOnSubmit(tx, &submit, dto); err != nil {
			return err
		}
		submitID = submit.ID
		return nil
	})
	if err != nil {
		log.Printf("[Supplier] 提交出货单失败: %v", err)
		return 0, err
	}
	return submitID, nil
}

// orderUnitWeight 按采购订单+物料查询理论单重（多行时按订单数量加权平均）
// 用于出货单明细自动带出重量：unit_weight 缺失时按 行总重÷订单数量 推导
func (h *SupplierHandler) orderUnitWeight(tx *gorm.DB, orderID, materialID int64) float64 {
	if orderID <= 0 || materialID <= 0 {
		return 0
	}
	var row struct {
		TotalWeight float64
		OrderQty    float64
	}
	tx.Table("t_purchase_order_detail").
		Where("order_id = ? AND material_id = ?", orderID, materialID).
		Select("COALESCE(SUM(total_weight),0) AS total_weight, COALESCE(SUM(order_quantity),0) AS order_qty").
		Scan(&row)
	if row.OrderQty > 0 && row.TotalWeight > 0 {
		return row.TotalWeight / row.OrderQty
	}
	return 0
}

// ReplenishOutbound 供应商对差异送货单发起补发（对应 Java replenishOutbound）
// 响应：{"code":200,"msg":"补发提交成功","data":{"id":xxx}}
func (h *SupplierHandler) ReplenishOutbound(c *gin.Context) {
	var dto model.SubmitOutboundDTO
	if err := c.ShouldBindJSON(&dto); err != nil {
		log.Printf("[Supplier] 补发出货单 绑定失败: %v", err)
		ajaxError(c, "补发提交失败: "+bindErrorHint(err))
		return
	}
	id, err := h.doReplenishOutbound(c, &dto)
	if err != nil {
		ajaxError(c, "补发提交失败: "+err.Error())
		return
	}
	ajaxData(c, gin.H{"id": id})
}

// doReplenishOutbound 补发核心逻辑
func (h *SupplierHandler) doReplenishOutbound(c *gin.Context, dto *model.SubmitOutboundDTO) (int64, error) {
	supplier, err := h.currentSupplier(c)
	if err != nil {
		return 0, err
	}
	username := supplier.Account

	if dto.ParentSubmitID <= 0 {
		return 0, errors.New("必须指定原差异送货单ID")
	}
	parentSubmitID := dto.ParentSubmitID

	var replenishID int64
	err = h.db.Transaction(func(tx *gorm.DB) error {
		// 2. 查询原差异单（含明细）
		parentSubmit, err := h.selectSubmitWithDetail(tx, parentSubmitID)
		if err != nil {
			return errors.New("原送货单不存在")
		}
		if parentSubmit.SupplierID != supplier.ID {
			return errors.New("无权对本供应商以外的送货单发起补发")
		}
		if parentSubmit.CheckStatus != "2" {
			return errors.New("只有已标注差异的送货单才能发起补发")
		}
		if parentSubmit.ReplenishStatus != "0" {
			return errors.New("该差异单已发起过补发，请勿重复操作")
		}

		// 3. 将原差异单标记为"待补发"
		if err := tx.Model(&model.SupplierOutboundSubmit{}).Where("id = ?", parentSubmit.ID).
			Update("replenish_status", "1").Error; err != nil {
			return err
		}

		// 4. 创建补发单（复制原单仓库/采购订单）
		now := time.Now()
		// 送货单号：为空时系统自动生成（DH + 年月日时分秒）
		deliveryNoteNo := dto.DeliveryNoteNo
		if deliveryNoteNo == "" {
			deliveryNoteNo = now.Format("DH20060102150405")
		}
		replenishSubmit := model.SupplierOutboundSubmit{
			SubmitNo:        generateNo("SO"),
			TenantID:        supplier.TenantID,
			SupplierID:      supplier.ID,
			SupplierName:    supplier.SupplierName,
			PurchaseOrderID: parentSubmit.PurchaseOrderID,
			PurchaseOrderNo: parentSubmit.PurchaseOrderNo,
			WarehouseID:     parentSubmit.WarehouseID,
			WarehouseName:   parentSubmit.WarehouseName,
			DeliveryNoteNo:  deliveryNoteNo,
			LicensePlate:    dto.LicensePlate,
			DriverName:      dto.DriverName,
			DriverPhone:     dto.DriverPhone,
			TotalAmount:     dto.TotalAmount,
			ImageURL:        dto.ImageURL,
			Remark:          "补发：原送货单[" + parentSubmit.SubmitNo + "]差异物料",
			Status:          "0", // 待确认（与正常出货单一致，Go 状态机 0 起）
			ParentSubmitID:  parentSubmit.ID,
			ReplenishStatus: "1",
			DelFlag:         "0",
			CreateBy:        username,
			CreateTime:      now,
		}
		if dt, ok := parseDate(dto.DeliveryDate); ok {
			replenishSubmit.DeliveryDate = dt
		} else {
			replenishSubmit.DeliveryDate = &now
		}
		if err := tx.Create(&replenishSubmit).Error; err != nil {
			return err
		}

		// 5. 处理物料明细：DTO 优先，否则原单差异项自动生成
		var details []model.SupplierOutboundSubmitDetail
		if len(dto.Materials) > 0 {
			for _, item := range dto.Materials {
				if item.Quantity <= 0 {
					continue
				}
				material, err := h.findOrCreateMaterial(tx, &item, username, supplier.TenantID)
				if err != nil {
					return err
				}
				uw := h.orderUnitWeight(tx, replenishSubmit.PurchaseOrderID, material.ID)
				details = append(details, model.SupplierOutboundSubmitDetail{
					SubmitID:          replenishSubmit.ID,
					ParentDetailID:    item.ParentDetailID,
					MaterialID:        material.ID,
					MaterialCode:      material.MaterialCode,
					MaterialName:      item.Name,
					Specification:     item.Spec,
					Length:            item.Length,
					MaterialType:      item.Material,
					Quantity:          item.Quantity,
					UnitWeight:        uw,
					TotalWeight:       math.Round(uw*item.Quantity*10000) / 10000,
					Unit:              item.Unit,
					UnitPrice:         item.UnitPrice,
					Amount:            item.Amount,
					CategoryID:        item.CategoryID,
					CategoryName:      item.CategoryName,
					ReplenishQuantity: item.Quantity,
					Remark:            "补发物料",
					CreateBy:          username,
					CreateTime:        now,
				})
			}
		} else {
			// 从原差异单的差异项自动生成（对应 Java 差异项自动补发）
			for _, pd := range parentSubmit.DetailList {
				if pd.DiscrepancyType == "" || pd.DiscrepancyType == "0" {
					continue
				}
				qty := pd.DiscrepancyQuantity
				if qty < 0 {
					qty = -qty
				}
				remark := "源自差异项："
				if pd.DiscrepancyRemark != "" {
					remark += pd.DiscrepancyRemark
				}
				// 重量：优先沿用原差异明细，缺失则回查采购订单明细
				uw := pd.UnitWeight
				if uw <= 0 {
					uw = h.orderUnitWeight(tx, replenishSubmit.PurchaseOrderID, pd.MaterialID)
				}
				details = append(details, model.SupplierOutboundSubmitDetail{
					SubmitID:          replenishSubmit.ID,
					ParentDetailID:    pd.ID,
					MaterialID:        pd.MaterialID,
					MaterialCode:      pd.MaterialCode,
					MaterialName:      pd.MaterialName,
					Specification:     pd.Specification,
					Length:            pd.Length,
					MaterialType:      pd.MaterialType,
					Quantity:          qty,
					UnitWeight:        uw,
					TotalWeight:       math.Round(uw*qty*10000) / 10000,
					Unit:              pd.Unit,
					UnitPrice:         pd.UnitPrice,
					CategoryID:        pd.CategoryID,
					CategoryName:      pd.CategoryName,
					ReplenishQuantity: qty,
					Remark:            remark,
					CreateBy:          username,
					CreateTime:        now,
				})
			}
		}
		if len(details) > 0 {
			if err := tx.Create(&details).Error; err != nil {
				return err
			}
		}

		// 6. 记录操作日志
		if err := h.saveSubmitLog(tx, c, replenishSubmit.ID, replenishSubmit.SubmitNo,
			"REPLENISH", "供应商发起补发，原送货单："+parentSubmit.SubmitNo, "", "3"); err != nil {
			return err
		}
		replenishID = replenishSubmit.ID
		return nil
	})
	if err != nil {
		log.Printf("[Supplier] 补发出货单失败: %v", err)
		return 0, err
	}
	return replenishID, nil
}

// SubmitList 出货单列表（分页；强制绑定当前供应商）
// 响应：{"code":200,"data":{"rows":[...],"total":N,"page":x,"size":y,"pageNum":x,"pageSize":y}}
func (h *SupplierHandler) SubmitList(c *gin.Context) {
	supplierID, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "供应商未登录")
		return
	}
	var q SubmitQuery
	if err := c.ShouldBindQuery(&q); err != nil {
		ajaxError(c, "请求参数错误")
		return
	}
	pageNum, pageSize := q.PageNum, q.PageSize
	if pageNum <= 0 {
		pageNum = 1
	}
	if pageSize <= 0 {
		pageSize = 10
	}

	query := h.db.Model(&model.SupplierOutboundSubmit{}).Where("del_flag = '0'").Where("supplier_id = ?", supplierID)
	if q.WarehouseID > 0 {
		query = query.Where("warehouse_id = ?", q.WarehouseID)
	}
	if q.StatusList != "" {
		statuses := strings.Split(q.StatusList, ",")
		query = query.Where("status IN ?", statuses)
	} else if q.Status != "" {
		query = query.Where("status = ?", q.Status)
	}
	if q.CheckStatus != "" {
		query = query.Where("check_status = ?", q.CheckStatus)
	}
	if q.ReplenishStatus != "" {
		query = query.Where("replenish_status = ?", q.ReplenishStatus)
	}
	if q.SupplierName != "" {
		query = query.Where("supplier_name like ?", "%"+q.SupplierName+"%")
	}
	if q.DeliveryNoteNo != "" {
		query = query.Where("delivery_note_no like ?", "%"+q.DeliveryNoteNo+"%")
	}
	if q.PurchaseOrderID > 0 {
		query = query.Where("purchase_order_id = ?", q.PurchaseOrderID)
	}

	var total int64
	if err := query.Count(&total).Error; err != nil {
		ajaxError(c, "查询失败")
		return
	}
	var list []model.SupplierOutboundSubmit
	if err := query.Order("create_time desc").Offset((pageNum - 1) * pageSize).Limit(pageSize).Find(&list).Error; err != nil {
		ajaxError(c, "查询失败")
		return
	}
	ajaxPage(c, list, total, pageNum, pageSize)
}

// SubmitDetail 出货单详情（含明细；对应 Java selectSupplierOutboundSubmitById，无 del_flag 过滤）
func (h *SupplierHandler) SubmitDetail(c *gin.Context) {
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil || id <= 0 {
		ajaxError(c, "提交记录不存在")
		return
	}
	submit, err := h.selectSubmitWithDetail(h.db, id)
	if err != nil {
		ajaxError(c, "提交记录不存在")
		return
	}
	ajaxData(c, submit)
}

// DeleteSubmit 删除出货单（软删除 del_flag='2'）
func (h *SupplierHandler) DeleteSubmit(c *gin.Context) {
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil || id <= 0 {
		ajaxError(c, "删除失败: 提交记录不存在")
		return
	}
	supplierID, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "供应商未登录")
		return
	}
	result := h.db.Model(&model.SupplierOutboundSubmit{}).
		Where("id = ? AND supplier_id = ?", id, supplierID).
		Update("del_flag", "2")
	if result.Error != nil {
		ajaxError(c, "删除失败: "+result.Error.Error())
		return
	}
	if result.RowsAffected == 0 {
		ajaxError(c, "删除失败: 提交记录不存在")
		return
	}
	ajaxMsg(c, "删除成功")
}

// SubmitLogs 出货单操作日志（对应 Java selectSubmitLogList）
func (h *SupplierHandler) SubmitLogs(c *gin.Context) {
	submitID, err := strconv.ParseInt(c.Param("submitId"), 10, 64)
	if err != nil || submitID <= 0 {
		ajaxError(c, "参数错误")
		return
	}
	var logs []model.SupplierSubmitLog
	if err := h.db.Where("submit_id = ?", submitID).Order("operation_time desc").Find(&logs).Error; err != nil {
		ajaxError(c, "查询失败")
		return
	}
	ajaxData(c, logs)
}

// AvailableDiscrepancies 可捎带补发的差异单列表（check_status=2 且 replenish_status=0 未处理），供下次发货页捎带
// 响应：data=[{id, submitNo, status, createTime, details:[{id, materialId, materialName, spec, quantity, actualQuantity, discrepancyQuantity, ...}]}]
func (h *SupplierHandler) AvailableDiscrepancies(c *gin.Context) {
	supplierID, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "供应商未登录")
		return
	}
	var subs []model.SupplierOutboundSubmit
	if err := h.db.Where("supplier_id = ? AND del_flag = '0' AND check_status = '2' AND replenish_status = '0'",
		supplierID).Order("check_time desc").Find(&subs).Error; err != nil {
		ajaxError(c, "查询失败")
		return
	}
	result := make([]gin.H, 0, len(subs))
	for i := range subs {
		var details []model.SupplierOutboundSubmitDetail
		if err := h.db.Where("submit_id = ? AND check_status = '2' AND discrepancy_quantity > 0", subs[i].ID).
			Find(&details).Error; err != nil {
			continue
		}
		result = append(result, gin.H{
			"id":         subs[i].ID,
			"submitNo":   subs[i].SubmitNo,
			"status":     subs[i].Status,
			"createTime": subs[i].CreateTime,
			"details":    details,
		})
	}
	ajaxData(c, result)
}

// DiscrepancyList 供应商有差异的送货单列表（对应 Java selectDiscrepancyList，含明细）
func (h *SupplierHandler) DiscrepancyList(c *gin.Context) {
	supplierID, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "供应商未登录")
		return
	}
	submits, err := h.selectSubmitsWithDetail(
		"supplier_id = ? AND del_flag = '0' AND check_status = '2'", []interface{}{supplierID}, "check_time desc")
	if err != nil {
		ajaxError(c, "查询失败")
		return
	}
	ajaxData(c, submits)
}

// DiscrepancyCount 差异送货单数量
// 响应：{"code":200,"data":{"count":N}}
func (h *SupplierHandler) DiscrepancyCount(c *gin.Context) {
	supplierID, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "供应商未登录")
		return
	}
	var count int64
	h.db.Model(&model.SupplierOutboundSubmit{}).
		Where("supplier_id = ? AND del_flag = '0' AND check_status = '2'", supplierID).
		Count(&count)
	ajaxData(c, gin.H{"count": count})
}

// ReplenishList 供应商待补发的差异送货单列表（对应 Java selectReplenishList，无明细）
func (h *SupplierHandler) ReplenishList(c *gin.Context) {
	supplierID, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "供应商未登录")
		return
	}
	var list []model.SupplierOutboundSubmit
	if err := h.db.Where("supplier_id = ? AND del_flag = '0' AND check_status = '2' AND replenish_status != '0'", supplierID).
		Order("check_time desc").Find(&list).Error; err != nil {
		ajaxError(c, "查询失败")
		return
	}
	ajaxData(c, list)
}

// ReplenishCount 待补发差异送货单数量
func (h *SupplierHandler) ReplenishCount(c *gin.Context) {
	supplierID, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "供应商未登录")
		return
	}
	var count int64
	h.db.Model(&model.SupplierOutboundSubmit{}).
		Where("supplier_id = ? AND del_flag = '0' AND check_status = '2' AND replenish_status = '1'", supplierID).
		Count(&count)
	ajaxData(c, gin.H{"count": count})
}

// ReplenishByParent 根据原差异单ID查询补发单列表（对应 Java selectByParentSubmitId）
func (h *SupplierHandler) ReplenishByParent(c *gin.Context) {
	parentSubmitID, err := strconv.ParseInt(c.Param("parentSubmitId"), 10, 64)
	if err != nil || parentSubmitID <= 0 {
		ajaxError(c, "参数错误")
		return
	}
	var list []model.SupplierOutboundSubmit
	if err := h.db.Where("parent_submit_id = ? AND del_flag = '0'", parentSubmitID).
		Order("create_time desc").Find(&list).Error; err != nil {
		ajaxError(c, "查询失败")
		return
	}
	ajaxData(c, list)
}

// WriteOffApply 供应商对差异送货单申请核销（免补发，等待仓库确认）
// 入参：{submitId, writeOffType(1损坏 2规格不符 3已协商免补发), writeOffRemark}
// 前置条件：checkStatus=2 且 replenishStatus=0（未补发未核销）；成功后 replenishStatus 0→3
// 响应：{"code":200,"msg":"核销申请已提交，等待仓库确认"}
func (h *SupplierHandler) WriteOffApply(c *gin.Context) {
	var req struct {
		SubmitID       int64  `json:"submitId" binding:"required"`
		WriteOffType   string `json:"writeOffType"`
		WriteOffRemark string `json:"writeOffRemark"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		ajaxError(c, "核销申请失败: 参数错误")
		return
	}
	if req.SubmitID <= 0 {
		ajaxError(c, "核销申请失败: 必须指定差异送货单")
		return
	}
	if req.WriteOffType != "1" && req.WriteOffType != "2" && req.WriteOffType != "3" {
		ajaxError(c, "核销申请失败: 请选择核销原因")
		return
	}
	supplier, err := h.currentSupplier(c)
	if err != nil {
		ajaxError(c, err.Error())
		return
	}

	now := time.Now()
	err = h.db.Transaction(func(tx *gorm.DB) error {
		var submit model.SupplierOutboundSubmit
		if err := tx.Where("id = ? AND del_flag = '0'", req.SubmitID).First(&submit).Error; err != nil {
			return errors.New("差异送货单不存在")
		}
		if submit.SupplierID != supplier.ID {
			return errors.New("无权对本供应商以外的送货单发起核销")
		}
		if submit.CheckStatus != "2" {
			return errors.New("只有已标注差异的送货单才能申请核销")
		}
		if submit.ReplenishStatus != "0" {
			return errors.New("该差异单已发起过补发或核销，请勿重复操作")
		}
		// 标记为核销申请中，记录核销原因与说明
		if err := tx.Model(&model.SupplierOutboundSubmit{}).Where("id = ?", submit.ID).Updates(map[string]interface{}{
			"replenish_status": "3",
			"write_off_type":   req.WriteOffType,
			"write_off_remark": req.WriteOffRemark,
			"write_off_time":   now,
			"update_time":      now,
		}).Error; err != nil {
			return err
		}
		// 记录操作日志
		return h.saveSubmitLog(tx, c, submit.ID, submit.SubmitNo,
			"WRITE_OFF_APPLY", "供应商申请核销（免补发），原因："+writeOffTypeText(req.WriteOffType), "", "3")
	})
	if err != nil {
		log.Printf("[Supplier] 申请核销失败: %v", err)
		ajaxError(c, "核销申请失败: "+err.Error())
		return
	}
	ajaxMsg(c, "核销申请已提交，等待仓库确认")
}

// writeOffTypeText 核销原因中文（对齐两端展示）
func writeOffTypeText(t string) string {
	switch t {
	case "1":
		return "损坏"
	case "2":
		return "规格不符"
	case "3":
		return "已协商免补发"
	default:
		return t
	}
}

// ======================== 私有业务方法 ========================

// currentSupplier 获取当前登录供应商完整信息
func (h *SupplierHandler) currentSupplier(c *gin.Context) (*model.Supplier, error) {
	id, ok := h.currentSupplierID(c)
	if !ok {
		return nil, errors.New("当前用户未关联供应商信息")
	}
	var supplier model.Supplier
	if err := h.db.First(&supplier, id).Error; err != nil {
		return nil, errors.New("当前用户未关联供应商信息")
	}
	return &supplier, nil
}

// selectSubmitWithDetail 查询出货单及明细
func (h *SupplierHandler) selectSubmitWithDetail(db *gorm.DB, id int64) (*model.SupplierOutboundSubmit, error) {
	var submit model.SupplierOutboundSubmit
	if err := db.First(&submit, id).Error; err != nil {
		return nil, err
	}
	var details []model.SupplierOutboundSubmitDetail
	if err := db.Where("submit_id = ?", id).Order("id asc").Find(&details).Error; err != nil {
		return nil, err
	}
	submit.DetailList = details
	return &submit, nil
}

// selectSubmitsWithDetail 批量查询出货单并附加明细
func (h *SupplierHandler) selectSubmitsWithDetail(where string, args []interface{}, order string) ([]model.SupplierOutboundSubmit, error) {
	var submits []model.SupplierOutboundSubmit
	if err := h.db.Where(where, args...).Order(order).Find(&submits).Error; err != nil {
		return nil, err
	}
	if len(submits) == 0 {
		return submits, nil
	}
	ids := make([]int64, 0, len(submits))
	for _, s := range submits {
		ids = append(ids, s.ID)
	}
	var details []model.SupplierOutboundSubmitDetail
	if err := h.db.Where("submit_id IN ?", ids).Order("id asc").Find(&details).Error; err != nil {
		return nil, err
	}
	detailMap := make(map[int64][]model.SupplierOutboundSubmitDetail)
	for _, d := range details {
		detailMap[d.SubmitID] = append(detailMap[d.SubmitID], d)
	}
	for i := range submits {
		submits[i].DetailList = detailMap[submits[i].ID]
	}
	return submits, nil
}

// findOrCreateMaterial 查找或创建物料（对应 Java submitOutbound/replenishOutbound 中的物料处理）
//
// tenantID 既用于**新建时定归属**，也用于**查找时限定租户**（拍板 D6：物料按租户隔离）：
// t_material 的 tenant_id 列 NOT NULL DEFAULT 1，而权威定义带 gorm default:1，不显式赋值时
// 零值会被 GORM 写成 1，于是自动新建的物料落进一个没有任何查询条件会命中的租户（实测：
// 开发库 77 条物料、11 家供应商全在 tenant_id=4，物料列表又按当前租户过滤 → 新料永远看不到）。
//
// 两段查找都带 tenant_id 限定，与 DB 唯一键口径一致：`uk_material_unique` 已改为
// (tenant_id, material_name, specification, length, material_type)（迁移脚本
// sql/migrate/20261025_material_tenant_isolation.sql，docs §7 D6）。在此之前它是全局键
// （不含 tenant_id），查找若加租户会「查找 miss → INSERT → 1062 回滚」；索引租户化后，
// 查找按租户才是正确的：不同租户送同名同规格各自成一条、互不串用（探针实测：跨租户插同键成功、
// 同租户插同键撞 1062，见 docs §3.14）。改这里务必与索引口径同步，别再一边全局一边租户。
func (h *SupplierHandler) findOrCreateMaterial(tx *gorm.DB, item *model.MaterialItem, username string, tenantID int64) (*model.SupplierMaterial, error) {
	// 1. 按 materialId 查找（限定本租户，避免复用其他租户的同 ID 物料）
	if item.MaterialID > 0 {
		var material model.SupplierMaterial
		if err := tx.Where("id = ? AND tenant_id = ?", item.MaterialID, tenantID).First(&material).Error; err == nil {
			return &material, nil
		}
	}

	// 2. 按 租户+名称+规格+长度+材质 唯一键查找（对应 Java selectMaterialByUniqueKey，
	//    与 uk_material_unique 的列集合一致）
	if item.Name != "" {
		query := tx.Model(&model.SupplierMaterial{}).Where("tenant_id = ?", tenantID).Where("material_name = ?", item.Name)
		if item.Spec != "" {
			query = query.Where("specification = ?", item.Spec)
		} else {
			query = query.Where("(specification is null or specification = '')")
		}
		if item.Length != "" {
			query = query.Where("length = ?", item.Length)
		} else {
			query = query.Where("(length is null or length = '')")
		}
		if item.Material != "" {
			query = query.Where("material_type = ?", item.Material)
		} else {
			query = query.Where("(material_type is null or material_type = '')")
		}
		var material model.SupplierMaterial
		if err := query.Limit(1).First(&material).Error; err == nil {
			return &material, nil
		}

		// 3. 创建新物料（编码 WL+yyyyMMddHHmmss+4位序号）
		now := time.Now()
		material = model.SupplierMaterial{
			TenantID:      tenantID,
			MaterialName:  item.Name,
			Specification: item.Spec,
			Length:        item.Length,
			MaterialType:  item.Material,
			Unit:          item.Unit,
			Status:        "0",
			CategoryID:    item.CategoryID,
			CategoryName:  item.CategoryName,
			CreateBy:      username,
			CreateTime:    now,
			// UpdateTime 必须显式赋值：并入权威定义后它是 time.Time（本包原先是 *time.Time），
			// 零值会被驱动写成 '0000-00-00 00:00:00'，而本库 sql_mode 带 NO_ZERO_DATE，
			// 直接 Error 1292 让整笔送货事务回滚（实测记录见 docs §3.12）。
			UpdateTime: now,
		}
		var createErr error
		// 唯一键冲突时重新取码重试（同秒批量建码的兜底）
		for attempt := 0; attempt < 5; attempt++ {
			material.MaterialCode = generateMaterialCode()
			if createErr = tx.Create(&material).Error; createErr == nil {
				break
			}
			if !strings.Contains(createErr.Error(), "uk_material_code") {
				break
			}
		}
		if createErr != nil {
			return nil, createErr
		}
		log.Printf("[Supplier] 创建新物料: %s", item.Name)
		return &material, nil
	}

	// 4. 无名称且无 ID：返回空物料（明细中 materialId 为 null）
	return &model.SupplierMaterial{}, nil
}

// supplierMaterialCodeSeq 同秒内建码序号（原子自增），避免撞 uk_material_code
var supplierMaterialCodeSeq uint64

// generateMaterialCode 生成物料编码 WL+yyyyMMddHHmmss+4位序号
func generateMaterialCode() string {
	seq := atomic.AddUint64(&supplierMaterialCodeSeq, 1) % 10000
	return fmt.Sprintf("WL%s%04d", time.Now().Format("20060102150405"), seq)
}

// saveSubmitLog 保存出货单操作日志（对应 Java saveSubmitLog）
func (h *SupplierHandler) saveSubmitLog(tx *gorm.DB, c *gin.Context, submitID int64, submitNo, operationType, operationContent, oldStatus, newStatus string) error {
	logEntry := model.SupplierSubmitLog{
		SubmitID:         submitID,
		SubmitNo:         submitNo,
		OperationType:    operationType,
		OperationContent: operationContent,
		OldStatus:        oldStatus,
		NewStatus:        newStatus,
		OperationTime:    time.Now(),
	}
	if id, ok := h.currentSupplierID(c); ok {
		logEntry.OperatorID = id
	}
	if name := c.GetHeader("X-User-Name"); name != "" {
		logEntry.OperatorName = name
	}
	if logEntry.OperatorName == "" {
		logEntry.OperatorID = 0
		logEntry.OperatorName = "system"
	}
	return tx.Create(&logEntry).Error
}

// syncPurchaseOrderOnSubmit 提交出货单时扣减待到货数量并推进订单为“执行中”（对应 Java syncPurchaseOrderOnSubmit 简化）
// 注意：发货只代表“已发货待收货”，不标记到货——
// 明细 delivery_status 与订单“部分到货4/全部到货5”只能由仓库确认收货后更新（对应 syncPurchaseOrderOnInbound）
func (h *SupplierHandler) syncPurchaseOrderOnSubmit(tx *gorm.DB, submit *model.SupplierOutboundSubmit, dto *model.SubmitOutboundDTO) error {
	if submit.PurchaseOrderID <= 0 {
		return nil
	}
	po := model.PurchaseOrder{}
	if err := tx.First(&po, submit.PurchaseOrderID).Error; err != nil {
		log.Printf("[Supplier] 提交联动跳过：关联采购订单不存在 - id:%d", submit.PurchaseOrderID)
		return nil
	}
	var orderDetails []model.PurchaseOrderDetail
	if err := tx.Where("order_id = ?", po.ID).Find(&orderDetails).Error; err != nil || len(orderDetails) == 0 {
		return nil
	}

	// 按 materialId 索引 PO 明细
	detailMap := make(map[int64]*model.PurchaseOrderDetail)
	for i := range orderDetails {
		if orderDetails[i].MaterialID > 0 {
			detailMap[orderDetails[i].MaterialID] = &orderDetails[i]
		}
	}

	// 遍历提交的物料，扣减 pendingQuantity（发货即扣减，防止重复发货）
	// 捎带补发行（ParentDetailID>0）不占用订单配额，跳过扣减；超发校验防重复发货
	for _, item := range dto.Materials {
		if item.ParentDetailID > 0 {
			continue
		}
		if item.MaterialID <= 0 || item.Quantity <= 0 {
			continue
		}
		od := detailMap[item.MaterialID]
		if od == nil {
			continue
		}
		if item.Quantity > od.PendingQuantity {
			return fmt.Errorf("物料[%s]发货数量 %.2f 超过待发数量 %.2f，请勿重复发货", od.MaterialName, item.Quantity, od.PendingQuantity)
		}
		newPending := od.PendingQuantity - item.Quantity
		if newPending < 0 {
			newPending = 0
		}
		if err := tx.Model(&model.PurchaseOrderDetail{}).Where("id = ?", od.ID).Update("pending_quantity", newPending).Error; err != nil {
			return err
		}
	}

	// 订单状态推进：仅“已审核1”提交发货后进入“执行中3”（已发货待收货）
	// 其余状态（3/4/5…）提交不再推进，到货状态由仓库确认收货驱动
	if po.Status != "1" {
		return nil
	}
	oldStatus := po.Status
	newStatus := "3" // 执行中（已发货待收货）
	now := time.Now()
	updates := map[string]interface{}{"status": newStatus, "update_time": now}
	if submit.CreateBy != "" {
		updates["update_by"] = submit.CreateBy
	}
	if err := tx.Model(&model.PurchaseOrder{}).Where("id = ?", po.ID).Updates(updates).Error; err != nil {
		return err
	}

	// 采购订单操作日志（对应 Java：SUBMIT_DELIVERY）
	operator := submit.CreateBy
	if operator == "" {
		operator = "system"
	}
	poLog := model.PurchaseOrderLog{
		OrderID:          po.ID,
		OrderNo:          po.OrderNo,
		OperationType:    "SUBMIT_DELIVERY",
		OperationContent: fmt.Sprintf("供应商提交出货单 %s，订单状态：%s → %s（待仓库确认收货）", submit.SubmitNo, purchaseStatusName(oldStatus), purchaseStatusName(newStatus)),
		OldStatus:        oldStatus,
		NewStatus:        newStatus,
		OperatorName:     operator,
		OperationTime:    now,
	}
	if err := tx.Create(&poLog).Error; err != nil {
		return err
	}
	log.Printf("[Supplier] 采购订单状态联动（提交时） - 订单号:%s, 状态:%s → %s", po.OrderNo, oldStatus, newStatus)
	return nil
}

// purchaseStatusName 采购订单状态名称（对应 Java statusName）
func purchaseStatusName(status string) string {
	switch status {
	case "0":
		return "待审核"
	case "1":
		return "已审核"
	case "2":
		return "已驳回"
	case "3":
		return "执行中"
	case "4":
		return "部分到货"
	case "5":
		return "全部到货"
	case "6":
		return "已完成"
	case "9":
		return "已取消"
	default:
		return status
	}
}

// parseDate 解析 yyyy-MM-dd 日期
func parseDate(s string) (*time.Time, bool) {
	if s == "" {
		return nil, false
	}
	t, err := time.ParseInLocation("2006-01-02", s, time.Local)
	if err != nil {
		return nil, false
	}
	return &t, true
}
