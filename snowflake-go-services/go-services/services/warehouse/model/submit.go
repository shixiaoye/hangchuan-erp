package model

import (
	"time"

	cmnmodel "github.com/snowflake/erp/common/model"
)

// ========== 持久层：权威定义已上收到 common/model（Phase 1 / 决策项 D1）==========
//
// 这三张表原本在本包与 services/supplier/model 各有一份，且两侧都在写同一行。
// 现在统一成 common/model 的一份权威结构体，本包用别名接过来，DB 读写代码只改字段名。
//
// 别名之下字段名以 supplier 侧为准（它是主创建方），仓库端因此要改一批引用
// （WhID→WarehouseID、SubmitQty→Quantity、ReceiptQty→ActualQuantity 等）。

type (
	WhSubmit       = cmnmodel.OutboundSubmit
	WhSubmitDetail = cmnmodel.OutboundSubmitDetail
	WhSubmitLog    = cmnmodel.SubmitLog
)

// ========== 响应/请求投影：仓库 APP 的键名契约 ==========
//
// 为什么必须有这一层：仓库端接口原先直接把模型本身序列化返回，仓库 APP 按
// submitQty / receiptQty / materialNo / spec / whId / inboundOrderId 这些键取值
// （Dart 取不到键就 `?? 0`，**不会报错，只会静默显示 0**），而权威结构体的键名
// 是供应商端的 quantity / actualQuantity / materialCode / specification / warehouseId。
// 所以列定义可以合并，JSON 键名不能——合并只发生在持久层，出参走这层投影。
//
// 字段声明顺序与改造前保持一致，这样响应体是逐字节相同的，而不只是键集合相同。
// 权威定义里多出来的列（imageUrl/checkTime/checkerId/reviewerId/writeOffTime/
// createBy/updateBy 等）不在这里出现，出参因此和以前一样。

// WhSubmitVO 送货单出参/建单入参（键名 = 改造前 WhSubmit 的 json 标签）
type WhSubmitVO struct {
	ID               int64      `json:"id"`
	TenantID         int64      `json:"tenantId"`
	SubmitNo         string     `json:"submitNo"`
	SupplierID       int64      `json:"supplierId"`
	SupplierName     string     `json:"supplierName"`
	PurchaseOrderID  int64      `json:"purchaseOrderId"`
	PurchaseOrderNo  string     `json:"purchaseOrderNo"`
	DeliveryDate     *time.Time `json:"deliveryDate"`
	DeliveryNoteNo   string     `json:"deliveryNoteNo"` // 手写单号
	LicensePlate     string     `json:"licensePlate"`
	DriverName       string     `json:"driverName"`
	DriverPhone      string     `json:"driverPhone"`
	SubmitDate       time.Time  `json:"submitDate"` // 兼容旧前端：数据源 delivery_date，由调用处回填
	Status           string     `json:"status"`
	CheckStatus      string     `json:"checkStatus"`
	CheckRemark      string     `json:"checkRemark"`
	DiscrepancyCount int        `json:"discrepancyCount"`
	TotalQuantity    float64    `json:"totalQuantity"` // 明细汇总，非表列
	TotalVariety     int        `json:"totalVariety"`  // 明细品种数，非表列
	WhID             int64      `json:"whId"`
	WhName           string     `json:"whName"`
	ReviewRemark     string     `json:"reviewRemark"`
	InboundOrderID   int64      `json:"inboundOrderId"`
	ParentSubmitID   int64      `json:"parentSubmitId"` // 非空=补发单
	ReplenishStatus  string     `json:"replenishStatus"`
	WriteOffType     string     `json:"writeOffType"`   // 核销原因：1损坏 2规格不符 3已协商免补发
	WriteOffRemark   string     `json:"writeOffRemark"` // 核销说明
	Remark           string     `json:"remark"`
	DelFlag          string     `json:"delFlag"`
	CreateTime       time.Time  `json:"createTime"`
	UpdateTime       *time.Time `json:"updateTime"`

	DetailList  []WhSubmitDetailVO `json:"detailList,omitempty"`
	LogList     []WhSubmitLogVO    `json:"logList,omitempty"`
	TotalAmount float64            `json:"totalAmount"` // 列表口径：明细金额汇总（覆盖列值）
	TotalWeight float64            `json:"totalWeight"` // 明细总重汇总(kg)
}

