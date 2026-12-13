package handler

import (
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/snowflake/erp/common/response"
	"github.com/snowflake/erp/common/tenant"
	mm "github.com/snowflake/erp/services/material/model"
	"gorm.io/gorm"
)

type MaterialHandler struct {
	db *gorm.DB
}

func NewMaterialHandler(db *gorm.DB) *MaterialHandler {
	return &MaterialHandler{db: db}
}

func (h *MaterialHandler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/list", h.ListMaterials)
	rg.GET("/:id", h.GetMaterial)
	rg.POST("", h.CreateMaterial)
	rg.PUT("/:id", h.UpdateMaterial)
	rg.DELETE("/:id", h.DeleteMaterial)
	rg.GET("/categories", h.ListCategories)
	rg.POST("/categories", h.CreateCategory)
	rg.PUT("/categories/:id", h.UpdateCategory)
	rg.DELETE("/categories/:id", h.DeleteCategory)
}

// withStockAgg 给查询挂上“聚合库存”：stock 不是 t_material 的列，
// 只有这条 Select+JOIN 出来的 `AS stock` 别名才是真值。
// 列表与详情必须走同一个口径 —— 否则详情永远返回 0（§3.8 记的就是这个坑）。
// 注意：用了它就必须把结果扫进 mm.MatMaterialWithStock（带 Stock 字段的读投影）。
func withStockAgg(q *gorm.DB) *gorm.DB {
	return q.Select("t_material.*, COALESCE(SUM(s.quantity), 0) AS stock").
		Joins("LEFT JOIN t_material_stock s ON s.material_id = t_material.id AND s.tenant_id = t_material.tenant_id").
		Group("t_material.id")
}

// currentOperator 取当前登录用户名，用于 create_by/update_by 留痕。
//
// 只认网关注入的 X-User-Name，不读 gin context：本服务（和 production/purchase/supplier
// 一样）没挂 AuthMiddleware —— 只有 auth、upms 挂了（见 cmd/material/main.go 与
// common/erpdev/erpdev.go），所以 c.Get("username") 在这里恒为空，写成读 context 就是一个
// 看起来对、实际永远不留痕的空操作。口径与 production/purchase 的 currentUser 一致。
// 取不到就写空串，不阻断业务写入。
func currentOperator(c *gin.Context) string {
	return c.GetHeader("X-User-Name")
}

// duplicateMaterialMsg 物料唯一键冲突时给前端的可读提示。
// t_material 有两个唯一键：uk_material_code(编码，全局唯一) 与
// uk_material_unique(同租户下 名称+规格+长度+材质，见 §7 D6 索引租户化)。
// 撞任一都属“已存在”，应提示而非裸 500（docs §3.14 记的缺陷：handler 把 err 吃了、只回“创建失败”）。
const duplicateMaterialMsg = "物料已存在：编码需唯一，且同租户下「名称+规格+长度+材质」不可重复，请核对后再提交"

// isDuplicateKey 判断是否 MySQL 唯一键冲突(1062 / Duplicate entry)。
// 用字符串判定而非 *mysql.MySQLError，是为了不把 go-sql-driver/mysql 从间接依赖
// 提成直接依赖（会动 go.mod）；1062 报错文案固定含 "Error 1062" 与 "Duplicate entry"，足够精确。
func isDuplicateKey(err error) bool {
	if err == nil {
		return false
	}
	msg := strings.ToLower(err.Error())
	return strings.Contains(msg, "duplicate entry") || strings.Contains(msg, "error 1062")
}

// statusFilterParam 解释列表的 status 查询参数：
//   - 不传 / 空 → '0'（与改造前完全一致，老调用方（映射管理选料）行为不变）；
//   - 'all' → 不加条件（管理端要看被软删/停用的行，否则「删除」后永远找不回来，
//     也没法重新启用 —— 物料软删是把 status 写成 '1'，不是独立标记列）；
//   - 其它值 → 按该值精确过滤。
func statusFilterParam(c *gin.Context) string {
	return c.DefaultQuery("status", "0")
}

