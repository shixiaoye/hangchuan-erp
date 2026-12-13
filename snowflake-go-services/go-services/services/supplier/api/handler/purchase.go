package handler

import (
	"strconv"

	"github.com/gin-gonic/gin"

	"github.com/snowflake/erp/services/supplier/model"
)

// 供应商可见订单状态（对应 Java SupplierPurchaseOrderController.VISIBLE_STATUS）
var purchaseVisibleStatus = map[string]bool{"1": true, "3": true, "4": true, "5": true, "6": true}

// 默认列表订单状态（对应 Java DEFAULT_LIST_STATUS）
var purchaseDefaultListStatus = map[string]bool{"1": true, "3": true, "4": true}

// 待发货订单状态（对应 Java PENDING_DELIVERY_STATUS）
var purchasePendingDeliveryStatus = map[string]bool{"1": true, "3": true, "4": true}

// PurchaseMyList 当前供应商采购订单列表（对应 Java myList）
// 响应：{"code":200,"data":{"rows":[...],"total":N,"page":x,"size":y,"pageNum":x,"pageSize":y}}
func (h *SupplierHandler) PurchaseMyList(c *gin.Context) {
	supplierID, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "当前未登录或非供应商账号")
		return
	}
	status := c.Query("status")
	searchValue := c.Query("searchValue")
	pageNum, err := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	if err != nil || pageNum <= 0 {
		pageNum = 1
	}
	pageSize, err := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	if err != nil || pageSize <= 0 {
		pageSize = 10
	}

	// 指定状态时仅允许可见状态（对应 Java：非可见状态返回空页）
	if status != "" && !purchaseVisibleStatus[status] {
		ajaxPage(c, []model.PurchaseOrder{}, 0, pageNum, pageSize)
		return
	}

	query := h.db.Model(&model.PurchaseOrder{}).
		Where("del_flag = '0'").Where("supplier_id = ?", supplierID)
	if status != "" {
		query = query.Where("status = ?", status)
	}
	if searchValue != "" {
		query = query.Where("(order_no like ? or supplier_name like ?)", "%"+searchValue+"%", "%"+searchValue+"%")
	}

	// 先分页查询，再按默认可见状态内存过滤（对应 Java：startPage 后过滤 DEFAULT_LIST_STATUS）
	var total int64
	if err := query.Count(&total).Error; err != nil {
		ajaxError(c, "查询失败: "+err.Error())
		return
	}
	var list []model.PurchaseOrder
	if err := query.Order("create_time desc").Offset((pageNum - 1) * pageSize).Limit(pageSize).Find(&list).Error; err != nil {
		ajaxError(c, "查询失败: "+err.Error())
		return
	}

	filtered := list
	if status == "" {
		filtered = make([]model.PurchaseOrder, 0, len(list))
		for _, po := range list {
			if purchaseDefaultListStatus[po.Status] {
				filtered = append(filtered, po)
			}
		}
		// total 修正为过滤后的数量（Java 端 total 为分页前总数，此处修正更准确）
		total = int64(len(filtered))
	}
	// 聚合待发数量：列表卡片据此判断是否还能「去发货」，
	// 已全部发完的待收货订单不应再显示发货入口
	if len(filtered) > 0 {
		ids := make([]int64, 0, len(filtered))
		for _, po := range filtered {
			ids = append(ids, po.ID)
		}
		var pendingRows []struct {
			OrderID int64   `gorm:"column:order_id"`
			Pending float64 `gorm:"column:pending"`
		}
		if err := h.db.Table("t_purchase_order_detail").
			Select("order_id, COALESCE(SUM(pending_quantity), 0) AS pending").
			Where("order_id IN ?", ids).
			Group("order_id").
			Scan(&pendingRows).Error; err == nil {
			pendingMap := make(map[int64]float64, len(pendingRows))
			for _, row := range pendingRows {
				pendingMap[row.OrderID] = row.Pending
			}
			for i := range filtered {
				filtered[i].PendingQuantity = pendingMap[filtered[i].ID]
			}
		}
	}
	ajaxPage(c, filtered, total, pageNum, pageSize)
}

// PurchaseDetail 采购订单详情（含明细；对应 Java getInfo）
func (h *SupplierHandler) PurchaseDetail(c *gin.Context) {
	supplierID, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "当前未登录或非供应商账号")
		return
	}
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil || id <= 0 {
		ajaxError(c, "订单不存在")
		return
	}

	var po model.PurchaseOrder
	if err := h.db.First(&po, id).Error; err != nil {
		ajaxError(c, "订单不存在")
		return
	}
	// 越权校验：订单必须属于当前供应商
	if po.SupplierID != supplierID {
		ajaxError(c, "无权查看该订单")
		return
	}
	// 可见性校验：仅可见状态的订单允许查看
	if !purchaseVisibleStatus[po.Status] {
		ajaxError(c, "该订单当前不可查看")
		return
	}
	// 加载明细（对应 Java selectDetailListByOrderId，无 del_flag 过滤）
	var details []model.PurchaseOrderDetail
	if err := h.db.Where("order_id = ?", po.ID).Order("id asc").Find(&details).Error; err != nil {
		ajaxError(c, "查询失败: "+err.Error())
		return
	}
	po.DetailList = details
	// 采购员信息：下单账号关联 bff_user 取姓名/电话，缺省回退订单联系人字段
	var purchaser struct {
		NickName string `gorm:"column:nick_name"`
		Phone    string `gorm:"column:phone"`
	}
	h.db.Table("bff_user").Select("nick_name, phone").
		Where("username = ?", po.CreateBy).Take(&purchaser)
	po.PurchaserName = purchaser.NickName
	if po.PurchaserName == "" {
		po.PurchaserName = po.CreateBy
	}
	if po.PurchaserName == "" {
		po.PurchaserName = po.ContactPerson
	}
	po.PurchaserPhone = purchaser.Phone
	if po.PurchaserPhone == "" {
		po.PurchaserPhone = po.ContactPhone
	}
	if po.OrderType == "" {
		po.OrderType = "1" // 历史数据兜底：正常采购
	}
	ajaxData(c, po)
}

// PurchasePendingCount 待发货订单数量（首页徽标用；对应 Java pendingCount）
// 响应：{"code":200,"data":{"count":N}}
func (h *SupplierHandler) PurchasePendingCount(c *gin.Context) {
	supplierID, ok := h.currentSupplierID(c)
	if !ok {
		ajaxError(c, "当前未登录或非供应商账号")
		return
	}
	var count int64
	if err := h.db.Model(&model.PurchaseOrder{}).
		Where("del_flag = '0'").Where("supplier_id = ?", supplierID).
		Where("status IN ?", []string{"1", "3", "4"}).
		Where("EXISTS (SELECT 1 FROM t_purchase_order_detail d WHERE d.order_id = t_purchase_order.id AND d.pending_quantity > 0)").
		Count(&count).Error; err != nil {
		ajaxError(c, "查询失败: "+err.Error())
		return
	}
	ajaxData(c, gin.H{"count": count})
}