// WhSubmitDetailVO 送货单明细出参/建单入参
type WhSubmitDetailVO struct {
	ID             int64   `json:"id"`
	SubmitID       int64   `json:"submitId"`
	ParentDetailID int64   `json:"parentDetailId"` // 捎带补发来源：原差异单明细ID（0=正常行）
	SubmitNo       string  `json:"submitNo"`       // 表里没这列，仅为出参
	MaterialID     int64   `json:"materialId"`
	MaterialNo     string  `json:"materialNo"`
	MaterialName   string  `json:"materialName"`
	Spec           string  `json:"spec"`
	Unit           string  `json:"unit"`
	UnitWeight     float64 `json:"unitWeight"` // 单重(kg)
	SubmitQty      float64 `json:"submitQty"`  // 送货数量
	TotalWeight    float64 `json:"totalWeight"`
	ReceiptQty     float64 `json:"receiptQty"` // 实收数量
	DiffQty        float64 `json:"diffQty"`    // 差异数量
	ReplenishedQty float64 `json:"replenishedQuantity"`
	UnitPrice      float64 `json:"unitPrice"`
	Amount         float64 `json:"amount"`
	Remark         string  `json:"remark"`

	// 质检信息（来自关联入库单明细，非本表列）
	QualifiedQty      float64 `json:"qualifiedQty"`
	UnqualifiedQty    float64 `json:"unqualifiedQty"`
	UnqualifiedReason string  `json:"unqualifiedReason"`
}

// WhSubmitLogVO 送货单操作日志出参
type WhSubmitLogVO struct {
	ID             int64     `json:"id"`
	SubmitID       int64     `json:"submitId"`
	SubmitNo       string    `json:"submitNo"`
	OperateType    string    `json:"operateType"`
	OperateContent string    `json:"operateContent"`
	OldStatus      string    `json:"oldStatus"`
	NewStatus      string    `json:"newStatus"`
	OperatorID     int64     `json:"operatorId"`
	OperatorName   string    `json:"operatorName"`
	OperateTime    time.Time `json:"operateTime"`
}

// 别名指向的是 common/model 里的类型，Go 不允许给非本地类型挂方法，
// 所以「权威 → 出参」写成包级函数；「出参 → 权威」的本体是本地 VO，用方法。

// SubmitToVO 权威结构体 → 仓库端出参。
// 只搬运仓库端契约里有的字段；SubmitDate / TotalQuantity / TotalVariety /
// TotalWeight 这几个本来就由调用处算完再填，不在这里推导。
func SubmitToVO(s WhSubmit) WhSubmitVO {
	return WhSubmitVO{
		ID: s.ID, TenantID: s.TenantID, SubmitNo: s.SubmitNo,
		SupplierID: s.SupplierID, SupplierName: s.SupplierName,
		PurchaseOrderID: s.PurchaseOrderID, PurchaseOrderNo: s.PurchaseOrderNo,
		DeliveryDate: s.DeliveryDate, DeliveryNoteNo: s.DeliveryNoteNo,
		LicensePlate: s.LicensePlate, DriverName: s.DriverName, DriverPhone: s.DriverPhone,
		Status: s.Status, CheckStatus: s.CheckStatus, CheckRemark: s.CheckRemark,
		DiscrepancyCount: s.DiscrepancyCount,
		WhID:             s.WarehouseID, WhName: s.WarehouseName,
		ReviewRemark: s.ReviewRemark, InboundOrderID: s.InboundReceiptID,
		ParentSubmitID: s.ParentSubmitID, ReplenishStatus: s.ReplenishStatus,
		WriteOffType: s.WriteOffType, WriteOffRemark: s.WriteOffRemark,
		Remark: s.Remark, DelFlag: s.DelFlag,
		CreateTime: s.CreateTime, UpdateTime: s.UpdateTime,
		TotalAmount: s.TotalAmount,
	}
}