func (h *MaterialHandler) ListMaterials(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("pageNum", "1"))
	size, _ := strconv.Atoi(c.DefaultQuery("pageSize", "10"))
	keyword := c.Query("keyword")
	categoryID := c.Query("categoryId")

	var total int64
	var list []mm.MatMaterialWithStock
	query := h.db.Model(&mm.MatMaterial{})
	if status := statusFilterParam(c); status != "all" {
		// 带表前缀：与下面 JOIN t_material_stock 后的裸列名同义且更稳（避免将来加列时撞 1052）
		query = query.Where("t_material.status = ?", status)
	}
	if tid, enforce := tenant.FromRequest(c); enforce {
		// 带表前缀：后续 JOIN t_material_stock 后裸 tenant_id 会报列歧义(1052)
		query = query.Where("t_material.tenant_id = ?", tid)
	}
	if keyword != "" {
		query = query.Where("material_code LIKE ? OR material_name LIKE ?", "%"+keyword+"%", "%"+keyword+"%")
	}
	if categoryID != "" {
		query = query.Where("category_id = ?", categoryID)
	}
	query.Count(&total)
	// 联查 t_material_stock 汇总库存（LEFT JOIN + GROUP BY，无库存为 0；库存按物料同租户汇总）
	withStockAgg(query).
		Offset((page - 1) * size).Limit(size).
		Order("t_material.create_time DESC").
		Scan(&list)
	response.SuccessPage(c, list, total, page, size)
}

func (h *MaterialHandler) GetMaterial(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	// 与列表走同一条聚合查询：早期这里用 db.First(&m, id)，`SELECT *` 里根本没有 stock 列，
	// 所以详情响应的 stock 恒为 0，与列表口径自相矛盾（GORM 不报错，属静默错值）。
	var m mm.MatMaterialWithStock
	if err := withStockAgg(h.db.Model(&mm.MatMaterial{})).
		Where("t_material.id = ?", id).First(&m).Error; err != nil {
		response.Error(c, 500, "物料不存在")
		return
	}
	if !tenant.TenantAccessible(c, m.TenantID) {
		response.Forbidden(c, "无权访问该物料")
		return
	}
	response.Success(c, m)
}

func (h *MaterialHandler) CreateMaterial(c *gin.Context) {
	var req mm.MatMaterial
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	req.TenantID = tenant.BodyTenantID(c, req.TenantID)
	// 操作人以登录态为准，不信任请求体里可能带来的 createBy/updateBy：
	// 早期这里根本不写这两列，管理端建的物料永远没有操作人，
	// 而供应商端自动建料写了 create_by —— 同一列在两条路径上一边有值一边 NULL。
	uname := currentOperator(c)
	req.CreateBy, req.UpdateBy = uname, uname
	req.CreateTime = time.Now()
	req.UpdateTime = time.Now()
	if req.Status == "" {
		req.Status = "0"
	}
	if err := h.db.Create(&req).Error; err != nil {
		if isDuplicateKey(err) {
			response.Error(c, 409, duplicateMaterialMsg)
			return
		}
		response.ServerError(c, "创建失败")
		return
	}
	response.Success(c, req)
}

func (h *MaterialHandler) UpdateMaterial(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var req mm.MatMaterial
	if err := c.ShouldBindJSON(&req); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	var cur mm.MatMaterial
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "物料不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该物料")
		return
	}
	// 改业务键(名称/规格/长度/材质)同样可能撞 uk_material_unique —— 早期这里没接 Updates 的
	// 返回值，冲突被静默吞掉、照样回 Success（实则没改），与 Create 的友好提示必须同口径。
	if err := h.db.Model(&mm.MatMaterial{}).Where("id = ?", id).Updates(map[string]interface{}{
		"material_name": req.MaterialName, "specification": req.Specification,
		"material_type": req.MaterialType, "length": req.Length, "unit": req.Unit,
		"category_id": req.CategoryID, "category_name": req.CategoryName,
		"status": req.Status, "remark": req.Remark, "update_time": time.Now(),
		"update_by": currentOperator(c),
	}).Error; err != nil {
		if isDuplicateKey(err) {
			response.Error(c, 409, duplicateMaterialMsg)
			return
		}
		response.ServerError(c, "更新失败")
		return
	}
	response.Success(c, nil)
}

func (h *MaterialHandler) DeleteMaterial(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var cur mm.MatMaterial
	if err := h.db.Select("tenant_id").First(&cur, id).Error; err != nil {
		response.Error(c, 500, "物料不存在")
		return
	}
	if !tenant.TenantAccessible(c, cur.TenantID) {
		response.Forbidden(c, "无权操作该物料")
		return
	}
	// 软删也留操作人（与 UpdateMaterial 同口径）
	h.db.Model(&mm.MatMaterial{}).Where("id = ?", id).Updates(map[string]interface{}{
		"status": "1", "update_by": currentOperator(c),
	})
	response.Success(c, nil)
}

func (h *MaterialHandler) ListCategories(c *gin.Context) {
	var list []mm.MatCategory
	query := h.db.Model(&mm.MatCategory{})
	if status := statusFilterParam(c); status != "all" {
		query = query.Where("status = ?", status)
	}
	query.Order("sort_order ASC").Find(&list)
	response.Success(c, list)
}

// duplicateCategoryMsg 分类编码唯一键冲突提示（与物料同口径）。
const duplicateCategoryMsg = "分类编码已存在，请换一个编码"

func (h *MaterialHandler) CreateCategory(c *gin.Context) {
	var cat mm.MatCategory
	if err := c.ShouldBindJSON(&cat); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	// category_code / category_name 在 DB 是 NOT NULL，且 code 有唯一键。
	// 早期这里既不校验必填、也不接 Create 的返回值：撞唯一键时 GORM 报错被吞掉，
	// 照样回 Success（返回的 id 还是 0）—— 前端提示“保存成功”但库里什么都没多。
	if strings.TrimSpace(cat.CategoryCode) == "" || strings.TrimSpace(cat.CategoryName) == "" {
		response.BadRequest(c, "分类编码和分类名称不能为空")
		return
	}
	if cat.Status == "" {
		cat.Status = "0"
	}
	uname := currentOperator(c)
	cat.CreateBy, cat.UpdateBy = uname, uname
	if err := h.db.Create(&cat).Error; err != nil {
		if isDuplicateKey(err) {
			response.Error(c, 409, duplicateCategoryMsg)
			return
		}
		response.ServerError(c, "创建失败")
		return
	}
	response.Success(c, cat)
}

func (h *MaterialHandler) UpdateCategory(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var cat mm.MatCategory
	if err := c.ShouldBindJSON(&cat); err != nil {
		response.BadRequest(c, "参数错误")
		return
	}
	// 自己当自己的上级会让分类树出现环（前端/APP 递归展示会转不完）。
	if cat.ParentID == id {
		response.BadRequest(c, "上级分类不能是自己")
		return
	}
	if strings.TrimSpace(cat.CategoryName) == "" {
		response.BadRequest(c, "分类名称不能为空")
		return
	}
	// 早期这里只更新 name/sort/status：parent_id 与 remark 传了也不生效
	// （PC 端改错上级、补备注都是静默失效），与 Create 支持的字段不对齐。
	// category_code 保持不可改 —— 它是唯一键且已被历史物料行引用。
	if err := h.db.Model(&mm.MatCategory{}).Where("id = ?", id).Updates(map[string]interface{}{
		"category_name": cat.CategoryName, "parent_id": cat.ParentID,
		"sort_order": cat.SortOrder, "status": cat.Status,
		"remark": cat.Remark, "update_by": currentOperator(c),
	}).Error; err != nil {
		if isDuplicateKey(err) {
			response.Error(c, 409, duplicateCategoryMsg)
			return
		}
		response.ServerError(c, "更新失败")
		return
	}
	response.Success(c, nil)
}

func (h *MaterialHandler) DeleteCategory(c *gin.Context) {
	id, _ := strconv.ParseInt(c.Param("id"), 10, 64)
	var count int64
	h.db.Model(&mm.MatMaterial{}).Where("category_id = ?", id).Count(&count)
	if count > 0 {
		response.Error(c, 500, "该分类下有物料，无法删除")
		return
	}
	h.db.Delete(&mm.MatCategory{}, id)
	response.Success(c, nil)
}