// ToSubmit 仓库端建单入参 → 权威结构体（POST /api/warehouse/submit 用）。
// 反向映射必须显式写：入参键名是仓库端的 submitQty/receiptQty/whId，
// 不映射就会把 0 写进 quantity/actual_quantity/warehouse_id。
func (v WhSubmitVO) ToSubmit() WhSubmit {
	s := WhSubmit{
		ID: v.ID, TenantID: v.TenantID, SubmitNo: v.SubmitNo,
		SupplierID: v.SupplierID, SupplierName: v.SupplierName,
		PurchaseOrderID: v.PurchaseOrderID, PurchaseOrderNo: v.PurchaseOrderNo,
		DeliveryDate: v.DeliveryDate, DeliveryNoteNo: v.DeliveryNoteNo,
		LicensePlate: v.LicensePlate, DriverName: v.DriverName, DriverPhone: v.DriverPhone,
		Status: v.Status, CheckStatus: v.CheckStatus, CheckRemark: v.CheckRemark,
		DiscrepancyCount: v.DiscrepancyCount,
		WarehouseID:      v.WhID, WarehouseName: v.WhName,
		ReviewRemark: v.ReviewRemark, InboundReceiptID: v.InboundOrderID,
		ParentSubmitID: v.ParentSubmitID, ReplenishStatus: v.ReplenishStatus,
		WriteOffType: v.WriteOffType, WriteOffRemark: v.WriteOffRemark,
		Remark: v.Remark, DelFlag: v.DelFlag,
		CreateTime: v.CreateTime, UpdateTime: v.UpdateTime,
		TotalAmount: v.TotalAmount,
	}
	if len(v.DetailList) > 0 {
		s.DetailList = make([]WhSubmitDetail, 0, len(v.DetailList))
		for _, d := range v.DetailList {
			s.DetailList = append(s.DetailList, d.ToDetail())
		}
	}
	return s
}

// DetailToVO 明细出参
func DetailToVO(d WhSubmitDetail) WhSubmitDetailVO {
	return WhSubmitDetailVO{
		ID: d.ID, SubmitID: d.SubmitID, ParentDetailID: d.ParentDetailID,
		MaterialID: d.MaterialID, MaterialNo: d.MaterialCode, MaterialName: d.MaterialName,
		Spec: d.Specification, Unit: d.Unit, UnitWeight: d.UnitWeight,
		SubmitQty: d.Quantity, TotalWeight: d.TotalWeight, ReceiptQty: d.ActualQuantity,
		DiffQty: d.DiscrepancyQuantity, ReplenishedQty: d.ReplenishedQuantity,
		UnitPrice: d.UnitPrice, Amount: d.Amount, Remark: d.Remark,
	}
}

// ToDetail 明细入参 → 权威结构体
func (v WhSubmitDetailVO) ToDetail() WhSubmitDetail {
	return WhSubmitDetail{
		ID: v.ID, SubmitID: v.SubmitID, ParentDetailID: v.ParentDetailID,
		MaterialID: v.MaterialID, MaterialCode: v.MaterialNo, MaterialName: v.MaterialName,
		Specification: v.Spec, Unit: v.Unit, UnitWeight: v.UnitWeight,
		Quantity: v.SubmitQty, TotalWeight: v.TotalWeight, ActualQuantity: v.ReceiptQty,
		DiscrepancyQuantity: v.DiffQty, ReplenishedQuantity: v.ReplenishedQty,
		UnitPrice: v.UnitPrice, Amount: v.Amount, Remark: v.Remark,
	}
}

// LogToVO 日志出参
func LogToVO(l WhSubmitLog) WhSubmitLogVO {
	return WhSubmitLogVO{
		ID: l.ID, SubmitID: l.SubmitID, SubmitNo: l.SubmitNo,
		OperateType: l.OperationType, OperateContent: l.OperationContent,
		OldStatus: l.OldStatus, NewStatus: l.NewStatus,
		OperatorID: l.OperatorID, OperatorName: l.OperatorName,
		OperateTime: l.OperationTime,
	}
}

// SubmitVOs 批量映射（列表接口用）
func SubmitVOs(list []WhSubmit) []WhSubmitVO {
	out := make([]WhSubmitVO, 0, len(list))
	for _, s := range list {
		out = append(out, SubmitToVO(s))
	}
	return out
}

// DetailVOs 批量映射
func DetailVOs(list []WhSubmitDetail) []WhSubmitDetailVO {
	out := make([]WhSubmitDetailVO, 0, len(list))
	for _, d := range list {
		out = append(out, DetailToVO(d))
	}
	return out
}

// LogVOs 批量映射
func LogVOs(list []WhSubmitLog) []WhSubmitLogVO {
	out := make([]WhSubmitLogVO, 0, len(list))
	for _, l := range list {
		out = append(out, LogToVO(l))
	}
	return out
}
